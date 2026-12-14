import SwiftUI

struct SavedBookmarkItem: Identifiable {
    var id: String { "\(book.id)_\(chapter)_\(verse)" }
    let book: BibleBook
    let chapter: Int
    let verse: Int
    let text: String
}

@MainActor
final class ProfileViewModel: ObservableObject {
    @Published var state: VerbumResult<UserProfile> = .loading
    @Published var bookmarks: [SavedBookmarkItem] = []

    private let repository: ProfileRepository

    init(repository: ProfileRepository? = nil) {
        self.repository = repository ?? ProfileRepository()
        loadProfile()
    }

    func loadProfile() {
        state = .success(repository.getProfile())
        bookmarks = repository.getBookmarks().map {
            SavedBookmarkItem(book: $0.book, chapter: $0.chapter, verse: $0.verse, text: $0.text)
        }
    }

    func updateProfile(displayName: String?, bio: String?, parish: String? = nil, favoriteVerse: String? = nil) {
        repository.updateProfile(displayName: displayName, bio: bio, parish: parish, favoriteVerse: favoriteVerse)
        loadProfile()
    }
}
