import Foundation
import SwiftData

/// Offline-first repository for daily Mass readings and liturgical day metadata.
///
/// Resolution strategy:
/// 1. In-memory cache (instant, shared across Home & Missal tabs)
/// 2. SwiftData persistent cache (`MissalReadingEntity`) enriched with `LiturgicalCalendarService`
/// 3. Parallel live HTTPS fetch from Evangelizo Reader v2 XML + LitCal v5 API
/// 4. Graceful degradation: if offline or outside Evangelizo's ±30 day window, still serves
///    authoritative LitCal/local liturgical metadata with an informative notice.
@MainActor
final class MissalRepository: ObservableObject {

    static let shared = MissalRepository()

    private let apiClient: VerbumAPIClient?
    private let modelContext: ModelContext
    private let readingsService: DailyReadingsService
    private let calendarService: LiturgicalCalendarService

    private var memoryCache: [String: DailyReadings] = [:]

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
        calendarService: LiturgicalCalendarService = .shared
    ) {
        self.apiClient = apiClient
        self.modelContext = modelContext ?? VerbumDatabase.modelContainer.mainContext
        self.readingsService = readingsService
        self.calendarService = calendarService
    }

    // MARK: - Public Async API

    /// Loads real daily Mass readings for `date`, using cache first unless `forceRefresh` is true.
    func fetchDailyReadings(for date: Date, forceRefresh: Bool = false) async -> DailyReadings {
        let dateKey = LiturgicalCalendarService.dateKey(for: date)
        let displayDate = Self.displayDateFormatter.string(from: date)

        if !forceRefresh, let cached = memoryCache[dateKey], !cached.readings.isEmpty {
            return cached
        }

        // Check SwiftData cache before hitting Evangelizo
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
            return composed
        }

        // Fetch LitCal calendar day & Evangelizo readings in parallel
        async let litDayTask = calendarService.liturgicalDay(for: date, forceRefresh: forceRefresh)
        async let readingsTask: Result<EvangelizoDayPayload, Error> = {
            do {
                return .success(try await readingsService.fetchReadings(for: date))
            } catch {
                return .failure(error)
            }
        }()

        let litDay = await litDayTask
        let readingsResult = await readingsTask

        switch readingsResult {
        case .success(let payload) where !payload.readings.isEmpty:
            persistReadings(payload.readings, dateKey: dateKey, season: litDay.season, feast: litDay.celebration)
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
            prefetchAdjacentDays(around: date)
            return composed

        case .success:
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
            // If we had stale cached readings during a forced refresh, keep them with a subtle notice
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

    /// Synchronous best-effort cached lookup (for instant first-frame display without spinner when cached).
    func cachedDailyReadings(for date: Date) -> DailyReadings? {
        let key = LiturgicalCalendarService.dateKey(for: date)
        return memoryCache[key]
    }

    /// Extracts an inspiring lead excerpt from today's Gospel (if loaded), or returns a timeless fallback.
    func gospelHighlight(from readings: DailyReadings) -> (text: String, reference: String)? {
        guard let gospel = readings.gospel else { return nil }
        let clean = gospel.text
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }

        // Take the first 1–2 sentences up to ~175 characters for an editorial pull-quote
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

    // MARK: - Background Prefetching

    private func prefetchAdjacentDays(around date: Date) {
        let cal = Calendar.current
        let adjacent = [1, -1].compactMap { cal.date(byAdding: .day, value: $0, to: date) }
        for targetDate in adjacent {
            let key = LiturgicalCalendarService.dateKey(for: targetDate)
            if memoryCache[key] != nil { continue }
            Task(priority: .utility) { [weak self] in
                guard let self else { return }
                let cached = self.loadCachedReadings(for: key)
                guard cached == nil || cached?.isEmpty == true else { return }
                if let payload = try? await self.readingsService.fetchReadings(for: targetDate),
                   !payload.readings.isEmpty {
                    let litDay = await self.calendarService.liturgicalDay(for: targetDate)
                    self.persistReadings(payload.readings, dateKey: key, season: litDay.season, feast: litDay.celebration)
                    let display = Self.displayDateFormatter.string(from: targetDate)
                    self.memoryCache[key] = self.composeDailyReadings(
                        dateKey: key,
                        displayDate: display,
                        liturgicalDay: litDay,
                        readings: payload.readings,
                        evangelizoTitle: payload.liturgicalTitle,
                        saint: payload.saint ?? litDay.saintOfDay,
                        commentary: payload.commentary,
                        notice: nil
                    )
                }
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

        let items: [PersistedReadingItem] = entities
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

        return items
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
