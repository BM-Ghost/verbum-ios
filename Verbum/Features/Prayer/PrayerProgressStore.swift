import Foundation

struct NovenaProgress: Codable, Hashable, Sendable {
    var completedDays: Set<Int>
    var lastUpdated: Date

    var isInProgress: Bool {
        !completedDays.isEmpty && completedDays.count < 9
    }

    var isCompleted: Bool {
        completedDays.count >= 9
    }

    var nextDayNumber: Int {
        for day in 1...9 where !completedDays.contains(day) {
            return day
        }
        return 9
    }
}

struct PrayerEngagementEntry: Codable, Hashable, Sendable {
    let prayerId: String
    var lastPrayedAt: Date
    var totalCount: Int
}

/// Lightweight local store tracking novena day progress and prayer engagement history.
/// Stored in UserDefaults so UI state updates instantly and feeds into `PrayerRelevanceEngine`.
@MainActor
final class PrayerProgressStore: ObservableObject {

    static let shared = PrayerProgressStore()

    @Published private(set) var novenaProgress: [String: NovenaProgress] = [:]
    @Published private(set) var engagementHistory: [String: PrayerEngagementEntry] = [:]

    private let defaults: UserDefaults
    private let novenaKey = "verbum_novena_progress_v1"
    private let engagementKey = "verbum_prayer_engagement_v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        load()
    }

    // MARK: - Novena Progress

    func progress(for novenaId: String) -> NovenaProgress {
        novenaProgress[novenaId] ?? NovenaProgress(completedDays: [], lastUpdated: .distantPast)
    }

    func toggleNovenaDay(_ dayNumber: Int, for novenaId: String, now: Date = Date()) {
        guard (1...9).contains(dayNumber) else { return }
        var current = novenaProgress[novenaId] ?? NovenaProgress(completedDays: [], lastUpdated: now)
        if current.completedDays.contains(dayNumber) {
            current.completedDays.remove(dayNumber)
        } else {
            current.completedDays.insert(dayNumber)
        }
        current.lastUpdated = now
        if current.completedDays.isEmpty {
            novenaProgress.removeValue(forKey: novenaId)
        } else {
            novenaProgress[novenaId] = current
        }
        saveNovenaProgress()
        recordPrayerOpened(prayerId: novenaId, now: now)
    }

    func resetNovena(_ novenaId: String) {
        novenaProgress.removeValue(forKey: novenaId)
        saveNovenaProgress()
    }

    var activeNovenaIds: Set<String> {
        Set(novenaProgress.compactMap { id, progress in
            progress.isInProgress ? id : nil
        })
    }

    // MARK: - Prayer Engagement

    func recordPrayerOpened(prayerId: String, now: Date = Date()) {
        var entry = engagementHistory[prayerId] ?? PrayerEngagementEntry(
            prayerId: prayerId,
            lastPrayedAt: now,
            totalCount: 0
        )
        entry.lastPrayedAt = now
        entry.totalCount += 1
        engagementHistory[prayerId] = entry
        saveEngagement()
    }

    func hasPrayedToday(_ prayerId: String, now: Date = Date()) -> Bool {
        guard let entry = engagementHistory[prayerId] else { return false }
        return Calendar.current.isDate(entry.lastPrayedAt, inSameDayAs: now)
    }

    // MARK: - Persistence

    private func load() {
        if let data = defaults.data(forKey: novenaKey),
           let decoded = try? JSONDecoder().decode([String: NovenaProgress].self, from: data) {
            novenaProgress = decoded
        }
        if let data = defaults.data(forKey: engagementKey),
           let decoded = try? JSONDecoder().decode([String: PrayerEngagementEntry].self, from: data) {
            engagementHistory = decoded
        }
    }

    private func saveNovenaProgress() {
        if let data = try? JSONEncoder().encode(novenaProgress) {
            defaults.set(data, forKey: novenaKey)
        }
    }

    private func saveEngagement() {
        if let data = try? JSONEncoder().encode(engagementHistory) {
            defaults.set(data, forKey: engagementKey)
        }
    }
}
