import SwiftUI

@MainActor
final class PrayerViewModel: ObservableObject {
    @Published var state: VerbumResult<[PrayerCategory: [Prayer]]> = .loading
    @Published var selectedCategory: PrayerCategory?
    @Published var suggestedPrayers: [PrayerRecommendation] = []
    @Published var suggestedNovenas: [PrayerRecommendation] = []
    @Published var readingInsightSummary: String?
    @Published var isSyncingOpenFeeds = false

    private let repository: PrayerRepository
    private let bibleRepository: BibleRepository
    private let missalRepository: MissalRepository
    private let progressStore: PrayerProgressStore
    private let relevanceEngine: PrayerRelevanceEngine

    private var latestDailyReadings: DailyReadings?
    private var activeSeason: LiturgicalSeason = LiturgicalCalendarEngine().computeSeason(date: Date())
    private var loadTask: Task<Void, Never>?

    init(
        repository: PrayerRepository? = nil,
        bibleRepository: BibleRepository? = nil,
        missalRepository: MissalRepository = .shared,
        progressStore: PrayerProgressStore? = nil,
        relevanceEngine: PrayerRelevanceEngine = PrayerRelevanceEngine()
    ) {
        self.repository = repository ?? PrayerRepository(modelContext: VerbumDatabase.modelContainer.mainContext)
        self.bibleRepository = bibleRepository ?? BibleRepository(modelContext: VerbumDatabase.modelContainer.mainContext)
        self.missalRepository = missalRepository
        self.progressStore = progressStore ?? .shared
        self.relevanceEngine = relevanceEngine
        Task { await loadPrayers(season: activeSeason) }
    }

    func loadPrayers(season: LiturgicalSeason? = nil) async {
        if let season {
            activeSeason = season
        }
        state = .loading
        await repository.ensureSeeded()

        let grouped = repository.getPrayersByCategory()
        state = .success(grouped)
        recomputeRecommendations()

        // Hydrate today's readings & optional open-source prayer feeds without blocking initial display
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            guard let self else { return }

            async let dailyTask = self.missalRepository.fetchDailyReadings(for: Date())
            self.isSyncingOpenFeeds = true
            async let feedsTask: Void = self.repository.syncOpenSourceFeeds()

            let daily = await dailyTask
            guard !Task.isCancelled else { return }
            self.latestDailyReadings = daily
            self.activeSeason = daily.season
            self.recomputeRecommendations()

            await feedsTask
            guard !Task.isCancelled else { return }
            self.isSyncingOpenFeeds = false
            self.state = .success(self.repository.getPrayersByCategory())
            self.recomputeRecommendations()
        }
    }

    func refreshRecommendations(season: LiturgicalSeason) {
        activeSeason = season
        recomputeRecommendations()
    }

    func refreshAll(season: LiturgicalSeason) async {
        activeSeason = season
        isSyncingOpenFeeds = true
        async let dailyTask = missalRepository.fetchDailyReadings(for: Date(), forceRefresh: true)
        async let feedsTask: Void = repository.syncOpenSourceFeeds(forceRefresh: true)
        let daily = await dailyTask
        await feedsTask
        latestDailyReadings = daily
        activeSeason = daily.season
        isSyncingOpenFeeds = false
        state = .success(repository.getPrayersByCategory())
        recomputeRecommendations()
    }

    var categories: [PrayerCategory] {
        PrayerCategory.allCases
    }

    func prayers(for category: PrayerCategory) -> [Prayer] {
        guard case .success(let map) = state else { return [] }
        return map[category] ?? []
    }

    func getPrayer(id: String) -> Prayer? {
        repository.getPrayer(id: id)
    }

    func novenaProgress(for prayerId: String) -> NovenaProgress {
        progressStore.progress(for: prayerId)
    }

    // MARK: - Recommendation Aggregation

    private func recomputeRecommendations() {
        let now = Date()
        let allPrayers = repository.getAllPrayers()
        guard !allPrayers.isEmpty else { return }

        let readingProfile = bibleRepository.buildUserReadingProfile(now: now)
        let daily = latestDailyReadings ?? missalRepository.cachedDailyReadings(for: now)
        let prayedToday = Set(progressStore.engagementHistory.compactMap { id, entry in
            Calendar.current.isDate(entry.lastPrayedAt, inSameDayAs: now) ? id : nil
        })

        let context = PrayerMatchingContext(
            season: activeSeason,
            date: now,
            dailyReadings: daily,
            readingProfile: readingProfile,
            activeNovenaProgress: progressStore.novenaProgress,
            recentlyPrayedToday: prayedToday
        )

        suggestedPrayers = relevanceEngine.recommend(from: allPrayers, context: context, limit: 4)
        suggestedNovenas = relevanceEngine.recommendedNovenas(from: allPrayers, context: context, limit: 3)

        var insightParts: [String] = [activeSeason.displayName]
        if let gospelRef = daily?.gospel?.reference {
            insightParts.append("Gospel \(gospelRef)")
        }
        if let summary = readingProfile.summaryLabel {
            insightParts.append(summary)
        }
        readingInsightSummary = insightParts.joined(separator: " · ")
    }
}
