import SwiftUI

struct ChapterSection: Identifiable, Equatable {
    let chapter: Int
    let verses: [Verse]
    var id: Int { chapter }
}

@MainActor
final class BibleReaderViewModel: ObservableObject {
    // MARK: - Core reading state
    @Published var state: VerbumResult<[Verse]> = .loading
    @Published var loadedChapters: [ChapterSection] = []
    @Published var currentChapter: Int = 1
    @Published var fontSize: CGFloat = 18
    @Published var bookmarkedVerses: Set<String> = []
    @Published var readingMode: ReadingMode = .scroll
    @Published var themeType: ReadingThemeType = .classic
    @Published var typographyStyle: ReadingTypographyStyle = .scripture

    // MARK: - In-reader search state
    @Published var showSearch = false
    @Published var searchQuery = ""
    @Published var searchSuggestions: [SearchResult] = []
    @Published var searchResults: [SearchResult] = []
    @Published var isSearching = false

    // MARK: - Target verses (scroll-to / highlight)
    @Published var targetChapter: Int? = nil
    @Published var targetVerses: Set<Int> = []
    @Published var targetVerseRange: (start: Int, end: Int)? = nil
    @Published var focusedTargetVerse: Int? = nil
    @Published var scrollTriggerCounter: Int = 0
    @Published var targetSegments: [ScriptureTargetSegment] = []
    @Published var currentTargetIndex: Int = 0
    @Published var targetVerseLocations: [(bookId: Int, bookName: String, chapter: Int, verse: Int)] = []
    @Published var selectedVerseReferences: [BibleCrossReference] = []
    @Published var isLoadingReferences = false
    @Published var currentVerse: Int = 1

    let book: BibleBook
    private let repository: BibleRepository
    private let searchUseCase: SearchBibleUseCase
    private var searchTask: Task<Void, Never>?
    private var suggestionTask: Task<Void, Never>?
    private var chapterLoadTask: Task<Void, Never>?
    var onBookSwitchNeeded: ((BibleBook, Int, [Int]) -> Void)?
    var onPassageSwitchNeeded: (([ScriptureTargetSegment], Int) -> Void)?

    private enum PreferenceKeys {
        static let themeType = "verbum_reader_theme_type"
        static let typographyStyle = "verbum_reader_typography_style"
        static let readingMode = "verbum_reader_reading_mode"
        static let fontSize = "verbum_reader_font_size"
    }

    init(
        book: BibleBook,
        initialChapter: Int = 1,
        initialVerse: Int? = nil,
        initialTargetVerses: [Int]? = nil,
        initialVerses: [Verse]? = nil,
        initialSegments: [ScriptureTargetSegment]? = nil,
        initialSegmentIndex: Int = 0,
        repository: BibleRepository? = nil
    ) {
        let repo = repository ?? BibleRepository(modelContext: VerbumDatabase.modelContainer.mainContext)
        self.book = book
        self.repository = repo
        self.searchUseCase = SearchBibleUseCase(repository: repo)
        let activeSeg: ScriptureTargetSegment? = {
            guard let initialSegments, !initialSegments.isEmpty else { return nil }
            let idx = min(max(initialSegmentIndex, 0), initialSegments.count - 1)
            return initialSegments[idx]
        }()
        let resolvedInitialChapter = activeSeg?.chapter ?? initialChapter
        self.currentChapter = min(max(resolvedInitialChapter, 1), book.chapterCount)
        self.currentVerse = activeSeg?.firstVerse ?? initialTargetVerses?.sorted().first ?? initialVerse ?? 1

        // Restore saved reader appearance preferences
        let defaults = UserDefaults.standard
        if let rawTheme = defaults.string(forKey: PreferenceKeys.themeType),
           let savedTheme = ReadingThemeType(rawValue: rawTheme) {
            self.themeType = savedTheme
        }
        if let rawTypo = defaults.string(forKey: PreferenceKeys.typographyStyle),
           let savedTypo = ReadingTypographyStyle(rawValue: rawTypo) {
            self.typographyStyle = savedTypo
        }
        if let rawMode = defaults.string(forKey: PreferenceKeys.readingMode),
           let savedMode = ReadingMode(rawValue: rawMode) {
            self.readingMode = savedMode
        }
        let savedFontSize = defaults.double(forKey: PreferenceKeys.fontSize)
        if savedFontSize >= 12 && savedFontSize <= 32 {
            self.fontSize = CGFloat(savedFontSize)
        }

        if let initialSegments, !initialSegments.isEmpty {
            setTargetSegments(initialSegments, startIndex: initialSegmentIndex)
        } else if let verses = initialVerses, !verses.isEmpty {
            setTargetVerses(verses, focusedChapter: self.currentChapter, focusedVerseNumber: initialVerse)
        } else if let verseNumbers = initialTargetVerses, !verseNumbers.isEmpty {
            setTargetVerseNumbers(verseNumbers, inChapter: self.currentChapter)
        } else if let verse = initialVerse {
            setTargetVerseNumbers([verse], inChapter: self.currentChapter)
        }
        loadChapter()
        saveCurrentPosition()
    }

    
    @Published var showChapterNav = false
    func onToggleChapterNav() {
        withAnimation(.easeInOut(duration: 0.2)) {
            showChapterNav.toggle()
        }
    }
    
    // MARK: - Chapter loading

    func loadChapter() {
        chapterLoadTask?.cancel()
        let chapter = currentChapter
        let bookId = book.id
        let verses = repository.getVerses(bookId: bookId, chapter: chapter)
        bookmarkedVerses = repository.getBookmarkedVerseIds(bookId: bookId, chapter: chapter)

        if !verses.isEmpty {
            loadedChapters = [ChapterSection(chapter: chapter, verses: verses)]
            state = .success(verses)
            saveCurrentPosition()
            return
        }

        // Initial Bible seeding may still be finishing — await it instead of showing a blank chapter
        state = .loading
        chapterLoadTask = Task { [weak self] in
            guard let self else { return }
            await self.repository.ensureSeeded()
            guard !Task.isCancelled, self.currentChapter == chapter else { return }
            let loaded = self.repository.getVerses(bookId: bookId, chapter: chapter)
            self.bookmarkedVerses = self.repository.getBookmarkedVerseIds(bookId: bookId, chapter: chapter)
            if loaded.isEmpty {
                self.state = .error("Could not load \(self.book.name) chapter \(chapter). Please try again.")
            } else {
                self.loadedChapters = [ChapterSection(chapter: chapter, verses: loaded)]
                self.state = .success(loaded)
                self.saveCurrentPosition()
            }
        }
    }

    /// Seamlessly appends the next chapter onto the continuous scroll when approaching the end of the current one.
    func appendNextChapterIfNeeded() {
        guard let lastLoaded = loadedChapters.last?.chapter,
              lastLoaded < book.chapterCount else { return }
        let nextChap = lastLoaded + 1
        guard !loadedChapters.contains(where: { $0.chapter == nextChap }) else { return }

        let nextVerses = repository.getVerses(bookId: book.id, chapter: nextChap)
        guard !nextVerses.isEmpty else { return }

        loadedChapters.append(ChapterSection(chapter: nextChap, verses: nextVerses))
        let nextBookmarks = repository.getBookmarkedVerseIds(bookId: book.id, chapter: nextChap)
        if !nextBookmarks.isEmpty {
            bookmarkedVerses.formUnion(nextBookmarks)
        }
    }

    func updateVisiblePosition(chapter: Int, verse: Int) {
        let clampedChapter = min(max(chapter, 1), book.chapterCount)
        let chapterChanged = clampedChapter != currentChapter
        if chapterChanged {
            currentChapter = clampedChapter
            if let section = loadedChapters.first(where: { $0.chapter == clampedChapter }) {
                state = .success(section.verses)
            }
        }
        if verse != currentVerse || chapterChanged {
            currentVerse = verse
            repository.recordReadingPosition(bookId: book.id, chapter: currentChapter, verse: currentVerse)
        }
    }

    func jumpToChapter(_ chapter: Int) {
        let clamped = min(max(chapter, 1), book.chapterCount)
        guard clamped != currentChapter else {
            showChapterNav = false
            return
        }
        currentChapter = clamped
        currentVerse = 1
        showChapterNav = false
        loadChapter()
    }

    func navigateToCrossReference(_ ref: BibleCrossReference) {
        let rangeVerses = Array(ref.toVerseStart...max(ref.toVerseStart, ref.toVerseEnd))
        if ref.toBookId == book.id {
            currentChapter = min(max(ref.toChapter, 1), book.chapterCount)
            currentVerse = ref.toVerseStart
            setTargetVerseNumbers(rangeVerses, inChapter: currentChapter)
            loadChapter()
        } else if let targetBook = BibleRepository.allBooks.first(where: { $0.id == ref.toBookId }) {
            onBookSwitchNeeded?(targetBook, ref.toChapter, rangeVerses)
        }
    }

    func loadCrossReferences(for verse: Verse) {
        isLoadingReferences = true
        selectedVerseReferences = []
        selectedVerseReferences = repository.getCrossReferences(bookId: book.id, chapter: verse.chapter, verse: verse.verseNumber)
        isLoadingReferences = false
    }

    func nextChapter() {
        guard currentChapter < book.chapterCount else { return }
        currentChapter += 1
        currentVerse = 1
        loadChapter()
        saveCurrentPosition()
    }

    func previousChapter() {
        guard currentChapter > 1 else { return }
        currentChapter -= 1
        currentVerse = 1
        loadChapter()
        saveCurrentPosition()
    }

    func updateCurrentVerse(_ verse: Int) {
        currentVerse = verse
        // Save immediately when verse changes
        repository.recordReadingPosition(bookId: book.id, chapter: currentChapter, verse: currentVerse)
    }

    func saveCurrentPosition() {
        repository.recordReadingPosition(bookId: book.id, chapter: currentChapter, verse: currentVerse)
    }

    // MARK: - Bookmarks

    func toggleBookmark(verse: Verse) {
        repository.toggleBookmark(bookId: verse.bookId, chapter: verse.chapter, verse: verse.verseNumber)
        if bookmarkedVerses.contains(verse.id) {
            bookmarkedVerses.remove(verse.id)
        } else {
            bookmarkedVerses.insert(verse.id)
        }
    }

    func toggleBookmark(verseId: String) {
        let parts = verseId.split(separator: "_").compactMap { Int($0) }
        if parts.count == 3 {
            repository.toggleBookmark(bookId: parts[0], chapter: parts[1], verse: parts[2])
        }
        if bookmarkedVerses.contains(verseId) {
            bookmarkedVerses.remove(verseId)
        } else {
            bookmarkedVerses.insert(verseId)
        }
    }

    // MARK: - Reading mode / theme

    func setReadingMode(_ mode: ReadingMode, isDarkMode: Bool) {
        let allowedModes = themeType.resolve(isDark: isDarkMode).allowedModes
        if let allowedModes, !allowedModes.contains(mode) {
            readingMode = allowedModes.first ?? .scroll
        } else {
            readingMode = mode
        }
        UserDefaults.standard.set(readingMode.rawValue, forKey: PreferenceKeys.readingMode)
    }

    func setThemeType(_ theme: ReadingThemeType, isDarkMode: Bool) {
        themeType = theme
        UserDefaults.standard.set(theme.rawValue, forKey: PreferenceKeys.themeType)
        let allowedModes = theme.resolve(isDark: isDarkMode).allowedModes
        if let allowedModes, !allowedModes.contains(readingMode) {
            readingMode = allowedModes.first ?? .scroll
            UserDefaults.standard.set(readingMode.rawValue, forKey: PreferenceKeys.readingMode)
        }
    }

    func applyAppearance(
        theme: ReadingThemeType,
        typography: ReadingTypographyStyle,
        readingMode: ReadingMode,
        fontSize: CGFloat,
        isDarkMode: Bool
    ) {
        self.themeType = theme
        self.typographyStyle = typography
        self.fontSize = min(max(fontSize, 12), 32)
        let allowedModes = theme.resolve(isDark: isDarkMode).allowedModes
        if let allowedModes, !allowedModes.contains(readingMode) {
            self.readingMode = allowedModes.first ?? .scroll
        } else {
            self.readingMode = readingMode
        }

        let defaults = UserDefaults.standard
        defaults.set(self.themeType.rawValue, forKey: PreferenceKeys.themeType)
        defaults.set(self.typographyStyle.rawValue, forKey: PreferenceKeys.typographyStyle)
        defaults.set(self.readingMode.rawValue, forKey: PreferenceKeys.readingMode)
        defaults.set(Double(self.fontSize), forKey: PreferenceKeys.fontSize)
    }

    func previewAppearance(
        theme: ReadingThemeType,
        typography: ReadingTypographyStyle,
        readingMode: ReadingMode,
        fontSize: CGFloat
    ) {
        self.themeType = theme
        self.typographyStyle = typography
        self.readingMode = readingMode
        self.fontSize = min(max(fontSize, 12), 32)
    }

    func previewThemeType(_ theme: ReadingThemeType) {
        themeType = theme
    }

    func setTypographyStyle(_ style: ReadingTypographyStyle) {
        typographyStyle = style
        UserDefaults.standard.set(style.rawValue, forKey: PreferenceKeys.typographyStyle)
    }

    // MARK: - Font size

    func increaseFontSize() {
        fontSize = min(fontSize + 2, 32)
        UserDefaults.standard.set(Double(fontSize), forKey: PreferenceKeys.fontSize)
    }

    func decreaseFontSize() {
        fontSize = max(fontSize - 2, 12)
        UserDefaults.standard.set(Double(fontSize), forKey: PreferenceKeys.fontSize)
    }

    // MARK: - In-reader search

    func onToggleSearch() {
        withAnimation(.easeInOut(duration: 0.22)) {
            showSearch.toggle()
        }
        if !showSearch { clearSearch() }
    }

    /// Called on every keystroke. Shows live suggestions after 300 ms.
    func onSearchQueryChange(_ query: String) {
        searchQuery = query
        suggestionTask?.cancel()
        searchTask?.cancel()
        searchSuggestions = []
        searchResults = []

        guard query.count >= 2 else {
            isSearching = false
            return
        }

        // In-reader shorthand (e.g. "16" or "3:16") — no network/DB call needed.
        if searchUseCase.parseInReaderShorthand(query: query, currentChapter: currentChapter) != nil {
            return
        }

        isSearching = true
        suggestionTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled, let self else { return }
            let results = self.searchUseCase.search(
                query: query, preferredBookId: self.book.id, limit: 8
            )
            self.searchSuggestions = results
            self.isSearching = false
        }
    }

    /// Called when the user submits the search (keyboard return or search button).
    func onSearch() {
        let q = searchQuery.trimmingCharacters(in: .whitespaces)

        // In-reader shorthand: jump within the open book (supports single verse or range like "3:16-20").
        if let nav = searchUseCase.parseInReaderShorthand(query: q, currentChapter: currentChapter) {
            suggestionTask?.cancel()
            searchTask?.cancel()
            let clampedChapter = min(max(nav.chapter, 1), book.chapterCount)
            if clampedChapter != currentChapter {
                currentChapter = clampedChapter
                loadChapter()
            }
            let verses = nav.verseSet.sorted()
            if !verses.isEmpty {
                currentVerse = verses[0]
                setTargetVerseNumbers(verses, inChapter: clampedChapter)
            }
            closeSearch()
            return
        }

        guard q.count >= 2 else { return }

        suggestionTask?.cancel()
        searchTask?.cancel()
        isSearching = true

        searchTask = Task { [weak self] in
            guard let self else { return }
            let results = self.searchUseCase.search(query: q, preferredBookId: self.book.id)
            self.searchResults = results
            self.isSearching = false
        }
    }

    /// Tapping a live suggestion navigates immediately, highlighting the entire matched range
    /// (e.g. searching "John 3:16-18" highlights verses 16, 17, and 18).
    func onSearchSuggestionTap(_ result: SearchResult) {
        suggestionTask?.cancel()
        searchTask?.cancel()
        if searchSuggestions.count > 1 {
            let matchedVerses = searchSuggestions.map(\.verse)
            setTargetVerses(matchedVerses, focusedChapter: result.verse.chapter, focusedVerseNumber: result.verse.verseNumber)
            navigateToLocation((result.verse.bookId, result.verse.bookName, result.verse.chapter, result.verse.verseNumber))
        } else {
            navigateTo(result.verse)
        }
        closeSearch()
    }

    /// Tapping a full result list item navigates and closes search.
    /// If there are multiple search results, sets all of them as target verses.
    func onSearchResultTap(_ result: SearchResult) {
        suggestionTask?.cancel()
        if searchResults.count > 1 {
            let matchedVerses = searchResults.map(\.verse)
            setTargetVerses(matchedVerses, focusedChapter: result.verse.chapter, focusedVerseNumber: result.verse.verseNumber)
            navigateToLocation((result.verse.bookId, result.verse.bookName, result.verse.chapter, result.verse.verseNumber))
        } else {
            navigateTo(result.verse)
        }
        closeSearch()
    }

    func onClearSearch() {
        clearSearch()
    }

    /// Called by `ScrollReadingView` after it has scrolled to the target verse.
    func onTargetVerseConsumed() {
        // No-op - highlights persist until book exit
    }

    // MARK: - Navigation between target passages / verses

    var activeTargetSegment: ScriptureTargetSegment? {
        guard targetSegments.indices.contains(currentTargetIndex) else { return nil }
        return targetSegments[currentTargetIndex]
    }

    var nextTargetSegment: ScriptureTargetSegment? {
        let nextIdx = currentTargetIndex + 1
        guard targetSegments.indices.contains(nextIdx) else { return nil }
        return targetSegments[nextIdx]
    }

    var previousTargetSegment: ScriptureTargetSegment? {
        let prevIdx = currentTargetIndex - 1
        guard targetSegments.indices.contains(prevIdx) else { return nil }
        return targetSegments[prevIdx]
    }

    func hasNextTargetVerse() -> Bool {
        currentTargetIndex < targetSegments.count - 1
    }

    func hasPreviousTargetVerse() -> Bool {
        currentTargetIndex > 0
    }

    func goToNextTargetVerse() {
        guard hasNextTargetVerse() else { return }
        currentTargetIndex += 1
        applyActiveSegment()
    }

    func goToPreviousTargetVerse() {
        guard hasPreviousTargetVerse() else { return }
        currentTargetIndex -= 1
        applyActiveSegment()
    }

    func setTargetSegments(_ segments: [ScriptureTargetSegment], startIndex: Int = 0) {
        guard !segments.isEmpty else {
            clearTargetVerses()
            return
        }
        targetSegments = segments
        currentTargetIndex = min(max(startIndex, 0), segments.count - 1)
        targetVerseLocations = segments.flatMap { seg in
            seg.verses.map { (seg.bookId, seg.bookName, seg.chapter, $0) }
        }
        applyActiveSegment(allowBookSwitch: false)
    }

    func setTargetVerseNumbers(_ verseNumbers: [Int], inChapter chapter: Int) {
        let segments = ScriptureTargetSegment.grouped(book: book, chapter: chapter, verses: verseNumbers)
        setTargetSegments(segments, startIndex: 0)
    }

    func setTargetVerses(_ verses: [Verse], focusedChapter: Int? = nil, focusedVerseNumber: Int? = nil) {
        guard !verses.isEmpty else {
            clearTargetVerses()
            return
        }
        let grouped = ScriptureTargetSegment.from(verses: verses)

        let startIndex: Int
        if let focusedChapter, let focusedVerseNumber,
           let idx = grouped.firstIndex(where: {
               $0.bookId == book.id && $0.chapter == focusedChapter && $0.verses.contains(focusedVerseNumber)
           }) {
            startIndex = idx
        } else {
            startIndex = 0
        }

        setTargetSegments(grouped, startIndex: startIndex)
    }

    private func applyActiveSegment(allowBookSwitch: Bool = true) {
        guard targetSegments.indices.contains(currentTargetIndex) else { return }
        let segment = targetSegments[currentTargetIndex]

        if segment.bookId != book.id {
            if allowBookSwitch {
                if let onPassageSwitchNeeded {
                    onPassageSwitchNeeded(targetSegments, currentTargetIndex)
                } else if let targetBook = BibleRepository.allBooks.first(where: { $0.id == segment.bookId }) {
                    onBookSwitchNeeded?(targetBook, segment.chapter, segment.verses)
                }
            }
            return
        }

        if segment.chapter != currentChapter {
            currentChapter = min(max(segment.chapter, 1), book.chapterCount)
            loadChapter()
        }

        let verseSet = Set(segment.verses)
        targetChapter = segment.chapter
        targetVerses = verseSet
        focusedTargetVerse = segment.firstVerse
        currentVerse = segment.firstVerse
        updateContiguousRange(from: verseSet)
        scrollTriggerCounter &+= 1
    }

    private func updateContiguousRange(from verses: Set<Int>) {
        guard verses.count > 1 else {
            targetVerseRange = nil
            return
        }
        let sorted = verses.sorted()
        if let first = sorted.first, let last = sorted.last, Set(first...last) == verses {
            targetVerseRange = (first, last)
        } else {
            targetVerseRange = nil
        }
    }

    func clearTargetVerses() {
        targetChapter = nil
        targetVerses = []
        targetVerseRange = nil
        focusedTargetVerse = nil
        targetSegments = []
        targetVerseLocations = []
        currentTargetIndex = 0
    }

    // MARK: - Private helpers

    private func navigateTo(_ verse: Verse) {
        setTargetVerses([verse])
        if verse.bookId != book.id {
            applyActiveSegment(allowBookSwitch: true)
        }
    }

    private func navigateToLocation(_ location: (bookId: Int, bookName: String, chapter: Int, verse: Int)) {
        if let idx = targetSegments.firstIndex(where: {
            $0.bookId == location.bookId && $0.chapter == location.chapter && $0.verses.contains(location.verse)
        }) {
            currentTargetIndex = idx
            applyActiveSegment(allowBookSwitch: true)
            return
        }
        if location.bookId != book.id,
           let targetBook = BibleRepository.allBooks.first(where: { $0.id == location.bookId }) {
            onBookSwitchNeeded?(targetBook, location.chapter, [location.verse])
            return
        }
        setTargetVerseNumbers([location.verse], inChapter: location.chapter)
    }

    private func clearSearch() {
        suggestionTask?.cancel()
        searchTask?.cancel()
        searchQuery = ""
        searchSuggestions = []
        searchResults = []
        isSearching = false
    }

    private func closeSearch() {
        withAnimation(.easeInOut(duration: 0.22)) {
            showSearch = false
        }
        clearSearch()
    }
}
