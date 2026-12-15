import SwiftUI

@MainActor
final class HomeViewModel: ObservableObject {
    @Published var verseOfDay: (text: String, reference: String) = (
        "In the beginning was the Word, and the Word was with God, and the Word was God.",
        "John 1:1"
    )
    @Published var todaysMass: (
        title: String,
        subtitle: String?,
        firstReading: String,
        gospel: String,
        color: LiturgicalColor,
        rank: CelebrationRank
    )
    @Published var continueReading: (book: String, verse: String)?
    @Published var continueReadingPosition: (bookId: Int, chapter: Int, verse: Int)?
    @Published var suggestedPrayer: PrayerRecommendation?

    private let bibleRepository: BibleRepository
    private let missalRepository: MissalRepository
    private let prayerRepository: PrayerRepository
    private let progressStore: PrayerProgressStore
    private let relevanceEngine: PrayerRelevanceEngine
    private var latestDailyReadings: DailyReadings?
    private var currentSeason: LiturgicalSeason
    private var massLoadTask: Task<Void, Never>?
    private var prayerLoadTask: Task<Void, Never>?

    init(
        bibleRepository: BibleRepository? = nil,
        missalRepository: MissalRepository = .shared,
        prayerRepository: PrayerRepository? = nil,
        progressStore: PrayerProgressStore? = nil,
        relevanceEngine: PrayerRelevanceEngine = PrayerRelevanceEngine()
    ) {
        self.bibleRepository = bibleRepository ?? BibleRepository(modelContext: VerbumDatabase.modelContainer.mainContext)
        self.missalRepository = missalRepository
        self.prayerRepository = prayerRepository ?? PrayerRepository(modelContext: VerbumDatabase.modelContainer.mainContext)
        self.progressStore = progressStore ?? .shared
        self.relevanceEngine = relevanceEngine

        let today = Date()
        let localDay = LiturgicalCalendarEngine().getLiturgicalDay(date: today)
        self.currentSeason = localDay.season
        self.latestDailyReadings = missalRepository.cachedDailyReadings(for: today)
        self.todaysMass = (
            title: localDay.celebration,
            subtitle: nil,
            firstReading: "Loading today's First Reading…",
            gospel: "Loading today's Gospel…",
            color: localDay.liturgicalColor,
            rank: localDay.rank
        )

        loadContinueReading()
        computeSuggestedPrayerSync(season: localDay.season)
        refreshSuggestedPrayer(season: localDay.season)
        loadTodaysMass()
    }

    func loadContinueReading() {
        guard let position = bibleRepository.lastReadPosition,
              let book = BibleRepository.allBooks.first(where: { $0.id == position.bookId }) else { return }
        continueReading = (book.name, "\(book.name) \(position.chapter):\(position.verse)")
        continueReadingPosition = (position.bookId, position.chapter, position.verse)
    }

    func refreshSuggestedPrayer(season: LiturgicalSeason) {
        currentSeason = season
        computeSuggestedPrayerSync(season: season)
        prayerLoadTask?.cancel()
        prayerLoadTask = Task { [weak self] in
            guard let self else { return }
            await self.prayerRepository.ensureSeeded()
            guard !Task.isCancelled else { return }
            self.computeSuggestedPrayerSync(season: self.currentSeason)
        }
    }

    func loadTodaysMass() {
        massLoadTask?.cancel()
        massLoadTask = Task { [weak self] in
            guard let self else { return }
            let daily = await self.missalRepository.fetchDailyReadings(for: Date())
            guard !Task.isCancelled else { return }

            self.latestDailyReadings = daily
            self.currentSeason = daily.season

            let first = daily.firstReading.map { "First Reading: \($0.reference)" } ?? "Tap to view today's readings"
            let gospel = daily.gospel.map { "Gospel: \($0.reference)" } ?? daily.date

            self.todaysMass = (
                title: daily.primaryTitle,
                subtitle: daily.liturgicalTitle,
                firstReading: first,
                gospel: gospel,
                color: daily.liturgicalColor,
                rank: daily.rank
            )

            if let highlight = self.missalRepository.gospelHighlight(from: daily) {
                self.verseOfDay = highlight
            }

            await self.prayerRepository.ensureSeeded()
            guard !Task.isCancelled else { return }
            self.computeSuggestedPrayerSync(season: daily.season)
        }
    }

    private func computeSuggestedPrayerSync(season: LiturgicalSeason) {
        let now = Date()
        let prayers = prayerRepository.getAllPrayers()
        guard !prayers.isEmpty else { return }

        let readingProfile = bibleRepository.buildUserReadingProfile(now: now)
        let prayedToday = Set(progressStore.engagementHistory.compactMap { id, entry in
            Calendar.current.isDate(entry.lastPrayedAt, inSameDayAs: now) ? id : nil
        })

        let context = PrayerMatchingContext(
            season: season,
            date: now,
            dailyReadings: latestDailyReadings ?? missalRepository.cachedDailyReadings(for: now),
            readingProfile: readingProfile,
            activeNovenaProgress: progressStore.novenaProgress,
            recentlyPrayedToday: prayedToday
        )
        suggestedPrayer = relevanceEngine.topHomePrayer(from: prayers, context: context)
    }

    func seasonEmoji(_ season: LiturgicalSeason) -> String {
        switch season {
        case .advent: return "🕯️"
        case .christmas: return "⭐"
        case .lent: return "✝️"
        case .easter: return "🌞"
        case .pentecost: return "🔥"
        case .ordinaryTime: return "🌿"
        }
    }

    func seasonGreeting(_ season: LiturgicalSeason) -> String {
        switch season {
        case .advent: return "Prepare the way of the Lord"
        case .christmas: return "The Word became flesh and dwelt among us"
        case .lent: return "Return to the Lord with all your heart"
        case .easter: return "He is risen! Alleluia!"
        case .pentecost: return "Come, Holy Spirit, fill the hearts of your faithful"
        case .ordinaryTime: return "Grow in the grace and knowledge of our Lord"
        }
    }

    func seasonPrayer(_ season: LiturgicalSeason) -> String {
        switch season {
        case .advent: return "Come, Lord Jesus. Fill our hearts with hope as we await your coming."
        case .christmas: return "O God, who wonderfully created human dignity and still more wonderfully restored it, grant that we may share in the divinity of Christ."
        case .lent: return "Lord, grant us the grace of true repentance. Help us turn our hearts back to You."
        case .easter: return "God of life, through the resurrection of your Son, you have filled us with joy. Help us be witnesses of your love."
        case .pentecost: return "Come, Holy Spirit, enkindle in us the fire of your love. Send forth your Spirit and renew the face of the earth."
        case .ordinaryTime: return "Lord, guide our steps today. May we grow closer to You in all that we do."
        }
    }
}
