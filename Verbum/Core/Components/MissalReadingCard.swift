import SwiftUI

struct MissalReadingCardView: View {
    let readingType: String
    let reference: String
    let text: String
    var icon: String = "book.closed.fill"
    var accentColor: Color? = nil
    var onOpenInBible: (() -> Void)? = nil
    var onReflectWithAI: (() -> Void)? = nil

    @Environment(\.verbumColors) private var colors

    private var resolvedAccent: Color {
        accentColor ?? colors.primary
    }

    private var shareText: String {
        "\(readingType) — \(reference)\n\n\(text)\n\n— Shared from Verbum Dei"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: VerbumSpacing.sm) {
            // Header row: Reading type badge + Share button
            HStack(spacing: VerbumSpacing.sm) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(resolvedAccent)
                    .frame(width: 3, height: 18)

                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(resolvedAccent)

                Text(readingType.uppercased())
                    .font(VerbumTypography.labelMedium)
                    .tracking(1.4)
                    .fontWeight(.semibold)
                    .foregroundStyle(resolvedAccent)

                Spacer()

                ShareLink(item: shareText) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(colors.surfaceVariant.opacity(0.6)))
                }
                .accessibilityLabel("Share \(readingType)")
            }

            // Scripture reference
            Text(reference)
                .font(VerbumTypography.titleSmall)
                .fontWeight(.semibold)
                .foregroundStyle(colors.onSurface)

            Divider()
                .overlay(colors.onSurfaceVariant.opacity(0.1))
                .padding(.vertical, 2)

            // Scripture text
            Text(text)
                .font(ScriptureTypography.verseText)
                .lineSpacing(8)
                .foregroundStyle(colors.onSurface)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

            // Action strip: Open in Bible + Reflect with AI
            if onOpenInBible != nil || onReflectWithAI != nil {
                HStack(spacing: VerbumSpacing.sm) {
                    if let onOpenInBible {
                        Button(action: onOpenInBible) {
                            Label("Open in Bible", systemImage: "book.fill")
                                .font(VerbumTypography.labelMedium)
                                .foregroundStyle(colors.primary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(
                                    Capsule().fill(colors.primary.opacity(0.1))
                                )
                        }
                    }

                    if let onReflectWithAI {
                        Button(action: onReflectWithAI) {
                            Label("Reflect", systemImage: "sparkles")
                                .font(VerbumTypography.labelMedium)
                                .foregroundStyle(colors.onPrimaryContainer)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(
                                    Capsule().fill(colors.primaryContainer.opacity(0.75))
                                )
                        }
                    }

                    Spacer()
                }
                .padding(.top, VerbumSpacing.xs)
            }
        }
        .padding(VerbumSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: VerbumShapes.large)
                .fill(colors.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: VerbumShapes.large)
                .stroke(colors.onSurfaceVariant.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.05), radius: 6, y: 3)
    }
}
