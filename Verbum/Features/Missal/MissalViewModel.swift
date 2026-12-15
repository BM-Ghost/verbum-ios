import SwiftUI

@MainActor
final class MissalViewModel: ObservableObject {
    @Published var state: VerbumResult<DailyReadings> = .loading
    @Published var selectedDate: Date = Date()
    @Published var weekDays: [Date] = []
    @Published var weekLiturgicalDays: [String: LiturgicalDay] = [:]
    @Published var isCommentaryExpanded = false

    private let repository: MissalRepository
    private let calendarService: LiturgicalCalendarService
    private let bibleSearch: SearchBibleUseCase
    private var loadTask: Task<Void, Never>?
    private var weekHydrationTask: Task<Void, Never>?

    init(
        repository: MissalRepository = .shared,
        calendarService: LiturgicalCalendarService = .shared
    ) {
        self.repository = repository
        self.calendarService = calendarService
        let bibleRepo = BibleRepository(modelContext: VerbumDatabase.modelContainer.mainContext)
        self.bibleSearch = SearchBibleUseCase(repository: bibleRepo)
        rebuildWeekStrip(around: selectedDate)
        loadReadings()
    }

    var isTodaySelected: Bool {
        Calendar.current.isDateInToday(selectedDate)
    }

    /// Liturgical season for the currently browsed Missal date (used to adapt the Missal screen theme).
    var selectedSeason: LiturgicalSeason {
        if case .success(let readings) = state {
            return readings.season
        }
        return liturgicalDay(for: selectedDate).season
    }

    func loadReadings(forceRefresh: Bool = false) {
        loadTask?.cancel()
        isCommentaryExpanded = false

        let targetDate = selectedDate
        if !forceRefresh, let cached = repository.cachedDailyReadings(for: targetDate) {
            state = .success(cached)
            return
        }

        state = .loading
        loadTask = Task { [weak self] in
            guard let self else { return }
            let readings = await self.repository.fetchDailyReadings(for: targetDate, forceRefresh: forceRefresh)
            guard !Task.isCancelled else { return }
            self.state = .success(readings)
        }
    }

    func refresh() async {
        let targetDate = selectedDate
        let readings = await repository.fetchDailyReadings(for: targetDate, forceRefresh: true)
        guard Calendar.current.isDate(targetDate, inSameDayAs: selectedDate) else { return }
        state = .success(readings)
        await hydrateWeekMetadata(for: weekDays, forceRefresh: true)
    }

    func selectDate(_ date: Date) {
        guard !Calendar.current.isDate(date, inSameDayAs: selectedDate) else { return }
        selectedDate = date
        rebuildWeekStrip(around: date)
        loadReadings()
    }

    func goToToday() {
        let today = Date()
        selectedDate = today
        rebuildWeekStrip(around: today)
        loadReadings()
    }

    func stepWeek(by weeks: Int) {
        guard let shifted = Calendar.current.date(byAdding: .day, value: weeks * 7, to: selectedDate) else { return }
        selectedDate = shifted
        rebuildWeekStrip(around: shifted)
        loadReadings()
    }

    func liturgicalDay(for date: Date) -> LiturgicalDay {
        let key = LiturgicalCalendarService.dateKey(for: date)
        return weekLiturgicalDays[key] ?? calendarService.localFallbackDay(for: date)
    }

    /// Resolves a Missal scripture reference (e.g. "Matt 21:23-27", "Num 24:2-7, 15-17a",
    /// "Ps 25:4-5ab, 6, 7bc, 8-9") into a local `BibleBook`, chapter, and ALL target verse numbers
    /// so the Bible reader highlights the full passage range.
    func resolveBibleNavigation(for reference: String) -> (book: BibleBook, chapter: Int, verses: [Int])? {
        let refs: [ScriptureRef]
        if let multi = bibleSearch.parseMultiReference(reference) {
            refs = multi.refs
        } else if let single = bibleSearch.parseReference(reference) {
            refs = [single]
        } else {
            return nil
        }

        guard let primary = refs.first,
              let book = BibleRepository.allBooks.first(where: {
                  $0.name.caseInsensitiveCompare(primary.book) == .orderedSame
              }) else {
            return nil
        }

        let safeChapter = min(max(primary.chapter, 1), book.chapterCount)

        // Collect all verse numbers belonging to the primary book & chapter
        var verseNumbers: Set<Int> = []
        for ref in refs where ref.book.caseInsensitiveCompare(primary.book) == .orderedSame && ref.chapter == primary.chapter {
            if let start = ref.verseStart {
                let end = max(start, ref.verseEnd ?? start)
                for v in start...end {
                    verseNumbers.insert(v)
                }
            }
        }

        return (book, safeChapter, verseNumbers.sorted())
    }

    // MARK: - Week Strip Helpers

    private func rebuildWeekStrip(around date: Date) {
        let cal = Calendar.current
        // 7-day strip centered on the selected day (-3...+3)
        let days = (-3...3).compactMap { cal.date(byAdding: .day, value: $0, to: date) }
        weekDays = days

        weekHydrationTask?.cancel()
        weekHydrationTask = Task { [weak self] in
            guard let self else { return }
            await self.hydrateWeekMetadata(for: days, forceRefresh: false)
        }
    }

    private func hydrateWeekMetadata(for days: [Date], forceRefresh: Bool) async {
        let years = Set(days.map { Calendar.current.component(.year, from: $0) })
        var updated = weekLiturgicalDays

        for year in years {
            if let yearMap = try? await calendarService.calendar(forYear: year, forceRefresh: forceRefresh) {
                for day in days {
                    let key = LiturgicalCalendarService.dateKey(for: day)
                    if let litDay = yearMap[key] {
                        updated[key] = litDay
                    }
                }
            }
        }

        guard !Task.isCancelled else { return }
        weekLiturgicalDays = updated
    }
}
