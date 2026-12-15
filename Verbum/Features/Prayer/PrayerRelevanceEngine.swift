import Foundation

// MARK: - Canonical Spiritual Themes

enum PrayerTheme: String, CaseIterable, Hashable, Codable, Sendable {
    case incarnationAdvent = "incarnation_advent"
    case nativityChristmas = "nativity_christmas"
    case repentanceLent = "repentance_lent"
    case resurrectionEaster = "resurrection_easter"
    case holySpirit = "holy_spirit"
    case marian = "marian"
    case mercyForgiveness = "mercy_forgiveness"
    case trustSurrender = "trust_surrender"
    case wisdomStudy = "wisdom_study"
    case eucharistWorship = "eucharist_worship"
    case sufferingPerseverance = "suffering_perseverance"
    case charityService = "charity_service"
    case spiritualWarfare = "spiritual_warfare"
    case apostolicMission = "apostolic_mission"
    case familyVocation = "family_vocation"
    case eternalLifeSouls = "eternal_life_souls"

    var displayName: String {
        switch self {
        case .incarnationAdvent: return "Waiting & Incarnation"
        case .nativityChristmas: return "Nativity & Light"
        case .repentanceLent: return "Repentance & the Cross"
        case .resurrectionEaster: return "Resurrection & Joy"
        case .holySpirit: return "the Holy Spirit"
        case .marian: return "Marian Devotion"
        case .mercyForgiveness: return "Mercy & Forgiveness"
        case .trustSurrender: return "Trust & Peace"
        case .wisdomStudy: return "Wisdom & Discernment"
        case .eucharistWorship: return "Worship & Eucharist"
        case .sufferingPerseverance: return "Strength in Trial"
        case .charityService: return "Charity & Humility"
        case .spiritualWarfare: return "Protection & Vigilance"
        case .apostolicMission: return "Faith & Witness"
        case .familyVocation: return "Family & Vocation"
        case .eternalLifeSouls: return "Eternal Hope"
        }
    }

    var keywords: [String: Double] {
        switch self {
        case .incarnationAdvent:
            return [
                "advent": 2.0, "emmanuel": 2.0, "messiah": 1.8, "prepare the way": 2.0,
                "prepare": 1.1, "watch": 1.0, "awake": 1.1, "dawn": 1.3, "wilderness": 1.3,
                "john the baptist": 1.8, "virgin": 1.4, "conceive": 1.5, "bethlehem": 1.6,
                "jesse": 1.7, "coming": 1.0, "promise": 1.0, "prophets": 1.1
            ]
        case .nativityChristmas:
            return [
                "christmas": 2.0, "nativity": 2.0, "manger": 1.9, "word became flesh": 2.2,
                "word was made flesh": 2.2, "bethlehem": 1.6, "shepherds": 1.5, "born": 1.2,
                "star": 1.2, "incarnation": 1.7, "glory to god": 1.6, "prince of peace": 1.8,
                "light": 1.0, "epiphany": 1.8
            ]
        case .repentanceLent:
            return [
                "repent": 2.0, "repentance": 2.0, "penance": 1.9, "contrition": 1.9,
                "crucified": 1.8, "cross": 1.5, "passion": 1.7, "calvary": 1.8,
                "fast": 1.4, "fasting": 1.6, "ashes": 1.7, "sin": 1.1, "sins": 1.1,
                "sinners": 1.3, "temptation": 1.4, "wounds": 1.6, "thorns": 1.6,
                "turn back": 1.5, "conversion": 1.6
            ]
        case .resurrectionEaster:
            return [
                "risen": 2.0, "resurrection": 2.0, "alleluia": 1.9, "easter": 2.0,
                "empty tomb": 1.9, "third day": 1.7, "alive": 1.1, "victory": 1.4,
                "emmaus": 1.8, "ascension": 1.6, "rejoice": 1.2, "new life": 1.5,
                "lamb": 1.2, "glory": 1.0
            ]
        case .holySpirit:
            return [
                "holy spirit": 2.2, "holy ghost": 2.0, "pentecost": 2.2, "paraclete": 2.0,
                "advocate": 1.7, "counselor": 1.6, "spirit": 1.2, "fire": 1.2,
                "tongues": 1.5, "anoint": 1.5, "wind": 1.1, "enkindle": 1.8,
                "consolation": 1.3, "gifts": 1.1
            ]
        case .marian:
            return [
                "mary": 2.0, "virgin": 1.6, "mother of god": 2.0, "handmaid": 1.8,
                "magnificat": 2.0, "annunciation": 1.9, "immaculate": 1.8, "rosary": 1.9,
                "queen of heaven": 2.0, "elizabeth": 1.5, "cana": 1.6, "blessed art thou": 2.0,
                "fiat": 1.7
            ]
        case .mercyForgiveness:
            return [
                "mercy": 2.0, "merciful": 1.9, "forgive": 1.8, "forgiveness": 1.9,
                "pardon": 1.8, "compassion": 1.7, "prodigal": 1.8, "grace": 1.1,
                "reconcile": 1.6, "healing": 1.3, "heal": 1.2, "lost sheep": 1.8,
                "repent": 1.2, "trespasses": 1.6, "cleanse": 1.3
            ]
        case .trustSurrender:
            return [
                "trust": 1.8, "peace": 1.5, "shepherd": 1.7, "fear not": 1.9,
                "do not be afraid": 1.9, "anxious": 1.7, "worry": 1.6, "rest": 1.3,
                "surrender": 1.8, "thy will": 1.8, "your will": 1.5, "refuge": 1.6,
                "fortress": 1.5, "rock": 1.2, "hope": 1.2, "patience": 1.3, "quiet": 1.2
            ]
        case .wisdomStudy:
            return [
                "wisdom": 2.0, "understanding": 1.7, "knowledge": 1.5, "discern": 1.7,
                "truth": 1.3, "teach": 1.2, "law": 1.1, "commandments": 1.3,
                "lamp": 1.4, "counsel": 1.6, "study": 1.7, "prudent": 1.5,
                "insight": 1.5, "word of god": 1.4
            ]
        case .eucharistWorship:
            return [
                "eucharist": 2.2, "communion": 1.9, "bread of life": 2.1, "body and blood": 2.1,
                "bread": 1.3, "cup": 1.3, "chalice": 1.7, "last supper": 1.9,
                "altar": 1.5, "sacrifice": 1.4, "praise": 1.3, "thanksgiving": 1.5,
                "worship": 1.5, "adore": 1.6, "tabernacle": 1.8, "sanctuary": 1.4
            ]
        case .sufferingPerseverance:
            return [
                "suffer": 1.7, "suffering": 1.8, "trial": 1.7, "trials": 1.7,
                "tribulation": 1.8, "endure": 1.6, "perseverance": 1.7, "tears": 1.6,
                "weeping": 1.6, "sorrow": 1.5, "valley": 1.4, "affliction": 1.7,
                "burden": 1.5, "grief": 1.6, "despair": 1.6, "persecute": 1.5
            ]
        case .charityService:
            return [
                "charity": 2.0, "love one another": 2.0, "neighbor": 1.7, "poor": 1.5,
                "humble": 1.5, "humility": 1.6, "servant": 1.4, "meek": 1.6,
                "kindness": 1.5, "justice": 1.3, "hungry": 1.4, "almsgiving": 1.7,
                "give": 1.0, "love": 1.1, "gentle": 1.3
            ]
        case .spiritualWarfare:
            return [
                "devil": 2.0, "satan": 2.0, "demon": 1.9, "evil": 1.5,
                "enemy": 1.5, "battle": 1.7, "armor": 1.8, "shield": 1.5,
                "defend": 1.5, "protection": 1.5, "angel": 1.6, "archangel": 2.0,
                "snares": 1.8, "deliver us": 1.6, "guard": 1.3, "tempt": 1.4
            ]
        case .apostolicMission:
            return [
                "apostle": 1.9, "apostles": 1.9, "gospel": 1.5, "preach": 1.6,
                "church": 1.5, "peter": 1.6, "paul": 1.6, "witness": 1.5,
                "nations": 1.4, "kingdom of heaven": 1.6, "kingdom of god": 1.6,
                "disciple": 1.5, "disciples": 1.5, "mission": 1.7, "keys": 1.5
            ]
        case .familyVocation:
            return [
                "joseph": 1.9, "family": 1.7, "household": 1.6, "home": 1.3,
                "marriage": 1.7, "spouse": 1.7, "father": 1.1, "mother": 1.1,
                "children": 1.3, "nazareth": 1.7, "work": 1.2, "labor": 1.4,
                "obedience": 1.4
            ]
        case .eternalLifeSouls:
            return [
                "eternal life": 1.9, "everlasting": 1.6, "heaven": 1.4, "souls": 1.7,
                "purgatory": 2.0, "departed": 1.9, "death": 1.3, "judgment": 1.5,
                "saints": 1.4, "paradise": 1.7, "immortal": 1.5
            ]
        }
    }

    var bookAffinities: Set<String> {
        switch self {
        case .incarnationAdvent: return ["Isaiah", "Micah", "Baruch", "Malachi", "Luke", "Matthew"]
        case .nativityChristmas: return ["Luke", "John", "Isaiah", "Matthew"]
        case .repentanceLent: return ["Joel", "Jonah", "Lamentations", "Psalms", "Mark", "Matthew"]
        case .resurrectionEaster: return ["Acts", "John", "1 Corinthians", "Revelation", "1 Peter"]
        case .holySpirit: return ["Acts", "John", "Romans", "Galatians", "Wisdom"]
        case .marian: return ["Luke", "John", "Revelation", "Song of Songs", "1 Samuel"]
        case .mercyForgiveness: return ["Luke", "Psalms", "Hosea", "Romans", "1 John", "Micah"]
        case .trustSurrender: return ["Psalms", "Philippians", "Matthew", "Proverbs", "Job"]
        case .wisdomStudy: return ["Proverbs", "Wisdom", "Sirach", "Ecclesiastes", "James"]
        case .eucharistWorship: return ["John", "Hebrews", "Psalms", "1 Corinthians", "Exodus"]
        case .sufferingPerseverance: return ["Job", "Lamentations", "Jeremiah", "2 Corinthians", "1 Peter", "Jude"]
        case .charityService: return ["1 John", "1 Corinthians", "Matthew", "James", "Tobit"]
        case .spiritualWarfare: return ["Ephesians", "Revelation", "Daniel", "Tobit", "Jude"]
        case .apostolicMission: return ["Acts", "Romans", "Galatians", "1 Peter", "2 Timothy", "Matthew"]
        case .familyVocation: return ["Ruth", "Tobit", "Sirach", "Ephesians", "Colossians", "Luke"]
        case .eternalLifeSouls: return ["2 Maccabees", "Wisdom", "Revelation", "1 Thessalonians", "John"]
        }
    }

    static func forSeason(_ season: LiturgicalSeason) -> [PrayerTheme] {
        switch season {
        case .advent: return [.incarnationAdvent, .marian, .trustSurrender]
        case .christmas: return [.nativityChristmas, .incarnationAdvent, .eucharistWorship]
        case .lent: return [.repentanceLent, .mercyForgiveness, .sufferingPerseverance]
        case .easter: return [.resurrectionEaster, .mercyForgiveness, .eucharistWorship]
        case .pentecost: return [.holySpirit, .apostolicMission, .wisdomStudy]
        case .ordinaryTime: return [.trustSurrender, .charityService, .wisdomStudy]
        }
    }
}

// MARK: - User Reading Pattern Models

struct ReadingHistorySignal: Hashable, Sendable {
    let bookName: String
    let chapter: Int
    let verse: Int
    let timestamp: Date
}

struct BookmarkSignal: Hashable, Sendable {
    let bookName: String
    let chapter: Int
    let verse: Int
    let verseText: String
    let createdAt: Date
}

struct UserReadingProfile: Sendable {
    let topBooks: [(bookName: String, weight: Double)]
    let themeWeights: [PrayerTheme: Double]
    let totalSignals: Int
    let summaryLabel: String?

    static let empty = UserReadingProfile(
        topBooks: [],
        themeWeights: [:],
        totalSignals: 0,
        summaryLabel: nil
    )

    var hasData: Bool { totalSignals > 0 }
}

// MARK: - Match Signals & Recommendation Output

enum PrayerMatchSignalKind: String, Hashable, Sendable {
    case feastDay = "Feast Day"
    case novenaWindow = "Novena Window"
    case activeNovena = "Active Novena"
    case season = "Season"
    case dailyReading = "Today's Readings"
    case readingPattern = "Your Reading"
    case timeOfDay = "Daily Rhythm"
    case rosaryDay = "Today's Mystery"
}

struct PrayerMatchSignal: Hashable, Sendable {
    let kind: PrayerMatchSignalKind
    let weight: Double
    let detail: String
}

struct PrayerRecommendation: Identifiable, Hashable, Sendable {
    var id: String { prayer.id }
    let prayer: Prayer
    let score: Double
    let primaryReason: String
    let badgeLabel: String
    let signals: [PrayerMatchSignal]
}

struct PrayerMatchingContext: Sendable {
    let season: LiturgicalSeason
    let date: Date
    let dailyReadings: DailyReadings?
    let readingProfile: UserReadingProfile
    let activeNovenaProgress: [String: NovenaProgress]
    let recentlyPrayedToday: Set<String>

    init(
        season: LiturgicalSeason,
        date: Date = Date(),
        dailyReadings: DailyReadings? = nil,
        readingProfile: UserReadingProfile = .empty,
        activeNovenaProgress: [String: NovenaProgress] = [:],
        recentlyPrayedToday: Set<String> = []
    ) {
        self.season = season
        self.date = date
        self.dailyReadings = dailyReadings
        self.readingProfile = readingProfile
        self.activeNovenaProgress = activeNovenaProgress
        self.recentlyPrayedToday = recentlyPrayedToday
    }
}

// MARK: - Local Relevance Aggregator & Matcher Engine

/// Pure, on-device relevance aggregator and matcher that ranks prayers and novenas by combining:
/// 1. Current liturgical season, feast/saint of the day, and upcoming novena windows
/// 2. Semantic themes & referenced Bible books extracted from today's Mass readings
/// 3. The user's personal Scripture reading history and bookmarked verses (with time decay)
/// 4. Daily rhythm (morning/evening, Rosary day-of-week, active novena continuity, and variety)
struct PrayerRelevanceEngine: Sendable {

    init() {}

    // MARK: - Reading Pattern Aggregation

    func buildReadingProfile(
        history: [ReadingHistorySignal],
        bookmarks: [BookmarkSignal],
        now: Date = Date()
    ) -> UserReadingProfile {
        guard !history.isEmpty || !bookmarks.isEmpty else { return .empty }

        var bookWeights: [String: Double] = [:]
        var rawThemes: [PrayerTheme: Double] = [:]

        // Deduplicate rapid scroll saves on the same chapter within the same day by capping repeated entries
        var chapterDayCounts: [String: Int] = [:]
        let calendar = Calendar.current

        for item in history {
            let dayComps = calendar.dateComponents([.year, .month, .day], from: item.timestamp)
            let dedupeKey = "\(item.bookName)_\(item.chapter)_\(dayComps.year ?? 0)_\(dayComps.month ?? 0)_\(dayComps.day ?? 0)"
            let seenCount = chapterDayCounts[dedupeKey, default: 0]
            chapterDayCounts[dedupeKey] = seenCount + 1
            // Diminishing returns for multiple scroll events in the same chapter on the same day
            let repetitionFactor = 1.0 / Double(seenCount + 1)

            let decay = timeDecay(from: item.timestamp, now: now, halfLifeDays: 10.0)
            let contribution = decay * repetitionFactor
            bookWeights[item.bookName, default: 0] += contribution

            for theme in PrayerTheme.allCases where theme.bookAffinities.contains(item.bookName) {
                rawThemes[theme, default: 0] += contribution * 0.55
            }
        }

        // Bookmarks represent high user intent (2.4x book affinity + direct verse text theme mining)
        for bookmark in bookmarks {
            let decay = timeDecay(from: bookmark.createdAt, now: now, halfLifeDays: 21.0)
            let weight = 2.4 * decay
            bookWeights[bookmark.bookName, default: 0] += weight

            for theme in PrayerTheme.allCases where theme.bookAffinities.contains(bookmark.bookName) {
                rawThemes[theme, default: 0] += weight * 0.45
            }

            if !bookmark.verseText.isEmpty {
                let verseThemes = extractThemeScores(from: bookmark.verseText)
                for (theme, score) in verseThemes {
                    rawThemes[theme, default: 0] += score * decay * 1.4
                }
            }
        }

        let sortedBooks = bookWeights
            .map { (bookName: $0.key, weight: $0.value) }
            .sorted { lhs, rhs in
                if lhs.weight != rhs.weight { return lhs.weight > rhs.weight }
                return lhs.bookName < rhs.bookName
            }

        let normalizedThemes = normalizeVector(rawThemes)
        let topNames = sortedBooks.prefix(2).map(\.bookName)
        let summary: String? = {
            switch topNames.count {
            case 0: return nil
            case 1: return "Your reading in \(topNames[0])"
            default: return "Your reading in \(topNames[0]) & \(topNames[1])"
            }
        }()

        return UserReadingProfile(
            topBooks: Array(sortedBooks.prefix(6)),
            themeWeights: normalizedThemes,
            totalSignals: history.count + bookmarks.count,
            summaryLabel: summary
        )
    }

    // MARK: - Recommendation Ranking

    /// Returns ranked prayer & novena recommendations tailored to `context`.
    func recommend(
        from prayers: [Prayer],
        context: PrayerMatchingContext,
        limit: Int = 6
    ) -> [PrayerRecommendation] {
        guard !prayers.isEmpty else { return [] }

        let readingAnalysis = context.dailyReadings.map { analyzeDailyReadings($0) }
        let scored = prayers.map { prayer in
            score(prayer: prayer, context: context, readingAnalysis: readingAnalysis)
        }
        .sorted { lhs, rhs in
            if abs(lhs.score - rhs.score) > 0.0001 {
                return lhs.score > rhs.score
            }
            return lhs.prayer.id < rhs.prayer.id
        }

        guard limit > 0, scored.count > limit else { return scored }

        // For multi-item suggestion carousels (limit >= 3), guarantee at least 1 timely novena appears
        // alongside regular prayers; for single-slot surfaces (like Home), always return the #1 overall match.
        var selected = Array(scored.prefix(limit))
        if limit >= 3 {
            let hasNovena = selected.contains { $0.prayer.isNovena }
            if !hasNovena, let topNovena = scored.first(where: { $0.prayer.isNovena }) {
                selected[limit - 1] = topNovena
            }
        }
        return selected
    }

    /// Picks the single best prayer for the Home screen's Prayer card.
    func topHomePrayer(
        from prayers: [Prayer],
        context: PrayerMatchingContext
    ) -> PrayerRecommendation? {
        recommend(from: prayers, context: context, limit: 1).first
    }

    /// Returns the top recommended Novenas specifically (for a dedicated Novena spotlight).
    func recommendedNovenas(
        from prayers: [Prayer],
        context: PrayerMatchingContext,
        limit: Int = 3
    ) -> [PrayerRecommendation] {
        let novenas = prayers.filter(\.isNovena)
        return recommend(from: novenas, context: context, limit: limit)
    }

    // MARK: - Single Prayer Scoring

    private func score(
        prayer: Prayer,
        context: PrayerMatchingContext,
        readingAnalysis: DailyReadingsAnalysis?
    ) -> PrayerRecommendation {
        var signals: [PrayerMatchSignal] = []
        var totalScore: Double = 0.05 // small baseline so every prayer has a positive floor

        let prayerThemes = buildPrayerThemeVector(for: prayer)
        let prayerBooksSet = Set(prayer.scriptureBooks.map { $0.lowercased() })

        // 1. Active Novena continuity (strongest user-initiated signal)
        if prayer.isNovena,
           let progress = context.activeNovenaProgress[prayer.id],
           progress.isInProgress {
            let weight = 0.24
            totalScore += weight
            signals.append(PrayerMatchSignal(
                kind: .activeNovena,
                weight: weight,
                detail: "Continue Day \(progress.nextDayNumber) of 9"
            ))
        }

        // 2. Feast / Saint of the day direct match
        if let feastSignal = matchFeastOrSaint(prayer: prayer, context: context) {
            totalScore += feastSignal.weight
            signals.append(feastSignal)
        }

        // 3. Novena feast-day 9-day countdown window
        if prayer.isNovena,
           let month = prayer.feastMonth,
           let day = prayer.feastDay,
           let daysUntil = daysUntilMonthDay(month: month, day: day, from: context.date),
           (0...9).contains(daysUntil) {
            let weight = daysUntil == 0 ? 0.30 : 0.24
            let detail = daysUntil == 0
                ? "Feast day culmination"
                : "In 9-day novena window (\(daysUntil)d to feast)"
            totalScore += weight
            signals.append(PrayerMatchSignal(
                kind: .novenaWindow,
                weight: weight,
                detail: detail
            ))
        }

        // 4. Liturgical Season alignment
        var seasonWeight = 0.0
        if let recSeason = prayer.seasonRecommendation {
            if recSeason == context.season {
                seasonWeight += 0.26
            } else if isCloselyAdjacentSeason(prayerSeason: recSeason, current: context.season) {
                seasonWeight += 0.06
            } else {
                // Penalize strongly out-of-season prayers (e.g. Regina Caeli during Lent, Christmas novena in Lent)
                totalScore -= 0.14
            }
        }
        let seasonThemes = PrayerTheme.forSeason(context.season)
        let seasonThemeMatch = seasonThemes.reduce(0.0) { acc, theme in
            acc + (prayerThemes[theme] ?? 0.0)
        } / Double(max(1, seasonThemes.count))
        seasonWeight += min(0.10, seasonThemeMatch * 0.12)

        if seasonWeight >= 0.09 {
            totalScore += seasonWeight
            signals.append(PrayerMatchSignal(
                kind: .season,
                weight: seasonWeight,
                detail: "For \(context.season.displayName)"
            ))
        }

        // 5. Daily Mass Readings semantic & scripture-book alignment
        if let analysis = readingAnalysis {
            let themeOverlap = cosineSimilarity(analysis.themeWeights, prayerThemes)
            let matchedBooks = analysis.referencedBooks.filter { prayerBooksSet.contains($0.lowercased()) }
            let bookBonus = matchedBooks.isEmpty ? 0.0 : min(0.12, 0.07 + 0.03 * Double(matchedBooks.count - 1))
            let readingWeight = min(0.36, themeOverlap * 0.28 + bookBonus)

            if readingWeight >= 0.08 {
                totalScore += readingWeight
                let topSharedTheme = strongestSharedTheme(between: analysis.themeWeights, and: prayerThemes)
                let detail: String
                if let gospelRef = analysis.gospelReference,
                   let firstBook = matchedBooks.first,
                   gospelRef.localizedCaseInsensitiveContains(firstBook) {
                    if let topSharedTheme {
                        detail = "Echoes today's Gospel (\(gospelRef)) on \(topSharedTheme.displayName)"
                    } else {
                        detail = "Echoes today's Gospel (\(gospelRef))"
                    }
                } else if let topSharedTheme {
                    detail = "Matches today's readings on \(topSharedTheme.displayName)"
                } else if let firstBook = matchedBooks.first {
                    detail = "Connects with today's reading in \(firstBook)"
                } else {
                    detail = "Aligned with today's Mass readings"
                }

                signals.append(PrayerMatchSignal(
                    kind: .dailyReading,
                    weight: readingWeight,
                    detail: detail
                ))
            }
        }

        // 6. User Reading Pattern (ReadingHistory + Bookmarks)
        if context.readingProfile.hasData {
            let patternThemeOverlap = cosineSimilarity(context.readingProfile.themeWeights, prayerThemes)
            let userBookMatch = context.readingProfile.topBooks.first { prayerBooksSet.contains($0.bookName.lowercased()) }
            let bookAffinityBonus: Double
            if let matched = userBookMatch, let maxWeight = context.readingProfile.topBooks.first?.weight, maxWeight > 0 {
                bookAffinityBonus = 0.14 * min(1.0, matched.weight / maxWeight)
            } else {
                bookAffinityBonus = 0.0
            }

            let patternWeight = min(0.30, patternThemeOverlap * 0.20 + bookAffinityBonus)
            if patternWeight >= 0.07 {
                totalScore += patternWeight
                let sharedTheme = strongestSharedTheme(between: context.readingProfile.themeWeights, and: prayerThemes)
                let detail: String
                if let book = userBookMatch?.bookName {
                    detail = "Matches your reading in \(book)"
                } else if let sharedTheme {
                    detail = "Reflects your Scripture themes on \(sharedTheme.displayName)"
                } else {
                    detail = "Tailored to your reading pattern"
                }

                signals.append(PrayerMatchSignal(
                    kind: .readingPattern,
                    weight: patternWeight,
                    detail: detail
                ))
            }
        }

        // 7. Day-of-week Rosary mystery alignment
        if prayer.category == .rosary, let rosarySignal = matchRosaryMysteryDay(prayer: prayer, date: context.date) {
            totalScore += rosarySignal.weight
            signals.append(rosarySignal)
        }

        // 8. Time-of-day rhythm
        if let timeSignal = matchTimeOfDay(prayer: prayer, date: context.date) {
            totalScore += timeSignal.weight
            signals.append(timeSignal)
        }

        // 9. Gentle recency rotation so non-novena prayers prayed today don't stay pinned forever
        if context.recentlyPrayedToday.contains(prayer.id), !prayer.isNovena {
            totalScore *= 0.85
        }

        let clampedScore = min(1.0, max(0.01, totalScore))
        let sortedSignals = signals.sorted { $0.weight > $1.weight }
        let (badge, reason) = composeExplanation(
            prayer: prayer,
            signals: sortedSignals,
            season: context.season
        )

        return PrayerRecommendation(
            prayer: prayer,
            score: clampedScore,
            primaryReason: reason,
            badgeLabel: badge,
            signals: sortedSignals
        )
    }

    // MARK: - Daily Readings Analysis

    private struct DailyReadingsAnalysis {
        let themeWeights: [PrayerTheme: Double]
        let referencedBooks: [String]
        let gospelReference: String?
    }

    private func analyzeDailyReadings(_ daily: DailyReadings) -> DailyReadingsAnalysis {
        var rawThemes: [PrayerTheme: Double] = [:]
        var books: [String] = []
        var seenBooks: Set<String> = []

        func addBook(_ name: String) {
            let key = name.lowercased()
            if !seenBooks.contains(key) {
                seenBooks.insert(key)
                books.append(name)
            }
        }

        for reading in daily.readings {
            let typeWeight: Double = switch reading.type {
            case .gospel: 1.4
            case .firstReading: 1.15
            case .psalm: 1.0
            case .secondReading: 1.0
            }

            let extracted = extractThemeScores(from: reading.text)
            for (theme, score) in extracted {
                rawThemes[theme, default: 0] += score * typeWeight
            }

            if let book = resolveBookName(fromReference: reading.reference) {
                addBook(book)
                for theme in PrayerTheme.allCases where theme.bookAffinities.contains(book) {
                    rawThemes[theme, default: 0] += 0.45 * typeWeight
                }
            }
        }

        if let commentary = daily.commentary {
            let extracted = extractThemeScores(from: commentary.title + " " + commentary.text)
            for (theme, score) in extracted {
                rawThemes[theme, default: 0] += score * 0.65
            }
        }

        if let feast = daily.feastOrMemorial {
            let extracted = extractThemeScores(from: feast)
            for (theme, score) in extracted {
                rawThemes[theme, default: 0] += score * 1.3
            }
        }

        return DailyReadingsAnalysis(
            themeWeights: normalizeVector(rawThemes),
            referencedBooks: books,
            gospelReference: daily.gospel?.reference
        )
    }

    // MARK: - Feature & Vector Helpers

    private func buildPrayerThemeVector(for prayer: Prayer) -> [PrayerTheme: Double] {
        var weights: [PrayerTheme: Double] = [:]

        for rawTag in prayer.themes {
            if let theme = PrayerTheme(rawValue: rawTag) {
                weights[theme, default: 0] += 1.0
            }
        }

        // Supplement with lexical extraction so open-source/remote prayers without explicit tags still match accurately
        let extracted = extractThemeScores(from: prayer.title + " " + prayer.text)
        for (theme, score) in extracted {
            weights[theme, default: 0] += score * 0.45
        }

        return normalizeVector(weights)
    }

    func extractThemeScores(from text: String) -> [PrayerTheme: Double] {
        let lowered = text.lowercased()
        guard !lowered.isEmpty else { return [:] }

        var scores: [PrayerTheme: Double] = [:]
        for theme in PrayerTheme.allCases {
            var themeTotal = 0.0
            for (keyword, weight) in theme.keywords {
                if lowered.contains(keyword) {
                    themeTotal += weight
                }
            }
            if themeTotal > 0 {
                scores[theme] = themeTotal
            }
        }
        return scores
    }

    private func normalizeVector(_ vector: [PrayerTheme: Double]) -> [PrayerTheme: Double] {
        let sumSquares = vector.values.reduce(0.0) { $0 + ($1 * $1) }
        guard sumSquares > 0 else { return [:] }
        let norm = sqrt(sumSquares)
        var normalized: [PrayerTheme: Double] = [:]
        for (key, value) in vector {
            normalized[key] = value / norm
        }
        return normalized
    }

    private func cosineSimilarity(
        _ lhs: [PrayerTheme: Double],
        _ rhs: [PrayerTheme: Double]
    ) -> Double {
        guard !lhs.isEmpty, !rhs.isEmpty else { return 0.0 }
        var dot = 0.0
        for (theme, lVal) in lhs {
            if let rVal = rhs[theme] {
                dot += lVal * rVal
            }
        }
        return min(1.0, max(0.0, dot))
    }

    private func strongestSharedTheme(
        between lhs: [PrayerTheme: Double],
        and rhs: [PrayerTheme: Double]
    ) -> PrayerTheme? {
        var bestTheme: PrayerTheme?
        var bestProduct = 0.0
        for (theme, lVal) in lhs {
            if let rVal = rhs[theme] {
                let product = lVal * rVal
                if product > bestProduct {
                    bestProduct = product
                    bestTheme = theme
                }
            }
        }
        return bestProduct > 0.04 ? bestTheme : nil
    }

    private func timeDecay(from past: Date, now: Date, halfLifeDays: Double) -> Double {
        let ageSeconds = max(0, now.timeIntervalSince(past))
        let ageDays = ageSeconds / 86_400.0
        return max(0.15, exp(-ageDays * log(2.0) / halfLifeDays))
    }

    // MARK: - Calendar & Rhythm Matchers

    private func matchFeastOrSaint(prayer: Prayer, context: PrayerMatchingContext) -> PrayerMatchSignal? {
        let feastCandidates = [
            context.dailyReadings?.feastOrMemorial,
            context.dailyReadings?.saintOfDay
        ]
        .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }

        guard !feastCandidates.isEmpty else { return nil }
        let combinedFeast = feastCandidates.joined(separator: " ").lowercased()
        let titleLower = prayer.title.lowercased()

        let saintMarkers: [(tokens: [String], label: String)] = [
            (["joseph"], "Saint Joseph"),
            (["michael"], "Saint Michael"),
            (["francis"], "Saint Francis"),
            (["thomas aquinas", "aquinas"], "Saint Thomas Aquinas"),
            (["teresa of ávila", "teresa of avila"], "Saint Teresa of Ávila"),
            (["thérèse", "therese"], "Saint Thérèse"),
            (["ignatius"], "Saint Ignatius"),
            (["mary magdalene", "magdalene"], "Saint Mary Magdalene"),
            (["peter"], "Saint Peter"),
            (["paul"], "Saint Paul"),
            (["anne", "joachim"], "Saint Anne"),
            (["jude"], "Saint Jude"),
            (["gertrude", "all souls"], "All Souls"),
            (["fatima"], "Our Lady of Fatima"),
            (["sacred heart"], "Sacred Heart"),
            (["sorrows", "our lady of sorrows", "dolors"], "Our Lady of Sorrows"),
            (["annunciation"], "the Annunciation"),
            (["assumption", "immaculate conception", "guadalupe", "mother of god"], "Marian Solemnity")
        ]

        for marker in saintMarkers {
            let feastMatches = marker.tokens.contains { combinedFeast.contains($0) }
            let prayerMatches = marker.tokens.contains { titleLower.contains($0) }
                || (marker.label == "Marian Solemnity" && prayer.themes.contains(PrayerTheme.marian.rawValue))
            if feastMatches && prayerMatches {
                return PrayerMatchSignal(
                    kind: .feastDay,
                    weight: 0.36,
                    detail: "Feast of \(marker.label)"
                )
            }
        }
        return nil
    }

    private func matchRosaryMysteryDay(prayer: Prayer, date: Date) -> PrayerMatchSignal? {
        let weekday = Calendar.current.component(.weekday, from: date) // 1 = Sun ... 7 = Sat
        let id = prayer.id.lowercased()
        let title = prayer.title.lowercased()

        let isJoyful = id.contains("joyful") || title.contains("joyful")
        let isSorrowful = id.contains("sorrowful") || title.contains("sorrowful")
        let isGlorious = id.contains("glorious") || title.contains("glorious")
        let isLuminous = id.contains("luminous") || title.contains("luminous")

        switch weekday {
        case 2, 7 where isJoyful:
            return PrayerMatchSignal(kind: .rosaryDay, weight: 0.14, detail: "Today's Rosary mystery (Joyful)")
        case 3, 6 where isSorrowful:
            return PrayerMatchSignal(kind: .rosaryDay, weight: 0.14, detail: "Today's Rosary mystery (Sorrowful)")
        case 1, 4 where isGlorious:
            return PrayerMatchSignal(kind: .rosaryDay, weight: 0.14, detail: "Today's Rosary mystery (Glorious)")
        case 5 where isLuminous:
            return PrayerMatchSignal(kind: .rosaryDay, weight: 0.14, detail: "Today's Rosary mystery (Luminous)")
        default:
            return nil
        }
    }

    private func matchTimeOfDay(prayer: Prayer, date: Date) -> PrayerMatchSignal? {
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case 5..<12 where prayer.category == .morning:
            return PrayerMatchSignal(kind: .timeOfDay, weight: 0.11, detail: "Morning prayer rhythm")
        case 12..<14 where prayer.id == "angelus" || prayer.id == "regina_caeli":
            return PrayerMatchSignal(kind: .timeOfDay, weight: 0.10, detail: "Traditional midday prayer")
        case 19...23, 0..<5 where prayer.category == .evening:
            return PrayerMatchSignal(kind: .timeOfDay, weight: 0.11, detail: "Evening prayer rhythm")
        default:
            return nil
        }
    }

    private func isCloselyAdjacentSeason(prayerSeason: LiturgicalSeason, current: LiturgicalSeason) -> Bool {
        switch (current, prayerSeason) {
        case (.advent, .christmas), (.christmas, .advent),
             (.easter, .pentecost), (.pentecost, .easter):
            return true
        default:
            return false
        }
    }

    private func daysUntilMonthDay(month: Int, day: Int, from date: Date) -> Int? {
        let cal = Calendar.current
        let startOfToday = cal.startOfDay(for: date)
        let year = cal.component(.year, from: startOfToday)
        guard let thisYearTarget = cal.date(from: DateComponents(year: year, month: month, day: day)) else {
            return nil
        }
        let target: Date
        if thisYearTarget >= startOfToday {
            target = thisYearTarget
        } else if let nextYearTarget = cal.date(from: DateComponents(year: year + 1, month: month, day: day)) {
            target = nextYearTarget
        } else {
            return nil
        }
        return cal.dateComponents([.day], from: startOfToday, to: target).day
    }

    private func composeExplanation(
        prayer: Prayer,
        signals: [PrayerMatchSignal],
        season: LiturgicalSeason
    ) -> (badge: String, reason: String) {
        guard let top = signals.first else {
            return (season.displayName, "Suggested for \(season.displayName)")
        }

        let badge: String = switch top.kind {
        case .activeNovena: top.detail
        case .feastDay: "Feast Day"
        case .novenaWindow: "Timely Novena"
        case .dailyReading: "Today's Readings"
        case .readingPattern: "Your Reading"
        case .season: season.displayName
        case .rosaryDay: "Today's Mystery"
        case .timeOfDay: prayer.category == .morning ? "Morning" : (prayer.category == .evening ? "Evening" : "Midday")
        }

        // Combine top 2 distinct signal details when available so users see the full aggregation
        let second = signals.dropFirst().first { $0.kind != top.kind && $0.weight >= 0.08 }
        if let second {
            return (badge, "\(top.detail) · \(second.detail)")
        }
        return (badge, top.detail)
    }

    // MARK: - Bible Reference Book Resolver

    /// Extracts canonical Bible book name from a Mass reading reference like "Lk 1:26-38", "Is 7:10-14", or "1 Cor 13:1-13".
    func resolveBookName(fromReference reference: String) -> String? {
        let trimmed = reference.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Strip chapter:verse tail (first digit that isn't a leading book number like "1 Cor")
        let tokens = trimmed.split(separator: " ").map(String.init)
        guard !tokens.isEmpty else { return nil }

        let bookPrefix: String
        if tokens.count >= 2, ["1", "2", "3", "I", "II", "III"].contains(tokens[0]) {
            let num: String = switch tokens[0] {
            case "I": "1"
            case "II": "2"
            case "III": "3"
            default: tokens[0]
            }
            bookPrefix = "\(num) \(tokens[1])"
        } else {
            bookPrefix = tokens[0]
        }

        let cleaned = bookPrefix
            .trimmingCharacters(in: CharacterSet(charactersIn: ".,;:"))
            .lowercased()

        if let mapped = Self.abbreviationMap[cleaned] {
            return mapped
        }

        // Fallback: match against Verbum's 73-book Catholic canon
        if let exact = BibleRepository.allBooks.first(where: {
            $0.name.lowercased() == cleaned || $0.abbreviation.lowercased() == cleaned
        }) {
            return exact.name
        }
        if let prefix = BibleRepository.allBooks.first(where: {
            $0.name.lowercased().hasPrefix(cleaned) && cleaned.count >= 3
        }) {
            return prefix.name
        }
        return nil
    }

    private static let abbreviationMap: [String: String] = [
        "gn": "Genesis", "gen": "Genesis",
        "ex": "Exodus", "exod": "Exodus",
        "lv": "Leviticus", "lev": "Leviticus",
        "nm": "Numbers", "num": "Numbers",
        "dt": "Deuteronomy", "deut": "Deuteronomy",
        "jos": "Joshua", "josh": "Joshua",
        "jgs": "Judges", "judg": "Judges",
        "ru": "Ruth", "rth": "Ruth",
        "1 sm": "1 Samuel", "1 sam": "1 Samuel",
        "2 sm": "2 Samuel", "2 sam": "2 Samuel",
        "1 kgs": "1 Kings", "2 kgs": "2 Kings",
        "1 chr": "1 Chronicles", "2 chr": "2 Chronicles",
        "ezr": "Ezra", "neh": "Nehemiah",
        "tb": "Tobit", "tob": "Tobit",
        "jdt": "Judith", "est": "Esther",
        "1 mc": "1 Maccabees", "1 macc": "1 Maccabees",
        "2 mc": "2 Maccabees", "2 macc": "2 Maccabees",
        "jb": "Job", "job": "Job",
        "ps": "Psalms", "psa": "Psalms", "psalm": "Psalms", "psalms": "Psalms",
        "prv": "Proverbs", "prov": "Proverbs",
        "eccl": "Ecclesiastes", "qoh": "Ecclesiastes",
        "sg": "Song of Songs", "song": "Song of Songs",
        "wis": "Wisdom", "sir": "Sirach",
        "is": "Isaiah", "isa": "Isaiah",
        "jer": "Jeremiah", "lam": "Lamentations",
        "bar": "Baruch", "ez": "Ezekiel", "ezek": "Ezekiel",
        "dn": "Daniel", "dan": "Daniel",
        "hos": "Hosea", "jl": "Joel", "am": "Amos",
        "ob": "Obadiah", "jon": "Jonah", "mi": "Micah", "mic": "Micah",
        "na": "Nahum", "hb": "Habakkuk", "hab": "Habakkuk",
        "zep": "Zephaniah", "zeph": "Zephaniah",
        "hg": "Haggai", "hag": "Haggai",
        "zec": "Zechariah", "zech": "Zechariah",
        "mal": "Malachi",
        "mt": "Matthew", "matt": "Matthew",
        "mk": "Mark", "mrk": "Mark",
        "lk": "Luke", "luk": "Luke",
        "jn": "John", "joh": "John",
        "acts": "Acts", "act": "Acts",
        "rom": "Romans", "rm": "Romans",
        "1 cor": "1 Corinthians", "2 cor": "2 Corinthians",
        "gal": "Galatians", "eph": "Ephesians",
        "phil": "Philippians", "php": "Philippians",
        "col": "Colossians",
        "1 thes": "1 Thessalonians", "1 thess": "1 Thessalonians",
        "2 thes": "2 Thessalonians", "2 thess": "2 Thessalonians",
        "1 tm": "1 Timothy", "1 tim": "1 Timothy",
        "2 tm": "2 Timothy", "2 tim": "2 Timothy",
        "ti": "Titus", "tit": "Titus",
        "phlm": "Philemon", "heb": "Hebrews",
        "jas": "James", "jm": "James",
        "1 pt": "1 Peter", "1 pet": "1 Peter",
        "2 pt": "2 Peter", "2 pet": "2 Peter",
        "1 jn": "1 John", "2 jn": "2 John", "3 jn": "3 John",
        "jude": "Jude",
        "rv": "Revelation", "rev": "Revelation", "apoc": "Revelation"
    ]
}
