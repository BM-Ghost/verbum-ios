import Foundation

struct DailyReadings: Identifiable, Sendable {
    var id: String { dateKey }
    let dateKey: String
    let date: String
    let season: LiturgicalSeason
    let feastOrMemorial: String?
    let liturgicalTitle: String?
    let liturgicalColor: LiturgicalColor
    let rank: CelebrationRank
    let saintOfDay: String?
    let liturgicalYear: String?
    let psalterWeek: Int?
    let readings: [MissalReading]
    let commentary: DailyCommentary?
    let notice: String?

    init(
        dateKey: String = "",
        date: String,
        season: LiturgicalSeason,
        feastOrMemorial: String?,
        liturgicalTitle: String? = nil,
        liturgicalColor: LiturgicalColor = .green,
        rank: CelebrationRank = .weekday,
        saintOfDay: String? = nil,
        liturgicalYear: String? = nil,
        psalterWeek: Int? = nil,
        readings: [MissalReading],
        commentary: DailyCommentary? = nil,
        notice: String? = nil
    ) {
        self.dateKey = dateKey.isEmpty ? date : dateKey
        self.date = date
        self.season = season
        self.feastOrMemorial = feastOrMemorial
        self.liturgicalTitle = liturgicalTitle
        self.liturgicalColor = liturgicalColor
        self.rank = rank
        self.saintOfDay = saintOfDay
        self.liturgicalYear = liturgicalYear
        self.psalterWeek = psalterWeek
        self.readings = readings
        self.commentary = commentary
        self.notice = notice
    }

    var primaryTitle: String {
        if let feast = feastOrMemorial, !feast.isEmpty {
            return feast
        }
        if let liturgicalTitle, !liturgicalTitle.isEmpty {
            return liturgicalTitle
        }
        return "Daily Mass"
    }

    var firstReading: MissalReading? {
        readings.first { $0.type == .firstReading }
    }

    var gospel: MissalReading? {
        readings.first { $0.type == .gospel }
    }
}

struct DailyCommentary: Hashable, Codable, Sendable {
    let title: String
    let author: String?
    let source: String?
    let text: String
}

struct MissalReading: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let type: ReadingType
    let title: String
    let reference: String
    let text: String
}

enum ReadingType: String, CaseIterable, Codable, Sendable {
    case firstReading = "First Reading"
    case psalm = "Responsorial Psalm"
    case secondReading = "Second Reading"
    case gospel = "Gospel"

    var displayName: String { rawValue }

    var shortLabel: String {
        switch self {
        case .firstReading: return "1st Reading"
        case .psalm: return "Psalm"
        case .secondReading: return "2nd Reading"
        case .gospel: return "Gospel"
        }
    }

    var icon: String {
        switch self {
        case .firstReading: return "book.closed.fill"
        case .psalm: return "music.note"
        case .secondReading: return "scroll.fill"
        case .gospel: return "text.book.closed.fill"
        }
    }

    var storageKey: String {
        switch self {
        case .firstReading: return "first_reading"
        case .psalm: return "psalm"
        case .secondReading: return "second_reading"
        case .gospel: return "gospel"
        }
    }

    var sortOrder: Int {
        switch self {
        case .firstReading: return 0
        case .psalm: return 1
        case .secondReading: return 2
        case .gospel: return 3
        }
    }

    static func from(_ raw: String) -> ReadingType {
        switch raw.lowercased() {
        case "first_reading", "first reading": return .firstReading
        case "psalm", "responsorial psalm": return .psalm
        case "second_reading", "second reading": return .secondReading
        case "gospel": return .gospel
        default: return .firstReading
        }
    }
}
