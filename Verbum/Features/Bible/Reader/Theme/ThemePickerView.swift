//
//  ThemePickerView.swift
//  Verbum
//
//  Created by Meshack Bwire on 23/04/2026.
//

import SwiftUI
import UIKit

struct ThemePickerView: View {

    @StateObject private var viewModel: ThemePickerViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    @State private var animatePreview = false
    @State private var livePreviewEnabled = true

    init(
        selectedTheme: ReadingThemeType,
        selectedTypography: ReadingTypographyStyle,
        selectedReadingMode: ReadingMode,
        selectedFontSize: CGFloat,
        onApply: @escaping (ReadingThemeType, ReadingTypographyStyle, ReadingMode, CGFloat) -> Void,
        onPreview: @escaping (ReadingThemeType, ReadingTypographyStyle, ReadingMode, CGFloat) -> Void
    ) {
        _viewModel = StateObject(wrappedValue: ThemePickerViewModel(
            selectedTheme: selectedTheme,
            selectedTypography: selectedTypography,
            selectedReadingMode: selectedReadingMode,
            selectedFontSize: selectedFontSize,
            onApply: onApply,
            onPreview: onPreview
        ))
    }

    private var selectedTheme: ReadingTheme {
        viewModel.draftTheme.resolve(isDark: colorScheme == .dark)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    immersivePreview
                    previewControls
                    themeGrid
                }
                .padding(16)
                .padding(.bottom, 20)
            }
            .background(selectedTheme.pageBackground)
            .navigationTitle("Reading Appearance")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        if livePreviewEnabled && viewModel.hasChanges {
                            viewModel.previewCommittedValues()
                        }
                        dismiss()
                    }
                    .foregroundStyle(selectedTheme.toolbarContent)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Apply") {
                        commitAndDismiss()
                    }
                    .font(VerbumTypography.labelLarge)
                    .fontWeight(.semibold)
                    .foregroundStyle(selectedTheme.accentColor)
                }
            }
            .safeAreaInset(edge: .bottom) {
                footerActions
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 3.4).repeatForever(autoreverses: true)) {
                animatePreview = true
            }
        }
        .onChange(of: viewModel.draftTheme) { _, _ in
            if livePreviewEnabled { viewModel.previewCurrentDraft() }
        }
        .onChange(of: viewModel.draftTypography) { _, _ in
            if livePreviewEnabled { viewModel.previewCurrentDraft() }
        }
        .onChange(of: viewModel.draftReadingMode) { _, _ in
            if livePreviewEnabled { viewModel.previewCurrentDraft() }
        }
        .onChange(of: viewModel.draftFontSize) { _, _ in
            if livePreviewEnabled { viewModel.previewCurrentDraft() }
        }
        .onChange(of: livePreviewEnabled) { _, isEnabled in
            if isEnabled {
                viewModel.previewCurrentDraft()
            } else {
                viewModel.previewCommittedValues()
            }
        }
        .onDisappear {
            if livePreviewEnabled && viewModel.hasChanges {
                viewModel.previewCommittedValues()
            }
        }
    }

    private func commitAndDismiss() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        viewModel.apply()
        dismiss()
    }

    private var previewControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("READING FORMAT")
                .font(VerbumTypography.labelSmall)
                .tracking(1.2)
                .foregroundStyle(selectedTheme.chapterTitleColor.opacity(0.85))

            Picker(
                "Reading Mode",
                selection: Binding(
                    get: { viewModel.draftReadingMode },
                    set: { viewModel.selectReadingMode($0) }
                )
            ) {
                ForEach(ReadingMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            Text("TYPOGRAPHY")
                .font(VerbumTypography.labelSmall)
                .tracking(1.2)
                .foregroundStyle(selectedTheme.chapterTitleColor.opacity(0.85))

            Picker(
                "Typography",
                selection: Binding(
                    get: { viewModel.draftTypography },
                    set: { viewModel.selectTypography($0) }
                )
            ) {
                ForEach(viewModel.typographyOptions) { option in
                    Text(option.displayName).tag(option)
                }
            }
            .pickerStyle(.segmented)

            // Font size control
            HStack(spacing: 12) {
                Text("A")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(selectedTheme.textColor.opacity(0.7))

                Slider(
                    value: Binding(
                        get: { viewModel.draftFontSize },
                        set: { viewModel.setFontSize($0.rounded()) }
                    ),
                    in: 14...28,
                    step: 1
                )
                .tint(selectedTheme.accentColor)

                Text("A")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(selectedTheme.textColor)

                Text("\(Int(viewModel.draftFontSize))pt")
                    .font(VerbumTypography.labelSmall)
                    .foregroundStyle(selectedTheme.textColor.opacity(0.75))
                    .frame(width: 34, alignment: .trailing)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(selectedTheme.toolbarBackground.opacity(0.55))
            )

            Toggle("Live Preview on Reader", isOn: $livePreviewEnabled)
                .font(VerbumTypography.labelMedium)
                .foregroundStyle(selectedTheme.textColor)
                .tint(selectedTheme.accentColor)
        }
    }

    private var immersivePreview: some View {
        let theme = selectedTheme

        return ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(theme.pageBackground)
                .shadow(color: theme.scrollShadowTint.opacity(0.22), radius: 12, y: 6)

            switch viewModel.draftReadingMode {
            case .scroll:
                scrollPreview(theme: theme)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            case .codex:
                codexPreview(theme: theme)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            case .article:
                articlePreview(theme: theme)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
        }
        .frame(height: 220)
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(theme.toolbarContent.opacity(0.14), lineWidth: 1)
        )
        .animation(.spring(response: 0.42, dampingFraction: 0.86), value: viewModel.draftReadingMode)
        .animation(.easeInOut(duration: 0.22), value: viewModel.draftTypography)
        .animation(.easeInOut(duration: 0.22), value: viewModel.draftTheme)
    }

    private func articlePreview(theme: ReadingTheme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("John 3")
                .font(VerbumTypography.titleMedium)
                .foregroundStyle(theme.chapterTitleColor)

            Divider()

            previewTextBlock(theme: theme)

            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func scrollPreview(theme: ReadingTheme) -> some View {
        VStack(spacing: 0) {
            // Animated top roller growing as scroll rolls up
            RoundedRectangle(cornerRadius: 6)
                .fill(
                    LinearGradient(
                        colors: [theme.accentColor.opacity(0.25), theme.accentColor.opacity(0.55), theme.accentColor.opacity(0.2)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(height: animatePreview ? 18 : 11)
                .padding(.horizontal, 12)
                .padding(.top, 8)

            VStack(alignment: .leading, spacing: 8) {
                Text("JOHN 3")
                    .font(VerbumTypography.labelMedium)
                    .tracking(1.4)
                    .foregroundStyle(theme.chapterTitleColor)

                previewTextBlock(theme: theme)
                    .offset(y: animatePreview ? -14 : 0)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipped()

            // Animated bottom roller shrinking as scroll rolls up
            RoundedRectangle(cornerRadius: 6)
                .fill(
                    LinearGradient(
                        colors: [theme.accentColor.opacity(0.2), theme.accentColor.opacity(0.55), theme.accentColor.opacity(0.25)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(height: animatePreview ? 11 : 18)
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
        }
    }

    private func codexPreview(theme: ReadingTheme) -> some View {
        HStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 6)
                .fill(
                    LinearGradient(
                        colors: [theme.accentColor.opacity(0.35), theme.accentColor.opacity(0.75), theme.accentColor.opacity(0.3)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: 12)

            ZStack {
                VStack(alignment: .leading, spacing: 8) {
                    Text("JOHN 3")
                        .font(VerbumTypography.labelMedium)
                        .tracking(1.4)
                        .foregroundStyle(theme.chapterTitleColor)

                    previewTextBlock(theme: theme)
                }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(theme.pageBackground)
                .rotation3DEffect(
                    .degrees(animatePreview ? -14 : 0),
                    axis: (x: 0, y: 1, z: 0),
                    anchor: .leading,
                    perspective: 0.5
                )
            }
            .clipped()
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(12)
    }

    private func previewTextBlock(theme: ReadingTheme) -> some View {
        let previewSize = min(max(viewModel.draftFontSize * 0.85, 13), 20)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("16")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.verseNumberColor)

                Text("For God so loved the world, as to give his only begotten Son; that whosoever believeth in him, may not perish, but may have life everlasting.")
                    .font(viewModel.draftTypography.readingFont(size: previewSize))
                    .foregroundStyle(theme.textColor)
                    .lineSpacing(viewModel.draftTypography.lineSpacing(base: 3))
                    .lineLimit(4)
            }
        }
    }

    private var themeGrid: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("CHOOSE THEME")
                .font(VerbumTypography.labelSmall)
                .tracking(1.2)
                .foregroundStyle(selectedTheme.chapterTitleColor.opacity(0.85))

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(viewModel.themes) { theme in
                    Button {
                        withAnimation(.snappy) {
                            viewModel.selectTheme(theme)
                        }
                    } label: {
                        ThemeCard(
                            theme: theme,
                            isSelected: theme == viewModel.draftTheme
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var footerActions: some View {
        HStack(spacing: 12) {
            if viewModel.hasChanges {
                Button("Reset") {
                    withAnimation(.snappy) {
                        viewModel.reset()
                        if livePreviewEnabled {
                            viewModel.previewCommittedValues()
                        }
                    }
                }
                .buttonStyle(.bordered)
                .tint(selectedTheme.toolbarContent)
            }

            Button {
                commitAndDismiss()
            } label: {
                Text(viewModel.hasChanges ? "Apply Changes" : "Done")
                    .font(VerbumTypography.labelLarge)
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(selectedTheme.accentColor)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
    }
}

struct ThemeCard: View {
    let theme: ReadingThemeType
    let isSelected: Bool

    @Environment(\.colorScheme) private var colorScheme

    private var resolvedTheme: ReadingTheme {
        theme.resolve(isDark: colorScheme == .dark)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle()
                    .fill(resolvedTheme.pageBackground)
                    .frame(width: 22, height: 22)
                    .overlay(
                        Circle()
                            .stroke(resolvedTheme.chapterTitleColor.opacity(0.5), lineWidth: 1)
                    )

                Circle()
                    .fill(resolvedTheme.accentColor)
                    .frame(width: 11, height: 11)

                Spacer()

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(resolvedTheme.accentColor)
                }
            }

            Text(theme.displayName)
                .font(VerbumTypography.labelLarge)
                .foregroundStyle(resolvedTheme.textColor)

            Text(theme.description)
                .font(VerbumTypography.labelSmall)
                .foregroundStyle(resolvedTheme.textColor.opacity(0.72))
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isSelected ? resolvedTheme.accentColor.opacity(0.16) : resolvedTheme.toolbarBackground.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isSelected ? resolvedTheme.accentColor : resolvedTheme.toolbarContent.opacity(0.14), lineWidth: isSelected ? 1.5 : 1)
        )
    }
}
