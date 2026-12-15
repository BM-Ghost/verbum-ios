import SwiftUI

struct AiChatScreen: View {
    @Environment(\.verbumColors) private var colors
    @Environment(\.dismiss) private var dismiss

    let initialPrompt: String?

    init(initialPrompt: String? = nil) {
        self.initialPrompt = initialPrompt
    }

    var body: some View {
        ScrollView {
            VStack(spacing: VerbumSpacing.xl) {
                // Hero Coming Soon card (matches CommunityFeedScreen styling)
                VStack(spacing: VerbumSpacing.md) {
                    ZStack {
                        Circle()
                            .fill(colors.primary.opacity(0.14))
                            .frame(width: 84, height: 84)
                        Circle()
                            .fill(colors.primary.opacity(0.1))
                            .frame(width: 64, height: 64)
                        Image(systemName: "sparkles")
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

                    Text("Verbum AI")
                        .font(ScriptureTypography.bookTitle)
                        .foregroundStyle(colors.onPrimaryContainer)

                    Text("Coming soon. We're carefully crafting a faithful Catholic companion for Scripture study, Catechism guidance, and daily Mass reflections.")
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

                // Upcoming capabilities
                VStack(alignment: .leading, spacing: VerbumSpacing.sm) {
                    Text("WHAT'S COMING")
                        .font(VerbumTypography.labelMedium)
                        .tracking(1.4)
                        .foregroundStyle(colors.onSurfaceVariant)
                        .padding(.horizontal, VerbumSpacing.screenPadding)

                    VStack(spacing: VerbumSpacing.sm) {
                        previewRow(
                            icon: "book.closed.fill",
                            title: "Scripture & Verse Study",
                            subtitle: "Explore historical context, cross-references, and Church Fathers on any passage."
                        )
                        previewRow(
                            icon: "building.columns.fill",
                            title: "Daily Mass Reflections",
                            subtitle: "Guided Lectio Divina reflections rooted in the day's readings and liturgical season."
                        )
                        previewRow(
                            icon: "text.book.closed.fill",
                            title: "Catechism & Catholic Tradition",
                            subtitle: "Thoughtful answers grounded in Sacred Scripture and the Catechism of the Catholic Church."
                        )
                    }
                    .padding(.horizontal, VerbumSpacing.screenPadding)
                }

                Spacer(minLength: VerbumSpacing.lg)
            }
            .padding(.top, VerbumSpacing.md)
            .padding(.bottom, VerbumSpacing.xl)
        }
        .background(colors.background.ignoresSafeArea())
        .navigationTitle("Verbum AI")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { dismiss() }
                    .foregroundStyle(colors.primary)
            }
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
