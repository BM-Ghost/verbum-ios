import Foundation
import SwiftData

@MainActor
final class PrayerRepository: ObservableObject {

    private let modelContext: ModelContext
    private let seeder: PrayerAssetSeeder
    private let feedService: OpenPrayerFeedService
    private var prayerCache: [PrayerCategory: [Prayer]]? = nil
    private var remotePrayers: [Prayer] = []

    private static let sharedSeeder = PrayerAssetSeeder(modelContainer: VerbumDatabase.modelContainer)

    init(
        modelContext: ModelContext,
        feedService: OpenPrayerFeedService = .shared
    ) {
        self.modelContext = modelContext
        self.feedService = feedService
        if modelContext.container === VerbumDatabase.modelContainer {
            self.seeder = Self.sharedSeeder
        } else {
            self.seeder = PrayerAssetSeeder(modelContainer: modelContext.container)
        }
    }

    // MARK: - Seeding & Remote Open-Source Sync

    func ensureSeeded() async {
        await seeder.seed()
        if remotePrayers.isEmpty {
            let cachedRemote = await feedService.loadCachedPrayers()
            if !cachedRemote.isEmpty {
                remotePrayers = cachedRemote
            }
        }
        prayerCache = nil
    }

    /// Fetches supplementary prayers/novenas from open-source JSON feeds (offline-first with disk cache)
    /// and merges them without duplicating bundled prayers.
    func syncOpenSourceFeeds(forceRefresh: Bool = false) async {
        let fetched = await feedService.fetchSupplementaryPrayers(forceRefresh: forceRefresh)
        remotePrayers = fetched
        prayerCache = nil
    }

    // MARK: - Queries

    func getAllPrayers() -> [Prayer] {
        let grouped = getPrayersByCategory()
        return PrayerCategory.allCases.flatMap { grouped[$0] ?? [] }
    }

    func getPrayersByCategory() -> [PrayerCategory: [Prayer]] {
        if let cached = prayerCache { return cached }
        let descriptor = FetchDescriptor<PrayerEntity>(
            sortBy: [SortDescriptor(\.orderIndex)]
        )
        let entities = (try? modelContext.fetch(descriptor)) ?? []
        let localPrayers: [Prayer]
        if entities.isEmpty {
            localPrayers = PrayerCategory.allCases.flatMap { Self.staticPrayers[$0] ?? [] }
        } else {
            localPrayers = entities.map { mapEntity($0) }
        }

        let merged = remotePrayers.isEmpty
            ? localPrayers
            : OpenPrayerFeedService.merge(local: localPrayers, remote: remotePrayers)

        var result: [PrayerCategory: [Prayer]] = [:]
        for prayer in merged {
            result[prayer.category, default: []].append(prayer)
        }
        prayerCache = result
        return result
    }

    func getPrayer(id: String) -> Prayer? {
        let descriptor = FetchDescriptor<PrayerEntity>(
            predicate: #Predicate { $0.id == id }
        )
        if let entity = (try? modelContext.fetch(descriptor))?.first {
            return mapEntity(entity)
        }
        return getAllPrayers().first(where: { $0.id == id })
    }

    // MARK: - Helpers

    private func mapEntity(_ entity: PrayerEntity) -> Prayer {
        let cat = PrayerCategory(rawValue: entity.category.capitalized)
            ?? PrayerCategory.fromSlug(entity.category)
        let themes = entity.themesRaw
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let scriptureBooks = entity.scriptureBooksRaw
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let novenaDays: [NovenaDay] = {
            guard let json = entity.novenaDaysJSON,
                  let data = json.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode([NovenaDay].self, from: data) else {
                return []
            }
            return decoded.sorted { $0.dayNumber < $1.dayNumber }
        }()
        let rosaryMysteries: [RosaryMystery] = {
            guard let json = entity.rosaryMysteriesJSON,
                  let data = json.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode([RosaryMystery].self, from: data) else {
                return []
            }
            return decoded.sorted { $0.number < $1.number }
        }()

        return Prayer(
            id: entity.id,
            title: entity.title,
            category: cat,
            text: entity.text,
            latinText: entity.latinText,
            seasonRecommendation: LiturgicalSeason.parseOptional(entity.seasonRecommendation),
            themes: themes,
            scriptureBooks: scriptureBooks,
            novenaDays: novenaDays,
            rosaryMysteries: rosaryMysteries,
            feastMonth: entity.feastMonth,
            feastDay: entity.feastDay,
            source: entity.source
        )
    }

    // MARK: - Static fallback (mirrors prayers.json content)
    static let staticPrayers: [PrayerCategory: [Prayer]] = [
            .rosary: [
                Prayer(id: "rosary_1", title: "Holy Rosary", category: .rosary,
                       text: "In the name of the Father, and of the Son, and of the Holy Spirit. Amen.\n\nI believe in God, the Father almighty, Creator of heaven and earth, and in Jesus Christ, His only Son, our Lord, who was conceived by the Holy Spirit, born of the Virgin Mary, suffered under Pontius Pilate, was crucified, died and was buried…",
                       latinText: "In nomine Patris, et Filii, et Spiritus Sancti. Amen.\n\nCredo in Deum Patrem omnipotentem, Creatorem caeli et terrae…"),
                Prayer(id: "rosary_2", title: "Mysteries of the Rosary", category: .rosary,
                       text: "The Joyful Mysteries (Monday, Saturday):\n1. The Annunciation\n2. The Visitation\n3. The Nativity\n4. The Presentation\n5. The Finding of Jesus in the Temple"),
            ],
            .devotion: [
                Prayer(id: "devotion_1", title: "Our Father", category: .devotion,
                       text: "Our Father, who art in heaven,\nhallowed be thy name;\nthy kingdom come,\nthy will be done\non earth as it is in heaven.\nGive us this day our daily bread,\nand forgive us our trespasses,\nas we forgive those who trespass against us;\nand lead us not into temptation,\nbut deliver us from evil.\nAmen.",
                       latinText: "Pater noster, qui es in caelis,\nsanctificetur nomen tuum.\nAdveniat regnum tuum.\nFiat voluntas tua,\nsicut in caelo et in terra.\nPanem nostrum quotidianum da nobis hodie,\net dimitte nobis debita nostra\nsicut et nos dimittimus debitoribus nostris.\nEt ne nos inducas in tentationem,\nsed libera nos a malo.\nAmen."),
                Prayer(id: "devotion_2", title: "Hail Mary", category: .devotion,
                       text: "Hail Mary, full of grace, the Lord is with thee. Blessed art thou amongst women, and blessed is the fruit of thy womb, Jesus. Holy Mary, Mother of God, pray for us sinners, now and at the hour of our death. Amen.",
                       latinText: "Ave Maria, gratia plena, Dominus tecum. Benedicta tu in mulieribus, et benedictus fructus ventris tui, Iesus. Sancta Maria, Mater Dei, ora pro nobis peccatoribus, nunc et in hora mortis nostrae. Amen."),
                Prayer(id: "devotion_3", title: "Glory Be", category: .devotion,
                       text: "Glory be to the Father, and to the Son, and to the Holy Spirit. As it was in the beginning, is now, and ever shall be, world without end. Amen."),
                Prayer(id: "devotion_4", title: "Act of Contrition", category: .devotion,
                       text: "O my God, I am heartily sorry for having offended Thee, and I detest all my sins because of Thy just punishments, but most of all because they offend Thee, my God, who art all good and deserving of all my love. I firmly resolve with the help of Thy grace to sin no more and to avoid the near occasions of sin. Amen."),
            ],
            .morning: [
                Prayer(id: "morning_1", title: "Morning Offering", category: .morning,
                       text: "O Jesus, through the Immaculate Heart of Mary, I offer You my prayers, works, joys, and sufferings of this day for all the intentions of Your Sacred Heart, in union with the Holy Sacrifice of the Mass throughout the world, for the salvation of souls, the reparation of sins, the reunion of all Christians, and in particular for the intentions of the Holy Father this month. Amen."),
                Prayer(id: "morning_2", title: "Prayer to the Guardian Angel", category: .morning,
                       text: "Angel of God, my guardian dear, to whom God's love commits me here, ever this day be at my side, to light, to guard, to rule, and guide. Amen."),
            ],
            .evening: [
                Prayer(id: "evening_1", title: "Night Prayer", category: .evening,
                       text: "Visit, we beseech You, O Lord, this dwelling, and drive far from it all snares of the enemy; let Your holy angels dwell within to preserve us in peace; and let Your blessing be upon us, through Jesus Christ our Lord. Amen."),
                Prayer(id: "evening_2", title: "Examen of Conscience", category: .evening,
                       text: "Lord, I thank You for the gifts of this day.\nHelp me to see where I have loved well,\nand where I have failed to love.\nGrant me the grace to begin again tomorrow\nmore closely following Your Son, Jesus Christ. Amen."),
            ],
            .saints: [
                Prayer(id: "saints_1", title: "Prayer to St. Joseph", category: .saints,
                       text: "O Saint Joseph, whose protection is so great, so strong, so prompt before the throne of God, I place in thee all my interests and desires. O Saint Joseph, assist me by thy powerful intercession and obtain for me from thy divine Son all spiritual blessings through Jesus Christ, our Lord. Amen."),
                Prayer(id: "saints_2", title: "Prayer to St. Michael", category: .saints,
                       text: "St. Michael the Archangel, defend us in battle. Be our defense against the wickedness and snares of the Devil. May God rebuke him, we humbly pray, and do thou, O Prince of the heavenly hosts, by the power of God, thrust into hell Satan, and all the evil spirits, who prowl about the world seeking the ruin of souls. Amen."),
            ],
        ]
}
