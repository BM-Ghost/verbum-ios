import SwiftUI

struct PrayerScreen: View {
    @StateObject private var viewModel = PrayerViewModel()
    @ObservedObject private var progressStore = PrayerProgressStore.shared
    @Environment(\.verbumColors) private var colors
    @Environment(\.liturgicalSeason) private var season

    let onSelectPrayer: (Prayer) -> Void

    @State private var searchQuery = ""

    private var isSearching: Bool {
        !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var visibleCategories: [PrayerCategory] {
        if let selected = viewModel.selectedCategory {
            return [selected]
        }
        return viewModel.categories
    }

    private var activeSuggestions: [PrayerRecommendation] {
        if viewModel.selectedCategory == .novena {
            return viewModel.suggestedNovenas
        }
        if viewModel.selectedCategory == nil {
            return viewModel.suggestedPrayers
        }
        return []
    }

    private func filteredPrayers(for category: PrayerCategory) -> [Prayer] {
        let items = viewModel.prayers(for: category)
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return items }
        return items.filter {
            $0.title.localizedCaseInsensitiveContains(q) ||
            $0.text.localizedCaseInsensitiveContains(q) ||
            $0.themes.contains(where: { $0.localizedCaseInsensitiveContains(q) })
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Prayers & Novenas")
                        .font(VerbumTypography.headlineSmall)
                        .foregroundStyle(colors.onSurface)
                    Text("Seasonal devotions, 9-day novenas, rosary & Latin texts")
                        .font(VerbumTypography.bodySmall)
                        .foregroundStyle(colors.onSurfaceVariant)
                }
                Spacer()
                if viewModel.isSyncingOpenFeeds {
                    ProgressView()
                        .controlSize(.small)
                        .tint(colors.primary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, VerbumSpacing.screenPadding)
            .padding(.top, VerbumSpacing.sm)

            // Search bar
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(colors.onSurfaceVariant)
                TextField("Search prayers & novenas…", text: $searchQuery)
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                if !searchQuery.isEmpty {
                    Button { searchQuery = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(colors.onSurfaceVariant)
                    }
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(11)
            .background(
                RoundedRectangle(cornerRadius: VerbumShapes.medium)
                    .fill(colors.surfaceVariant.opacity(0.5))
            )
            .padding(.horizontal, VerbumSpacing.screenPadding)
            .padding(.top, VerbumSpacing.sm)

            // Category filter pills
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    categoryChip(title: "All", isSelected: viewModel.selectedCategory == nil) {
                        withAnimation(.snappy) { viewModel.selectedCategory = nil }
                    }
                    ForEach(viewModel.categories, id: \.self) { category in
                        categoryChip(
                            title: "\(category.emoji) \(category.displayName)",
                            isSelected: viewModel.selectedCategory == category
                        ) {
                            withAnimation(.snappy) { viewModel.selectedCategory = category }
                        }
                    }
                }
                .padding(.horizontal, VerbumSpacing.screenPadding)
                .padding(.vertical, VerbumSpacing.sm)
            }

            Divider()

            switch viewModel.state {
            case .loading:
                VerbumLoadingView(message: "Loading prayers & novenas…")
            case .error(let message):
                VerbumErrorView(message: message) { Task { await viewModel.loadPrayers(season: season) } }
            case .success:
                ScrollView {
                    VStack(alignment: .leading, spacing: VerbumSpacing.lg) {
                        if !isSearching && !activeSuggestions.isEmpty {
                            suggestedSection
                        }

                        ForEach(visibleCategories, id: \.self) { category in
                            let prayers = filteredPrayers(for: category)
                            if !prayers.isEmpty {
                                VStack(alignment: .leading, spacing: VerbumSpacing.sm) {
                                    Text("\(category.emoji) \(category.displayName)")
                                        .font(VerbumTypography.titleMedium)
                                        .foregroundStyle(colors.onSurface)
                                        .padding(.horizontal, VerbumSpacing.screenPadding)

                                    VStack(spacing: VerbumSpacing.xs) {
                                        ForEach(prayers, id: \.id) { prayer in
                                            prayerRow(prayer)
                                        }
                                    }
                                    .padding(.horizontal, VerbumSpacing.screenPadding)
                                }
                            }
                        }

                        Spacer(minLength: VerbumSpacing.xxl + VerbumSpacing.lg)
                    }
                    .padding(.top, VerbumSpacing.md)
                }
                .refreshable {
                    await viewModel.refreshAll(season: season)
                }
            }
        }
        .onAppear {
            viewModel.refreshRecommendations(season: season)
        }
    }

    // MARK: - Suggested For You Section

    private var suggestedSection: some View {
        VStack(alignment: .leading, spacing: VerbumSpacing.sm) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(colors.primary)
                    Text(viewModel.selectedCategory == .novena ? "TIMELY NOVENAS" : "SUGGESTED FOR YOU")
                        .font(VerbumTypography.labelMedium)
                        .tracking(1.4)
                        .foregroundStyle(colors.primary)
                }

                if let summary = viewModel.readingInsightSummary {
                    Text(summary)
                        .font(VerbumTypography.bodySmall)
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(2)
                }
            }
            .padding(.horizontal, VerbumSpacing.screenPadding)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: VerbumSpacing.sm) {
                    ForEach(activeSuggestions) { recommendation in
                        suggestedCard(recommendation)
                    }
                }
                .padding(.horizontal, VerbumSpacing.screenPadding)
            }
        }
    }

    private func suggestedCard(_ recommendation: PrayerRecommendation) -> some View {
        let prayer = recommendation.prayer
        let progress = progressStore.progress(for: prayer.id)

        return Button { onSelectPrayer(prayer) } label: {
            VStack(alignment: .leading, spacing: VerbumSpacing.xs) {
                HStack(spacing: 6) {
                    Text(recommendation.badgeLabel.uppercased())
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(colors.primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(colors.surface.opacity(0.8)))

                    Spacer(minLength: 4)

                    if prayer.isNovena {
                        Text(progress.isInProgress ? "DAY \(progress.nextDayNumber)/9" : "9 DAYS")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(colors.onPrimaryContainer.opacity(0.75))
                    } else {
                        Text(prayer.category.emoji)
                            .font(.system(size: 13))
                    }
                }

                Text(prayer.title)
                    .font(VerbumTypography.titleSmall)
                    .foregroundStyle(colors.onPrimaryContainer)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                Text(recommendation.primaryReason)
                    .font(VerbumTypography.bodySmall)
                    .foregroundStyle(colors.onPrimaryContainer.opacity(0.78))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                Spacer(minLength: 2)

                HStack {
                    Text(prayer.isNovena ? "Open Novena" : "Pray Now")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(colors.primary)
                    Spacer()
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(colors.primary)
                }
            }
            .padding(VerbumSpacing.md)
            .frame(width: 248, height: 150, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 18)
                    .fill(
                        LinearGradient(
                            colors: [colors.primaryContainer, colors.primaryContainer.opacity(0.55)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(colors.primary.opacity(0.14), lineWidth: 1)
            )
            .shadow(color: colors.primary.opacity(0.08), radius: 6, y: 3)
        }
    }

    // MARK: - Prayer List Row

    private func prayerRow(_ prayer: Prayer) -> some View {
        let novenaProgress = progressStore.progress(for: prayer.id)

        return Button { onSelectPrayer(prayer) } label: {
            HStack(spacing: VerbumSpacing.sm) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(prayer.title)
                            .font(VerbumTypography.bodyLarge)
                            .fontWeight(.medium)
                            .foregroundStyle(colors.onSurface)
                            .multilineTextAlignment(.leading)

                        if prayer.isNovena {
                            let pillText = novenaProgress.isInProgress
                                ? "DAY \(novenaProgress.nextDayNumber)/9"
                                : (novenaProgress.isCompleted ? "COMPLETED" : "9 DAYS")
                            Text(pillText)
                                .font(.system(size: 9, weight: .bold))
                                .tracking(0.7)
                                .foregroundStyle(colors.onPrimary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(colors.primary))
                        } else if prayer.isScripturalRosary {
                            Text("SCRIPTURAL")
                                .font(.system(size: 9, weight: .bold))
                                .tracking(0.7)
                                .foregroundStyle(colors.primary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(colors.primary.opacity(0.12)))
                        } else if prayer.latinText != nil {
                            Text("LATIN")
                                .font(.system(size: 9, weight: .bold))
                                .tracking(0.8)
                                .foregroundStyle(colors.primary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    Capsule().fill(colors.primary.opacity(0.12))
                                )
                        }

                        if let source = prayer.source, source != "Traditional" {
                            Text(source.uppercased())
                                .font(.system(size: 8, weight: .semibold))
                                .tracking(0.6)
                                .foregroundStyle(colors.onSurfaceVariant)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(
                                    Capsule().fill(colors.surfaceVariant.opacity(0.7))
                                )
                        }
                    }

                    Text(prayer.text.replacingOccurrences(of: "\n", with: " "))
                        .font(VerbumTypography.bodySmall)
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(colors.onSurfaceVariant.opacity(0.5))
            }
            .padding(VerbumSpacing.md)
            .background(
                RoundedRectangle(cornerRadius: VerbumShapes.medium)
                    .fill(colors.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: VerbumShapes.medium)
                    .stroke(colors.onSurfaceVariant.opacity(0.08), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.03), radius: 3, y: 1)
        }
    }

    private func categoryChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(VerbumTypography.labelMedium)
                .foregroundStyle(isSelected ? colors.onPrimary : colors.onSurface)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    Capsule().fill(isSelected ? colors.primary : colors.surfaceVariant.opacity(0.65))
                )
        }
    }
}
