import Foundation

@MainActor
final class ProfileRepository: ObservableObject {
    private enum Keys {
        static let displayName = "verbum_profile_display_name"
        static let bio = "verbum_profile_bio"
        static let parish = "verbum_profile_parish"
        static let favoriteVerse = "verbum_profile_favorite_verse"
        static let joinedDate = "verbum_profile_joined_date"
    }

    private let bibleRepository: BibleRepository

    init(bibleRepository: BibleRepository? = nil) {
        self.bibleRepository = bibleRepository ?? BibleRepository(modelContext: VerbumDatabase.modelContainer.mainContext)
        if UserDefaults.standard.object(forKey: Keys.joinedDate) == nil {
            UserDefaults.standard.set(Int64(Date().timeIntervalSince1970), forKey: Keys.joinedDate)
        }
    }

    func getProfile() -> UserProfile {
        let defaults = UserDefaults.standard
        let name = defaults.string(forKey: Keys.displayName) ?? "Faithful Reader"
        let bio = defaults.string(forKey: Keys.bio) ?? "Seeking God's word daily."
        let parish = defaults.string(forKey: Keys.parish)
        let favoriteVerse = defaults.string(forKey: Keys.favoriteVerse)
            ?? "Philippians 4:13 — I can do all things in him who strengtheneth me."
        let joined = Int64(defaults.integer(forKey: Keys.joinedDate))

        let bookmarks = bibleRepository.bookmarkCount()
        let chaptersRead = bibleRepository.readingHistoryCount()

        return UserProfile(
            id: "current_user",
            displayName: name,
            email: "reader@verbum.app",
            avatarUrl: nil,
            bio: bio,
            parish: parish?.isEmpty == true ? nil : parish,
            favoriteVerse: favoriteVerse.isEmpty ? nil : favoriteVerse,
            postsCount: chaptersRead,
            followersCount: 0,
            followingCount: 0,
            joinedDate: joined > 0 ? joined : Int64(Date().timeIntervalSince1970),
            readingStreak: max(1, min(chaptersRead, 30)),
            bookmarksCount: bookmarks
        )
    }

    func getBookmarks() -> [(book: BibleBook, chapter: Int, verse: Int, text: String)] {
        bibleRepository.getAllBookmarks()
    }

    func updateProfile(displayName: String?, bio: String?, parish: String? = nil, favoriteVerse: String? = nil) {
        let defaults = UserDefaults.standard
        if let displayName {
            let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { defaults.set(trimmed, forKey: Keys.displayName) }
        }
        if let bio {
            defaults.set(bio.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Keys.bio)
        }
        if let parish {
            defaults.set(parish.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Keys.parish)
        }
        if let favoriteVerse {
            defaults.set(favoriteVerse.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Keys.favoriteVerse)
        }
    }
}
