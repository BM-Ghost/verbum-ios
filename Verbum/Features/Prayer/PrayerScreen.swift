import SwiftUI

struct PrayerScreen: View {
    @StateObject private var viewModel = PrayerViewModel()
    @Environment(\.verbumColors) private var colors
    @Environment(\.liturgicalSeason) private var season

    let onSelectPrayer: (Prayer) -> Void

    @State private var searchQuery = ""

    private var visibleCategories: [PrayerCategory] {
        if let selected = viewModel.selectedCategory {
            return [selected]
        }
        return viewModel.categories
    }

    private func filteredPrayers(for category: PrayerCategory) -> [Prayer] {
        let items = viewModel.prayers(for: category)
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return items }
        return items.filter {
            $0.title.localizedCaseInsensitiveContains(q) ||
            $0.text.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            VStack(alignment: .leading, spacing: 2) {
                Text("Prayers")
                    .font(VerbumTypography.headlineSmall)
                    .foregroundStyle(colors.onSurface)
                Text("Catholic devotions, rosary, and traditional Latin texts")
                    .font(VerbumTypography.bodySmall)
                    .foregroundStyle(colors.onSurfaceVariant)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, VerbumSpacing.screenPadding)
            .padding(.top, VerbumSpacing.sm)

            // Search bar
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(colors.onSurfaceVariant)
                TextField("Search prayers…", text: $searchQuery)
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                if !searchQuery.isEmpty {
                    Button { searchQuery = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(colors.onSurfaceVariant)
                    }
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
                VerbumLoadingView(message: "Loading prayers…")
            case .error(let message):
                VerbumErrorView(message: message) { Task { await viewModel.loadPrayers() } }
            case .success:
                ScrollView {
                    VStack(alignment: .leading, spacing: VerbumSpacing.lg) {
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
                                            Button { onSelectPrayer(prayer) } label: {
                                                HStack(spacing: VerbumSpacing.sm) {
                                                    VStack(alignment: .leading, spacing: 4) {
                                                        HStack(spacing: 6) {
                                                            Text(prayer.title)
                                                                .font(VerbumTypography.bodyLarge)
                                                                .fontWeight(.medium)
                                                                .foregroundStyle(colors.onSurface)
                                                            if prayer.latinText != nil {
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
                                    }
                                    .padding(.horizontal, VerbumSpacing.screenPadding)
                                }
                            }
                        }

                        Spacer(minLength: VerbumSpacing.xxl + VerbumSpacing.lg)
                    }
                    .padding(.top, VerbumSpacing.md)
                }
            }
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
