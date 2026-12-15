import Foundation
import SwiftData

// MARK: - Codable structures for JSON parsing

private struct PrayerJSON: Codable {
    let id: String
    let title: String
    let category: String
    let text: String
    let latinText: String?
    let seasonRecommendation: String?
    let themes: [String]?
    let scriptureBooks: [String]?
    let novenaDays: [NovenaDay]?
    let rosaryMysteries: [RosaryMystery]?
    let feastMonth: Int?
    let feastDay: Int?
    let source: String?
    let orderIndex: Int
}

private struct PrayersFileJSON: Codable {
    let version: Int
    let prayers: [PrayerJSON]
}

// MARK: - PrayerAssetSeeder

/// Seeds the SwiftData store with the complete Catholic prayer & novena collection.
/// Re-seeds whenever `PRAYER_SEED_VERSION` bumps.
actor PrayerAssetSeeder {

    static let currentVersion = 5
    private static let versionKey = "PRAYER_SEED_VERSION"

    private let modelContainer: ModelContainer
    private var hasSeeded = false
    private var activeSeedTask: Task<Void, Never>?

    init(modelContainer: ModelContainer) {
        self.modelContainer = modelContainer
    }

    func seed() async {
        guard !hasSeeded else { return }
        if let activeSeedTask {
            await activeSeedTask.value
            return
        }
        let stored = UserDefaults.standard.integer(forKey: Self.versionKey)
        guard stored < Self.currentVersion else {
            hasSeeded = true
            return
        }
        let task = Task(priority: .utility) {
            await self.performSeed()
        }
        activeSeedTask = task
        await task.value
        activeSeedTask = nil
        hasSeeded = true
    }

    private func performSeed() async {
        guard
            let url = Bundle.main.url(forResource: "prayers", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let file = try? JSONDecoder().decode(PrayersFileJSON.self, from: data)
        else { return }

        let context = ModelContext(modelContainer)
        context.autosaveEnabled = false

        try? context.delete(model: PrayerEntity.self)

        let encoder = JSONEncoder()
        for prayer in file.prayers {
            let novenaJSON: String? = {
                guard let days = prayer.novenaDays, !days.isEmpty,
                      let encoded = try? encoder.encode(days) else { return nil }
                return String(data: encoded, encoding: .utf8)
            }()

            let rosaryJSON: String? = {
                guard let mysteries = prayer.rosaryMysteries, !mysteries.isEmpty,
                      let encoded = try? encoder.encode(mysteries) else { return nil }
                return String(data: encoded, encoding: .utf8)
            }()

            let entity = PrayerEntity(
                id: prayer.id,
                title: prayer.title,
                category: prayer.category,
                text: prayer.text,
                latinText: prayer.latinText,
                seasonRecommendation: prayer.seasonRecommendation,
                orderIndex: prayer.orderIndex,
                themesRaw: (prayer.themes ?? []).joined(separator: ","),
                scriptureBooksRaw: (prayer.scriptureBooks ?? []).joined(separator: ","),
                novenaDaysJSON: novenaJSON,
                rosaryMysteriesJSON: rosaryJSON,
                feastMonth: prayer.feastMonth,
                feastDay: prayer.feastDay,
                source: prayer.source ?? "Traditional"
            )
            context.insert(entity)
        }

        try? context.save()
        UserDefaults.standard.set(Self.currentVersion, forKey: Self.versionKey)
    }
}
