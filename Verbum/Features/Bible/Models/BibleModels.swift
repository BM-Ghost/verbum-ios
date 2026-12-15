import Foundation

struct BibleBook: Identifiable, Hashable, Sendable {
    let id: Int
    let name: String
    let abbreviation: String
    let testament: Testament
    let totalChapters: Int

    var chapterCount: Int { totalChapters }
}

enum Testament: String, CaseIterable, Sendable {
    case old = "Old Testament"
    case new = "New Testament"
    var displayName: String { rawValue }
}

struct Verse: Identifiable, Hashable, Sendable {
    var id: String { "\(bookId)_\(chapter)_\(verseNumber)" }
    let bookId: Int
    let bookName: String
    let chapter: Int
    let verseNumber: Int
    let text: String
    var isBookmarked: Bool = false
    var highlightColor: String? = nil
    var note: String? = nil
}

struct BibleCrossReference: Identifiable, Hashable, Sendable {
    var id: String { "\(fromBookId)_\(fromChapter)_\(fromVerse)_\(toBookId)_\(toChapter)_\(toVerseStart)" }
    let fromBookId: Int
    let fromChapter: Int
    let fromVerse: Int
    let toBookId: Int
    let toBookName: String
    let toChapter: Int
    let toVerseStart: Int
    let toVerseEnd: Int
    let votes: Int
}

enum VerseActionType: CaseIterable, Sendable {
    case bookmark, highlight, note, share, askAi
}

/// A single contiguous verse or verse range within a Bible chapter (e.g., `Luke 1:26-28` or `Luke 1:38`).
/// Multi-part Scripture references like `Luke 1:26-28, 38` or `John 19:1; Isaiah 53:4-5`
/// resolve into an ordered list of `ScriptureTargetSegment` steps so the reader highlights
/// the active passage first and lets the user step forward/backward cleanly.
struct ScriptureTargetSegment: Identifiable, Hashable, Sendable {
    let bookId: Int
    let bookName: String
    let chapter: Int
    let verses: [Int]

    var id: String {
        "\(bookId)_\(chapter)_\(verses.first ?? 0)_\(verses.last ?? 0)"
    }

    var firstVerse: Int {
        verses.first ?? 1
    }

    var label: String {
        guard let first = verses.first else {
            return "\(bookName) \(chapter)"
        }
        if let last = verses.last, last > first {
            return "\(bookName) \(chapter):\(first)-\(last)"
        }
        return "\(bookName) \(chapter):\(first)"
    }

    var shortLabel: String {
        guard let first = verses.first else {
            return "\(bookName) \(chapter)"
        }
        if let last = verses.last, last > first {
            return "\(chapter):\(first)-\(last)"
        }
        return "\(chapter):\(first)"
    }

    /// Groups an unsorted or non-contiguous list of verse numbers in a single chapter into
    /// ordered contiguous `ScriptureTargetSegment` steps (e.g. `[26, 27, 28, 38]` -> `[26-28, 38]`).
    static func grouped(book: BibleBook, chapter: Int, verses: [Int]) -> [ScriptureTargetSegment] {
        let sorted = Array(Set(verses)).sorted()
        guard !sorted.isEmpty else {
            return [ScriptureTargetSegment(bookId: book.id, bookName: book.name, chapter: chapter, verses: [1])]
        }

        var segments: [ScriptureTargetSegment] = []
        var runStart = sorted[0]
        var runPrev = sorted[0]

        for v in sorted.dropFirst() {
            if v == runPrev + 1 {
                runPrev = v
            } else {
                segments.append(ScriptureTargetSegment(
                    bookId: book.id,
                    bookName: book.name,
                    chapter: chapter,
                    verses: Array(runStart...runPrev)
                ))
                runStart = v
                runPrev = v
            }
        }
        segments.append(ScriptureTargetSegment(
            bookId: book.id,
            bookName: book.name,
            chapter: chapter,
            verses: Array(runStart...runPrev)
        ))
        return segments
    }

    /// Groups an ordered list of `Verse` search results into contiguous `(book, chapter, verse-range)`
    /// segments while preserving their original order (so e.g. `Luke 1:26-28, 38` becomes
    /// `[Luke 1:26-28, Luke 1:38]` and cross-book searches stay navigable in sequence).
    static func from(verses: [Verse]) -> [ScriptureTargetSegment] {
        guard !verses.isEmpty else { return [] }
        var result: [ScriptureTargetSegment] = []
        var runBookId = verses[0].bookId
        var runBookName = verses[0].bookName
        var runChapter = verses[0].chapter
        var runVerses: [Int] = [verses[0].verseNumber]

        for v in verses.dropFirst() {
            if v.bookId == runBookId && v.chapter == runChapter && v.verseNumber == (runVerses.last ?? -1) + 1 {
                runVerses.append(v.verseNumber)
            } else if v.bookId == runBookId && v.chapter == runChapter && v.verseNumber == runVerses.last {
                continue
            } else {
                result.append(ScriptureTargetSegment(
                    bookId: runBookId,
                    bookName: runBookName,
                    chapter: runChapter,
                    verses: runVerses
                ))
                runBookId = v.bookId
                runBookName = v.bookName
                runChapter = v.chapter
                runVerses = [v.verseNumber]
            }
        }
        result.append(ScriptureTargetSegment(
            bookId: runBookId,
            bookName: runBookName,
            chapter: runChapter,
            verses: runVerses
        ))
        return result
    }
}
