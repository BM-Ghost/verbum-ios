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
/// Runs once on first launch and skips completely with zero DB writes on subsequent
/// launches unless `PRAYER_SEED_VERSION` or the bundled `prayers.json` SHA-256 changes.
actor PrayerAssetSeeder {

    static let currentVersion = 5
    private static let versionKey = "PRAYER_SEED_VERSION"
    private static let assetHashKey = "PRAYER_SEED_SHA256"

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
        guard shouldSeed() else {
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

    private func shouldSeed() -> Bool {
        let storedVersion = UserDefaults.standard.integer(forKey: Self.versionKey)
        if storedVersion < Self.currentVersion { return true }

        let context = ModelContext(modelContainer)
        let count = (try? context.fetchCount(FetchDescriptor<PrayerEntity>())) ?? 0
        if count == 0 { return true }

        // Only re-upsert if the bundled prayers.json content hash genuinely changed
        if let url = Bundle.main.url(forResource: "prayers", withExtension: "json"),
           let data = try? Data(contentsOf: url) {
            let currentHash = ContentHash.sha256Hex(data)
            let storedHash = UserDefaults.standard.string(forKey: Self.assetHashKey)
            if let storedHash, storedHash == currentHash {
                return false
            }
            if storedHash == nil && storedVersion >= Self.currentVersion && count > 0 {
                // Record baseline hash without overwriting existing rows
                UserDefaults.standard.set(currentHash, forKey: Self.assetHashKey)
                return false
            }
            return true
        }
        return false
    }

    private func performSeed() async {
        guard
            let url = Bundle.main.url(forResource: "prayers", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let file = try? JSONDecoder().decode(PrayersFileJSON.self, from: data)
        else { return }

        let bundleHash = ContentHash.sha256Hex(data)
        let context = ModelContext(modelContainer)
        context.autosaveEnabled = false

        let existingEntities = (try? context.fetch(FetchDescriptor<PrayerEntity>())) ?? []
        var existingById = Dictionary(uniqueKeysWithValues: existingEntities.map { ($0.id, $0) })

        let encoder = JSONEncoder()
        var incomingIds = Set<String>()
        var didMutate = false

        for prayer in file.prayers {
            incomingIds.insert(prayer.id)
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

            let themesRaw = (prayer.themes ?? []).joined(separator: ",")
            let scriptureBooksRaw = (prayer.scriptureBooks ?? []).joined(separator: ",")
            let source = prayer.source ?? "Traditional"

            if let existing = existingById.removeValue(forKey: prayer.id) {
                let changed = existing.title != prayer.title ||
                    existing.category != prayer.category ||
                    existing.text != prayer.text ||
                    existing.latinText != prayer.latinText ||
                    existing.seasonRecommendation != prayer.seasonRecommendation ||
                    existing.orderIndex != prayer.orderIndex ||
                    existing.themesRaw != themesRaw ||
                    existing.scriptureBooksRaw != scriptureBooksRaw ||
                    existing.novenaDaysJSON != novenaJSON ||
                    existing.rosaryMysteriesJSON != rosaryJSON ||
                    existing.feastMonth != prayer.feastMonth ||
                    existing.feastDay != prayer.feastDay ||
                    existing.source != source

                if changed {
                    existing.title = prayer.title
                    existing.category = prayer.category
                    existing.text = prayer.text
                    existing.latinText = prayer.latinText
                    existing.seasonRecommendation = prayer.seasonRecommendation
                    existing.orderIndex = prayer.orderIndex
                    existing.themesRaw = themesRaw
                    existing.scriptureBooksRaw = scriptureBooksRaw
                    existing.novenaDaysJSON = novenaJSON
                    existing.rosaryMysteriesJSON = rosaryJSON
                    existing.feastMonth = prayer.feastMonth
                    existing.feastDay = prayer.feastDay
                    existing.source = source
                    didMutate = true
                }
            } else {
                let entity = PrayerEntity(
                    id: prayer.id,
                    title: prayer.title,
                    category: prayer.category,
                    text: prayer.text,
                    latinText: prayer.latinText,
                    seasonRecommendation: prayer.seasonRecommendation,
                    orderIndex: prayer.orderIndex,
                    themesRaw: themesRaw,
                    scriptureBooksRaw: scriptureBooksRaw,
                    novenaDaysJSON: novenaJSON,
                    rosaryMysteriesJSON: rosaryJSON,
                    feastMonth: prayer.feastMonth,
                    feastDay: prayer.feastDay,
                    source: source
                )
                context.insert(entity)
                didMutate = true
            }
        }

        // Remove only obsolete bundled IDs that no longer exist in prayers.json
        for (_, obsolete) in existingById where !incomingIds.contains(obsolete.id) {
            context.delete(obsolete)
            didMutate = true
        }

        if didMutate {
            try? context.save()
        }
        UserDefaults.standard.set(Self.currentVersion, forKey: Self.versionKey)
        UserDefaults.standard.set(bundleHash, forKey: Self.assetHashKey)
    }
}
