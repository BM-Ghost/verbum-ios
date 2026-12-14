//
//  ThemePickerViewModel.swift
//  Verbum
//
//  Created by Meshack Bwire on 23/04/2026.
//

import SwiftUI

@MainActor
final class ThemePickerViewModel: ObservableObject {

    @Published var draftTheme: ReadingThemeType
    @Published var draftTypography: ReadingTypographyStyle
    @Published var draftReadingMode: ReadingMode
    @Published var draftFontSize: CGFloat

    let themes: [ReadingThemeType]
    let typographyOptions: [ReadingTypographyStyle]

    private var committedTheme: ReadingThemeType
    private var committedTypography: ReadingTypographyStyle
    private var committedReadingMode: ReadingMode
    private var committedFontSize: CGFloat

    private let onApply: (ReadingThemeType, ReadingTypographyStyle, ReadingMode, CGFloat) -> Void
    private let onPreview: (ReadingThemeType, ReadingTypographyStyle, ReadingMode, CGFloat) -> Void

    init(
        selectedTheme: ReadingThemeType,
        selectedTypography: ReadingTypographyStyle,
        selectedReadingMode: ReadingMode = .scroll,
        selectedFontSize: CGFloat = 18,
        themes: [ReadingThemeType] = ReadingThemeType.allCases,
        typographyOptions: [ReadingTypographyStyle] = ReadingTypographyStyle.allCases,
        onApply: @escaping (ReadingThemeType, ReadingTypographyStyle, ReadingMode, CGFloat) -> Void,
        onPreview: @escaping (ReadingThemeType, ReadingTypographyStyle, ReadingMode, CGFloat) -> Void = { _, _, _, _ in }
    ) {
        self.draftTheme = selectedTheme
        self.draftTypography = selectedTypography
        self.draftReadingMode = selectedReadingMode
        self.draftFontSize = selectedFontSize
        self.themes = themes
        self.typographyOptions = typographyOptions
        self.committedTheme = selectedTheme
        self.committedTypography = selectedTypography
        self.committedReadingMode = selectedReadingMode
        self.committedFontSize = selectedFontSize
        self.onApply = onApply
        self.onPreview = onPreview
    }

    var hasChanges: Bool {
        draftTheme != committedTheme
            || draftTypography != committedTypography
            || draftReadingMode != committedReadingMode
            || abs(draftFontSize - committedFontSize) > 0.1
    }

    func selectTheme(_ theme: ReadingThemeType) {
        draftTheme = theme
    }

    func selectTypography(_ typography: ReadingTypographyStyle) {
        draftTypography = typography
    }

    func selectReadingMode(_ mode: ReadingMode) {
        draftReadingMode = mode
    }

    func setFontSize(_ size: CGFloat) {
        draftFontSize = min(max(size, 14), 30)
    }

    func apply() {
        committedTheme = draftTheme
        committedTypography = draftTypography
        committedReadingMode = draftReadingMode
        committedFontSize = draftFontSize
        onApply(draftTheme, draftTypography, draftReadingMode, draftFontSize)
    }

    func reset() {
        draftTheme = committedTheme
        draftTypography = committedTypography
        draftReadingMode = committedReadingMode
        draftFontSize = committedFontSize
    }

    func previewCurrentDraft() {
        onPreview(draftTheme, draftTypography, draftReadingMode, draftFontSize)
    }

    func previewCommittedValues() {
        onPreview(committedTheme, committedTypography, committedReadingMode, committedFontSize)
    }
}
