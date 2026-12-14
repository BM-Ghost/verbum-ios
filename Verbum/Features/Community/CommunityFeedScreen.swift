import SwiftUI

struct CommunityFeedScreen: View {
    @ObservedObject var viewModel: CommunityViewModel
    @Environment(\.verbumColors) private var colors
    @Environment(\.liturgicalSeason) private var season

    let onCreatePost: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: VerbumSpacing.xl) {
                // Header
                VStack(alignment: .leading, spacing: 2) {
                    Text("Community")
                        .font(VerbumTypography.headlineSmall)
                        .foregroundStyle(colors.onSurface)
                    Text("Fellowship in Sacred Scripture")
                        .font(VerbumTypography.bodySmall)
                        .foregroundStyle(colors.onSurfaceVariant)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, VerbumSpacing.screenPadding)
                .padding(.top, VerbumSpacing.sm)

                // Hero Coming Soon card
                VStack(spacing: VerbumSpacing.md) {
                    ZStack {
                        Circle()
                            .fill(colors.primary.opacity(0.14))
                            .frame(width: 84, height: 84)
                        Circle()
                            .fill(colors.primary.opacity(0.1))
                            .frame(width: 64, height: 64)
                        Image(systemName: "person.3.fill")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(colors.primary)
                    }

                    Text("COMING SOON")
                        .font(VerbumTypography.labelMedium)
                        .tracking(2.0)
                        .foregroundStyle(colors.onPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(colors.primary))

                    Text("Catholic Community")
                        .font(ScriptureTypography.bookTitle)
                        .foregroundStyle(colors.onPrimaryContainer)

                    Text("We're building a reverent space to share daily reflections, pray for one another's intentions, and study Scripture together.")
                        .font(VerbumTypography.bodyMedium)
                        .foregroundStyle(colors.onPrimaryContainer.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                }
                .padding(VerbumSpacing.xl)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 24)
                        .fill(
                            RadialGradient(
                                colors: [colors.primary.opacity(0.16), colors.primaryContainer, colors.surface],
                                center: UnitPoint(x: 0.5, y: 0.1),
                                startRadius: 0,
                                endRadius: 340
                            )
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 24)
                        .stroke(colors.primary.opacity(0.12), lineWidth: 1)
                )
                .shadow(color: colors.primary.opacity(0.08), radius: 10, y: 5)
                .padding(.horizontal, VerbumSpacing.screenPadding)

                // Upcoming highlights preview
                VStack(alignment: .leading, spacing: VerbumSpacing.sm) {
                    Text("WHAT'S COMING")
                        .font(VerbumTypography.labelMedium)
                        .tracking(1.4)
                        .foregroundStyle(colors.onSurfaceVariant)
                        .padding(.horizontal, VerbumSpacing.screenPadding)

                    VStack(spacing: VerbumSpacing.sm) {
                        previewRow(
                            icon: "quote.bubble.fill",
                            title: "Daily Mass Reflections",
                            subtitle: "Discuss the day's Gospel and share insights with fellow readers."
                        )
                        previewRow(
                            icon: "hands.sparkles.fill",
                            title: "Prayer Intentions Wall",
                            subtitle: "Lift up intentions and tap Amen to pray for others in real time."
                        )
                        previewRow(
                            icon: "book.pages.fill",
                            title: "Parish & Study Circles",
                            subtitle: "Read through books of the Bible together with your community."
                        )
                    }
                    .padding(.horizontal, VerbumSpacing.screenPadding)
                }

                Spacer(minLength: VerbumSpacing.xxl + VerbumSpacing.lg)
            }
            .padding(.bottom, VerbumSpacing.xl)
        }
    }

    private func previewRow(icon: String, title: String, subtitle: String) -> some View {
        HStack(alignment: .top, spacing: VerbumSpacing.md) {
            ZStack {
                Circle()
                    .fill(colors.primary.opacity(0.12))
                    .frame(width: 38, height: 38)
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(colors.primary)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(VerbumTypography.titleSmall)
                    .foregroundStyle(colors.onSurface)
                Text(subtitle)
                    .font(VerbumTypography.bodySmall)
                    .foregroundStyle(colors.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(VerbumSpacing.md)
        .background(
            RoundedRectangle(cornerRadius: VerbumShapes.large)
                .fill(colors.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: VerbumShapes.large)
                .stroke(colors.onSurfaceVariant.opacity(0.08), lineWidth: 1)
        )
    }
}
