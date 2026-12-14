import Foundation

/// Fetches and caches Roman Catholic liturgical calendar data from the
/// Liturgical Calendar API (LitCal v5) with a 3-tier cache (memory → disk → network)
/// and seamless offline fallback to `LiturgicalCalendarEngine`.
actor LiturgicalCalendarService {

    static let shared = LiturgicalCalendarService()

    private let session: URLSession
    private let localEngine = LiturgicalCalendarEngine()
    private let cacheDirectory: URL

    /// year -> ["YYYY-MM-DD": LiturgicalDay]
    private var memoryCache: [Int: [String: LiturgicalDay]] = [:]
    private var inFlightYears: [Int: Task<[String: LiturgicalDay], Error>] = [:]

    /// Disk cache time-to-live (30 days — liturgical calendar for a year rarely changes).
    private let diskTTL: TimeInterval = 30 * 24 * 60 * 60

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 15
            config.timeoutIntervalForResource = 25
            self.session = URLSession(configuration: config)
        }

        let baseCaches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.cacheDirectory = baseCaches.appendingPathComponent("LitCal", isDirectory: true)
    }

    // MARK: - Public API

    /// Returns the authoritative `LiturgicalDay` for `date` from LitCal (cached by year),
    /// falling back to `LiturgicalCalendarEngine` if offline and uncached.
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
    func calendar(forYear year: Int, forceRefresh: Bool = false) async throws -> [String: LiturgicalDay] {
        if !forceRefresh, let cached = memoryCache[year] {
            return cached
        }

        if !forceRefresh, let diskData = loadFromDisk(year: year),
           let parsed = try? parseYearResponse(data: diskData) {
            memoryCache[year] = parsed
            return parsed
        }

        if let existing = inFlightYears[year] {
            return try await existing.value
        }

        let task = Task<[String: LiturgicalDay], Error> {
            let data = try await self.fetchYearFromNetwork(year: year)
            let parsed = try self.parseYearResponse(data: data)
            self.saveToDisk(data: data, year: year)
            return parsed
        }
        inFlightYears[year] = task

        do {
            let result = try await task.value
            memoryCache[year] = result
            inFlightYears[year] = nil
            return result
        } catch {
            inFlightYears[year] = nil
            throw error
        }
    }

    /// Synchronous best-available lookup for immediate UI rendering before async hydration completes.
    nonisolated func localFallbackDay(for date: Date) -> LiturgicalDay {
        LiturgicalCalendarEngine().getLiturgicalDay(date: date)
    }

    // MARK: - Networking

    private func fetchYearFromNetwork(year: Int) async throws -> Data {
        guard let url = URL(string: "https://litcal.johnromanodorazio.com/api/v5/calendar/nation/US/\(year)?year_type=CIVIL") else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("en", forHTTPHeaderField: "Accept-Language")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return data
    }

    // MARK: - Disk Cache

    private func cacheFileURL(for year: Int) -> URL {
        cacheDirectory.appendingPathComponent("litcal_us_\(year).json")
    }

    private func loadFromDisk(year: Int) -> Data? {
        let url = cacheFileURL(for: year)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
           let modified = attrs[.modificationDate] as? Date,
           Date().timeIntervalSince(modified) > diskTTL {
            return nil
        }
        return try? Data(contentsOf: url)
    }

    private func saveToDisk(data: Data, year: Int) {
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        try? data.write(to: cacheFileURL(for: year), options: .atomic)
    }

    // MARK: - Parsing & Liturgical Resolution

    private func parseYearResponse(data: Data) throws -> [String: LiturgicalDay] {
        let decoded = try JSONDecoder().decode(LitCalEnvelopeDTO.self, from: data)
        var eventsByDay: [String: [LitCalEventDTO]] = [:]

        for event in decoded.litcal {
            // Exclude evening vigil masses so the day's actual daytime celebration takes precedence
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

        // Highest liturgical grade wins as the primary celebration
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
