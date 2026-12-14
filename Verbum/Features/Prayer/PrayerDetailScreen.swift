import SwiftUI

struct PrayerDetailScreen: View {
    let prayer: Prayer
    @Environment(\.verbumColors) private var colors

    @State private var languageMode: PrayerLanguageMode = .english
    @State private var fontSize: CGFloat = 19

    private enum PrayerLanguageMode: String, CaseIterable {
        case english = "English"
        case latin = "Latin"
        case both = "Both"
    }

    private var sharePayload: String {
        var result = "\(prayer.title)\n\n\(prayer.text)"
        if let latin = prayer.latinText {
            result += "\n\n— Latin —\n\(latin)"
        }
        result += "\n\n— Shared from Verbum Dei"
        return result
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: VerbumSpacing.lg) {
                // Header card
                VStack(alignment: .leading, spacing: VerbumSpacing.sm) {
                    Text("\(prayer.category.emoji) \(prayer.category.displayName.uppercased())")
                        .font(VerbumTypography.labelMedium)
                        .tracking(1.2)
                        .foregroundStyle(colors.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(colors.primary.opacity(0.12)))

                    Text(prayer.title)
                        .font(ScriptureTypography.bookTitle)
                        .foregroundStyle(colors.onSurface)
                }

                // Language selector if Latin text is available
                if prayer.latinText != nil {
                    Picker("Language", selection: $languageMode) {
                        ForEach(PrayerLanguageMode.allCases, id: \.self) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                // Prayer body
                if languageMode == .english || languageMode == .both || prayer.latinText == nil {
                    VStack(alignment: .leading, spacing: VerbumSpacing.sm) {
                        if languageMode == .both {
                            Text("ENGLISH")
                                .font(VerbumTypography.labelMedium)
                                .tracking(1.5)
                                .foregroundStyle(colors.primary)
                        }
                        Text(prayer.text)
                            .font(.custom("EBGaramond-Regular", size: fontSize))
                            .lineSpacing(8)
                            .foregroundStyle(colors.onSurface)
                            .textSelection(.enabled)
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
                }

                if let latin = prayer.latinText, (languageMode == .latin || languageMode == .both) {
                    VStack(alignment: .leading, spacing: VerbumSpacing.sm) {
                        Text("LATIN")
                            .font(VerbumTypography.labelMedium)
                            .tracking(1.5)
                            .foregroundStyle(colors.primary)
                        Text(latin)
                            .font(.custom("EBGaramond-Italic", size: fontSize))
                            .lineSpacing(8)
                            .foregroundStyle(colors.onSurface.opacity(0.9))
                            .textSelection(.enabled)
                    }
                    .padding(VerbumSpacing.lg)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: VerbumShapes.large)
                            .fill(colors.surfaceVariant.opacity(0.45))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: VerbumShapes.large)
                            .stroke(colors.primary.opacity(0.1), lineWidth: 1)
                    )
                }

                Spacer(minLength: VerbumSpacing.xxl)
            }
            .padding(VerbumSpacing.screenPadding)
        }
        .navigationTitle(prayer.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    fontSize = max(15, fontSize - 2)
                } label: {
                    Text("A-")
                        .font(VerbumTypography.labelMedium)
                }
                .accessibilityLabel("Decrease prayer font size")

                Button {
                    fontSize = min(28, fontSize + 2)
                } label: {
                    Text("A+")
                        .font(VerbumTypography.labelMedium)
                }
                .accessibilityLabel("Increase prayer font size")

                ShareLink(item: sharePayload) {
                    Image(systemName: "square.and.arrow.up")
                }
            }
        }
    }
}
