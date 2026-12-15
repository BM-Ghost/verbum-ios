import Foundation

struct NovenaDay: Identifiable, Hashable, Codable, Sendable {
    let dayNumber: Int
    let title: String
    let intention: String
    let prayerText: String
    let scriptureRef: String?

    var id: Int { dayNumber }
}

struct RosaryMystery: Identifiable, Hashable, Codable, Sendable {
    let number: Int
    let title: String
    let fruit: String
    let clausula: String?
    let scriptureRef: String
    let scripturePassage: String
    let meditation: String
    let decadeVerses: [String]
    let closingPetition: String

    var id: Int { number }
}

struct Prayer: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let category: PrayerCategory
    let text: String
    let latinText: String?
    let seasonRecommendation: LiturgicalSeason?
    let themes: [String]
    let scriptureBooks: [String]
    let novenaDays: [NovenaDay]
    let rosaryMysteries: [RosaryMystery]
    let feastMonth: Int?
    let feastDay: Int?
    let source: String?

    var isNovena: Bool {
        category == .novena || !novenaDays.isEmpty
    }

    var isScripturalRosary: Bool {
        !rosaryMysteries.isEmpty
    }

    init(
        id: String,
        title: String,
        category: PrayerCategory,
        text: String,
        latinText: String? = nil,
        seasonRecommendation: LiturgicalSeason? = nil,
        themes: [String] = [],
        scriptureBooks: [String] = [],
        novenaDays: [NovenaDay] = [],
        rosaryMysteries: [RosaryMystery] = [],
        feastMonth: Int? = nil,
        feastDay: Int? = nil,
        source: String? = nil
    ) {
        self.id = id
        self.title = title
        self.category = category
        self.text = text
        self.latinText = latinText
        self.seasonRecommendation = seasonRecommendation
        self.themes = themes
        self.scriptureBooks = scriptureBooks
        self.novenaDays = novenaDays
        self.rosaryMysteries = rosaryMysteries
        self.feastMonth = feastMonth
        self.feastDay = feastDay
        self.source = source
    }
}

enum PrayerCategory: String, CaseIterable, Hashable, Sendable {
    case novena = "Novenas"
    case rosary = "Rosary"
    case devotion = "Devotions"
    case morning = "Morning Prayers"
    case evening = "Evening Prayers"
    case saints = "Prayers to Saints"

    var displayName: String { rawValue }

    var emoji: String {
        switch self {
        case .novena: return "🕊️"
        case .rosary: return "📿"
        case .devotion: return "🕯️"
        case .morning: return "🌅"
        case .evening: return "🌙"
        case .saints: return "⭐"
        }
    }

    var slug: String {
        switch self {
        case .novena: return "novena"
        case .rosary: return "rosary"
        case .devotion: return "devotion"
        case .morning: return "morning"
        case .evening: return "evening"
        case .saints: return "saints"
        }
    }

    static func fromSlug(_ slug: String) -> PrayerCategory {
        switch slug.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "novena", "novenas": return .novena
        case "rosary": return .rosary
        case "morning", "morning prayers": return .morning
        case "evening", "evening prayers", "night": return .evening
        case "saints", "prayers to saints", "saint": return .saints
        default: return .devotion
        }
    }
}
