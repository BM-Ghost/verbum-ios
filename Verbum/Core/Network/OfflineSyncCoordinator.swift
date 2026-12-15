import Foundation

/// Coordinates background offline-first delta synchronization across the whole app:
/// - Ensures local bundled Bible & Prayer assets are seeded once (never re-seeding or overwriting)
/// - Keeps LitCal v5 cached for the full civil year (+ next year near year-end) via ETag + SHA-256
/// - Maintains a rolling 31-day offline horizon of real Mass readings + Patristic Reflections (`today - 1 ... today + 30`)
/// - Syncs open-source prayer feeds on a 30-day cadence via ETag + SHA-256 without overwriting unchanged feeds
///
/// Throttled to at most once every 12 hours unless explicitly triggered, and silently exits if offline.
@MainActor
final class OfflineSyncCoordinator {

    static let shared = OfflineSyncCoordinator()

    private let lastSyncKey = "verbum_last_offline_horizon_sync_v1"
    private let minBackgroundSyncInterval: TimeInterval = 12 * 60 * 60
    private var activeTask: Task<Void, Never>?

    func syncIfNeeded(
        bibleRepository: BibleRepository,
        prayerRepository: PrayerRepository,
        missalRepository: MissalRepository = .shared,
        force: Bool = false
    ) async {
        if let activeTask {
            await activeTask.value
            return
        }

        let task = Task(priority: .utility) {
            // 1. Ensure bundled Bible & Prayers are seeded once (instant no-op on subsequent launches)
            async let bibleSeed: Void = bibleRepository.ensureSeeded()
            async let prayerSeed: Void = prayerRepository.ensureSeeded()
            _ = await (bibleSeed, prayerSeed)

            // 2. Check whether background online sync is needed (either >12h elapsed OR <25 days cached ahead)
            let lastSync = UserDefaults.standard.object(forKey: self.lastSyncKey) as? Date
            let isDue = force
                || lastSync == nil
                || Date().timeIntervalSince(lastSync ?? .distantPast) >= self.minBackgroundSyncInterval
                || missalRepository.cachedHorizonDayCount(daysAhead: 30) < 25

            guard isDue else { return }

            // 3. Delta-sync 30-day Mass readings + LitCal v5 + Open-Source Prayers in parallel
            async let missalSync = missalRepository.syncOfflineHorizon(daysAhead: 30, daysBehind: 1)
            async let prayerFeedSync: Void = prayerRepository.syncOpenSourceFeeds(forceRefresh: false)
            _ = await (missalSync, prayerFeedSync)

            UserDefaults.standard.set(Date(), forKey: self.lastSyncKey)
        }

        activeTask = task
        await task.value
        activeTask = nil
    }
}
