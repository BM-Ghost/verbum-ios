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
