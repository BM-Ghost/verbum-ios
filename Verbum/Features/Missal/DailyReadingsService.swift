import Foundation

/// Parsed daily Mass payload returned by the Evangelizo Reader v2 XML API.
struct EvangelizoDayPayload: Sendable {
    let dateKey: String
    let liturgicalTitle: String?
    let saint: String?
    let readings: [MissalReading]
    let commentary: DailyCommentary?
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
/// over HTTPS from the Evangelizo Reader v2 XML endpoint.
actor DailyReadingsService {

    static let shared = DailyReadingsService()

    private let session: URLSession
    private var inFlightRequests: [String: Task<EvangelizoDayPayload, Error>] = [:]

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
        let key = LiturgicalCalendarService.dateKey(for: date)
        let compactDate = key.replacingOccurrences(of: "-", with: "")

        if let existing = inFlightRequests[compactDate] {
            return try await existing.value
        }

        let task = Task<EvangelizoDayPayload, Error> {
            try await self.performFetch(dateKey: key, compactDate: compactDate)
        }
        inFlightRequests[compactDate] = task

        do {
            let payload = try await task.value
            inFlightRequests[compactDate] = nil
            return payload
        } catch {
            inFlightRequests[compactDate] = nil
            throw error
        }
    }

    // MARK: - Private

    private func performFetch(dateKey: String, compactDate: String) async throws -> EvangelizoDayPayload {
        guard let url = URL(string: "https://feed.evangelizo.org/v2/reader.php?date=\(compactDate)&lang=AM&type=xml") else {
            throw DailyReadingsServiceError.networkError
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/xml, text/xml", forHTTPHeaderField: "Accept")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw DailyReadingsServiceError.networkError
        }

        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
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

        return buildPayload(dateKey: dateKey, fields: fields)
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

    /// Converts European scripture punctuation (e.g. `Num 24,2-7.15-17a.`, `Ps 25(24),4-5ab.6.`)
    /// into clean English notation (`Num 24:2-7, 15-17a`, `Ps 25:4-5ab, 6`).
    static func formatReference(_ raw: String) -> String {
        var ref = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while ref.hasSuffix(".") {
            ref.removeLast()
        }
        // Remove alternate Septuagint psalm numbering like "25(24)" -> "25"
        ref = ref.replacingOccurrences(of: #"\(\d+\)"#, with: "", options: .regularExpression)
        // Replace chapter,verse comma with colon (e.g. "24,2-7" -> "24:2-7")
        ref = ref.replacingOccurrences(of: #"(\d+),(\d+)"#, with: "$1:$2", options: .regularExpression)
        // Replace verse-separator periods with ", " (e.g. "2-7.15-17a" -> "2-7, 15-17a")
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
