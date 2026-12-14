import Foundation

struct LiturgicalDay: Identifiable, Hashable, Sendable {
    var id: Date { date }
    let date: Date
    let season: LiturgicalSeason
    let celebration: String
    let rank: CelebrationRank
    let liturgicalColor: LiturgicalColor
    let saintOfDay: String?
    let optionalMemorials: [String]
    let liturgicalYear: String?
    let psalterWeek: Int?

    init(
        date: Date,
        season: LiturgicalSeason,
        celebration: String,
        rank: CelebrationRank,
        liturgicalColor: LiturgicalColor,
        saintOfDay: String? = nil,
        optionalMemorials: [String] = [],
        liturgicalYear: String? = nil,
        psalterWeek: Int? = nil
    ) {
        self.date = date
        self.season = season
        self.celebration = celebration
        self.rank = rank
        self.liturgicalColor = liturgicalColor
        self.saintOfDay = saintOfDay
        self.optionalMemorials = optionalMemorials
        self.liturgicalYear = liturgicalYear
        self.psalterWeek = psalterWeek
    }
}

enum CelebrationRank: String, Hashable, Sendable {
    case solemnity = "Solemnity"
    case feast = "Feast"
    case memorial = "Memorial"
    case optionalMemorial = "Optional Memorial"
    case weekday = "Weekday"
    case sunday = "Sunday"
}

enum LiturgicalColor: String, Hashable, Sendable {
    case green = "Green"
    case violet = "Violet"
    case white = "White"
    case red = "Red"
    case rose = "Rose"
    case black = "Black"
    case gold = "Gold"

    var displayName: String { rawValue }
}

struct LiturgicalWeek: Sendable {
    let weekNumber: Int
    let season: LiturgicalSeason
    let days: [LiturgicalDay]
}
