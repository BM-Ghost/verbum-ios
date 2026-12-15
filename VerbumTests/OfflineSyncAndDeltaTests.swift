import Foundation
import SwiftData
import XCTest
@testable import Verbum

// MARK: - Deterministic URLProtocol Stub for Offline & Delta Sync Tests

private final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    struct StubResponse {
        let statusCode: Int
        let headers: [String: String]
        let data: Data
    }

    nonisolated(unsafe) static var handler: ((URLRequest) throws -> StubResponse)?
    nonisolated(unsafe) static var recordedRequests: [URLRequest] = []
    private static let lock = NSLock()

    static func reset() {
        lock.lock()
        handler = nil
        recordedRequests = []
        lock.unlock()
    }

    static func requestCount() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return recordedRequests.count
    }

    static func lastRequest() -> URLRequest? {
        lock.lock()
        defer { lock.unlock() }
        return recordedRequests.last
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lock.lock()
        Self.recordedRequests.append(request)
        let currentHandler = Self.handler
        Self.lock.unlock()

        guard let currentHandler else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }

        do {
            let stub = try currentHandler(request)
            let url = request.url ?? URL(string: "https://example.org")!
            let httpResponse = HTTPURLResponse(
                url: url,
                statusCode: stub.statusCode,
                httpVersion: "HTTP/1.1",
                headerFields: stub.headers
            )!
            client?.urlProtocol(self, didReceive: httpResponse, cacheStoragePolicy: .notAllowed)
            if !stub.data.isEmpty {
                client?.urlProtocol(self, didLoad: stub.data)
            }
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

// MARK: - Tests

final class OfflineSyncAndDeltaTests: XCTestCase {

    private var tempDir: URL!
    private var stubSession: URLSession!

    override func setUp() {
        super.setUp()
        StubURLProtocol.reset()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("VerbumOfflineTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        stubSession = URLSession(configuration: config)
    }

    override func tearDown() {
        StubURLProtocol.reset()
        try? FileManager.default.removeItem(at: tempDir)
        super.tearDown()
    }

    // MARK: - 1. Deterministic SHA-256 & SyncMetadataStore

    func testContentHashIsDeterministic() {
        let h1 = ContentHash.sha256Hex("hello world")
        let h2 = ContentHash.sha256Hex("hello world")
        XCTAssertEqual(h1, h2)
        XCTAssertEqual(h1, "b94d27b9934d3e08a52e52d7da7dabfac484efe37a5380ee9088f7ace2efcde9")
        XCTAssertNotEqual(h1, ContentHash.sha256Hex("hello world!"))
    }

    func testSyncMetadataStorePersistsAcrossInstancesAndRespects30DayInterval() async {
        let metaDir = tempDir.appendingPathComponent("Meta", isDirectory: true)
        let store1 = SyncMetadataStore(directory: metaDir)
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)

        await store1.recordUpdated(
            for: "litcal_2026",
            sha256: "abc123",
            etag: "\"v1\"",
            lastModified: "Mon, 01 Jan 2026 00:00:00 GMT",
            now: t0
        )

        // Fresh store pointing at same directory loads persisted metadata
        let store2 = SyncMetadataStore(directory: metaDir)
        let loaded = await store2.metadata(for: "litcal_2026")
        XCTAssertEqual(loaded?.contentSha256, "abc123")
        XCTAssertEqual(loaded?.etag, "\"v1\"")

        let thirtyDays: TimeInterval = 30 * 24 * 60 * 60
        XCTAssertFalse(loaded!.needsOnlineCheck(interval: thirtyDays, now: t0.addingTimeInterval(29 * 86_400)))
        XCTAssertTrue(loaded!.needsOnlineCheck(interval: thirtyDays, now: t0.addingTimeInterval(31 * 86_400)))

        // Marking unchanged advances lastCheckedAt without changing lastUpdatedAt
        let t1 = t0.addingTimeInterval(31 * 86_400)
        await store2.recordCheckedUnchanged(for: "litcal_2026", etag: "\"v1\"", now: t1)
        let updated = await store2.metadata(for: "litcal_2026")
        XCTAssertEqual(updated?.lastUpdatedAt, t0)
        XCTAssertEqual(updated?.lastCheckedAt, t1)
        XCTAssertFalse(updated!.needsOnlineCheck(interval: thirtyDays, now: t1.addingTimeInterval(10 * 86_400)))
    }

    // MARK: - 2. ConditionalHTTPFetcher (304, Identical SHA-256, Changed SHA-256, Offline)

    func testConditionalFetcherHandles304IdenticalAndChangedResponses() async {
        let url = URL(string: "https://example.org/resource.json")!
        let initialBytes = Data("{\"version\":1}".utf8)
        let initialSha = ContentHash.sha256Hex(initialBytes)
        let meta = ResourceSyncMetadata(
            etag: "\"etag-1\"",
            lastModified: "Tue, 02 Jan 2026 00:00:00 GMT",
            contentSha256: initialSha,
            lastCheckedAt: Date(),
            lastUpdatedAt: Date()
        )

        // Case A: 304 Not Modified
        StubURLProtocol.handler = { req in
            XCTAssertEqual(req.value(forHTTPHeaderField: "If-None-Match"), "\"etag-1\"")
            XCTAssertEqual(req.value(forHTTPHeaderField: "If-Modified-Since"), "Tue, 02 Jan 2026 00:00:00 GMT")
            return .init(statusCode: 304, headers: ["ETag": "\"etag-1\""], data: Data())
        }
        let outcome304 = await ConditionalHTTPFetcher.fetch(url: url, accept: "application/json", existingMetadata: meta, session: stubSession)
        if case .notModified = outcome304 {
            // expected
        } else {
            XCTFail("Expected .notModified on HTTP 304, got \(outcome304)")
        }

        // Case B: 200 OK with identical bytes -> still .notModified (no overwrite!)
        StubURLProtocol.handler = { _ in
            .init(statusCode: 200, headers: ["ETag": "\"etag-1b\""], data: initialBytes)
        }
        let outcomeSame = await ConditionalHTTPFetcher.fetch(url: url, accept: "application/json", existingMetadata: meta, session: stubSession)
        if case .notModified(let newEtag, _) = outcomeSame {
            XCTAssertEqual(newEtag, "\"etag-1b\"")
        } else {
            XCTFail("Expected .notModified on identical SHA-256 bytes, got \(outcomeSame)")
        }

        // Case C: 200 OK with genuinely changed bytes -> .updated
        let changedBytes = Data("{\"version\":2}".utf8)
        StubURLProtocol.handler = { _ in
            .init(statusCode: 200, headers: ["ETag": "\"etag-2\""], data: changedBytes)
        }
        let outcomeChanged = await ConditionalHTTPFetcher.fetch(url: url, accept: "application/json", existingMetadata: meta, session: stubSession)
        if case .updated(let data, let sha, let etag, _) = outcomeChanged {
            XCTAssertEqual(data, changedBytes)
            XCTAssertEqual(sha, ContentHash.sha256Hex(changedBytes))
            XCTAssertEqual(etag, "\"etag-2\"")
        } else {
            XCTFail("Expected .updated on changed bytes, got \(outcomeChanged)")
        }

        // Case D: Offline network error -> .unavailable
        StubURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        let outcomeOffline = await ConditionalHTTPFetcher.fetch(url: url, accept: "application/json", existingMetadata: meta, session: stubSession)
        if case .unavailable = outcomeOffline {
            // expected
        } else {
            XCTFail("Expected .unavailable when offline, got \(outcomeOffline)")
        }
    }

    // MARK: - 3. OpenPrayerFeedService Offline Retention & No-Overwrite Delta Sync

    func testOpenPrayerFeedSurvivesOfflineForOver30DaysAndOnlyWritesOnChange() async {
        let feedDir = tempDir.appendingPathComponent("OpenPrayerFeeds", isDirectory: true)
        let metaStore = SyncMetadataStore(directory: tempDir.appendingPathComponent("MetaPrayers", isDirectory: true))
        let source = OpenPrayerFeedSource(
            id: "test_feed",
            displayName: "Test Feed",
            url: URL(string: "https://example.org/prayers.json")!,
            format: .openPrayers
        )
        let v1JSON = Data("""
        [
          { "title": "Anima Christi", "text": "Soul of Christ, sanctify me.", "category": "Devotions" }
        ]
        """.utf8)
        let v2JSON = Data("""
        [
          { "title": "Anima Christi", "text": "Soul of Christ, sanctify me. Body of Christ, save me.", "category": "Devotions" }
        ]
        """.utf8)

        // 1. First sync online populates durable disk cache
        StubURLProtocol.handler = { _ in
            .init(statusCode: 200, headers: ["ETag": "\"p-v1\""], data: v1JSON)
        }
        let service1 = OpenPrayerFeedService(session: stubSession, cacheDirectory: feedDir, metadataStore: metaStore)
        let synced1 = await service1.fetchSupplementaryPrayers(sources: [source], forceRefresh: false)
        XCTAssertEqual(synced1.count, 1)
        XCTAssertEqual(synced1.first?.title, "Anima Christi")

        // Backdate lastCheckedAt to 45 days ago to simulate >1 month offline
        let oldDate = Date().addingTimeInterval(-45 * 86_400)
        await metaStore.recordUpdated(
            for: "prayer_feed_test_feed",
            sha256: ContentHash.sha256Hex(v1JSON),
            etag: "\"p-v1\"",
            now: oldDate
        )

        // 2. Completely offline (network throws) after 45 days -> MUST still serve cached prayer!
        StubURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        let serviceOffline = OpenPrayerFeedService(session: stubSession, cacheDirectory: feedDir, metadataStore: metaStore)
        let cachedOnly = await serviceOffline.loadCachedPrayers(sources: [source])
        XCTAssertEqual(cachedOnly.count, 1)
        let offlineFetch = await serviceOffline.fetchSupplementaryPrayers(sources: [source], forceRefresh: false)
        XCTAssertEqual(offlineFetch.count, 1)
        XCTAssertEqual(offlineFetch.first?.text, "Soul of Christ, sanctify me.")

        // 3. Back online with HTTP 304 -> disk file is NOT overwritten
        let diskFile = feedDir.appendingPathComponent("test_feed.json")
        let modDateBefore = (try? FileManager.default.attributesOfItem(atPath: diskFile.path)[.modificationDate] as? Date)
        StubURLProtocol.handler = { _ in
            .init(statusCode: 304, headers: ["ETag": "\"p-v1\""], data: Data())
        }
        let unchangedFetch = await serviceOffline.fetchSupplementaryPrayers(sources: [source], forceRefresh: true)
        XCTAssertEqual(unchangedFetch.count, 1)
        let modDateAfter304 = (try? FileManager.default.attributesOfItem(atPath: diskFile.path)[.modificationDate] as? Date)
        XCTAssertEqual(modDateBefore, modDateAfter304)

        // 4. Upstream genuinely changes -> disk file & memory update to v2
        StubURLProtocol.handler = { _ in
            .init(statusCode: 200, headers: ["ETag": "\"p-v2\""], data: v2JSON)
        }
        let updatedFetch = await serviceOffline.fetchSupplementaryPrayers(sources: [source], forceRefresh: true)
        XCTAssertEqual(updatedFetch.first?.text, "Soul of Christ, sanctify me. Body of Christ, save me.")
    }

    // MARK: - 4. MissalRepository 30+ Day Offline Horizon & Delta-Only Sync

    @MainActor
    func testMissalRepository30DayHorizonSkipsUnchangedAndUpdatesOnDelta() async throws {
        let schema = Schema([MissalReadingEntity.self])
        let modelConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [modelConfig])

        let metaStore = SyncMetadataStore(directory: tempDir.appendingPathComponent("MetaMissal", isDirectory: true))
        let calDir = tempDir.appendingPathComponent("LitCal", isDirectory: true)
        let missalDir = tempDir.appendingPathComponent("MissalDays", isDirectory: true)

        let calendarService = LiturgicalCalendarService(session: stubSession, storageDirectory: calDir, metadataStore: metaStore)
        let readingsService = DailyReadingsService(session: stubSession)
        let repo = MissalRepository(
            apiClient: nil,
            modelContext: container.mainContext,
            readingsService: readingsService,
            calendarService: calendarService,
            metadataStore: metaStore,
            dayStorageDirectory: missalDir
        )

        var version = 1
        StubURLProtocol.handler = { req in
            let urlStr = req.url?.absoluteString ?? ""
            if urlStr.contains("litcal.johnromanodorazio.com") {
                // Minimal valid LitCal v5 JSON
                let litcal = Data("""
                { "litcal": [] }
                """.utf8)
                return .init(statusCode: 200, headers: ["ETag": "\"litcal-1\""], data: litcal)
            }
            // Evangelizo Reader v2 XML
            let xml = Self.sampleEvangelizoXML(gospelSuffix: version == 1 ? "Initial Gospel text." : "Updated Gospel text v2.")
            return .init(statusCode: 200, headers: ["ETag": "\"ev-v\(version)\""], data: Data(xml.utf8))
        }

        let today = Calendar.current.startOfDay(for: Date())

        // 1. Initial sync fills 32 days (today - 1 through today + 30)
        let summary1 = await repo.syncOfflineHorizon(around: today, daysAhead: 30, daysBehind: 1)
        XCTAssertEqual(summary1.fetchedNew, 32)
        XCTAssertEqual(summary1.updatedChanged, 0)
        XCTAssertGreaterThanOrEqual(summary1.cachedHorizonDays, 31)

        // 2. Second sync immediately after skips ALL 32 cached dates without overwriting
        let requestsBeforeSecondSync = StubURLProtocol.requestCount()
        let summary2 = await repo.syncOfflineHorizon(around: today, daysAhead: 30, daysBehind: 1)
        XCTAssertEqual(summary2.fetchedNew, 0)
        XCTAssertEqual(summary2.updatedChanged, 0)
        XCTAssertEqual(summary2.skippedUnchanged, 32)
        XCTAssertEqual(StubURLProtocol.requestCount(), requestsBeforeSecondSync)

        // 3. Offline read of today + 25 days serves full readings AND Patristic commentary with zero network!
        StubURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        let futureDate = Calendar.current.date(byAdding: .day, value: 25, to: today)!
        let offlineDay = await repo.fetchDailyReadings(for: futureDate, forceRefresh: false)
        XCTAssertFalse(offlineDay.readings.isEmpty)
        XCTAssertEqual(offlineDay.commentary?.author, "Saint Augustine")
        XCTAssertNil(offlineDay.notice)

        // 4. Force refresh online with identical content -> keeps data intact, does NOT overwrite
        let todayKey = LiturgicalCalendarService.dateKey(for: today)
        let todayFile = missalDir.appendingPathComponent("\(todayKey).json")
        let todayModBefore = (try? FileManager.default.attributesOfItem(atPath: todayFile.path)[.modificationDate] as? Date)

        StubURLProtocol.handler = { req in
            let urlStr = req.url?.absoluteString ?? ""
            if urlStr.contains("litcal.johnromanodorazio.com") {
                return .init(statusCode: 304, headers: [:], data: Data())
            }
            let xml = Self.sampleEvangelizoXML(gospelSuffix: "Initial Gospel text.")
            return .init(statusCode: 200, headers: ["ETag": "\"ev-v1\""], data: Data(xml.utf8))
        }
        _ = await repo.fetchDailyReadings(for: today, forceRefresh: true)
        let todayModAfterUnchanged = (try? FileManager.default.attributesOfItem(atPath: todayFile.path)[.modificationDate] as? Date)
        XCTAssertEqual(todayModBefore, todayModAfterUnchanged)

        // 5. Upstream genuinely updates Gospel text -> delta sync updates disk & memory
        version = 2
        StubURLProtocol.handler = { req in
            let urlStr = req.url?.absoluteString ?? ""
            if urlStr.contains("litcal.johnromanodorazio.com") {
                return .init(statusCode: 304, headers: [:], data: Data())
            }
            let xml = Self.sampleEvangelizoXML(gospelSuffix: "Updated Gospel text v2.")
            return .init(statusCode: 200, headers: ["ETag": "\"ev-v2\""], data: Data(xml.utf8))
        }
        let updatedDay = await repo.fetchDailyReadings(for: today, forceRefresh: true)
        XCTAssertTrue(updatedDay.readings.contains(where: { $0.text.contains("Updated Gospel text v2.") }))
    }

    private static func sampleEvangelizoXML(gospelSuffix: String) -> String {
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <evangelizo>
          <liturgic_t>Feria</liturgic_t>
          <saint>St. Benedict</saint>
          <reading_text1_st>Genesis 1:1-5</reading_text1_st>
          <reading_text1_lt>Book of Genesis 1:1-5</reading_text1_lt>
          <reading_text1>In the beginning God created heaven and earth, and the earth was void and empty.</reading_text1>
          <reading_text2_st>Psalm 23:1-3</reading_text2_st>
          <reading_text2_lt>Psalms 23:1-3</reading_text2_lt>
          <reading_text2>The Lord is my shepherd; I shall not want. He maketh me to lie down in green pastures.</reading_text2>
          <reading_gospel_st>John 1:1-5</reading_gospel_st>
          <reading_gospel_lt>Holy Gospel of Jesus Christ according to Saint John 1:1-5</reading_gospel_lt>
          <reading_gospel>In the beginning was the Word, and the Word was with God. \(gospelSuffix)</reading_gospel>
          <comment_t>On the Eternal Word</comment_t>
          <comment_a>Saint Augustine</comment_a>
          <comment>Lift up your hearts to the eternal Word of God who became flesh for our salvation.</comment>
        </evangelizo>
        """
    }
}
