import SwiftUI
import SwiftData

@main
struct VerbumApp: App {
    @StateObject private var seasonalState = SeasonalState()
    @Environment(\.scenePhase) private var scenePhase
    private let bibleRepository = BibleRepository(modelContext: VerbumDatabase.modelContainer.mainContext)
    private let prayerRepository = PrayerRepository(modelContext: VerbumDatabase.modelContainer.mainContext)

    var body: some Scene {
        WindowGroup {
            RootThemedView()
                .environmentObject(seasonalState)
                .task(priority: .utility) {
                    // Seed once if needed and quietly maintain a 30-day offline horizon via delta sync
                    await OfflineSyncCoordinator.shared.syncIfNeeded(
                        bibleRepository: bibleRepository,
                        prayerRepository: prayerRepository
                    )
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        Task(priority: .utility) {
                            await OfflineSyncCoordinator.shared.syncIfNeeded(
                                bibleRepository: bibleRepository,
                                prayerRepository: prayerRepository
                            )
                        }
                    }
                }
        }
    }
}

private struct RootThemedView: View {
    @EnvironmentObject private var seasonalState: SeasonalState
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let scheme = LiturgicalThemeEngine.colorScheme(for: seasonalState.currentSeason, isDark: colorScheme == .dark)
        VerbumNavigation()
            .environment(\.liturgicalSeason, seasonalState.currentSeason)
            .environment(\.verbumColors, scheme)
            .tint(scheme.primary)
    }
}
