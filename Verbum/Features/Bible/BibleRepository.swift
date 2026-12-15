import Foundation
import SwiftData

/// Bible data repository backed by SwiftData (seeded from bundled JSON on first launch).
/// All public methods are synchronous after `ensureSeeded()` completes.
@MainActor
final class BibleRepository: ObservableObject {

    private let modelContext: ModelContext
    private let seeder: BibleAssetSeeder

    // In-memory verse cache: "bookId_chapter" → verses
    private var verseCache: [String: [Verse]] = [:]
    private var bookCache: [BibleBook]? = nil
    private var allVerseCache: [Verse]? = nil
    
    // Track if refresh is in progress
    private var isRefreshing = false

    private static let sharedSeeder = BibleAssetSeeder(modelContainer: VerbumDatabase.modelContainer)

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
        if modelContext.container === VerbumDatabase.modelContainer {
            self.seeder = Self.sharedSeeder
        } else {
            self.seeder = BibleAssetSeeder(modelContainer: modelContext.container)
        }
    }

    // MARK: - Seeding

    /// Call once from ViewModel before querying.
    func ensureSeeded() async {
        await seeder.seed()
        bookCache = nil
        verseCache = [:]
        allVerseCache = nil
    }

    // MARK: - Books

    func getBooks() -> [BibleBook] {
        if let cached = bookCache { return cached }
        let descriptor = FetchDescriptor<BibleBookEntity>(
            sortBy: [SortDescriptor(\.orderIndex)]
        )
        let entities = (try? modelContext.fetch(descriptor)) ?? []
        // Fall back to static list if DB not yet seeded
        let books = entities.isEmpty ? Self.allBooks : entities.map { $0.toDomain() }
        bookCache = books
        return books
    }

    // MARK: - Verses

    func getVerses(bookId: Int, chapter: Int) -> [Verse] {
        let key = "\(bookId)_\(chapter)"
        if let cached = verseCache[key] { return cached }

        let bookName = (bookCache ?? getBooks()).first(where: { $0.id == bookId })?.name ?? "Unknown"

        let descriptor = FetchDescriptor<BibleVerseEntity>(
            predicate: #Predicate { $0.bookId == bookId && $0.chapter == chapter },
            sortBy: [SortDescriptor(\.verse)]
        )
        let entities = (try? modelContext.fetch(descriptor)) ?? []
        let verses = entities.map { entity in
            Verse(bookId: bookId, bookName: bookName, chapter: chapter,
                  verseNumber: entity.verse, text: entity.text)
        }

        if verseCache.count > 24 { verseCache.removeAll() }
        // Only cache non-empty chapters so an early read during initial seeding never locks in an empty list
        if !verses.isEmpty {
            verseCache[key] = verses
        }
        return verses
    }

    func getCrossReferences(bookId: Int, chapter: Int, verse: Int, limit: Int = 20) -> [BibleCrossReference] {
        let descriptor = FetchDescriptor<BibleCrossReferenceEntity>(
            predicate: #Predicate { $0.fromBookId == bookId && $0.fromChapter == chapter && $0.fromVerse == verse },
            sortBy: [SortDescriptor(\.votes, order: .reverse)]
        )
        let books = getBooks()
        return ((try? modelContext.fetch(descriptor)) ?? []).prefix(limit).map { reference in
            BibleCrossReference(
                fromBookId: reference.fromBookId,
                fromChapter: reference.fromChapter,
                fromVerse: reference.fromVerse,
                toBookId: reference.toBookId,
                toBookName: books.first(where: { $0.id == reference.toBookId })?.name ?? "Unknown",
                toChapter: reference.toChapter,
                toVerseStart: reference.toVerseStart,
                toVerseEnd: reference.toVerseEnd,
                votes: reference.votes
            )
        }
    }

    func refreshDrcFromOnline() async -> Result<Int, Error> {
        guard !isRefreshing else { return .failure(NSError(domain: "BibleRepository", code: -1, userInfo: [NSLocalizedDescriptionKey: "Refresh already in progress"])) }
        isRefreshing = true
        
        do {
            // Runs on a dedicated background ModelContext inside BibleAssetSeeder
            let count = try await seeder.refreshDrcFromOnline()
            // Clear cache AFTER refresh completes to force reload from updated database
            verseCache.removeAll()
            bookCache = nil
            allVerseCache = nil
            isRefreshing = false
            return .success(count)
        } catch {
            isRefreshing = false
            return .failure(error)
        }
    }

    func searchVerses(query: String) -> [Verse] {
        guard query.count >= 3 else { return [] }
        let q = query.lowercased()
        let descriptor = FetchDescriptor<BibleVerseEntity>(
            predicate: #Predicate { $0.text.localizedStandardContains(q) }
        )
        let entities = (try? modelContext.fetch(descriptor)) ?? []
        let books = getBooks()
        return entities.map { entity in
            let bookName = books.first(where: { $0.id == entity.bookId })?.name ?? "Unknown"
            return Verse(bookId: entity.bookId, bookName: bookName,
                         chapter: entity.chapter, verseNumber: entity.verse, text: entity.text)
        }
    }

    // MARK: - Reference search

    func searchByReference(bookQuery: String, chapter: Int, verseStart: Int?, verseEnd: Int?) -> [Verse] {
        let q = bookQuery.lowercased()
        guard let book = getBooks().first(where: {
            $0.name.lowercased() == q || $0.name.lowercased().hasPrefix(q)
        }) else { return [] }

        let verses = getVerses(bookId: book.id, chapter: chapter)
        if let start = verseStart {
            let end = verseEnd ?? start
            return verses.filter { $0.verseNumber >= start && $0.verseNumber <= end }
        }
        return verses
    }

    /// All verses — used by SearchBibleUseCase for ranked full-text search.
    func allVerses() -> [Verse] {
        if let allVerseCache { return allVerseCache }
        let descriptor = FetchDescriptor<BibleVerseEntity>()
        let entities = (try? modelContext.fetch(descriptor)) ?? []
        let books = getBooks()
        let verses = entities.map { entity in
            let bookName = books.first(where: { $0.id == entity.bookId })?.name ?? "Unknown"
            return Verse(bookId: entity.bookId, bookName: bookName,
                         chapter: entity.chapter, verseNumber: entity.verse, text: entity.text)
        }
        allVerseCache = verses
        return verses
    }

    // MARK: - Bookmarks

    func toggleBookmark(bookId: Int, chapter: Int, verse: Int) {
        let descriptor = FetchDescriptor<BookmarkEntity>(
            predicate: #Predicate {
                $0.bookId == bookId && $0.chapter == chapter && $0.verse == verse
            }
        )
        if let existing = try? modelContext.fetch(descriptor), !existing.isEmpty {
            existing.forEach { modelContext.delete($0) }
        } else {
            modelContext.insert(BookmarkEntity(bookId: bookId, chapter: chapter, verse: verse))
        }
        try? modelContext.save()
    }

    func isBookmarked(bookId: Int, chapter: Int, verse: Int) -> Bool {
        let descriptor = FetchDescriptor<BookmarkEntity>(
            predicate: #Predicate {
                $0.bookId == bookId && $0.chapter == chapter && $0.verse == verse
            }
        )
        return !((try? modelContext.fetch(descriptor)) ?? []).isEmpty
    }

    func getBookmarkedVerseIds(bookId: Int, chapter: Int) -> Set<String> {
        let descriptor = FetchDescriptor<BookmarkEntity>(
            predicate: #Predicate {
                $0.bookId == bookId && $0.chapter == chapter
            }
        )
        let entities = (try? modelContext.fetch(descriptor)) ?? []
        return Set(entities.map { "\($0.bookId)_\($0.chapter)_\($0.verse)" })
    }

    func getAllBookmarks() -> [(book: BibleBook, chapter: Int, verse: Int, text: String)] {
        let descriptor = FetchDescriptor<BookmarkEntity>(
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        let entities = (try? modelContext.fetch(descriptor)) ?? []
        let booksById = Dictionary(uniqueKeysWithValues: Self.allBooks.map { ($0.id, $0) })
        return entities.compactMap { entity in
            guard let book = booksById[entity.bookId] else { return nil }
            let chapterVerses = getVerses(bookId: entity.bookId, chapter: entity.chapter)
            let text = chapterVerses.first(where: { $0.verseNumber == entity.verse })?.text ?? ""
            return (book, entity.chapter, entity.verse, text)
        }
    }

    func bookmarkCount() -> Int {
        (try? modelContext.fetchCount(FetchDescriptor<BookmarkEntity>())) ?? 0
    }

    func readingHistoryCount() -> Int {
        let descriptor = FetchDescriptor<ReadingHistoryEntity>()
        let entries = (try? modelContext.fetch(descriptor)) ?? []
        let uniqueChapters = Set(entries.map { "\($0.bookId)_\($0.chapter)" })
        return uniqueChapters.count
    }

    /// Aggregates recent Bible reading history and bookmarked verses into a local
    /// `UserReadingProfile` for contextual prayer and novena recommendations.
    func buildUserReadingProfile(
        historyLimit: Int = 60,
        bookmarkLimit: Int = 25,
        now: Date = Date()
    ) -> UserReadingProfile {
        let booksById = Dictionary(uniqueKeysWithValues: Self.allBooks.map { ($0.id, $0.name) })

        var historyDescriptor = FetchDescriptor<ReadingHistoryEntity>(
            sortBy: [SortDescriptor(\.timestamp, order: .reverse)]
        )
        historyDescriptor.fetchLimit = historyLimit
        let historyEntities = (try? modelContext.fetch(historyDescriptor)) ?? []
        let historySignals: [ReadingHistorySignal] = historyEntities.compactMap { entity in
            guard let bookName = booksById[entity.bookId] else { return nil }
            return ReadingHistorySignal(
                bookName: bookName,
                chapter: entity.chapter,
                verse: entity.lastVerse,
                timestamp: entity.timestamp
            )
        }

        var bookmarkDescriptor = FetchDescriptor<BookmarkEntity>(
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        bookmarkDescriptor.fetchLimit = bookmarkLimit
        let bookmarkEntities = (try? modelContext.fetch(bookmarkDescriptor)) ?? []
        let bookmarkSignals: [BookmarkSignal] = bookmarkEntities.compactMap { entity in
            guard let bookName = booksById[entity.bookId] else { return nil }
            let chapterVerses = getVerses(bookId: entity.bookId, chapter: entity.chapter)
            let verseText = chapterVerses.first(where: { $0.verseNumber == entity.verse })?.text ?? ""
            return BookmarkSignal(
                bookName: bookName,
                chapter: entity.chapter,
                verse: entity.verse,
                verseText: verseText,
                createdAt: entity.createdAt
            )
        }

        return PrayerRelevanceEngine().buildReadingProfile(
            history: historySignals,
            bookmarks: bookmarkSignals,
            now: now
        )
    }

    // MARK: - Reading position persistence

    private struct ReadingPosition: Codable {
        let bookId: Int
        let chapter: Int
        let verse: Int
    }

    private let positionKey = "verbum_last_reading_position"

    func recordReadingPosition(bookId: Int, chapter: Int, verse: Int = 1) {
        let pos = ReadingPosition(bookId: bookId, chapter: chapter, verse: verse)
        if let data = try? JSONEncoder().encode(pos) {
            UserDefaults.standard.set(data, forKey: positionKey)
        }
        let history = ReadingHistoryEntity(bookId: bookId, chapter: chapter, lastVerse: verse)
        modelContext.insert(history)
        try? modelContext.save()
    }

    var lastReadPosition: (bookId: Int, chapter: Int, verse: Int)? {
        guard let data = UserDefaults.standard.data(forKey: positionKey),
              let pos = try? JSONDecoder().decode(ReadingPosition.self, from: data) else { return nil }
        return (pos.bookId, pos.chapter, pos.verse)
    }

    // MARK: - Static scripture reference target resolver (no DB required)

    /// Parses single or multi-part Scripture references into ordered contiguous segments:
    /// - `"Luke 1:26-38"` -> `[Luke 1:26-38]`
    /// - `"Luke 1:26-28, 38"` -> `[Luke 1:26-28, Luke 1:38]`
    /// - `"Luke 2:7, 10-11"` -> `[Luke 2:7, Luke 2:10-11]`
    /// - `"John 19:1; Isaiah 53:4-5"` -> `[John 19:1, Isaiah 53:4-5]`
    nonisolated static func resolveScriptureSegments(from reference: String) -> [ScriptureTargetSegment] {
        let normalized = reference
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "–", with: "-")
            .replacingOccurrences(of: "—", with: "-")
            // Strip alternate psalm numbering in parentheses like "Psalm 22 (23):1-6" -> "Psalm 22:1-6"
            .replacingOccurrences(of: #"\s*\(\d+\)"#, with: "", options: .regularExpression)
        guard !normalized.isEmpty else { return [] }

        var segments: [ScriptureTargetSegment] = []
        var lastBook: BibleBook?
        var lastChapter: Int?

        // Split top-level semicolon clauses (e.g. "John 19:1; Isaiah 53:4-5")
        let semicolonClauses = normalized.split(separator: ";").map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty }

        for clause in semicolonClauses {
            // Split comma parts (e.g. "Luke 1:26-28, 38" -> ["Luke 1:26-28", "38"])
            let commaParts = clause.split(separator: ",").map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }.filter { !$0.isEmpty }

            for part in commaParts {
                if let parsed = parseFullClause(part) {
                    lastBook = parsed.book
                    lastChapter = parsed.chapter
                    let verses = parsed.verses.isEmpty ? [1] : parsed.verses
                    segments.append(ScriptureTargetSegment(
                        bookId: parsed.book.id,
                        bookName: parsed.book.name,
                        chapter: parsed.chapter,
                        verses: verses
                    ))
                } else if let currentBook = lastBook, let chVerse = parseChapterVerseOnly(part, book: currentBook) {
                    lastChapter = chVerse.chapter
                    segments.append(ScriptureTargetSegment(
                        bookId: currentBook.id,
                        bookName: currentBook.name,
                        chapter: chVerse.chapter,
                        verses: chVerse.verses
                    ))
                } else if let currentBook = lastBook, let currentChapter = lastChapter,
                          let verseRange = parseVerseOnly(part) {
                    segments.append(ScriptureTargetSegment(
                        bookId: currentBook.id,
                        bookName: currentBook.name,
                        chapter: currentChapter,
                        verses: verseRange
                    ))
                }
            }
        }

        return segments
    }

    /// Resolves the first passage target from a reference string.
    nonisolated static func resolveScriptureTarget(from reference: String) -> (book: BibleBook, chapter: Int, verses: [Int])? {
        guard let first = resolveScriptureSegments(from: reference).first,
              let book = allBooks.first(where: { $0.id == first.bookId }) else {
            return nil
        }
        return (book, first.chapter, first.verses)
    }

    private nonisolated static func parseFullClause(_ text: String) -> (book: BibleBook, chapter: Int, verses: [Int])? {
        let pattern = #"^((?:[1-3]\s+)?[A-Za-z][A-Za-z\s\.]+?)\s+(\d+)(?::(\d+)[a-z]?(?:\s*-\s*(\d+)[a-z]?)?)?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let bookRange = Range(match.range(at: 1), in: text),
              let chapterRange = Range(match.range(at: 2), in: text),
              let rawChapter = Int(text[chapterRange]) else {
            return nil
        }

        let rawBook = String(text[bookRange])
            .trimmingCharacters(in: CharacterSet(charactersIn: " ."))
            .lowercased()

        let book: BibleBook? = {
            if rawBook == "psalm" || rawBook == "ps" || rawBook == "psa" {
                return allBooks.first { $0.name == "Psalms" }
            }
            if let exact = allBooks.first(where: {
                $0.name.lowercased() == rawBook || $0.abbreviation.lowercased() == rawBook
            }) {
                return exact
            }
            if let resolved = PrayerRelevanceEngine().resolveBookName(fromReference: "\(rawBook) 1") {
                return allBooks.first { $0.name.caseInsensitiveCompare(resolved) == .orderedSame }
            }
            return allBooks.first { $0.name.lowercased().hasPrefix(rawBook) && rawBook.count >= 3 }
        }()

        guard let matchedBook = book else { return nil }
        let safeChapter = min(max(rawChapter, 1), matchedBook.chapterCount)

        var verses: [Int] = []
        if match.range(at: 3).location != NSNotFound,
           let startRange = Range(match.range(at: 3), in: text),
           let startVerse = Int(text[startRange]) {
            if match.range(at: 4).location != NSNotFound,
               let endRange = Range(match.range(at: 4), in: text),
               let endVerse = Int(text[endRange]),
               endVerse >= startVerse {
                verses = Array(startVerse...min(endVerse, startVerse + 60))
            } else {
                verses = [startVerse]
            }
        }
        return (matchedBook, safeChapter, verses)
    }

    private nonisolated static func parseChapterVerseOnly(_ text: String, book: BibleBook) -> (chapter: Int, verses: [Int])? {
        let pattern = #"^(\d+):(\d+)[a-z]?(?:\s*-\s*(\d+)[a-z]?)?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let chRange = Range(match.range(at: 1), in: text),
              let startRange = Range(match.range(at: 2), in: text),
              let rawChapter = Int(text[chRange]),
              let startVerse = Int(text[startRange]) else {
            return nil
        }
        let safeChapter = min(max(rawChapter, 1), book.chapterCount)
        if match.range(at: 3).location != NSNotFound,
           let endRange = Range(match.range(at: 3), in: text),
           let endVerse = Int(text[endRange]),
           endVerse >= startVerse {
            return (safeChapter, Array(startVerse...min(endVerse, startVerse + 60)))
        }
        return (safeChapter, [startVerse])
    }

    private nonisolated static func parseVerseOnly(_ text: String) -> [Int]? {
        let pattern = #"^(\d+)[a-z]?(?:\s*-\s*(\d+)[a-z]?)?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let startRange = Range(match.range(at: 1), in: text),
              let startVerse = Int(text[startRange]) else {
            return nil
        }
        if match.range(at: 2).location != NSNotFound,
           let endRange = Range(match.range(at: 2), in: text),
           let endVerse = Int(text[endRange]),
           endVerse >= startVerse {
            return Array(startVerse...min(endVerse, startVerse + 60))
        }
        return [startVerse]
    }

    // MARK: - Static book list (fallback / for SearchBibleUseCase)

    // This is referenced by SearchBibleUseCase; keep it available.
    nonisolated static let john1Verses: [Verse] = [
        Verse(bookId: 50, bookName: "John", chapter: 1, verseNumber: 1, text: "In the beginning was the Word, and the Word was with God, and the Word was God."),
        Verse(bookId: 50, bookName: "John", chapter: 1, verseNumber: 2, text: "He was in the beginning with God."),
        Verse(bookId: 50, bookName: "John", chapter: 1, verseNumber: 3, text: "All things were made through him, and without him was not any thing made that was made."),
        Verse(bookId: 50, bookName: "John", chapter: 1, verseNumber: 4, text: "In him was life, and the life was the light of men."),
        Verse(bookId: 50, bookName: "John", chapter: 1, verseNumber: 5, text: "The light shines in the darkness, and the darkness has not overcome it."),
        Verse(bookId: 50, bookName: "John", chapter: 1, verseNumber: 6, text: "There was a man sent from God, whose name was John."),
        Verse(bookId: 50, bookName: "John", chapter: 1, verseNumber: 7, text: "He came as a witness, to bear witness about the light, that all might believe through him."),
        Verse(bookId: 50, bookName: "John", chapter: 1, verseNumber: 8, text: "He was not the light, but came to bear witness about the light."),
        Verse(bookId: 50, bookName: "John", chapter: 1, verseNumber: 9, text: "The true light, which gives light to everyone, was coming into the world."),
        Verse(bookId: 50, bookName: "John", chapter: 1, verseNumber: 10, text: "He was in the world, and the world was made through him, yet the world did not know him."),
        Verse(bookId: 50, bookName: "John", chapter: 1, verseNumber: 11, text: "He came to his own, and his own people did not receive him."),
        Verse(bookId: 50, bookName: "John", chapter: 1, verseNumber: 12, text: "But to all who did receive him, who believed in his name, he gave the right to become children of God."),
        Verse(bookId: 50, bookName: "John", chapter: 1, verseNumber: 13, text: "Who were born, not of blood nor of the will of the flesh nor of the will of man, but of God."),
        Verse(bookId: 50, bookName: "John", chapter: 1, verseNumber: 14, text: "And the Word became flesh and dwelt among us, and we have seen his glory, glory as of the only Son from the Father, full of grace and truth."),
    ]

    nonisolated static let allBooks: [BibleBook] = {
        var books: [BibleBook] = []
        // Old Testament (Catholic Canon = 46 books)
        let ot: [(Int, String, String, Int)] = [
            (1, "Genesis", "Gn", 50), (2, "Exodus", "Ex", 40), (3, "Leviticus", "Lv", 27), (4, "Numbers", "Nm", 36),
            (5, "Deuteronomy", "Dt", 34), (6, "Joshua", "Jos", 24), (7, "Judges", "Jgs", 21), (8, "Ruth", "Ru", 4),
            (9, "1 Samuel", "1 Sm", 31), (10, "2 Samuel", "2 Sm", 24), (11, "1 Kings", "1 Kgs", 22), (12, "2 Kings", "2 Kgs", 25),
            (13, "1 Chronicles", "1 Chr", 29), (14, "2 Chronicles", "2 Chr", 36), (15, "Ezra", "Ezr", 10), (16, "Nehemiah", "Neh", 13),
            (17, "Tobit", "Tb", 14), (18, "Judith", "Jdt", 16), (19, "Esther", "Est", 10), (20, "1 Maccabees", "1 Mc", 16),
            (21, "2 Maccabees", "2 Mc", 15), (22, "Job", "Jb", 42), (23, "Psalms", "Ps", 150), (24, "Proverbs", "Prv", 31),
            (25, "Ecclesiastes", "Eccl", 12), (26, "Song of Songs", "Sg", 8), (27, "Wisdom", "Wis", 19), (28, "Sirach", "Sir", 51),
            (29, "Isaiah", "Is", 66), (30, "Jeremiah", "Jer", 52), (31, "Lamentations", "Lam", 5), (32, "Baruch", "Bar", 6),
            (33, "Ezekiel", "Ez", 48), (34, "Daniel", "Dn", 14), (35, "Hosea", "Hos", 14), (36, "Joel", "Jl", 4),
            (37, "Amos", "Am", 9), (38, "Obadiah", "Ob", 1), (39, "Jonah", "Jon", 4), (40, "Micah", "Mi", 7),
            (41, "Nahum", "Na", 3), (42, "Habakkuk", "Hb", 3), (43, "Zephaniah", "Zep", 3), (44, "Haggai", "Hg", 2),
            (45, "Zechariah", "Zec", 14), (46, "Malachi", "Mal", 4),
        ]
        for (id, name, abbr, ch) in ot {
            books.append(BibleBook(id: id, name: name, abbreviation: abbr, testament: .old, totalChapters: ch))
        }
        // New Testament (27 books)
        let nt: [(Int, String, String, Int)] = [
            (47, "Matthew", "Mt", 28), (48, "Mark", "Mk", 16), (49, "Luke", "Lk", 24), (50, "John", "Jn", 21),
            (51, "Acts", "Acts", 28), (52, "Romans", "Rom", 16), (53, "1 Corinthians", "1 Cor", 16), (54, "2 Corinthians", "2 Cor", 13),
            (55, "Galatians", "Gal", 6), (56, "Ephesians", "Eph", 6), (57, "Philippians", "Phil", 4), (58, "Colossians", "Col", 4),
            (59, "1 Thessalonians", "1 Thes", 5), (60, "2 Thessalonians", "2 Thes", 3), (61, "1 Timothy", "1 Tm", 6),
            (62, "2 Timothy", "2 Tm", 4), (63, "Titus", "Ti", 3), (64, "Philemon", "Phlm", 1), (65, "Hebrews", "Heb", 13),
            (66, "James", "Jas", 5), (67, "1 Peter", "1 Pt", 5), (68, "2 Peter", "2 Pt", 3), (69, "1 John", "1 Jn", 5),
            (70, "2 John", "2 Jn", 1), (71, "3 John", "3 Jn", 1), (72, "Jude", "Jude", 1), (73, "Revelation", "Rv", 22),
        ]
        for (id, name, abbr, ch) in nt {
            books.append(BibleBook(id: id, name: name, abbreviation: abbr, testament: .new, totalChapters: ch))
        }
        return books
    }()
}

// MARK: - Entity → Domain mapping

private extension BibleBookEntity {
    func toDomain() -> BibleBook {
        BibleBook(
            id: id,
            name: name,
            abbreviation: abbreviation,
            testament: testament == "OT" ? .old : .new,
            totalChapters: totalChapters
        )
    }
}
