import CryptoKit
import Foundation

/// Deterministic SHA-256 content hashing (stable across app launches, unlike Swift's randomized `String.hash`).
enum ContentHash {
    static func sha256Hex(_ data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func sha256Hex(_ string: String) -> String {
        sha256Hex(Data(string.utf8))
    }
}

/// Persistent sync metadata for a single cached remote resource (e.g., a LitCal year,
/// an open-source prayer feed, a daily Mass date, or online Bible CSV).
struct ResourceSyncMetadata: Codable, Hashable, Sendable {
    var etag: String?
    var lastModified: String?
    var contentSha256: String
    var lastCheckedAt: Date
    var lastUpdatedAt: Date

    func needsOnlineCheck(interval: TimeInterval, now: Date = Date()) -> Bool {
        now.timeIntervalSince(lastCheckedAt) >= interval
    }
}

/// Result of a conditional HTTP sync check (`If-None-Match` / `If-Modified-Since` + SHA-256 diff).
enum ConditionalFetchOutcome: Sendable {
    /// Upstream returned HTTP 304 OR identical SHA-256 bytes — do NOT overwrite local cache.
    case notModified(etag: String?, lastModified: String?)
    /// Upstream returned genuinely different bytes — update local cache atomically.
    case updated(data: Data, sha256: String, etag: String?, lastModified: String?)
    /// Network unavailable, timeout, or non-2xx/304 status — keep existing offline cache intact.
    case unavailable(statusCode: Int?)
}

/// Shared persistent offline storage paths in `Library/Application Support/VerbumOfflineCache/`
/// (excluded from iCloud backup, never purged like `Library/Caches/` under low-disk pressure).
enum OfflineStoragePaths {
    static func persistentDirectory(named subfolder: String) -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        var dir = appSupport
            .appendingPathComponent("VerbumOfflineCache", isDirectory: true)
            .appendingPathComponent(subfolder, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? dir.setResourceValues(values)
        return dir
    }

    static func legacyCachesDirectory(named subfolder: String) -> URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return caches.appendingPathComponent(subfolder, isDirectory: true)
    }
}

/// Thread-safe persistent metadata registry tracking ETags, Last-Modified headers, SHA-256 content hashes,
/// and last-checked timestamps so online sync only overwrites local storage when upstream content actually changed.
actor SyncMetadataStore {

    static let shared = SyncMetadataStore()

    private let fileURL: URL
    private var entries: [String: ResourceSyncMetadata] = [:]
    private var isLoaded = false

    init(directory: URL? = nil) {
        let dir = directory ?? OfflineStoragePaths.persistentDirectory(named: "SyncMeta")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("sync_metadata_v1.json")
    }

    func metadata(for key: String) -> ResourceSyncMetadata? {
        ensureLoaded()
        return entries[key]
    }

    func recordCheckedUnchanged(
        for key: String,
        etag: String? = nil,
        lastModified: String? = nil,
        now: Date = Date()
    ) {
        ensureLoaded()
        guard var current = entries[key] else { return }
        if let etag, !etag.isEmpty { current.etag = etag }
        if let lastModified, !lastModified.isEmpty { current.lastModified = lastModified }
        current.lastCheckedAt = now
        entries[key] = current
        persist()
    }

    func recordUpdated(
        for key: String,
        sha256: String,
        etag: String? = nil,
        lastModified: String? = nil,
        now: Date = Date()
    ) {
        ensureLoaded()
        entries[key] = ResourceSyncMetadata(
            etag: etag,
            lastModified: lastModified,
            contentSha256: sha256,
            lastCheckedAt: now,
            lastUpdatedAt: now
        )
        persist()
    }

    func remove(for key: String) {
        ensureLoaded()
        entries.removeValue(forKey: key)
        persist()
    }

    private func ensureLoaded() {
        guard !isLoaded else { return }
        isLoaded = true
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([String: ResourceSyncMetadata].self, from: data) else {
            return
        }
        entries = decoded
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}

/// Performs conditional HTTP GET requests using stored `ETag` / `Last-Modified` headers
/// and verifies deterministic SHA-256 content hashes before signalling an update.
enum ConditionalHTTPFetcher {
    static func fetch(
        url: URL,
        accept: String,
        extraHeaders: [String: String] = [:],
        existingMetadata: ResourceSyncMetadata?,
        session: URLSession
    ) async -> ConditionalFetchOutcome {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue(accept, forHTTPHeaderField: "Accept")
        for (header, value) in extraHeaders {
            request.setValue(value, forHTTPHeaderField: header)
        }
        if let etag = existingMetadata?.etag, !etag.isEmpty {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        if let lastModified = existingMetadata?.lastModified, !lastModified.isEmpty {
            request.setValue(lastModified, forHTTPHeaderField: "If-Modified-Since")
        }

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .unavailable(statusCode: nil)
            }
            let newEtag = http.value(forHTTPHeaderField: "ETag")
            let newLastModified = http.value(forHTTPHeaderField: "Last-Modified")

            if http.statusCode == 304 {
                return .notModified(etag: newEtag, lastModified: newLastModified)
            }
            guard (200...299).contains(http.statusCode) else {
                return .unavailable(statusCode: http.statusCode)
            }

            let sha = ContentHash.sha256Hex(data)
            if let existingSha = existingMetadata?.contentSha256, existingSha == sha {
                return .notModified(etag: newEtag, lastModified: newLastModified)
            }
            return .updated(data: data, sha256: sha, etag: newEtag, lastModified: newLastModified)
        } catch {
            return .unavailable(statusCode: nil)
        }
    }
}
