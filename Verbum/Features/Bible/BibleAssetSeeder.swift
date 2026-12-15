import Foundation
import SwiftData

// MARK: - Codable structures for bundled JSON fallback

private struct BibleBookJSON: Codable {
    let id: Int
    let name: String
    let abbreviation: String
    let testament: String   // "OT" or "NT"
    let chapters: [[String]] // chapters[0] = ch1 verses, chapters[0][0] = ch1 v1
}

private struct BibleFileJSON: Codable {
    let version: Int
    let books: [BibleBookJSON]
}

// MARK: - BibleAssetSeeder

/// Seeds the SwiftData store with the complete Douay-Rheims (Challoner revision) Bible on first launch
/// using a 2-stage background pipeline:
/// 1. Fast stage (`seed()`): seeds all 73 books + 37,000+ verses (preferring bundled `DRC.csv` with
///    automatic fallback to the 7 bundled JSON files), verifying actual persisted verse count so an
///    empty store always self-heals.
/// 2. Deferred background stage: seeds cross-references in batches at `.background` priority without
///    ever blocking Bible reading or search.
actor BibleAssetSeeder {

    static let currentVersion = 2026
    private static let versionKey = "BIBLE_SEED_VERSION"
    private static let xrefVersionKey = "BIBLE_XREF_SEED_VERSION"
    private static let onlineDataHashKey = "BIBLE_ONLINE_DATA_HASH"
    private static let batchSaveSize = 2_500

    private static let bundledJSONFiles: [String] = [
        "nt_gospels",
        "nt_acts_epistles",
        "nt_catholic_rev",
        "ot_law",
        "ot_history",
        "ot_wisdom",
        "ot_prophets",
    ]

    private let modelContainer: ModelContainer
    private var hasSeededVerses = false
    private var activeVerseSeedTask: Task<Void, Never>?
    private var activeXrefSeedTask: Task<Void, Never>?

    init(modelContainer: ModelContainer) {
        self.modelContainer = modelContainer
    }

    /// Ensures books & verses are seeded and ready to read, then launches cross-reference seeding
    /// asynchronously in the background. Safe to call concurrently from multiple views.
    func seed() async {
        if !hasSeededVerses {
            if let activeVerseSeedTask {
                await activeVerseSeedTask.value
            } else {
                let needsVerses = shouldSeedVerses()
                if needsVerses {
                    let task = Task(priority: .userInitiated) {
                        await self.performVerseSeed()
                    }
                    activeVerseSeedTask = task
                    await task.value
                    activeVerseSeedTask = nil
                }
                hasSeededVerses = true
            }
        }

        scheduleCrossReferenceSeedIfNeeded()
    }

    func refreshDrcFromOnline() async throws -> Int {
        let url = URL(string: "https://raw.githubusercontent.com/scrollmapper/bible_databases/2025/formats/csv/DRC.csv")!
        let metaKey = "bible_drc_online_csv"
        let existingMeta = await SyncMetadataStore.shared.metadata(for: metaKey)
        let outcome = await ConditionalHTTPFetcher.fetch(
            url: url,
            accept: "text/csv, text/plain",
            existingMetadata: existingMeta,
            session: .shared
        )

        let data: Data
        let newSha: String
        let etag: String?
        let lastModified: String?

        switch outcome {
        case .notModified(let newEtag, let newLastMod):
            await SyncMetadataStore.shared.recordCheckedUnchanged(for: metaKey, etag: newEtag, lastModified: newLastMod)
            return 0
        case .updated(let fetchedData, let sha, let newEtag, let newLastMod):
            data = fetchedData
            newSha = sha
            etag = newEtag
            lastModified = newLastMod
        case .unavailable:
            throw URLError(.notConnectedToInternet)
        }

        guard let csv = String(data: data, encoding: .utf8) else { throw URLError(.cannotDecodeContentData) }

        // Also compare against bundled DRC.csv hash so we never overwrite identical bundled verses
        if let bundledURL = Bundle.main.url(forResource: "DRC", withExtension: "csv"),
           let bundledData = try? Data(contentsOf: bundledURL),
           ContentHash.sha256Hex(bundledData) == newSha {
            await SyncMetadataStore.shared.recordUpdated(for: metaKey, sha256: newSha, etag: etag, lastModified: lastModified)
            UserDefaults.standard.set(newSha, forKey: Self.onlineDataHashKey)
            return 0
        }

        let books = BibleRepository.allBooks
        let bookIDs = Dictionary(uniqueKeysWithValues: books.map { ($0.abbreviation, $0.id) })
        let rows = csvRows(csv)
        guard rows.count > 30_000 else { throw URLError(.cannotParseResponse) }

        var newVerses: [(bookId: Int, chapter: Int, verse: Int, text: String)] = []
        newVerses.reserveCapacity(rows.count)
        let sourceNames = Self.sourceBookNames
        for row in rows.dropFirst() {
            guard row.count >= 4,
                  let abbreviation = sourceNames[row[0].trimmingCharacters(in: .whitespacesAndNewlines)],
                  let bookId = bookIDs[abbreviation],
                  let chapter = Int(row[1]),
                  let verse = Int(row[2]) else { continue }
            let text = normalizeWhitespace(row[3])
            guard !text.isEmpty else { continue }
            newVerses.append((bookId, chapter, verse, text))
        }

        let context = ModelContext(modelContainer)
        context.autosaveEnabled = false

        let existingDescriptor = FetchDescriptor<BibleVerseEntity>()
        let existingVerses = (try? context.fetch(existingDescriptor)) ?? []
        let existingMap = Dictionary(uniqueKeysWithValues: existingVerses.map { (key: "\($0.bookId)_\($0.chapter)_\($0.verse)", value: $0) })

        for verse in newVerses {
            let key = "\(verse.bookId)_\(verse.chapter)_\(verse.verse)"
            if let existing = existingMap[key] {
                existing.text = verse.text
            } else {
                context.insert(BibleVerseEntity(bookId: verse.bookId, chapter: verse.chapter, verse: verse.verse, text: verse.text))
            }
        }

        let newKeys = Set(newVerses.map { "\($0.bookId)_\($0.chapter)_\($0.verse)" })
        for (key, entity) in existingMap where !newKeys.contains(key) {
            context.delete(entity)
        }

        try context.save()
        await SyncMetadataStore.shared.recordUpdated(for: metaKey, sha256: newSha, etag: etag, lastModified: lastModified)
        UserDefaults.standard.set(newSha, forKey: Self.onlineDataHashKey)
        UserDefaults.standard.set(Self.currentVersion, forKey: Self.versionKey)

        return newVerses.count
    }

    // MARK: - Stage 1: Books + Verses (Fast)

    private func shouldSeedVerses() -> Bool {
        let stored = UserDefaults.standard.integer(forKey: Self.versionKey)
        if stored < Self.currentVersion { return true }

        // Self-heal if version key was bumped previously while zero verses were persisted
        let context = ModelContext(modelContainer)
        let verseCount = (try? context.fetchCount(FetchDescriptor<BibleVerseEntity>())) ?? 0
        return verseCount < 1_000
    }

    private func performVerseSeed() async {
        let context = ModelContext(modelContainer)
        context.autosaveEnabled = false

        try? context.delete(model: BibleBookEntity.self)
        try? context.delete(model: BibleVerseEntity.self)
        try? context.save()

        let books = BibleRepository.allBooks
        let bookIDs = Dictionary(uniqueKeysWithValues: books.map { ($0.abbreviation, $0.id) })

        for book in books {
            context.insert(BibleBookEntity(
                id: book.id,
                name: book.name,
                abbreviation: book.abbreviation,
                testament: book.testament == .old ? "OT" : "NT",
                totalChapters: book.totalChapters,
                orderIndex: book.id
            ))
        }
        try? context.save()
        await Task.yield()

        var insertedCount = 0

        if let csvURL = Bundle.main.url(forResource: "DRC", withExtension: "csv")
            ?? Bundle.main.url(forResource: "DRC", withExtension: "csv", subdirectory: "Bible/scrollmapper"),
           let csv = try? String(contentsOf: csvURL, encoding: .utf8) {
            insertedCount = await seedVersesFromCSV(csv, bookIDs: bookIDs, in: context)
        }

        // Automatic fallback to bundled JSON volumes if DRC.csv wasn't present or yielded 0 rows
        if insertedCount == 0 {
            insertedCount = await seedVersesFromJSON(in: context)
        }

        try? context.save()

        // Only mark seeded when verses were actually persisted
        if insertedCount > 0 {
            UserDefaults.standard.set(Self.currentVersion, forKey: Self.versionKey)
        }
    }

    private func seedVersesFromCSV(_ csv: String, bookIDs: [String: Int], in context: ModelContext) async -> Int {
        let sourceNames = Self.sourceBookNames
        var pending = 0
        var total = 0

        for row in csvRows(csv).dropFirst() {
            guard row.count >= 4,
                  let abbreviation = sourceNames[row[0].trimmingCharacters(in: .whitespacesAndNewlines)],
                  let bookId = bookIDs[abbreviation],
                  let chapter = Int(row[1]),
                  let verse = Int(row[2]) else { continue }
            let text = normalizeWhitespace(row[3])
            guard !text.isEmpty else { continue }

            context.insert(BibleVerseEntity(bookId: bookId, chapter: chapter, verse: verse, text: text))
            pending += 1
            total += 1
            if pending >= Self.batchSaveSize {
                try? context.save()
                pending = 0
                await Task.yield()
            }
        }
        if pending > 0 {
            try? context.save()
        }
        return total
    }

    private func seedVersesFromJSON(in context: ModelContext) async -> Int {
        var pending = 0
        var total = 0
        let decoder = JSONDecoder()

        for fileName in Self.bundledJSONFiles {
            guard let url = Bundle.main.url(forResource: fileName, withExtension: "json")
                ?? Bundle.main.url(forResource: fileName, withExtension: "json", subdirectory: "Bible"),
                  let data = try? Data(contentsOf: url),
                  let file = try? decoder.decode(BibleFileJSON.self, from: data) else { continue }

            for book in file.books {
                for (chapterIdx, verses) in book.chapters.enumerated() {
                    let chapterNum = chapterIdx + 1
                    for (verseIdx, rawText) in verses.enumerated() {
                        let text = normalizeWhitespace(rawText)
                        guard !text.isEmpty else { continue }
                        context.insert(BibleVerseEntity(
                            bookId: book.id,
                            chapter: chapterNum,
                            verse: verseIdx + 1,
                            text: text
                        ))
                        pending += 1
                        total += 1
                        if pending >= Self.batchSaveSize {
                            try? context.save()
                            pending = 0
                            await Task.yield()
                        }
                    }
                }
            }
        }
        if pending > 0 {
            try? context.save()
        }
        return total
    }

    // MARK: - Stage 2: Cross-References (Deferred Background)

    private func scheduleCrossReferenceSeedIfNeeded() {
        guard activeXrefSeedTask == nil else { return }

        let stored = UserDefaults.standard.integer(forKey: Self.xrefVersionKey)
        if stored >= Self.currentVersion {
            let context = ModelContext(modelContainer)
            let count = (try? context.fetchCount(FetchDescriptor<BibleCrossReferenceEntity>())) ?? 0
            if count > 0 { return }
        }

        activeXrefSeedTask = Task(priority: .background) {
            await self.performCrossReferenceSeed()
            self.activeXrefSeedTask = nil
        }
    }

    private func performCrossReferenceSeed() async {
        guard let referencesURL = Bundle.main.url(forResource: "cross_references", withExtension: "txt")
            ?? Bundle.main.url(forResource: "cross_references", withExtension: "txt", subdirectory: "Bible/scrollmapper"),
              let references = try? String(contentsOf: referencesURL, encoding: .utf8) else {
            return
        }

        let context = ModelContext(modelContainer)
        context.autosaveEnabled = false

        try? context.delete(model: BibleCrossReferenceEntity.self)
        try? context.save()

        let books = BibleRepository.allBooks
        let bookIDs = Dictionary(uniqueKeysWithValues: books.map { ($0.abbreviation, $0.id) })
        let aliases = Self.crossReferenceAliases

        var pending = 0
        var total = 0

        for line in references.split(whereSeparator: \.isNewline).dropFirst() {
            let columns = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard columns.count >= 3,
                  let from = parseReference(columns[0], aliases: aliases, bookIDs: bookIDs),
                  let to = parseReference(columns[1], aliases: aliases, bookIDs: bookIDs),
                  let votes = Int(columns[2]),
                  votes >= 1 else { continue }

            context.insert(BibleCrossReferenceEntity(
                fromBookId: from.bookId,
                fromChapter: from.chapter,
                fromVerse: from.verse,
                toBookId: to.bookId,
                toChapter: to.chapter,
                toVerseStart: to.verse,
                toVerseEnd: to.verseEnd,
                votes: votes
            ))
            pending += 1
            total += 1
            if pending >= Self.batchSaveSize {
                try? context.save()
                pending = 0
                await Task.yield()
            }
        }
        if pending > 0 {
            try? context.save()
        }

        if total > 0 {
            UserDefaults.standard.set(Self.currentVersion, forKey: Self.xrefVersionKey)
        }
    }

    // MARK: - Helpers

    private func normalizeWhitespace(_ raw: String) -> String {
        raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private func parseReference(_ value: String, aliases: [String: String], bookIDs: [String: Int]) -> (bookId: Int, chapter: Int, verse: Int, verseEnd: Int)? {
        let endpoints = value.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
        let start = endpoints[0].split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard start.count == 3, let abbreviation = aliases[start[0]], let bookId = bookIDs[abbreviation], let chapter = Int(start[1]), let verse = Int(start[2]) else { return nil }
        let verseEnd: Int
        if endpoints.count == 2 {
            let end = endpoints[1].split(separator: ".", omittingEmptySubsequences: false).map(String.init)
            guard end.count == 3, end[0] == start[0], Int(end[1]) == chapter, let parsedEnd = Int(end[2]) else { return nil }
            verseEnd = parsedEnd
        } else {
            verseEnd = verse
        }
        guard verseEnd >= verse else { return nil }
        return (bookId, chapter, verse, verseEnd)
    }

    private func csvRows(_ content: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        for character in content {
            if character == "\"" { quoted.toggle() }
            else if character == "," && !quoted { row.append(field); field = "" }
            else if character.isNewline && !quoted { row.append(field); field = ""; if !row.isEmpty { rows.append(row); row = [] } }
            else { field.append(character) }
        }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        return rows
    }

    private static let sourceBookNames: [String: String] = [
        "Genesis": "Gn", "Exodus": "Ex", "Leviticus": "Lv", "Numbers": "Nm", "Deuteronomy": "Dt",
        "Joshua": "Jos", "Judges": "Jgs", "Ruth": "Ru", "I Samuel": "1 Sm", "II Samuel": "2 Sm",
        "I Kings": "1 Kgs", "II Kings": "2 Kgs", "I Chronicles": "1 Chr", "II Chronicles": "2 Chr",
        "Ezra": "Ezr", "Nehemiah": "Neh", "Tobit": "Tb", "Judith": "Jdt", "Esther": "Est",
        "Job": "Jb", "Psalms": "Ps", "Proverbs": "Prv", "Ecclesiastes": "Eccl", "Song of Solomon": "Sg",
        "Wisdom": "Wis", "Sirach": "Sir", "Isaiah": "Is", "Jeremiah": "Jer", "Lamentations": "Lam",
        "Baruch": "Bar", "Ezekiel": "Ez", "Daniel": "Dn", "Hosea": "Hos", "Joel": "Jl", "Amos": "Am",
        "Obadiah": "Ob", "Jonah": "Jon", "Micah": "Mi", "Nahum": "Na", "Habakkuk": "Hb", "Zephaniah": "Zep",
        "Haggai": "Hg", "Zechariah": "Zec", "Malachi": "Mal", "I Maccabees": "1 Mc", "II Maccabees": "2 Mc",
        "Matthew": "Mt", "Mark": "Mk", "Luke": "Lk", "John": "Jn", "Acts": "Acts", "Romans": "Rom",
        "I Corinthians": "1 Cor", "II Corinthians": "2 Cor", "Galatians": "Gal", "Ephesians": "Eph",
        "Philippians": "Phil", "Colossians": "Col", "I Thessalonians": "1 Thes", "II Thessalonians": "2 Thes",
        "I Timothy": "1 Tm", "II Timothy": "2 Tm", "Titus": "Ti", "Philemon": "Phlm", "Hebrews": "Heb",
        "James": "Jas", "I Peter": "1 Pt", "II Peter": "2 Pt", "I John": "1 Jn", "II John": "2 Jn",
        "III John": "3 Jn", "Jude": "Jude", "Revelation of John": "Rv",
    ]

    private static let crossReferenceAliases: [String: String] = [
        "Gen": "Gn", "Exod": "Ex", "Lev": "Lv", "Num": "Nm", "Deut": "Dt", "Josh": "Jos", "Judg": "Jgs",
        "Ruth": "Ru", "1Sam": "1 Sm", "2Sam": "2 Sm", "1Kgs": "1 Kgs", "2Kgs": "2 Kgs", "1Chr": "1 Chr", "2Chr": "2 Chr",
        "Ezra": "Ezr", "Neh": "Neh", "Tob": "Tb", "Jdt": "Jdt", "Esth": "Est", "Job": "Jb", "Ps": "Ps", "Prov": "Prv",
        "Eccl": "Eccl", "Song": "Sg", "Wis": "Wis", "Sir": "Sir", "Isa": "Is", "Jer": "Jer", "Lam": "Lam", "Bar": "Bar",
        "Ezek": "Ez", "Dan": "Dn", "Hos": "Hos", "Joel": "Jl", "Amos": "Am", "Obad": "Ob", "Jonah": "Jon", "Mic": "Mi",
        "Nah": "Na", "Hab": "Hb", "Zeph": "Zep", "Hag": "Hg", "Zech": "Zec", "Mal": "Mal", "1Macc": "1 Mc", "2Macc": "2 Mc",
        "Matt": "Mt", "Mark": "Mk", "Luke": "Lk", "John": "Jn", "Acts": "Acts", "Rom": "Rom", "1Cor": "1 Cor", "2Cor": "2 Cor",
        "Gal": "Gal", "Eph": "Eph", "Phil": "Phil", "Col": "Col", "1Thess": "1 Thes", "2Thess": "2 Thes", "1Tim": "1 Tm", "2Tim": "2 Tm",
        "Titus": "Ti", "Phlm": "Phlm", "Heb": "Heb", "Jas": "Jas", "1Pet": "1 Pt", "2Pet": "2 Pt", "1John": "1 Jn", "2John": "2 Jn",
        "3John": "3 Jn", "Jude": "Jude", "Rev": "Rv",
    ]
}
