import Foundation
import SwiftData

/// Summary returned by `MissalRepository.syncOfflineHorizon(...)`.
struct MissalSyncSummary: Equatable, Sendable {
    let fetchedNew: Int
    let updatedChanged: Int
    let skippedUnchanged: Int
    let cachedHorizonDays: Int
}

/// Offline-first repository for daily Mass readings and liturgical day metadata.
///
/// Guarantees 30+ days of offline availability once synced while NEVER overwriting
/// unchanged local data:
/// 1. In-memory cache (instant, shared across Home & Missal tabs)
/// 2. Durable full-day disk cache (`Application Support/VerbumOfflineCache/MissalDays/`)
///    retaining full readings + Daily Patristic Reflection commentary + SHA-256 content hash
/// 3. SwiftData `MissalReadingEntity` mirror (kept in sync only when SHA-256 changes)
/// 4. Conditional HTTPS delta sync (`If-None-Match` / `If-Modified-Since` + SHA-256 diff)
/// 5. Rolling 31-day background offline horizon (`today - 1 ... today + 30`) that skips
///    already-cached dates and only fetches new days or genuine liturgical updates.
@MainActor
final class MissalRepository: ObservableObject {

    static let shared = MissalRepository()

    private let apiClient: VerbumAPIClient?
    private let modelContext: ModelContext
    private let readingsService: DailyReadingsService
    private let calendarService: LiturgicalCalendarService
    private let metadataStore: SyncMetadataStore
    private let dayStorageDirectory: URL

    private var memoryCache: [String: DailyReadings] = [:]
    private var horizonSyncTask: Task<MissalSyncSummary, Never>?

    /// Re-check near-term cached days (`today..+3`) for liturgical updates at most once per 24h.
    private let nearTermUpdateCheckInterval: TimeInterval = 24 * 60 * 60
    /// Prune past offline day files older than 60 days to keep disk usage tiny.
    private let pastRetentionDays: Int = 60

    private static let displayDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .full
        formatter.timeStyle = .none
        return formatter
    }()

    init(
        apiClient: VerbumAPIClient? = nil,
        modelContext: ModelContext? = nil,
        readingsService: DailyReadingsService = .shared,
        calendarService: LiturgicalCalendarService = .shared,
        metadataStore: SyncMetadataStore = .shared,
        dayStorageDirectory: URL? = nil
    ) {
        self.apiClient = apiClient
        self.modelContext = modelContext ?? VerbumDatabase.modelContainer.mainContext
        self.readingsService = readingsService
        self.calendarService = calendarService
        self.metadataStore = metadataStore
        self.dayStorageDirectory = dayStorageDirectory ?? OfflineStoragePaths.persistentDirectory(named: "MissalDays")
    }

    // MARK: - Public Async API

    /// Loads real daily Mass readings for `date`, serving durable offline cache first unless `forceRefresh` is true.
    /// When `forceRefresh` is true, performs a conditional check and ONLY overwrites storage if SHA-256 changed.
    func fetchDailyReadings(for date: Date, forceRefresh: Bool = false) async -> DailyReadings {
        let dateKey = LiturgicalCalendarService.dateKey(for: date)
        let displayDate = Self.displayDateFormatter.string(from: date)

        if !forceRefresh, let cached = memoryCache[dateKey], !cached.readings.isEmpty {
            scheduleNearTermUpdateCheckIfDue(for: date, dateKey: dateKey)
            return cached
        }

        // 1. Check durable full-day disk cache (includes Patristic Reflection commentary!)
        if !forceRefresh, let storedPayload = loadStoredDayPayload(for: dateKey), !storedPayload.readings.isEmpty {
            let litDay = await calendarService.liturgicalDay(for: date)
            let composed = composeDailyReadings(
                dateKey: dateKey,
                displayDate: displayDate,
                liturgicalDay: litDay,
                readings: storedPayload.readings,
                evangelizoTitle: storedPayload.liturgicalTitle,
                saint: storedPayload.saint ?? litDay.saintOfDay,
                commentary: storedPayload.commentary,
                notice: nil
            )
            memoryCache[dateKey] = composed
            scheduleNearTermUpdateCheckIfDue(for: date, dateKey: dateKey)
            return composed
        }

        // 2. Fallback to legacy SwiftData cache if disk file not yet written
        if !forceRefresh, let persisted = loadCachedReadings(for: dateKey), !persisted.isEmpty {
            let litDay = await calendarService.liturgicalDay(for: date)
            let composed = composeDailyReadings(
                dateKey: dateKey,
                displayDate: displayDate,
                liturgicalDay: litDay,
                readings: persisted.map(\.reading),
                evangelizoTitle: persisted.first?.feastOrMemorial,
                saint: litDay.saintOfDay,
                commentary: nil,
                notice: nil
            )
            memoryCache[dateKey] = composed
            scheduleNearTermUpdateCheckIfDue(for: date, dateKey: dateKey)
            return composed
        }

        // 3. Conditional network fetch (LitCal + Evangelizo in parallel)
        let metaKey = metadataKey(for: dateKey)
        let existingMeta = await metadataStore.metadata(for: metaKey)

        async let litDayTask = calendarService.liturgicalDay(for: date, forceRefresh: forceRefresh)
        async let readingsTask: Result<DailyReadingsFetchResult, Error> = {
            do {
                return .success(try await readingsService.fetchReadingsConditional(
                    for: date,
                    existingMetadata: existingMeta
                ))
            } catch {
                return .failure(error)
            }
        }()

        let litDay = await litDayTask
        let readingsResult = await readingsTask

        switch readingsResult {
        case .success(.notModified(let etag, let lastModified)):
            // Unchanged upstream — do NOT overwrite disk or SwiftData; just touch lastCheckedAt!
            await metadataStore.recordCheckedUnchanged(for: metaKey, etag: etag, lastModified: lastModified)
            if let storedPayload = loadStoredDayPayload(for: dateKey), !storedPayload.readings.isEmpty {
                let composed = composeDailyReadings(
                    dateKey: dateKey,
                    displayDate: displayDate,
                    liturgicalDay: litDay,
                    readings: storedPayload.readings,
                    evangelizoTitle: storedPayload.liturgicalTitle,
                    saint: storedPayload.saint ?? litDay.saintOfDay,
                    commentary: storedPayload.commentary,
                    notice: nil
                )
                memoryCache[dateKey] = composed
                return composed
            }
            if let existing = memoryCache[dateKey] { return existing }
            return composeDailyReadings(
                dateKey: dateKey,
                displayDate: displayDate,
                liturgicalDay: litDay,
                readings: [],
                evangelizoTitle: nil,
                saint: litDay.saintOfDay,
                commentary: nil,
                notice: "Readings for this date are not yet published."
            )

        case .success(.updated(let payload, let etag, let lastModified)) where !payload.readings.isEmpty:
            // Only persist if SHA-256 differs from what we already have on disk
            let existingStored = loadStoredDayPayload(for: dateKey)
            if existingStored?.contentSha256 != payload.contentSha256 {
                saveStoredDayPayload(payload)
                persistReadings(payload.readings, dateKey: dateKey, season: litDay.season, feast: litDay.celebration)
                await metadataStore.recordUpdated(
                    for: metaKey,
                    sha256: payload.contentSha256,
                    etag: etag,
                    lastModified: lastModified
                )
            } else {
                await metadataStore.recordCheckedUnchanged(for: metaKey, etag: etag, lastModified: lastModified)
            }

            let composed = composeDailyReadings(
                dateKey: dateKey,
                displayDate: displayDate,
                liturgicalDay: litDay,
                readings: payload.readings,
                evangelizoTitle: payload.liturgicalTitle,
                saint: payload.saint ?? litDay.saintOfDay,
                commentary: payload.commentary,
                notice: nil
            )
            memoryCache[dateKey] = composed
            return composed

        case .success(.updated):
            return composeDailyReadings(
                dateKey: dateKey,
                displayDate: displayDate,
                liturgicalDay: litDay,
                readings: [],
                evangelizoTitle: nil,
                saint: litDay.saintOfDay,
                commentary: nil,
                notice: "Readings for this date are not yet published."
            )

        case .failure(let error):
            // Offline or error: preserve and serve any stored full-day payload or SwiftData cache
            if let storedPayload = loadStoredDayPayload(for: dateKey), !storedPayload.readings.isEmpty {
                let composed = composeDailyReadings(
                    dateKey: dateKey,
                    displayDate: displayDate,
                    liturgicalDay: litDay,
                    readings: storedPayload.readings,
                    evangelizoTitle: storedPayload.liturgicalTitle,
                    saint: storedPayload.saint ?? litDay.saintOfDay,
                    commentary: storedPayload.commentary,
                    notice: "Showing saved offline readings."
                )
                memoryCache[dateKey] = composed
                return composed
            }
            if let persisted = loadCachedReadings(for: dateKey), !persisted.isEmpty {
                return composeDailyReadings(
                    dateKey: dateKey,
                    displayDate: displayDate,
                    liturgicalDay: litDay,
                    readings: persisted.map(\.reading),
                    evangelizoTitle: persisted.first?.feastOrMemorial,
                    saint: litDay.saintOfDay,
                    commentary: nil,
                    notice: "Showing saved offline readings."
                )
            }

            let notice: String
            if let serviceError = error as? DailyReadingsServiceError {
                notice = serviceError.localizedDescription
            } else {
                notice = "Connect to the internet to download Mass readings for this date."
            }

            return composeDailyReadings(
                dateKey: dateKey,
                displayDate: displayDate,
                liturgicalDay: litDay,
                readings: [],
                evangelizoTitle: nil,
                saint: litDay.saintOfDay,
                commentary: nil,
                notice: notice
            )
        }
    }

    // MARK: - 30-Day Rolling Offline Horizon Sync (Delta-Only, Zero Unnecessary Overwrites)

    /// Quietly ensures at least a full month (`daysBehind` yesterday through `daysAhead` = 30 days ahead)
    /// of authentic daily Mass readings + Patristic Reflections are persisted locally for offline use.
    ///
    /// - Skips any date already cached locally (zero network call, zero overwrite).
    /// - Checks near-term days (`today...today+3`) only when `lastCheckedAt > 24h`, updating ONLY if SHA-256 changed.
    /// - Stops gracefully on offline/network errors without disturbing cached data.
    @discardableResult
    func syncOfflineHorizon(
        around referenceDate: Date = Date(),
        daysAhead: Int = 30,
        daysBehind: Int = 1
    ) async -> MissalSyncSummary {
        if let existing = horizonSyncTask {
            return await existing.value
        }

        let task = Task<MissalSyncSummary, Never> {
            await self.performOfflineHorizonSync(
                around: referenceDate,
                daysAhead: daysAhead,
                daysBehind: daysBehind
            )
        }
        horizonSyncTask = task
        let summary = await task.value
        horizonSyncTask = nil
        return summary
    }

    /// Counts how many days in `[referenceDate ... referenceDate + daysAhead]` currently have
    /// full offline Mass readings stored locally.
    func cachedHorizonDayCount(around referenceDate: Date = Date(), daysAhead: Int = 30) -> Int {
        let cal = Calendar.current
        var count = 0
        for offset in 0...daysAhead {
            guard let target = cal.date(byAdding: .day, value: offset, to: referenceDate) else { continue }
            let key = LiturgicalCalendarService.dateKey(for: target)
            if hasDurableReadings(for: key) {
                count += 1
            }
        }
        return count
    }

    private func performOfflineHorizonSync(
        around referenceDate: Date,
        daysAhead: Int,
        daysBehind: Int
    ) async -> MissalSyncSummary {
        let cal = Calendar.current
        // First ensure liturgical calendar covers today + 45 days (crossing Dec/Jan cleanly)
        await calendarService.syncCalendarWindow(around: referenceDate)

        // Prioritize today first, then forward 1...30, then yesterday (-1)
        var offsets: [Int] = Array(0...max(0, daysAhead))
        if daysBehind > 0 {
            offsets.append(contentsOf: (1...daysBehind).map { -$0 })
        }

        var fetchedNew = 0
        var updatedChanged = 0
        var skippedUnchanged = 0
        var consecutiveNetworkFailures = 0

        for offset in offsets {
            guard !Task.isCancelled else { break }
            guard let targetDate = cal.date(byAdding: .day, value: offset, to: referenceDate) else { continue }
            let key = LiturgicalCalendarService.dateKey(for: targetDate)
            let metaKey = metadataKey(for: key)
            let existingPayload = loadStoredDayPayload(for: key)
            let existingMeta = await metadataStore.metadata(for: metaKey)

            if let existingPayload, !existingPayload.readings.isEmpty {
                // Already cached locally! Only re-check near-term days (today..+3) if >24h stale
                let isNearTerm = (0...3).contains(offset)
                let dueForCheck = isNearTerm && (existingMeta?.needsOnlineCheck(interval: nearTermUpdateCheckInterval, now: referenceDate) ?? true)
                guard dueForCheck else {
                    skippedUnchanged += 1
                    continue
                }
            }

            do {
                let result = try await readingsService.fetchReadingsConditional(
                    for: targetDate,
                    existingMetadata: existingMeta
                )
                consecutiveNetworkFailures = 0

                switch result {
                case .notModified(let etag, let lastModified):
                    await metadataStore.recordCheckedUnchanged(for: metaKey, etag: etag, lastModified: lastModified)
                    skippedUnchanged += 1

                case .updated(let payload, let etag, let lastModified) where !payload.readings.isEmpty:
                    if existingPayload?.contentSha256 == payload.contentSha256 {
                        await metadataStore.recordCheckedUnchanged(for: metaKey, etag: etag, lastModified: lastModified)
                        skippedUnchanged += 1
                    } else {
                        let litDay = await calendarService.liturgicalDay(for: targetDate)
                        saveStoredDayPayload(payload)
                        persistReadings(payload.readings, dateKey: key, season: litDay.season, feast: litDay.celebration)
                        await metadataStore.recordUpdated(
                            for: metaKey,
                            sha256: payload.contentSha256,
                            etag: etag,
                            lastModified: lastModified
                        )
                        if existingPayload == nil {
                            fetchedNew += 1
                        } else {
                            updatedChanged += 1
                        }
                    }

                case .updated:
                    skippedUnchanged += 1
                }
            } catch DailyReadingsServiceError.dateOutOfRange {
                // Evangelizo ±30-day boundary reached — stop forward scan cleanly
                if offset > 0 { break }
            } catch {
                consecutiveNetworkFailures += 1
                if consecutiveNetworkFailures >= 2 {
                    // Device appears offline — stop immediately without touching existing offline cache
                    break
                }
            }
        }

        pruneExpiredPastDays(before: referenceDate)

        let covered = cachedHorizonDayCount(around: referenceDate, daysAhead: daysAhead)
        return MissalSyncSummary(
            fetchedNew: fetchedNew,
            updatedChanged: updatedChanged,
            skippedUnchanged: skippedUnchanged,
            cachedHorizonDays: covered
        )
    }

    /// Synchronous best-effort cached lookup (for instant first-frame display without spinner when cached).
    func cachedDailyReadings(for date: Date) -> DailyReadings? {
        let key = LiturgicalCalendarService.dateKey(for: date)
        if let mem = memoryCache[key] { return mem }
        guard let stored = loadStoredDayPayload(for: key), !stored.readings.isEmpty else { return nil }
        let litDay = calendarService.localFallbackDay(for: date)
        let displayDate = Self.displayDateFormatter.string(from: date)
        return composeDailyReadings(
            dateKey: key,
            displayDate: displayDate,
            liturgicalDay: litDay,
            readings: stored.readings,
            evangelizoTitle: stored.liturgicalTitle,
            saint: stored.saint ?? litDay.saintOfDay,
            commentary: stored.commentary,
            notice: nil
        )
    }

    func gospelHighlight(from readings: DailyReadings) -> (text: String, reference: String)? {
        guard let gospel = readings.gospel else { return nil }
        let clean = gospel.text
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }

        var excerpt = ""
        clean.enumerateSubstrings(in: clean.startIndex..<clean.endIndex, options: .bySentences) { sentence, _, _, stop in
            guard let sentence else { return }
            let trimmed = sentence.trimmingCharacters(in: .whitespaces)
            if excerpt.isEmpty {
                excerpt = trimmed
            } else if excerpt.count + trimmed.count + 1 <= 185 {
                excerpt += " " + trimmed
            } else {
                stop = true
            }
            if excerpt.count >= 110 {
                stop = true
            }
        }

        let finalExcerpt = excerpt.isEmpty ? String(clean.prefix(170)) : excerpt
        return (finalExcerpt, gospel.reference)
    }

    func getVerseOfTheDay() -> Verse {
        Verse(
            bookId: 50,
            bookName: "John",
            chapter: 1,
            verseNumber: 14,
            text: "And the Word became flesh and dwelt among us, and we have seen his glory, glory as of the only Son from the Father, full of grace and truth."
        )
    }

    // MARK: - Background Conditional Check Helper

    private func scheduleNearTermUpdateCheckIfDue(for date: Date, dateKey: String) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let target = cal.startOfDay(for: date)
        let diffDays = cal.dateComponents([.day], from: today, to: target).day ?? 99
        guard (0...3).contains(diffDays) else { return }

        Task(priority: .utility) { [weak self] in
            guard let self else { return }
            let metaKey = self.metadataKey(for: dateKey)
            let meta = await self.metadataStore.metadata(for: metaKey)
            guard meta?.needsOnlineCheck(interval: self.nearTermUpdateCheckInterval) ?? true else { return }

            guard let result = try? await self.readingsService.fetchReadingsConditional(
                for: date,
                existingMetadata: meta
            ) else { return }

            switch result {
            case .notModified(let etag, let lastModified):
                await self.metadataStore.recordCheckedUnchanged(for: metaKey, etag: etag, lastModified: lastModified)
            case .updated(let payload, let etag, let lastModified) where !payload.readings.isEmpty:
                let existing = self.loadStoredDayPayload(for: dateKey)
                guard existing?.contentSha256 != payload.contentSha256 else {
                    await self.metadataStore.recordCheckedUnchanged(for: metaKey, etag: etag, lastModified: lastModified)
                    return
                }
                let litDay = await self.calendarService.liturgicalDay(for: date)
                self.saveStoredDayPayload(payload)
                self.persistReadings(payload.readings, dateKey: dateKey, season: litDay.season, feast: litDay.celebration)
                await self.metadataStore.recordUpdated(
                    for: metaKey,
                    sha256: payload.contentSha256,
                    etag: etag,
                    lastModified: lastModified
                )
                let display = Self.displayDateFormatter.string(from: date)
                self.memoryCache[dateKey] = self.composeDailyReadings(
                    dateKey: dateKey,
                    displayDate: display,
                    liturgicalDay: litDay,
                    readings: payload.readings,
                    evangelizoTitle: payload.liturgicalTitle,
                    saint: payload.saint ?? litDay.saintOfDay,
                    commentary: payload.commentary,
                    notice: nil
                )
            case .updated:
                break
            }
        }
    }

    // MARK: - Durable Full-Day Disk Persistence

    private func metadataKey(for dateKey: String) -> String {
        "missal_day_\(dateKey)"
    }

    private func dayFileURL(for dateKey: String) -> URL {
        dayStorageDirectory.appendingPathComponent("\(dateKey).json")
    }

    private func hasDurableReadings(for dateKey: String) -> Bool {
        if let payload = loadStoredDayPayload(for: dateKey), !payload.readings.isEmpty {
            return true
        }
        if let persisted = loadCachedReadings(for: dateKey), !persisted.isEmpty {
            return true
        }
        return false
    }

    private func loadStoredDayPayload(for dateKey: String) -> EvangelizoDayPayload? {
        let url = dayFileURL(for: dateKey)
        guard let data = try? Data(contentsOf: url),
              let payload = try? JSONDecoder().decode(EvangelizoDayPayload.self, from: data) else {
            return nil
        }
        return payload
    }

    private func saveStoredDayPayload(_ payload: EvangelizoDayPayload) {
        try? FileManager.default.createDirectory(at: dayStorageDirectory, withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(payload) else { return }
        try? data.write(to: dayFileURL(for: payload.dateKey), options: .atomic)
    }

    private func pruneExpiredPastDays(before referenceDate: Date) {
        guard let cutoff = Calendar.current.date(byAdding: .day, value: -pastRetentionDays, to: referenceDate) else { return }
        let cutoffKey = LiturgicalCalendarService.dateKey(for: cutoff)
        guard let files = try? FileManager.default.contentsOfDirectory(at: dayStorageDirectory, includingPropertiesForKeys: nil) else {
            return
        }
        for file in files where file.pathExtension == "json" {
            let key = file.deletingPathExtension().lastPathComponent
            if key.count == 10 && key < cutoffKey {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    // MARK: - SwiftData Persistence

    private struct PersistedReadingItem {
        let reading: MissalReading
        let feastOrMemorial: String?
    }

    private func loadCachedReadings(for dateKey: String) -> [PersistedReadingItem]? {
        let descriptor = FetchDescriptor<MissalReadingEntity>(
            predicate: #Predicate { $0.date == dateKey }
        )
        guard let entities = try? modelContext.fetch(descriptor), !entities.isEmpty else {
            return nil
        }

        return entities
            .map { entity in
                let type = ReadingType.from(entity.readingType)
                let reading = MissalReading(
                    id: entity.id,
                    type: type,
                    title: entity.title,
                    reference: entity.reference,
                    text: entity.text
                )
                return PersistedReadingItem(reading: reading, feastOrMemorial: entity.feastOrMemorial)
            }
            .sorted { $0.reading.type.sortOrder < $1.reading.type.sortOrder }
    }

    private func persistReadings(
        _ readings: [MissalReading],
        dateKey: String,
        season: LiturgicalSeason,
        feast: String?
    ) {
        let existingDescriptor = FetchDescriptor<MissalReadingEntity>(
            predicate: #Predicate { $0.date == dateKey }
        )
        if let existing = try? modelContext.fetch(existingDescriptor) {
            for entity in existing {
                modelContext.delete(entity)
            }
        }

        for reading in readings {
            let entity = MissalReadingEntity(
                id: reading.id,
                date: dateKey,
                readingType: reading.type.storageKey,
                title: reading.title,
                reference: reading.reference,
                text: reading.text,
                liturgicalSeason: season.rawValue,
                feastOrMemorial: feast
            )
            modelContext.insert(entity)
        }

        try? modelContext.save()
    }

    // MARK: - Composition Helpers

    private func composeDailyReadings(
        dateKey: String,
        displayDate: String,
        liturgicalDay: LiturgicalDay,
        readings: [MissalReading],
        evangelizoTitle: String?,
        saint: String?,
        commentary: DailyCommentary?,
        notice: String?
    ) -> DailyReadings {
        let subtitle: String? = {
            guard let ev = evangelizoTitle, !ev.isEmpty,
                  ev.caseInsensitiveCompare(liturgicalDay.celebration) != .orderedSame else {
                return nil
            }
            return ev
        }()

        return DailyReadings(
            dateKey: dateKey,
            date: displayDate,
            season: liturgicalDay.season,
            feastOrMemorial: liturgicalDay.celebration,
            liturgicalTitle: subtitle,
            liturgicalColor: liturgicalDay.liturgicalColor,
            rank: liturgicalDay.rank,
            saintOfDay: saint,
            liturgicalYear: liturgicalDay.liturgicalYear,
            psalterWeek: liturgicalDay.psalterWeek,
            readings: readings,
            commentary: commentary,
            notice: notice
        )
    }
}
