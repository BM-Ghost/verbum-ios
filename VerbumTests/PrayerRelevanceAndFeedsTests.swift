import XCTest
import SwiftData
@testable import Verbum

@MainActor
final class PrayerRelevanceAndFeedsTests: XCTestCase {

    private let engine = PrayerRelevanceEngine()

    private var sampleCatalog: [Prayer] {
        [
            Prayer(
                id: "angelus",
                title: "Angelus",
                category: .devotion,
                text: "The Angel of the Lord declared unto Mary. And the Word was made flesh and dwelt among us.",
                seasonRecommendation: .advent,
                themes: ["incarnation_advent", "marian", "nativity_christmas"],
                scriptureBooks: ["Luke", "John", "Isaiah"]
            ),
            Prayer(
                id: "anima_christi",
                title: "Anima Christi",
                category: .devotion,
                text: "Soul of Christ, sanctify me. Passion of Christ, strengthen me. Within Thy wounds hide me.",
                seasonRecommendation: .lent,
                themes: ["repentance_lent", "eucharist_worship", "suffering_perseverance"],
                scriptureBooks: ["John", "Isaiah"]
            ),
            Prayer(
                id: "regina_caeli",
                title: "Regina Caeli",
                category: .devotion,
                text: "Queen of Heaven, rejoice, alleluia! For the Lord is truly risen, alleluia.",
                seasonRecommendation: .easter,
                themes: ["resurrection_easter", "marian"],
                scriptureBooks: ["Luke", "Acts"]
            ),
            Prayer(
                id: "come_holy_spirit",
                title: "Come, Holy Spirit (Veni Sancte Spiritus)",
                category: .devotion,
                text: "Come, Holy Spirit, fill the hearts of Thy faithful and enkindle in them the fire of Thy love.",
                seasonRecommendation: .pentecost,
                themes: ["holy_spirit", "wisdom_study", "apostolic_mission"],
                scriptureBooks: ["Acts", "John", "Romans"]
            ),
            Prayer(
                id: "psalm_23_good_shepherd",
                title: "The Lord Is My Shepherd (Psalm 23)",
                category: .devotion,
                text: "The Lord is my shepherd; if I should walk in the valley of darkness no evil would I fear.",
                themes: ["trust_surrender", "suffering_perseverance"],
                scriptureBooks: ["Psalms", "John"]
            ),
            Prayer(
                id: "prayer_st_joseph",
                title: "Prayer to Saint Joseph",
                category: .saints,
                text: "O Saint Joseph, guardian of the Holy Family, whose protection is so great and strong.",
                themes: ["family_vocation", "trust_surrender"],
                scriptureBooks: ["Matthew", "Luke"],
                feastMonth: 3,
                feastDay: 19
            ),
            Prayer(
                id: "novena_st_andrew_christmas",
                title: "St. Andrew Christmas Novena",
                category: .novena,
                text: "Hail and blessed be the hour and moment in which the Son of God was born in Bethlehem.",
                seasonRecommendation: .advent,
                themes: ["incarnation_advent", "nativity_christmas", "marian"],
                scriptureBooks: ["Isaiah", "Luke", "Matthew"],
                novenaDays: (1...9).map {
                    NovenaDay(dayNumber: $0, title: "Day \($0)", intention: "Prepare for Christ", prayerText: "Hail and blessed be the hour...", scriptureRef: "Isaiah 7:14")
                },
                feastMonth: 12,
                feastDay: 25
            ),
            Prayer(
                id: "novena_st_jude",
                title: "Novena to Saint Jude Thaddeus",
                category: .novena,
                text: "Patron of hopeless cases, pray for us in deep trial, tribulation, and suffering.",
                themes: ["suffering_perseverance", "trust_surrender"],
                scriptureBooks: ["Jude", "Job", "Psalms", "Lamentations"],
                novenaDays: (1...9).map {
                    NovenaDay(dayNumber: $0, title: "Day \($0)", intention: "Hope in trials", prayerText: "Most holy Apostle St. Jude...", scriptureRef: "Psalm 46:1")
                },
                feastMonth: 10,
                feastDay: 28
            )
        ]
    }

    // MARK: - Seasonal & Novena Window Matching

    func testAdventAndChristmasNovenaWindowPrioritizeAdventPrayersAndPenalizeEaster() {
        let dec18 = makeDate(year: 2026, month: 12, day: 18, hour: 10)
        let context = PrayerMatchingContext(season: .advent, date: dec18)

        let recs = engine.recommend(from: sampleCatalog, context: context, limit: 8)
        XCTAssertEqual(recs.first?.prayer.id, "novena_st_andrew_christmas")
        XCTAssertTrue(recs.first?.signals.contains(where: { $0.kind == .novenaWindow }) == true)

        let adventIndex = recs.firstIndex { $0.prayer.id == "angelus" }
        let easterIndex = recs.firstIndex { $0.prayer.id == "regina_caeli" }
        XCTAssertNotNil(adventIndex)
        XCTAssertNotNil(easterIndex)
        if let adventIndex, let easterIndex {
            XCTAssertLessThan(adventIndex, easterIndex)
        }
    }

    // MARK: - Daily Mass Readings Matching

    func testDailyReadingsPentecostGospelSurfacesHolySpiritPrayer() {
        let pentecostDate = makeDate(year: 2026, month: 5, day: 24, hour: 10)
        let readings = DailyReadings(
            dateKey: "2026-05-24",
            date: "Sunday, May 24, 2026",
            season: .pentecost,
            feastOrMemorial: "Pentecost Sunday",
            readings: [
                MissalReading(
                    id: "r1",
                    type: .firstReading,
                    title: "Acts 2:1-11",
                    reference: "Acts 2:1-11",
                    text: "They were all filled with the Holy Spirit and began to speak in different tongues as fire came to rest on each of them."
                ),
                MissalReading(
                    id: "gospel",
                    type: .gospel,
                    title: "John 20:19-23",
                    reference: "Jn 20:19-23",
                    text: "Jesus breathed on them and said: Receive the Holy Spirit. Whose sins you forgive are forgiven them."
                )
            ]
        )

        let context = PrayerMatchingContext(
            season: .pentecost,
            date: pentecostDate,
            dailyReadings: readings
        )
        let top = engine.topHomePrayer(from: sampleCatalog, context: context)
        XCTAssertEqual(top?.prayer.id, "come_holy_spirit")
        XCTAssertTrue(top?.signals.contains(where: { $0.kind == .dailyReading }) == true)
    }

    // MARK: - User Reading Pattern Aggregation

    func testUserReadingPatternsAndBookmarksInfluenceSuggestions() {
        let now = makeDate(year: 2026, month: 7, day: 10, hour: 15)
        let history = [
            ReadingHistorySignal(bookName: "Psalms", chapter: 23, verse: 4, timestamp: now.addingTimeInterval(-3600)),
            ReadingHistorySignal(bookName: "Job", chapter: 19, verse: 25, timestamp: now.addingTimeInterval(-7200)),
            ReadingHistorySignal(bookName: "Lamentations", chapter: 3, verse: 22, timestamp: now.addingTimeInterval(-86_400))
        ]
        let bookmarks = [
            BookmarkSignal(
                bookName: "Psalms",
                chapter: 23,
                verse: 4,
                verseText: "Even though I walk through the valley of darkness I fear no evil, for you are my shepherd and refuge in trial and suffering.",
                createdAt: now.addingTimeInterval(-1800)
            )
        ]

        let profile = engine.buildReadingProfile(history: history, bookmarks: bookmarks, now: now)
        XCTAssertTrue(profile.hasData)
        XCTAssertEqual(profile.topBooks.first?.bookName, "Psalms")
        XCTAssertNotNil(profile.summaryLabel)

        let context = PrayerMatchingContext(
            season: .ordinaryTime,
            date: now,
            readingProfile: profile
        )
        let recs = engine.recommend(from: sampleCatalog, context: context, limit: 3)
        let topIds = Set(recs.prefix(2).map(\.prayer.id))
        XCTAssertTrue(topIds.contains("psalm_23_good_shepherd") || topIds.contains("novena_st_jude"))
        XCTAssertTrue(recs.first?.signals.contains(where: { $0.kind == .readingPattern }) == true)
    }

    // MARK: - Feast Day & Active Novena Continuity

    func testFeastOfStJosephSurfacesStJosephPrayer() {
        let march19 = makeDate(year: 2026, month: 3, day: 19, hour: 10)
        let readings = DailyReadings(
            dateKey: "2026-03-19",
            date: "Thursday, March 19, 2026",
            season: .lent,
            feastOrMemorial: "Solemnity of Saint Joseph, Spouse of the Blessed Virgin Mary",
            saintOfDay: "Saint Joseph",
            readings: []
        )

        let context = PrayerMatchingContext(
            season: .lent,
            date: march19,
            dailyReadings: readings
        )
        let top = engine.topHomePrayer(from: sampleCatalog, context: context)
        XCTAssertEqual(top?.prayer.id, "prayer_st_joseph")
        XCTAssertEqual(top?.badgeLabel, "Feast Day")
    }

    func testActiveNovenaProgressBoostsContinuingNovena() {
        let now = makeDate(year: 2026, month: 8, day: 10, hour: 15)
        let progress = [
            "novena_st_jude": NovenaProgress(completedDays: [1, 2, 3], lastUpdated: now)
        ]
        let context = PrayerMatchingContext(
            season: .ordinaryTime,
            date: now,
            activeNovenaProgress: progress
        )

        let top = engine.topHomePrayer(from: sampleCatalog, context: context)
        XCTAssertEqual(top?.prayer.id, "novena_st_jude")
        XCTAssertTrue(top?.primaryReason.contains("Day 4 of 9") == true)
    }

    // MARK: - Open-Source Prayer Feed Parsers & Deduplication

    func testCodexCommunionParserAndDeduplication() throws {
        let json = """
        {
          "prayers": [
            {
              "metadata": {
                "id": "our-father",
                "title": "Our Father",
                "primary_category": "christological",
                "labels": ["core", "daily"]
              },
              "translations": {
                "en": { "text": "Our Father, who art in heaven, hallowed be thy name, thy kingdom come." },
                "la": { "text": "Pater noster, qui es in caelis, sanctificetur nomen tuum." }
              }
            },
            {
              "metadata": {
                "id": "sub-tuum-praesidium",
                "title": "Sub Tuum Praesidium",
                "primary_category": "marian",
                "labels": ["marian", "ancient"]
              },
              "translations": {
                "en": { "text": "We fly to thy patronage, O holy Mother of God; despise not our petitions in our necessities." },
                "la": { "text": "Sub tuum praesidium confugimus, Sancta Dei Genetrix." }
              }
            }
          ]
        }
        """
        let data = try XCTUnwrap(json.data(using: .utf8))
        let source = OpenPrayerFeedSource(
            id: "codex_test",
            displayName: "Codex Communion",
            url: try XCTUnwrap(URL(string: "https://example.org/prayer-index.json")),
            format: .codexCommunion
        )

        let parsed = OpenPrayerFeedService.parse(data: data, source: source)
        XCTAssertEqual(parsed.count, 2)

        // Local catalog already has "Our Father (Pater Noster)" -> must deduplicate cleanly
        let local = [
            Prayer(id: "our_father", title: "Our Father (Pater Noster)", category: .devotion, text: "Our Father...")
        ]
        let merged = OpenPrayerFeedService.merge(local: local, remote: parsed)
        XCTAssertEqual(merged.count, 2)
        XCTAssertEqual(merged.last?.title, "Sub Tuum Praesidium")
        XCTAssertNotNil(merged.last?.latinText)
    }

    func testOpenPrayersGenericNovenaParsing() throws {
        let json = """
        {
          "novenas": [
            {
              "id": "st_anthony",
              "title": "Novena to St. Anthony",
              "text": "O wonderful St. Anthony, glorious on account of the fame of your miracles.",
              "novenaDays": [
                { "dayNumber": 1, "title": "Day 1", "intention": "Lost things", "prayerText": "O Holy St. Anthony, gentlest of saints, help us in our need." }
              ]
            }
          ]
        }
        """
        let data = try XCTUnwrap(json.data(using: .utf8))
        let source = OpenPrayerFeedSource(
            id: "openprayers_test",
            displayName: "openPrayers",
            url: try XCTUnwrap(URL(string: "https://example.org/novenas.json")),
            format: .openPrayers
        )

        let parsed = OpenPrayerFeedService.parse(data: data, source: source)
        XCTAssertEqual(parsed.count, 1)
        XCTAssertEqual(parsed.first?.category, .novena)
        XCTAssertEqual(parsed.first?.novenaDays.count, 1)
    }

    // MARK: - Bundled prayers.json Integrity

    func testBundledPrayersJsonContainsCompleteNineDayNovenas() throws {
        let bundle = Bundle(for: PrayerRepository.self)
        let url = try XCTUnwrap(bundle.url(forResource: "prayers", withExtension: "json"))
        let data = try Data(contentsOf: url)

        struct RawFile: Decodable {
            let version: Int
            let prayers: [RawPrayer]
        }
        struct RawPrayer: Decodable {
            let id: String
            let category: String
            let novenaDays: [NovenaDay]?
            let rosaryMysteries: [RosaryMystery]?
        }

        let decoded = try JSONDecoder().decode(RawFile.self, from: data)
        XCTAssertGreaterThanOrEqual(decoded.version, 4)

        let novenas = decoded.prayers.filter { $0.category == "novena" }
        XCTAssertGreaterThanOrEqual(novenas.count, 9)
        XCTAssertTrue(novenas.contains { $0.id == "novena_seven_sorrows" })
        for novena in novenas {
            let days = novena.novenaDays ?? []
            XCTAssertEqual(days.map(\.dayNumber), Array(1...9), "Novena \(novena.id) should have complete days 1...9")
            for day in days {
                if let ref = day.scriptureRef {
                    XCTAssertNotNil(
                        BibleRepository.resolveScriptureTarget(from: ref),
                        "Novena \(novena.id) day \(day.dayNumber) scriptureRef '\(ref)' should resolve to a Bible book"
                    )
                }
            }
        }

        let scripturalRosaries = decoded.prayers.filter { !($0.rosaryMysteries ?? []).isEmpty }
        XCTAssertEqual(scripturalRosaries.count, 4, "All 4 Rosary sets should include Scriptural Mysteries")
        for rosary in scripturalRosaries {
            let mysteries = rosary.rosaryMysteries ?? []
            XCTAssertEqual(mysteries.map(\.number), [1, 2, 3, 4, 5], "\(rosary.id) should have 5 mysteries")
            for mystery in mysteries {
                XCTAssertFalse(mystery.fruit.isEmpty)
                XCTAssertFalse(mystery.scripturePassage.isEmpty)
                XCTAssertFalse(mystery.meditation.isEmpty)
                XCTAssertEqual(mystery.decadeVerses.count, 10, "\(rosary.id) mystery \(mystery.number) should have 10 bead verses")
                XCTAssertNotNil(
                    BibleRepository.resolveScriptureTarget(from: mystery.scriptureRef),
                    "Rosary \(rosary.id) mystery \(mystery.number) ref '\(mystery.scriptureRef)' should resolve to a Bible book"
                )
            }
        }
    }

    func testSevenSorrowsNovenaIsLowInAdventAndHighInSeptemberWindowAndLent() {
        let sevenSorrows = Prayer(
            id: "novena_seven_sorrows",
            title: "Novena to Our Lady of Sorrows (Seven Sorrows)",
            category: .novena,
            text: "By the seven swords of sorrow that pierced your Immaculate Heart, accompany us in our trials.",
            seasonRecommendation: .lent,
            themes: ["marian", "suffering_perseverance", "repentance_lent", "mercy_forgiveness"],
            scriptureBooks: ["Luke", "Matthew", "John", "Lamentations"],
            novenaDays: (1...9).map {
                NovenaDay(dayNumber: $0, title: "Day \($0)", intention: "Compassion", prayerText: "O Sorrowful Mother...", scriptureRef: "Luke 2:34-35")
            },
            feastMonth: 9,
            feastDay: 15
        )
        let catalogWithSorrows = sampleCatalog + [sevenSorrows]

        // In Advent (Dec 15): Seven Sorrows must NOT be top; Advent prayers & St. Andrew Christmas Novena lead
        let dec15 = makeDate(year: 2026, month: 12, day: 15, hour: 10)
        let adventRecs = engine.recommend(
            from: catalogWithSorrows,
            context: PrayerMatchingContext(season: .advent, date: dec15),
            limit: 10
        )
        let stAndrewIndex = adventRecs.firstIndex { $0.prayer.id == "novena_st_andrew_christmas" }
        let angelusIndex = adventRecs.firstIndex { $0.prayer.id == "angelus" }
        let sorrowsAdventIndex = adventRecs.firstIndex { $0.prayer.id == "novena_seven_sorrows" }
        XCTAssertNotNil(stAndrewIndex)
        XCTAssertNotNil(angelusIndex)
        XCTAssertNotNil(sorrowsAdventIndex)
        if let stAndrewIndex, let angelusIndex, let sorrowsAdventIndex {
            XCTAssertLessThan(stAndrewIndex, sorrowsAdventIndex)
            XCTAssertLessThan(angelusIndex, sorrowsAdventIndex)
        }

        // On September 15 (Memorial of Our Lady of Sorrows): rises to #1 with Feast Day / Novena Window signals
        let sept15 = makeDate(year: 2026, month: 9, day: 15, hour: 10)
        let septReadings = DailyReadings(
            dateKey: "2026-09-15",
            date: "Tuesday, September 15, 2026",
            season: .ordinaryTime,
            feastOrMemorial: "Memorial of Our Lady of Sorrows",
            saintOfDay: "Our Lady of Sorrows",
            readings: []
        )
        let septTop = engine.topHomePrayer(
            from: catalogWithSorrows,
            context: PrayerMatchingContext(season: .ordinaryTime, date: sept15, dailyReadings: septReadings)
        )
        XCTAssertEqual(septTop?.prayer.id, "novena_seven_sorrows")
    }

    // MARK: - Multi-Segment Scripture Highlighting & Next-Verse Stepping

    func testResolveScriptureSegmentsHandlesRangesMultipleVersesAndCrossBooks() {
        // Range + another verse in same chapter
        let annunciation = BibleRepository.resolveScriptureSegments(from: "Luke 1:26-28, 38")
        XCTAssertEqual(annunciation.count, 2)
        XCTAssertEqual(annunciation[0].bookName, "Luke")
        XCTAssertEqual(annunciation[0].chapter, 1)
        XCTAssertEqual(annunciation[0].verses, [26, 27, 28])
        XCTAssertEqual(annunciation[1].verses, [38])

        // Single verse + range
        let nativity = BibleRepository.resolveScriptureSegments(from: "Luke 2:7, 10-11")
        XCTAssertEqual(nativity.count, 2)
        XCTAssertEqual(nativity[0].verses, [7])
        XCTAssertEqual(nativity[1].verses, [10, 11])

        // Multiple individual verses
        let cana = BibleRepository.resolveScriptureSegments(from: "John 2:3, 5, 11")
        XCTAssertEqual(cana.map(\.verses), [[3], [5], [11]])

        // Cross-book semicolon reference
        let scourging = BibleRepository.resolveScriptureSegments(from: "John 19:1; Isaiah 53:4-5")
        XCTAssertEqual(scourging.count, 2)
        XCTAssertEqual(scourging[0].bookName, "John")
        XCTAssertEqual(scourging[0].chapter, 19)
        XCTAssertEqual(scourging[0].verses, [1])
        XCTAssertEqual(scourging[1].bookName, "Isaiah")
        XCTAssertEqual(scourging[1].chapter, 53)
        XCTAssertEqual(scourging[1].verses, [4, 5])
    }

    func testBibleReaderHighlightsFirstSegmentThenAdvancesToNextSegment() throws {
        let schema = Schema([
            BibleBookEntity.self,
            BibleVerseEntity.self,
            BookmarkEntity.self,
            ReadingHistoryEntity.self
        ])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        let context = ModelContext(container)
        let repo = BibleRepository(modelContext: context)

        let segments = BibleRepository.resolveScriptureSegments(from: "Luke 1:26-28, 38")
        let luke = try XCTUnwrap(BibleRepository.allBooks.first { $0.name == "Luke" })
        let vm = BibleReaderViewModel(
            book: luke,
            initialChapter: 1,
            initialSegments: segments,
            initialSegmentIndex: 0,
            repository: repo
        )

        // Initially ONLY the first range (26-28) is highlighted, focused at verse 26
        XCTAssertEqual(vm.targetVerses, Set([26, 27, 28]))
        XCTAssertEqual(vm.focusedTargetVerse, 26)
        XCTAssertEqual(vm.targetVerseRange?.start, 26)
        XCTAssertEqual(vm.targetVerseRange?.end, 28)
        XCTAssertTrue(vm.hasNextTargetVerse())
        XCTAssertFalse(vm.hasPreviousTargetVerse())

        // Tapping Next advances highlight & scroll trigger to verse 38
        let beforeScroll = vm.scrollTriggerCounter
        vm.goToNextTargetVerse()
        XCTAssertEqual(vm.targetVerses, Set([38]))
        XCTAssertEqual(vm.focusedTargetVerse, 38)
        XCTAssertNil(vm.targetVerseRange)
        XCTAssertNotEqual(vm.scrollTriggerCounter, beforeScroll)
        XCTAssertFalse(vm.hasNextTargetVerse())
        XCTAssertTrue(vm.hasPreviousTargetVerse())

        // Tapping Previous returns cleanly to verses 26-28
        vm.goToPreviousTargetVerse()
        XCTAssertEqual(vm.targetVerses, Set([26, 27, 28]))
        XCTAssertEqual(vm.focusedTargetVerse, 26)
    }

    func testCrossBookNextSegmentInvokesPassageSwitchCallback() throws {
        let schema = Schema([
            BibleBookEntity.self,
            BibleVerseEntity.self,
            BookmarkEntity.self,
            ReadingHistoryEntity.self
        ])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        let repo = BibleRepository(modelContext: ModelContext(container))

        let segments = BibleRepository.resolveScriptureSegments(from: "John 19:1; Isaiah 53:4-5")
        let john = try XCTUnwrap(BibleRepository.allBooks.first { $0.name == "John" })
        let vm = BibleReaderViewModel(
            book: john,
            initialChapter: 19,
            initialSegments: segments,
            initialSegmentIndex: 0,
            repository: repo
        )

        var switchedToIndex: Int?
        var switchedSegmentsCount: Int?
        vm.onPassageSwitchNeeded = { allSegments, nextIdx in
            switchedSegmentsCount = allSegments.count
            switchedToIndex = nextIdx
        }

        XCTAssertEqual(vm.targetVerses, Set([1]))
        vm.goToNextTargetVerse()
        XCTAssertEqual(switchedSegmentsCount, 2)
        XCTAssertEqual(switchedToIndex, 1)
    }

    // MARK: - Helpers

    private func makeDate(year: Int, month: Int, day: Int, hour: Int) -> Date {
        let components = DateComponents(year: year, month: month, day: day, hour: hour)
        return Calendar.current.date(from: components) ?? Date()
    }
}
