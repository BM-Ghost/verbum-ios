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

    private let bibleRepository: BibleRepository
    private let missalRepository: MissalRepository
    private var massLoadTask: Task<Void, Never>?

    init(
        bibleRepository: BibleRepository? = nil,
        missalRepository: MissalRepository = .shared
    ) {
        self.bibleRepository = bibleRepository ?? BibleRepository(modelContext: VerbumDatabase.modelContainer.mainContext)
        self.missalRepository = missalRepository

        let today = Date()
        let localDay = LiturgicalCalendarEngine().getLiturgicalDay(date: today)
        self.todaysMass = (
            title: localDay.celebration,
            subtitle: nil,
            firstReading: "Loading today's First Reading…",
            gospel: "Loading today's Gospel…",
            color: localDay.liturgicalColor,
            rank: localDay.rank
        )

        loadContinueReading()
        loadTodaysMass()
    }

    func loadContinueReading() {
        guard let position = bibleRepository.lastReadPosition,
              let book = BibleRepository.allBooks.first(where: { $0.id == position.bookId }) else { return }
        continueReading = (book.name, "\(book.name) \(position.chapter):\(position.verse)")
        continueReadingPosition = (position.bookId, position.chapter, position.verse)
    }

    func loadTodaysMass() {
        massLoadTask?.cancel()
        massLoadTask = Task { [weak self] in
            guard let self else { return }
            let daily = await self.missalRepository.fetchDailyReadings(for: Date())
            guard !Task.isCancelled else { return }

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
        }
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
