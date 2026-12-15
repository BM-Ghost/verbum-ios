import Foundation

/// Parsed daily Mass payload returned by the Evangelizo Reader v2 XML API.
struct EvangelizoDayPayload: Codable, Hashable, Sendable {
    let dateKey: String
    let liturgicalTitle: String?
    let saint: String?
    let readings: [MissalReading]
    let commentary: DailyCommentary?
    let contentSha256: String

    init(
        dateKey: String,
        liturgicalTitle: String?,
        saint: String?,
        readings: [MissalReading],
        commentary: DailyCommentary?,
        contentSha256: String? = nil
    ) {
        self.dateKey = dateKey
        self.liturgicalTitle = liturgicalTitle
        self.saint = saint
        self.readings = readings
        self.commentary = commentary
        self.contentSha256 = contentSha256 ?? Self.computeCanonicalHash(
            dateKey: dateKey,
            liturgicalTitle: liturgicalTitle,
            saint: saint,
            readings: readings,
            commentary: commentary
        )
    }

    static func computeCanonicalHash(
        dateKey: String,
        liturgicalTitle: String?,
        saint: String?,
        readings: [MissalReading],
        commentary: DailyCommentary?
    ) -> String {
        var canonical = "\(dateKey)|\(liturgicalTitle ?? "")|\(saint ?? "")"
        for r in readings.sorted(by: { $0.type.sortOrder < $1.type.sortOrder }) {
            canonical += "|\(r.type.storageKey)|\(r.reference)|\(r.text)"
        }
        if let c = commentary {
            canonical += "|comment|\(c.title)|\(c.author ?? "")|\(c.text)"
        }
        return ContentHash.sha256Hex(canonical)
    }
}

enum DailyReadingsFetchResult: Sendable {
    case notModified(etag: String?, lastModified: String?)
    case updated(payload: EvangelizoDayPayload, etag: String?, lastModified: String?)
}

enum DailyReadingsServiceError: LocalizedError, Sendable {
    case dateOutOfRange
    case networkError
    case parsingFailed

    var errorDescription: String? {
        switch self {
        case .dateOutOfRange:
            return "Live Mass readings are available within 30 days of today."
        case .networkError:
            return "Unable to reach the daily readings service. Check your connection and try again."
        case .parsingFailed:
            return "Could not read today's Mass readings format."
        }
    }
}

/// Fetches real Catholic daily Mass readings (First Reading, Responsorial Psalm,
/// Second Reading on Sundays/Solemnities, Gospel, Saint, and Patristic Reflection)
/// over HTTPS from the Evangelizo Reader v2 XML endpoint with conditional HTTP support.
actor DailyReadingsService {

    static let shared = DailyReadingsService()

    private let session: URLSession
    private var inFlightRequests: [String: Task<DailyReadingsFetchResult, Error>] = [:]

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 15
            config.timeoutIntervalForResource = 25
            self.session = URLSession(configuration: config)
        }
    }

    /// Fetches daily readings for `date` (within ±30 days of today).
    func fetchReadings(for date: Date) async throws -> EvangelizoDayPayload {
        switch try await fetchReadingsConditional(for: date, existingMetadata: nil) {
        case .updated(let payload, _, _):
            return payload
        case .notModified:
            throw DailyReadingsServiceError.parsingFailed
        }
    }

    /// Conditional fetch using stored ETag / Last-Modified / SHA-256 so unchanged days are never overwritten.
    func fetchReadingsConditional(
        for date: Date,
        existingMetadata: ResourceSyncMetadata?
    ) async throws -> DailyReadingsFetchResult {
        let key = LiturgicalCalendarService.dateKey(for: date)
        let compactDate = key.replacingOccurrences(of: "-", with: "")

        if existingMetadata == nil, let existing = inFlightRequests[compactDate] {
            return try await existing.value
        }

        let task = Task<DailyReadingsFetchResult, Error> {
            try await self.performFetch(dateKey: key, compactDate: compactDate, existingMetadata: existingMetadata)
        }
        if existingMetadata == nil {
            inFlightRequests[compactDate] = task
        }

        do {
            let result = try await task.value
            inFlightRequests[compactDate] = nil
            return result
        } catch {
            inFlightRequests[compactDate] = nil
            throw error
        }
    }

    // MARK: - Private

    private func performFetch(
        dateKey: String,
        compactDate: String,
        existingMetadata: ResourceSyncMetadata?
    ) async throws -> DailyReadingsFetchResult {
        guard let url = URL(string: "https://feed.evangelizo.org/v2/reader.php?date=\(compactDate)&lang=AM&type=xml") else {
            throw DailyReadingsServiceError.networkError
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/xml, text/xml", forHTTPHeaderField: "Accept")
        if let etag = existingMetadata?.etag, !etag.isEmpty {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        if let lastModified = existingMetadata?.lastModified, !lastModified.isEmpty {
            request.setValue(lastModified, forHTTPHeaderField: "If-Modified-Since")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw DailyReadingsServiceError.networkError
        }

        guard let http = response as? HTTPURLResponse else {
            throw DailyReadingsServiceError.networkError
        }
        let newEtag = http.value(forHTTPHeaderField: "ETag")
        let newLastModified = http.value(forHTTPHeaderField: "Last-Modified")

        if http.statusCode == 304 {
            return .notModified(etag: newEtag, lastModified: newLastModified)
        }
        guard (200...299).contains(http.statusCode) else {
            throw DailyReadingsServiceError.networkError
        }

        // Evangelizo returns an HTML error page (HTTP 200) when date exceeds ±30 days
        if let prefix = String(data: data.prefix(256), encoding: .utf8),
           prefix.localizedCaseInsensitiveContains("<!DOCTYPE html") || prefix.localizedCaseInsensitiveContains("<html") {
            throw DailyReadingsServiceError.dateOutOfRange
        }

        let parser = EvangelizoXMLParser()
        guard let fields = parser.parse(data: data), !fields.isEmpty else {
            throw DailyReadingsServiceError.parsingFailed
        }

        let payload = buildPayload(dateKey: dateKey, fields: fields)
        if let storedSha = existingMetadata?.contentSha256, storedSha == payload.contentSha256 {
            return .notModified(etag: newEtag, lastModified: newLastModified)
        }
        return .updated(payload: payload, etag: newEtag, lastModified: newLastModified)
    }

    private func buildPayload(dateKey: String, fields: [String: String]) -> EvangelizoDayPayload {
        let liturgicalTitle = Self.cleanText(fields["litugic_t"] ?? fields["liturgic_t"])
        let saint = Self.cleanText(fields["saint"])

        var readings: [MissalReading] = []

        if let r1 = makeReading(
            dateKey: dateKey,
            type: .firstReading,
            shortRef: fields["reading_text1_st"],
            longRef: fields["reading_text1_lt"],
            body: fields["reading_text1"]
        ) {
            readings.append(r1)
        }

        if let r2 = makeReading(
            dateKey: dateKey,
            type: .psalm,
            shortRef: fields["reading_text2_st"],
            longRef: fields["reading_text2_lt"],
            body: fields["reading_text2"]
        ) {
            readings.append(r2)
        }

        if let r3 = makeReading(
            dateKey: dateKey,
            type: .secondReading,
            shortRef: fields["reading_text3_st"],
            longRef: fields["reading_text3_lt"],
            body: fields["reading_text3"]
        ) {
            readings.append(r3)
        }

        if let gospel = makeReading(
            dateKey: dateKey,
            type: .gospel,
            shortRef: fields["reading_gospel_st"],
            longRef: fields["reading_gospel_lt"],
            body: fields["reading_gospel"]
        ) {
            readings.append(gospel)
        }

        let commentary: DailyCommentary? = {
            guard let body = Self.cleanBodyText(fields["comment"]), !body.isEmpty else { return nil }
            let title = Self.cleanText(fields["comment_t"]) ?? "Daily Reflection"
            let author = Self.cleanText(fields["comment_a"])
            let source = Self.cleanText(fields["comment_s"])
            return DailyCommentary(title: title, author: author, source: source, text: body)
        }()

        return EvangelizoDayPayload(
            dateKey: dateKey,
            liturgicalTitle: liturgicalTitle,
            saint: saint,
            readings: readings,
            commentary: commentary
        )
    }

    private func makeReading(
        dateKey: String,
        type: ReadingType,
        shortRef: String?,
        longRef: String?,
        body: String?
    ) -> MissalReading? {
        guard let cleanedBody = Self.cleanBodyText(body), !cleanedBody.isEmpty else { return nil }
        let rawRef = Self.cleanText(shortRef) ?? Self.cleanText(longRef) ?? type.displayName
        let formattedRef = Self.formatReference(rawRef)
        let title = Self.cleanText(longRef).map { Self.formatReference($0) } ?? type.displayName

        return MissalReading(
            id: "\(dateKey)_\(type.storageKey)",
            type: type,
            title: title,
            reference: formattedRef,
            text: cleanedBody
        )
    }

    // MARK: - Text & Reference Formatting

    static func formatReference(_ raw: String) -> String {
        var ref = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while ref.hasSuffix(".") {
            ref.removeLast()
        }
        ref = ref.replacingOccurrences(of: #"\(\d+\)"#, with: "", options: .regularExpression)
        ref = ref.replacingOccurrences(of: #"(\d+),(\d+)"#, with: "$1:$2", options: .regularExpression)
        ref = ref.replacingOccurrences(of: #"\.(?=\d)"#, with: ", ", options: .regularExpression)
        return ref.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func cleanText(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func cleanBodyText(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let normalized = raw
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return normalized.isEmpty ? nil : normalized
    }
}

// MARK: - Lightweight Native XMLParser Delegate

private final class EvangelizoXMLParser: NSObject, XMLParserDelegate {
    private var fields: [String: String] = [:]
    private var currentElement: String?
    private var currentBuffer = ""

    func parse(data: Data) -> [String: String]? {
        let parser = XMLParser(data: data)
        parser.delegate = self
        guard parser.parse() else { return nil }
        return fields
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        currentElement = elementName
        currentBuffer = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if currentElement != nil {
            currentBuffer += string
        }
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        if currentElement != nil, let text = String(data: CDATABlock, encoding: .utf8) {
            currentBuffer += text
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        if currentElement == elementName {
            let trimmed = currentBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                fields[elementName] = trimmed
            }
            currentElement = nil
            currentBuffer = ""
        }
    }
}
