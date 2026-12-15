import SwiftUI

/// Represents the liturgical seasons of the Catholic Church.
/// Drives theme changes, prayer suggestions, and AI tone adaptation.
enum LiturgicalSeason: String, CaseIterable, Codable, Sendable {
    case advent = "Advent"
    case christmas = "Christmas"
    case lent = "Lent"
    case easter = "Easter"
    case pentecost = "Pentecost"
    case ordinaryTime = "Ordinary Time"

    var displayName: String { rawValue }

    static func from(_ value: String) -> LiturgicalSeason {
        let normalized = value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: " ")
        return allCases.first { $0.rawValue.caseInsensitiveCompare(normalized) == .orderedSame }
            ?? .ordinaryTime
    }

    static func parseOptional(_ value: String?) -> LiturgicalSeason? {
        guard let value else { return nil }
        let normalized = value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: " ")
        guard !normalized.isEmpty else { return nil }
        return allCases.first { $0.rawValue.caseInsensitiveCompare(normalized) == .orderedSame }
    }
}
