import Foundation

/// Fetches and caches Roman Catholic liturgical calendar data from the
/// Liturgical Calendar API (LitCal v5) with durable offline storage (Application Support,
/// never discarded when offline) and conditional delta updates (ETag / Last-Modified + SHA-256).
actor LiturgicalCalendarService {

    static let shared = LiturgicalCalendarService()

    private let session: URLSession
    private let localEngine = LiturgicalCalendarEngine()
    private let storageDirectory: URL
    private let legacyCachesDirectory: URL
    private let metadataStore: SyncMetadataStore

    /// year -> ["YYYY-MM-DD": LiturgicalDay]
    private var memoryCache: [Int: [String: LiturgicalDay]] = [:]
    private var inFlightYears: [Int: Task<[String: LiturgicalDay], Error>] = [:]

    /// Online update check cadence: 30 days (full-year liturgical data rarely changes; cached data
    /// remains usable indefinitely while offline without ever expiring).
    private let updateCheckInterval: TimeInterval = 30 * 24 * 60 * 60

    init(
        session: URLSession? = nil,
        storageDirectory: URL? = nil,
        metadataStore: SyncMetadataStore = .shared
    ) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 15
            config.timeoutIntervalForResource = 25
            self.session = URLSession(configuration: config)
        }
        self.storageDirectory = storageDirectory ?? OfflineStoragePaths.persistentDirectory(named: "LitCal")
        self.legacyCachesDirectory = OfflineStoragePaths.legacyCachesDirectory(named: "LitCal")
        self.metadataStore = metadataStore
    }

    // MARK: - Public API

    /// Returns the authoritative `LiturgicalDay` for `date` from cached LitCal data (offline-first),
    /// syncing updates online only when due or forced, and falling back to `LiturgicalCalendarEngine`
    /// if offline and uncached.
    func liturgicalDay(for date: Date, forceRefresh: Bool = false) async -> LiturgicalDay {
        let year = Calendar.current.component(.year, from: date)
        let key = Self.dateKey(for: date)
        if let yearMap = try? await calendar(forYear: year, forceRefresh: forceRefresh),
           let day = yearMap[key] {
            return day
        }
        return localEngine.getLiturgicalDay(date: date)
    }

    /// Returns all cached or freshly fetched days for an entire civil year (`"YYYY-MM-DD" -> LiturgicalDay`).
    /// Cached disk data is NEVER discarded when offline; online checks only overwrite when upstream changed.
    func calendar(forYear year: Int, forceRefresh: Bool = false) async throws -> [String: LiturgicalDay] {
        let metaKey = metadataKey(for: year)

        if !forceRefresh, let cached = memoryCache[year] {
            if let meta = await metadataStore.metadata(for: metaKey),
               meta.needsOnlineCheck(interval: updateCheckInterval) {
                Task(priority: .utility) { [weak self] in
                    _ = try? await self?.checkForYearUpdate(year: year)
                }
            }
            return cached
        }

        if !forceRefresh, let diskData = loadPersistentData(year: year),
           let parsed = try? parseYearResponse(data: diskData) {
            memoryCache[year] = parsed
            let existingMeta = await metadataStore.metadata(for: metaKey)
            if existingMeta == nil {
                // Backfill metadata hash without re-downloading
                await metadataStore.recordUpdated(
                    for: metaKey,
                    sha256: ContentHash.sha256Hex(diskData)
                )
            } else if existingMeta?.needsOnlineCheck(interval: updateCheckInterval) == true {
                Task(priority: .utility) { [weak self] in
                    _ = try? await self?.checkForYearUpdate(year: year)
                }
            }
            return parsed
        }

        if let existing = inFlightYears[year] {
            return try await existing.value
        }

        let task = Task<[String: LiturgicalDay], Error> {
            try await self.fetchOrConfirmYear(year: year)
        }
        inFlightYears[year] = task

        do {
            let result = try await task.value
            memoryCache[year] = result
            inFlightYears[year] = nil
            return result
        } catch {
            inFlightYears[year] = nil
            // If network failed during a forced refresh, serve existing disk cache gracefully
            if let fallbackData = loadPersistentData(year: year),
               let parsed = try? parseYearResponse(data: fallbackData) {
                memoryCache[year] = parsed
                return parsed
            }
            throw error
        }
    }

    /// Ensures the current civil year (and next year when within 45 days of year-end) is cached
    /// for 30+ days of offline use. Only writes if missing or genuinely updated upstream.
    func syncCalendarWindow(around date: Date = Date()) async {
        let cal = Calendar.current
        let currentYear = cal.component(.year, from: date)
        _ = try? await calendar(forYear: currentYear, forceRefresh: false)

        if let futureDate = cal.date(byAdding: .day, value: 45, to: date) {
            let futureYear = cal.component(.year, from: futureDate)
            if futureYear != currentYear {
                _ = try? await calendar(forYear: futureYear, forceRefresh: false)
            }
        }
    }

    /// Synchronous best-available lookup for immediate UI rendering before async hydration completes.
    nonisolated func localFallbackDay(for date: Date) -> LiturgicalDay {
        LiturgicalCalendarEngine().getLiturgicalDay(date: date)
    }

    // MARK: - Conditional Delta Networking

    @discardableResult
    private func checkForYearUpdate(year: Int) async throws -> Bool {
        let metaKey = metadataKey(for: year)
        let existingMeta = await metadataStore.metadata(for: metaKey)
        guard let url = yearURL(for: year) else { return false }

        let outcome = await ConditionalHTTPFetcher.fetch(
            url: url,
            accept: "application/json",
            extraHeaders: ["Accept-Language": "en"],
            existingMetadata: existingMeta,
            session: session
        )

        switch outcome {
        case .notModified(let etag, let lastModified):
            await metadataStore.recordCheckedUnchanged(for: metaKey, etag: etag, lastModified: lastModified)
            return false
        case .updated(let data, let sha256, let etag, let lastModified):
            let parsed = try parseYearResponse(data: data)
            savePersistentData(data: data, year: year)
            memoryCache[year] = parsed
            await metadataStore.recordUpdated(for: metaKey, sha256: sha256, etag: etag, lastModified: lastModified)
            return true
        case .unavailable:
            return false
        }
    }

    private func fetchOrConfirmYear(year: Int) async throws -> [String: LiturgicalDay] {
        let metaKey = metadataKey(for: year)
        let existingMeta = await metadataStore.metadata(for: metaKey)
        guard let url = yearURL(for: year) else { throw URLError(.badURL) }

        let outcome = await ConditionalHTTPFetcher.fetch(
            url: url,
            accept: "application/json",
            extraHeaders: ["Accept-Language": "en"],
            existingMetadata: existingMeta,
            session: session
        )

        switch outcome {
        case .notModified(let etag, let lastModified):
            await metadataStore.recordCheckedUnchanged(for: metaKey, etag: etag, lastModified: lastModified)
            if let existing = memoryCache[year] { return existing }
            if let diskData = loadPersistentData(year: year) {
                return try parseYearResponse(data: diskData)
            }
            throw URLError(.cannotLoadFromNetwork)

        case .updated(let data, let sha256, let etag, let lastModified):
            let parsed = try parseYearResponse(data: data)
            savePersistentData(data: data, year: year)
            await metadataStore.recordUpdated(for: metaKey, sha256: sha256, etag: etag, lastModified: lastModified)
            return parsed

        case .unavailable:
            if let diskData = loadPersistentData(year: year),
               let parsed = try? parseYearResponse(data: diskData) {
                return parsed
            }
            throw URLError(.notConnectedToInternet)
        }
    }

    private func yearURL(for year: Int) -> URL? {
        URL(string: "https://litcal.johnromanodorazio.com/api/v5/calendar/nation/US/\(year)?year_type=CIVIL")
    }

    private func metadataKey(for year: Int) -> String {
        "litcal_us_\(year)"
    }

    // MARK: - Durable Disk Storage (Never Expires Offline)

    private func cacheFileURL(for year: Int) -> URL {
        storageDirectory.appendingPathComponent("litcal_us_\(year).json")
    }

    private func loadPersistentData(year: Int) -> Data? {
        let primary = cacheFileURL(for: year)
        if let data = try? Data(contentsOf: primary), !data.isEmpty {
            return data
        }
        // Migrate transparently from legacy Caches/LitCal if present
        let legacy = legacyCachesDirectory.appendingPathComponent("litcal_us_\(year).json")
        if let data = try? Data(contentsOf: legacy), !data.isEmpty {
            savePersistentData(data: data, year: year)
            return data
        }
        return nil
    }

    private func savePersistentData(data: Data, year: Int) {
        try? FileManager.default.createDirectory(at: storageDirectory, withIntermediateDirectories: true)
        try? data.write(to: cacheFileURL(for: year), options: .atomic)
    }

    // MARK: - Parsing & Liturgical Resolution

    private func parseYearResponse(data: Data) throws -> [String: LiturgicalDay] {
        let decoded = try JSONDecoder().decode(LitCalEnvelopeDTO.self, from: data)
        var eventsByDay: [String: [LitCalEventDTO]] = [:]

        for event in decoded.litcal {
            if event.isVigilMass == true { continue }
            guard let key = Self.dateKey(fromISO: event.date) else { continue }
            eventsByDay[key, default: []].append(event)
        }

        var result: [String: LiturgicalDay] = [:]
        result.reserveCapacity(eventsByDay.count)

        for (key, events) in eventsByDay {
            guard let date = Self.date(fromKey: key),
                  let day = resolveDay(date: date, events: events) else { continue }
            result[key] = day
        }
        return result
    }

    private func resolveDay(date: Date, events: [LitCalEventDTO]) -> LiturgicalDay? {
        guard !events.isEmpty else { return nil }

        let sorted = events.sorted { lhs, rhs in
            if lhs.grade != rhs.grade { return lhs.grade > rhs.grade }
            return (lhs.eventIdx ?? Int.max) < (rhs.eventIdx ?? Int.max)
        }

        let primary = sorted[0]
        let cleanedPrimaryName = Self.cleanEventName(primary.name)
        let season = Self.mapSeason(primary.liturgicalSeason, eventKey: primary.eventKey, date: date, engine: localEngine)
        let rank = Self.mapRank(grade: primary.grade, date: date, season: season)
        let color = Self.mapColor(primary.color.first, fallbackSeason: season)

        let secondaryEvents = sorted.dropFirst().map { Self.cleanEventName($0.name) }
            .filter { !$0.isEmpty && $0 != cleanedPrimaryName }

        let saintOfDay: String? = {
            if primary.type == "fixed" && primary.grade >= 1 && primary.grade <= 4 {
                return cleanedPrimaryName
            }
            if let fixedSecondary = sorted.dropFirst().first(where: { $0.type == "fixed" }) {
                return Self.cleanEventName(fixedSecondary.name)
            }
            return localEngine.getLiturgicalDay(date: date).saintOfDay
        }()

        let liturgicalYear = sorted.compactMap(\.liturgicalYear).first
        let psalterWeek = sorted.compactMap(\.psalterWeek).first

        return LiturgicalDay(
            date: date,
            season: season,
            celebration: cleanedPrimaryName,
            rank: rank,
            liturgicalColor: color,
            saintOfDay: saintOfDay,
            optionalMemorials: Array(secondaryEvents),
            liturgicalYear: liturgicalYear,
            psalterWeek: psalterWeek
        )
    }

    // MARK: - Mapping Helpers

    private static func cleanEventName(_ raw: String) -> String {
        var name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.hasPrefix("["), let close = name.firstIndex(of: "]") {
            name = String(name[name.index(after: close)...]).trimmingCharacters(in: .whitespaces)
        }
        return name
    }

    private static func mapSeason(
        _ raw: String?,
        eventKey: String?,
        date: Date,
        engine: LiturgicalCalendarEngine
    ) -> LiturgicalSeason {
        if let key = eventKey?.lowercased(), key.contains("pentecost") {
            return .pentecost
        }
        switch raw?.uppercased() {
        case "ADVENT": return .advent
        case "CHRISTMAS": return .christmas
        case "LENT", "EASTER_TRIDUUM": return .lent
        case "EASTER":
            let local = engine.computeSeason(date: date)
            return local == .pentecost ? .pentecost : .easter
        case "ORDINARY_TIME": return .ordinaryTime
        default: return engine.computeSeason(date: date)
        }
    }

    private static func mapRank(grade: Int, date: Date, season: LiturgicalSeason) -> CelebrationRank {
        let isSunday = Calendar.current.component(.weekday, from: date) == 1
        switch grade {
        case 6...7: return isSunday && (season == .advent || season == .lent || season == .easter) ? .sunday : .solemnity
        case 5: return .solemnity
        case 4: return .feast
        case 3: return .memorial
        case 1...2: return .optionalMemorial
        default: return isSunday ? .sunday : .weekday
        }
    }

    private static func mapColor(_ raw: String?, fallbackSeason: LiturgicalSeason) -> LiturgicalColor {
        switch raw?.lowercased() {
        case "rose", "pink": return .rose
        case "purple", "violet": return .violet
        case "white": return .white
        case "red": return .red
        case "green": return .green
        case "gold": return .gold
        case "black": return .black
        default:
            switch fallbackSeason {
            case .advent, .lent: return .violet
            case .christmas, .easter: return .white
            case .pentecost: return .red
            case .ordinaryTime: return .green
            }
        }
    }

    static func dateKey(for date: Date) -> String {
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
    }

    private static func dateKey(fromISO iso: String) -> String? {
        guard iso.count >= 10 else { return nil }
        return String(iso.prefix(10))
    }

    private static func date(fromKey key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}

// MARK: - LitCal v5 DTOs

private struct LitCalEnvelopeDTO: Decodable, Sendable {
    let litcal: [LitCalEventDTO]
}

private struct LitCalEventDTO: Decodable, Sendable {
    let eventKey: String?
    let eventIdx: Int?
    let name: String
    let color: [String]
    let grade: Int
    let type: String?
    let date: String
    let isVigilMass: Bool?
    let liturgicalYear: String?
    let psalterWeek: Int?
    let liturgicalSeason: String?

    enum CodingKeys: String, CodingKey {
        case eventKey = "event_key"
        case eventIdx = "event_idx"
        case name
        case color
        case grade
        case type
        case date
        case isVigilMass = "is_vigil_mass"
        case liturgicalYear = "liturgical_year"
        case psalterWeek = "psalter_week"
        case liturgicalSeason = "liturgical_season"
    }
}
