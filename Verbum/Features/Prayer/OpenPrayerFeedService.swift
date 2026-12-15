import Foundation

/// Source descriptor for an open-source Catholic prayer or novena JSON feed.
struct OpenPrayerFeedSource: Hashable, Sendable {
    let id: String
    let displayName: String
    let url: URL
    let format: FeedFormat

    enum FeedFormat: String, Sendable {
        case openPrayers
        case codexCommunion
        case genericCatalog
    }
}

/// Offline-first client that aggregates supplementary Catholic prayers and novenas
/// from open-source JSON feeds (e.g. `openPrayers` and `codexcommunion/prayer-collection`),
/// caches them on disk (14-day TTL), and normalizes them into `Prayer` models.
///
/// Bundled prayers in `prayers.json` remain the authoritative offline foundation;
/// remote entries are merged and deduplicated by normalized title so the app never blocks or duplicates.
actor OpenPrayerFeedService {

    static let shared = OpenPrayerFeedService()

    private let session: URLSession
    private let cacheDirectory: URL
    private let diskTTL: TimeInterval = 14 * 24 * 60 * 60
    private var memoryCache: [Prayer]?
    private var inFlightTask: Task<[Prayer], Never>?

    /// Default public, unauthenticated open-source Catholic JSON feeds.
    static let defaultSources: [OpenPrayerFeedSource] = {
        var list: [OpenPrayerFeedSource] = []
        if let openPrayersBasic = URL(string: "https://erickouassi.github.io/openPrayers/basic_prayers.json") {
            list.append(OpenPrayerFeedSource(
                id: "openprayers_basic",
                displayName: "openPrayers",
                url: openPrayersBasic,
                format: .openPrayers
            ))
        }
        if let openPrayersStations = URL(string: "https://erickouassi.github.io/openPrayers/stations_of_the_cross.json") {
            list.append(OpenPrayerFeedSource(
                id: "openprayers_stations",
                displayName: "openPrayers",
                url: openPrayersStations,
                format: .openPrayers
            ))
        }
        if let codexIndex = URL(string: "https://raw.githubusercontent.com/codexcommunion/prayer-collection/main/lib/prayer-index.json") {
            list.append(OpenPrayerFeedSource(
                id: "codex_communion",
                displayName: "Codex Communion",
                url: codexIndex,
                format: .codexCommunion
            ))
        }
        return list
    }()

    init(session: URLSession? = nil, cacheDirectory: URL? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 10
            config.timeoutIntervalForResource = 20
            self.session = URLSession(configuration: config)
        }

        if let cacheDirectory {
            self.cacheDirectory = cacheDirectory
        } else {
            let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.cacheDirectory = base.appendingPathComponent("OpenPrayerFeeds", isDirectory: true)
        }
    }

    /// Returns cached or freshly fetched supplementary prayers from open-source feeds.
    /// Never throws; returns empty array gracefully if offline or upstream schema changes.
    func fetchSupplementaryPrayers(
        sources: [OpenPrayerFeedSource] = OpenPrayerFeedService.defaultSources,
        forceRefresh: Bool = false
    ) async -> [Prayer] {
        if !forceRefresh, let memoryCache {
            return memoryCache
        }
        if let inFlightTask {
            return await inFlightTask.value
        }

        let task = Task<[Prayer], Never> {
            var aggregated: [Prayer] = []
            for source in sources {
                let items = await self.loadSource(source, forceRefresh: forceRefresh)
                aggregated.append(contentsOf: items)
            }
            return Self.deduplicate(aggregated)
        }
        inFlightTask = task
        let result = await task.value
        memoryCache = result
        inFlightTask = nil
        return result
    }

    // MARK: - Source Loading

    private func loadSource(_ source: OpenPrayerFeedSource, forceRefresh: Bool) async -> [Prayer] {
        if !forceRefresh, let cachedData = loadFromDisk(sourceId: source.id) {
            return Self.parse(data: cachedData, source: source)
        }

        var request = URLRequest(url: source.url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return loadStaleFallback(source: source)
            }
            let parsed = Self.parse(data: data, source: source)
            if !parsed.isEmpty {
                saveToDisk(data: data, sourceId: source.id)
            }
            return parsed
        } catch {
            return loadStaleFallback(source: source)
        }
    }

    private func loadStaleFallback(source: OpenPrayerFeedSource) -> [Prayer] {
        let url = cacheFileURL(for: source.id)
        guard let data = try? Data(contentsOf: url) else { return [] }
        return Self.parse(data: data, source: source)
    }

    // MARK: - Disk Cache

    private func cacheFileURL(for sourceId: String) -> URL {
        cacheDirectory.appendingPathComponent("\(sourceId).json")
    }

    private func loadFromDisk(sourceId: String) -> Data? {
        let url = cacheFileURL(for: sourceId)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
           let modified = attrs[.modificationDate] as? Date,
           Date().timeIntervalSince(modified) > diskTTL {
            return nil
        }
        return try? Data(contentsOf: url)
    }

    private func saveToDisk(data: Data, sourceId: String) {
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        try? data.write(to: cacheFileURL(for: sourceId), options: .atomic)
    }

    // MARK: - Resilient Parsers (Testable / Pure)

    nonisolated static func parse(data: Data, source: OpenPrayerFeedSource) -> [Prayer] {
        guard let jsonObject = try? JSONSerialization.jsonObject(with: data) else {
            return []
        }

        switch source.format {
        case .codexCommunion:
            return parseCodexCommunion(jsonObject, sourceName: source.displayName)
        case .openPrayers:
            return parseOpenPrayers(jsonObject, sourceId: source.id, sourceName: source.displayName)
        case .genericCatalog:
            return parseGenericCatalog(jsonObject, sourceId: source.id, sourceName: source.displayName)
        }
    }

    /// Parses `codexcommunion/prayer-collection` JSON payloads (`metadata` + `translations`).
    nonisolated static func parseCodexCommunion(_ root: Any, sourceName: String) -> [Prayer] {
        let items: [[String: Any]]
        if let array = root as? [[String: Any]] {
            items = array
        } else if let dict = root as? [String: Any] {
            if let array = dict["prayers"] as? [[String: Any]] {
                items = array
            } else {
                items = dict.values.compactMap { $0 as? [String: Any] }
            }
        } else {
            return []
        }

        var result: [Prayer] = []
        for item in items {
            let metadata = (item["metadata"] as? [String: Any]) ?? item
            guard let rawTitle = stringValue(metadata["title"] ?? metadata["name"]),
                  !rawTitle.isEmpty else { continue }

            let translations = item["translations"] as? [String: Any]
            let englishText = extractTranslationText(translations?["en"])
                ?? stringValue(item["text"] ?? item["prayer"])
            guard let text = englishText, text.count >= 20 else { continue }

            let latinText = extractTranslationText(translations?["la"])
            let idBase = stringValue(metadata["id"]) ?? slugify(rawTitle)
            let primaryCategory = stringValue(metadata["primary_category"] ?? metadata["category"]) ?? "devotion"
            let labels = (metadata["labels"] as? [String]) ?? []

            let category = mapCategory(primary: primaryCategory, labels: labels, title: rawTitle)
            let inferredThemes = inferThemes(fromTitle: rawTitle, text: text, labels: labels)

            result.append(Prayer(
                id: "ext_codex_\(idBase)",
                title: rawTitle,
                category: category,
                text: text,
                latinText: latinText,
                seasonRecommendation: inferSeason(from: labels, title: rawTitle, text: text),
                themes: inferredThemes,
                scriptureBooks: [],
                novenaDays: [],
                source: sourceName
            ))
        }
        return result
    }

    /// Parses `erickouassi/openPrayers` JSON shapes (basic prayers arrays/objects or Stations of the Cross).
    nonisolated static func parseOpenPrayers(_ root: Any, sourceId: String, sourceName: String) -> [Prayer] {
        // Handle Stations of the Cross as a unified devotional prayer if station entries are detected
        if sourceId.contains("stations"), let stationsPrayer = parseStationsOfTheCross(root, sourceName: sourceName) {
            return [stationsPrayer]
        }

        let entries = extractEntryDictionaries(from: root)
        var prayers: [Prayer] = []

        for (index, entry) in entries.enumerated() {
            guard let title = stringValue(entry["title"] ?? entry["name"] ?? entry["prayer_name"]),
                  !title.isEmpty else { continue }

            let body = extractBodyText(from: entry)
            guard let text = body, text.count >= 20 else { continue }

            let latin = stringValue(entry["latin"] ?? entry["latinText"] ?? entry["latin_text"])
            let rawCategory = stringValue(entry["category"] ?? entry["type"]) ?? "devotion"
            let idSlug = stringValue(entry["id"]) ?? slugify(title)
            let novenaDays = parseNovenaDays(from: entry["novenaDays"] ?? entry["days"])
            let category: PrayerCategory = novenaDays.isEmpty
                ? mapCategory(primary: rawCategory, labels: [], title: title)
                : .novena

            prayers.append(Prayer(
                id: "ext_\(sourceId)_\(idSlug.isEmpty ? "\(index)" : idSlug)",
                title: title,
                category: category,
                text: text,
                latinText: latin,
                seasonRecommendation: inferSeason(from: [], title: title, text: text),
                themes: inferThemes(fromTitle: title, text: text, labels: []),
                scriptureBooks: [],
                novenaDays: novenaDays,
                source: sourceName
            ))
        }

        return prayers
    }

    nonisolated static func parseGenericCatalog(_ root: Any, sourceId: String, sourceName: String) -> [Prayer] {
        parseOpenPrayers(root, sourceId: sourceId, sourceName: sourceName)
    }

    /// Merges remote prayers with an existing local collection without creating duplicates.
    nonisolated static func merge(local: [Prayer], remote: [Prayer]) -> [Prayer] {
        var seenTitles = Set(local.map { normalizedTitleKey($0.title) })
        var seenIds = Set(local.map(\.id))
        var merged = local

        for prayer in remote {
            let key = normalizedTitleKey(prayer.title)
            guard !key.isEmpty, !seenTitles.contains(key), !seenIds.contains(prayer.id) else {
                continue
            }
            seenTitles.insert(key)
            seenIds.insert(prayer.id)
            merged.append(prayer)
        }
        return merged
    }

    nonisolated static func normalizedTitleKey(_ title: String) -> String {
        // Strip parenthetical Latin/subtitle qualifiers like "(Pater Noster)" before deduplicating
        let stripped = title.replacingOccurrences(of: #"\([^)]*\)"#, with: "", options: .regularExpression)
        let lowered = stripped.lowercased()
        let alphanumeric = lowered.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == " " }
        return String(String.UnicodeScalarView(alphanumeric))
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Private Parsing Helpers

    private nonisolated static func deduplicate(_ prayers: [Prayer]) -> [Prayer] {
        merge(local: [], remote: prayers)
    }

    private nonisolated static func parseStationsOfTheCross(_ root: Any, sourceName: String) -> Prayer? {
        let entries = extractEntryDictionaries(from: root)
        guard entries.count >= 12 else { return nil }

        var sections: [String] = []
        for (idx, entry) in entries.enumerated() {
            let stationTitle = stringValue(entry["title"] ?? entry["station"] ?? entry["name"]) ?? "Station \(idx + 1)"
            let body = extractBodyText(from: entry) ?? ""
            guard !body.isEmpty else { continue }
            sections.append("\(stationTitle)\n\(body)")
        }
        guard sections.count >= 12 else { return nil }

        return Prayer(
            id: "ext_openprayers_stations_of_the_cross",
            title: "Stations of the Cross",
            category: .devotion,
            text: sections.joined(separator: "\n\n"),
            latinText: nil,
            seasonRecommendation: .lent,
            themes: ["repentance_lent", "suffering_perseverance", "mercy_forgiveness"],
            scriptureBooks: ["Matthew", "Mark", "Luke", "John", "Isaiah"],
            novenaDays: [],
            source: sourceName
        )
    }

    private nonisolated static func extractEntryDictionaries(from root: Any) -> [[String: Any]] {
        if let array = root as? [[String: Any]] {
            return array
        }
        if let dict = root as? [String: Any] {
            for key in ["prayers", "novenas", "stations", "data", "items"] {
                if let array = dict[key] as? [[String: Any]] {
                    return array
                }
            }
            // Some openPrayers JSON files map prayer keys directly to objects or strings
            var collected: [[String: Any]] = []
            for (key, value) in dict {
                if var subDict = value as? [String: Any] {
                    if subDict["title"] == nil && subDict["name"] == nil {
                        subDict["title"] = key.replacingOccurrences(of: "_", with: " ").capitalized
                    }
                    collected.append(subDict)
                } else if let text = value as? String, text.count >= 20 {
                    collected.append([
                        "id": slugify(key),
                        "title": key.replacingOccurrences(of: "_", with: " ").capitalized,
                        "text": text
                    ])
                }
            }
            return collected
        }
        return []
    }

    private nonisolated static func extractBodyText(from entry: [String: Any]) -> String? {
        for key in ["text", "prayer", "body", "content", "description", "meditation"] {
            if let str = stringValue(entry[key]), !str.isEmpty {
                return str
            }
            if let lines = entry[key] as? [String] {
                let joined = lines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                    .joined(separator: "\n\n")
                if !joined.isEmpty { return joined }
            }
        }
        return nil
    }

    private nonisolated static func extractTranslationText(_ raw: Any?) -> String? {
        guard let dict = raw as? [String: Any] else { return nil }
        if let text = stringValue(dict["text"]), !text.isEmpty {
            return text
        }
        if let parts = dict["content"] as? [[String: Any]] {
            let texts = parts.compactMap { stringValue($0["text"] ?? $0["value"]) }
            let joined = texts.joined(separator: "\n\n")
            return joined.isEmpty ? nil : joined
        }
        return nil
    }

    private nonisolated static func parseNovenaDays(from raw: Any?) -> [NovenaDay] {
        guard let list = raw as? [[String: Any]] else { return [] }
        var days: [NovenaDay] = []
        for (idx, item) in list.enumerated() {
            let dayNum = (item["dayNumber"] as? Int) ?? (item["day"] as? Int) ?? (idx + 1)
            let title = stringValue(item["title"]) ?? "Day \(dayNum)"
            let intention = stringValue(item["intention"]) ?? ""
            guard let prayerText = stringValue(item["prayerText"] ?? item["text"] ?? item["prayer"]),
                  !prayerText.isEmpty else { continue }
            let ref = stringValue(item["scriptureRef"] ?? item["scripture"])
            days.append(NovenaDay(
                dayNumber: dayNum,
                title: title,
                intention: intention,
                prayerText: prayerText,
                scriptureRef: ref
            ))
        }
        return days.sorted { $0.dayNumber < $1.dayNumber }
    }

    private nonisolated static func mapCategory(primary: String, labels: [String], title: String) -> PrayerCategory {
        let combined = ([primary, title] + labels).joined(separator: " ").lowercased()
        if combined.contains("novena") { return .novena }
        if combined.contains("rosary") { return .rosary }
        if combined.contains("morning") || combined.contains("lauds") { return .morning }
        if combined.contains("evening") || combined.contains("night") || combined.contains("compline") || combined.contains("vespers") { return .evening }
        if combined.contains("saint") || combined.contains("st.") || combined.contains("archangel") { return .saints }
        return .devotion
    }

    private nonisolated static func inferSeason(from labels: [String], title: String, text: String) -> LiturgicalSeason? {
        let combined = ([title, text] + labels).joined(separator: " ").lowercased()
        if combined.contains("advent") || combined.contains("emmanuel") { return .advent }
        if combined.contains("christmas") || combined.contains("nativity") || combined.contains("bethlehem") { return .christmas }
        if combined.contains("lent") || combined.contains("stations of the cross") || combined.contains("passion") { return .lent }
        if combined.contains("easter") || combined.contains("resurrection") || combined.contains("alleluia") { return .easter }
        if combined.contains("pentecost") || combined.contains("veni sancte") { return .pentecost }
        return nil
    }

    private nonisolated static func inferThemes(fromTitle title: String, text: String, labels: [String]) -> [String] {
        let combined = ([title, text] + labels).joined(separator: " ").lowercased()
        var themes: [String] = []
        let probes: [(String, [String])] = [
            ("marian", ["mary", "virgin", "mother of god", "magnificat", "rosary"]),
            ("mercy_forgiveness", ["mercy", "forgive", "pardon", "sinner", "contrition"]),
            ("repentance_lent", ["cross", "passion", "crucified", "penance", "repent"]),
            ("holy_spirit", ["holy spirit", "holy ghost", "pentecost", "paraclete"]),
            ("eucharist_worship", ["eucharist", "communion", "body and blood", "altar", "praise"]),
            ("trust_surrender", ["trust", "peace", "shepherd", "thy will", "refuge"]),
            ("spiritual_warfare", ["devil", "satan", "evil", "angel", "defend", "temptation"]),
            ("charity_service", ["charity", "neighbor", "love", "poor", "humble"])
        ]
        for (theme, words) in probes where words.contains(where: { combined.contains($0) }) {
            themes.append(theme)
        }
        return themes
    }

    private nonisolated static func stringValue(_ raw: Any?) -> String? {
        guard let str = raw as? String else { return nil }
        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private nonisolated static func slugify(_ input: String) -> String {
        let lowered = input.lowercased()
        let allowed = lowered.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : "_" }
        return String(allowed)
            .replacingOccurrences(of: "_+", with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
    }
}
