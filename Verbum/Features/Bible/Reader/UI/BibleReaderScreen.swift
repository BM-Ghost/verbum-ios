import SwiftUI
import UIKit

struct BibleReaderScreen: View {
    @StateObject private var viewModel: BibleReaderViewModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedVerse: Verse?
    @State private var showThemePicker = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    let onAskAi: (String) -> Void
    let onBookSwitchNeeded: ((BibleBook, Int, [Int]) -> Void)?
    let onPassageSwitchNeeded: (([ScriptureTargetSegment], Int) -> Void)?

    init(
        book: BibleBook,
        initialChapter: Int = 1,
        initialVerse: Int? = nil,
        initialTargetVerses: [Int]? = nil,
        initialVerses: [Verse]? = nil,
        initialSegments: [ScriptureTargetSegment]? = nil,
        initialSegmentIndex: Int = 0,
        onAskAi: @escaping (String) -> Void = { _ in },
        onBookSwitchNeeded: ((BibleBook, Int, [Int]) -> Void)? = nil,
        onPassageSwitchNeeded: (([ScriptureTargetSegment], Int) -> Void)? = nil
    ) {
        if let segments = initialSegments, !segments.isEmpty {
            _viewModel = StateObject(wrappedValue: BibleReaderViewModel(
                book: book,
                initialChapter: initialChapter,
                initialSegments: segments,
                initialSegmentIndex: initialSegmentIndex
            ))
        } else if let verses = initialVerses, !verses.isEmpty {
            _viewModel = StateObject(wrappedValue: BibleReaderViewModel(book: book, initialChapter: initialChapter, initialVerse: initialVerse, initialVerses: verses))
        } else if let targetNumbers = initialTargetVerses, !targetNumbers.isEmpty {
            _viewModel = StateObject(wrappedValue: BibleReaderViewModel(book: book, initialChapter: initialChapter, initialTargetVerses: targetNumbers))
        } else {
            _viewModel = StateObject(wrappedValue: BibleReaderViewModel(book: book, initialChapter: initialChapter, initialVerse: initialVerse))
        }
        self.onAskAi = onAskAi
        self.onBookSwitchNeeded = onBookSwitchNeeded
        self.onPassageSwitchNeeded = onPassageSwitchNeeded
    }

    var body: some View {
        let theme = viewModel.themeType.resolve(isDark: colorScheme == .dark)

        ZStack(alignment: .bottomTrailing) {
            VStack(spacing: 0) {
            // Chapter navigation bar
            ReadingToolbarView(
                bookName: viewModel.book.name,
                chapter: viewModel.currentChapter,
                totalChapters: viewModel.book.chapterCount,
                readingMode: viewModel.readingMode,
                theme: theme,
                onBack: {
                    viewModel.clearTargetVerses()
                    dismiss()
                },
                onPrevChapter: { viewModel.previousChapter() },
                onNextChapter: { viewModel.nextChapter() },
                onOpenChapterNav: { viewModel.onToggleChapterNav() },
                onToggleSearch: { viewModel.onToggleSearch() },
                onReadingModeChange: { mode in
                    viewModel.setReadingMode(mode, isDarkMode: colorScheme == .dark)
                },
                onThemeTap: {
                    showThemePicker = true
                }
            )

            Divider()

            // Content
            switch viewModel.state {
            case .loading:
                VerbumLoadingView()
            case .error(let message):
                VerbumErrorView(message: message) { viewModel.loadChapter() }
            case .success(let verses):
                Group {
                    switch viewModel.readingMode {
                    case .scroll, .article:
                        ScrollReadingView(
                            chapterSections: viewModel.loadedChapters.isEmpty
                                ? [ChapterSection(chapter: viewModel.currentChapter, verses: verses)]
                                : viewModel.loadedChapters,
                            chapter: viewModel.currentChapter,
                            totalChapters: viewModel.book.chapterCount,
                            bookName: viewModel.book.name,
                            fontSize: viewModel.fontSize,
                            typographyStyle: viewModel.typographyStyle,
                            theme: theme,
                            isArticleMode: viewModel.readingMode == .article,
                            bookmarkedVerses: viewModel.bookmarkedVerses,
                            targetChapter: viewModel.targetChapter,
                            targetVerses: viewModel.targetVerses,
                            targetVerseRange: viewModel.targetVerseRange,
                            focusedTargetVerse: viewModel.focusedTargetVerse,
                            scrollTriggerCounter: viewModel.scrollTriggerCounter,
                            onTargetVerseConsumed: { viewModel.onTargetVerseConsumed() },
                            onVerseTap: { verse in
                                viewModel.loadCrossReferences(for: verse)
                                selectedVerse = verse
                            },
                            onVisiblePositionChange: { chapter, verse in
                                viewModel.updateVisiblePosition(chapter: chapter, verse: verse)
                            },
                            onReachEndOfLoadedChapters: {
                                viewModel.appendNextChapterIfNeeded()
                            }
                        )
                    case .codex:
                        CodexReadingView(
                            verses: verses,
                            chapter: viewModel.currentChapter,
                            totalChapters: viewModel.book.chapterCount,
                            bookName: viewModel.book.name,
                            fontSize: viewModel.fontSize,
                            typographyStyle: viewModel.typographyStyle,
                            theme: theme,
                            bookmarkedVerses: viewModel.bookmarkedVerses,
                            targetVerses: viewModel.targetVerses,
                            targetVerseRange: viewModel.targetVerseRange,
                            focusedTargetVerse: viewModel.focusedTargetVerse,
                            scrollTriggerCounter: viewModel.scrollTriggerCounter,
                            onVerseTap: { verse in
                                viewModel.loadCrossReferences(for: verse)
                                selectedVerse = verse
                            },
                            onChapterChange: { chapter in
                                guard chapter >= 1, chapter <= viewModel.book.chapterCount else { return }
                                viewModel.currentChapter = chapter
                                viewModel.loadChapter()
                            }
                        )
                    }
                }
                .overlay(alignment: .top) {
                    if viewModel.showSearch {
                        readerSearchOverlay(theme: theme)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                .animation(.easeInOut(duration: 0.22), value: viewModel.showSearch)
            }
            }

            // Floating navigation bar for highlighted target passage(s)
            if let activeSegment = viewModel.activeTargetSegment {
                HStack(spacing: 8) {
                    if viewModel.targetSegments.count > 1 {
                        Button(action: { viewModel.goToPreviousTargetVerse() }) {
                            Image(systemName: "chevron.up")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(theme.accentColor)
                                .frame(width: 34, height: 34)
                                .background(Circle().fill(theme.accentColor.opacity(0.12)))
                        }
                        .disabled(!viewModel.hasPreviousTargetVerse())
                        .opacity(viewModel.hasPreviousTargetVerse() ? 1 : 0.35)
                        .accessibilityLabel("Previous highlighted verse")
                    }

                    Button {
                        viewModel.scrollTriggerCounter &+= 1
                    } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(activeSegment.label)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(theme.textColor)
                                .lineLimit(1)
                            if viewModel.targetSegments.count > 1 {
                                Text("Passage \(viewModel.currentTargetIndex + 1) of \(viewModel.targetSegments.count)")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(theme.textColor.opacity(0.65))
                            }
                        }
                    }

                    if let nextSeg = viewModel.nextTargetSegment {
                        Button(action: { viewModel.goToNextTargetVerse() }) {
                            HStack(spacing: 4) {
                                Text("Next: \(nextSeg.bookId == viewModel.book.id ? nextSeg.shortLabel : nextSeg.label)")
                                    .font(.system(size: 12, weight: .semibold))
                                    .lineLimit(1)
                                Image(systemName: "arrow.down")
                                    .font(.system(size: 11, weight: .bold))
                            }
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(theme.accentColor))
                        }
                        .accessibilityLabel("Go to next verse \(nextSeg.label)")
                    } else if viewModel.targetSegments.count > 1 {
                        Button(action: { viewModel.clearTargetVerses() }) {
                            Text("Done")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(theme.accentColor)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(theme.accentColor.opacity(0.12)))
                        }
                    } else {
                        Button(action: { viewModel.clearTargetVerses() }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(theme.textColor.opacity(0.6))
                                .frame(width: 28, height: 28)
                                .background(Circle().fill(theme.textColor.opacity(0.08)))
                        }
                        .accessibilityLabel("Dismiss verse highlight")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    Capsule()
                        .fill(theme.toolbarBackground)
                        .shadow(color: Color.black.opacity(0.16), radius: 10, x: 0, y: 4)
                )
                .overlay(
                    Capsule()
                        .stroke(theme.accentColor.opacity(0.18), lineWidth: 1)
                )
                .padding(.trailing, 16)
                .padding(.bottom, 92)
            }
        }
        .background(theme.pageBackground)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            viewModel.onBookSwitchNeeded = { newBook, chapter, verses in
                onBookSwitchNeeded?(newBook, chapter, verses)
            }
            viewModel.onPassageSwitchNeeded = { segments, nextIndex in
                onPassageSwitchNeeded?(segments, nextIndex)
            }
            viewModel.saveCurrentPosition()
        }
        .onDisappear {
            // Save current position when leaving the screen (any method)
            viewModel.saveCurrentPosition()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .inactive || newPhase == .background {
                // Save position when app goes to background
                viewModel.saveCurrentPosition()
            }
        }
        .sheet(isPresented: $viewModel.showChapterNav) {
            ChapterPickerSheet(
                bookName: viewModel.book.name,
                totalChapters: viewModel.book.chapterCount,
                currentChapter: viewModel.currentChapter,
                accentColor: theme.accentColor,
                onSelectChapter: { chapter in
                    viewModel.jumpToChapter(chapter)
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showThemePicker) {
            ThemePickerView(
                selectedTheme: viewModel.themeType,
                selectedTypography: viewModel.typographyStyle,
                selectedReadingMode: viewModel.readingMode,
                selectedFontSize: viewModel.fontSize,
                onApply: { theme, typography, mode, size in
                    viewModel.applyAppearance(
                        theme: theme,
                        typography: typography,
                        readingMode: mode,
                        fontSize: size,
                        isDarkMode: colorScheme == .dark
                    )
                },
                onPreview: { theme, typography, mode, size in
                    viewModel.previewAppearance(
                        theme: theme,
                        typography: typography,
                        readingMode: mode,
                        fontSize: size
                    )
                }
            )
            .presentationDetents([.large, .medium])
            .presentationDragIndicator(.visible)
        }
        .sheet(item: $selectedVerse) { verse in
            VerseActionsSheet(
                verse: verse,
                references: viewModel.selectedVerseReferences,
                isLoadingReferences: viewModel.isLoadingReferences,
                isBookmarked: viewModel.bookmarkedVerses.contains(verse.id),
                onBookmark: { viewModel.toggleBookmark(verse: verse) },
                onCopy: {
                    UIPasteboard.general.string =
                        "\(verse.bookName) \(verse.chapter):\(verse.verseNumber)\n\n\(verse.text)"
                },
                onSelectReference: { ref in
                    selectedVerse = nil
                    viewModel.navigateToCrossReference(ref)
                },
                onAskAi: {
                    let prompt = "Please explain \(verse.bookName) \(verse.chapter):\(verse.verseNumber): \(verse.text)"
                    selectedVerse = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        onAskAi(prompt)
                    }
                },
                onDismiss: { selectedVerse = nil }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    // MARK: - In-reader search overlay

    @ViewBuilder
    private func readerSearchOverlay(theme: ReadingTheme) -> some View {
        VStack(spacing: 0) {
            // Search field row
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(theme.chapterTitleColor.opacity(0.7))
                    .font(.system(size: 16))

                TextField(
                    "Search or jump to verse… (e.g. John 3:16, or '16')",
                    text: Binding(
                        get: { viewModel.searchQuery },
                        set: { viewModel.onSearchQueryChange($0) }
                    )
                )
                .textFieldStyle(.plain)
                .foregroundStyle(theme.textColor)
                .font(VerbumTypography.bodyMedium)
                .autocorrectionDisabled()
                .onSubmit { viewModel.onSearch() }

                if !viewModel.searchQuery.isEmpty {
                    Button {
                        viewModel.onClearSearch()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(theme.chapterTitleColor.opacity(0.6))
                    }
                }

                Button {
                    viewModel.onToggleSearch()
                } label: {
                    Text("Cancel")
                        .font(VerbumTypography.labelMedium)
                        .foregroundStyle(theme.accentColor)
                }
            }
            .padding(.horizontal, VerbumSpacing.screenPadding)
            .padding(.vertical, VerbumSpacing.sm)
            .background(theme.toolbarBackground)

            Divider().opacity(0.4)

            if viewModel.isSearching {
                HStack {
                    ProgressView()
                        .tint(theme.accentColor)
                    Text("Searching…")
                        .font(VerbumTypography.bodySmall)
                        .foregroundStyle(theme.textColor.opacity(0.6))
                }
                .frame(maxWidth: .infinity)
                .padding(VerbumSpacing.md)
                .background(theme.pageBackground)

            } else if !viewModel.searchResults.isEmpty {
                // Full results (after submit)
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(viewModel.searchResults) { result in
                            ReaderSearchResultRow(result: result, theme: theme)
                                .onTapGesture { viewModel.onSearchResultTap(result) }
                            Divider()
                                .padding(.leading, VerbumSpacing.screenPadding)
                                .opacity(0.3)
                        }
                    }
                }
                .frame(maxHeight: 300)
                .background(theme.pageBackground)

            } else if !viewModel.searchSuggestions.isEmpty {
                // Live suggestions (while typing)
                VStack(spacing: 0) {
                    ForEach(viewModel.searchSuggestions) { result in
                        ReaderSearchResultRow(result: result, theme: theme)
                            .onTapGesture { viewModel.onSearchSuggestionTap(result) }
                        Divider()
                            .padding(.leading, VerbumSpacing.screenPadding)
                            .opacity(0.3)
                    }
                }
                .background(theme.toolbarBackground)

            } else if viewModel.searchQuery.count >= 2 {
                Text("No results. Try 'John 3:16', a verse number, or a phrase.")
                    .font(VerbumTypography.bodySmall)
                    .foregroundStyle(theme.textColor.opacity(0.5))
                    .multilineTextAlignment(.center)
                    .padding(VerbumSpacing.md)
                    .frame(maxWidth: .infinity)
                    .background(theme.pageBackground)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 0))
        .shadow(color: theme.codexShadowTint.opacity(0.15), radius: 8, y: 4)
    }
}

// MARK: - Chapter Picker Sheet

private struct ChapterPickerSheet: View {
    let bookName: String
    let totalChapters: Int
    let currentChapter: Int
    let accentColor: Color
    let onSelectChapter: (Int) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 5)

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(1...max(1, totalChapters), id: \.self) { chapter in
                        let isCurrent = chapter == currentChapter
                        Button {
                            onSelectChapter(chapter)
                        } label: {
                            Text("\(chapter)")
                                .font(VerbumTypography.titleSmall)
                                .fontWeight(isCurrent ? .bold : .medium)
                                .foregroundStyle(isCurrent ? Color.white : Color.primary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(isCurrent ? accentColor : Color.secondary.opacity(0.12))
                                )
                        }
                    }
                }
                .padding(VerbumSpacing.screenPadding)
            }
            .navigationTitle("\(bookName) — Chapters")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Verse Actions Sheet

private struct VerseActionsSheet: View {
    let verse: Verse
    let references: [BibleCrossReference]
    let isLoadingReferences: Bool
    let isBookmarked: Bool
    let onBookmark: () -> Void
    let onCopy: () -> Void
    let onSelectReference: (BibleCrossReference) -> Void
    let onAskAi: () -> Void
    let onDismiss: () -> Void

    @State private var copied = false

    private var sharePayload: String {
        "\(verse.bookName) \(verse.chapter):\(verse.verseNumber)\n\n“\(verse.text)”\n\n— Verbum Dei"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: VerbumSpacing.md) {
                // Header
                HStack {
                    Text("\(verse.bookName) \(verse.chapter):\(verse.verseNumber)")
                        .font(VerbumTypography.titleMedium)
                        .foregroundStyle(Color.accentColor)
                    Spacer()
                    if isBookmarked {
                        Label("Saved", systemImage: "bookmark.fill")
                            .font(VerbumTypography.labelSmall)
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                    }
                }

                // Verse text
                Text("“\(verse.text)”")
                    .font(ScriptureTypography.verseText)
                    .lineSpacing(6)
                    .foregroundStyle(Color.primary)
                    .fixedSize(horizontal: false, vertical: true)

                // Quick Action Bar
                HStack(spacing: 10) {
                    actionTile(
                        title: isBookmarked ? "Saved" : "Bookmark",
                        icon: isBookmarked ? "bookmark.fill" : "bookmark",
                        action: {
                            onBookmark()
                            onDismiss()
                        }
                    )

                    actionTile(
                        title: copied ? "Copied" : "Copy",
                        icon: copied ? "checkmark" : "doc.on.doc",
                        action: {
                            onCopy()
                            copied = true
                        }
                    )

                    ShareLink(item: sharePayload) {
                        VStack(spacing: 6) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 16, weight: .medium))
                            Text("Share")
                                .font(VerbumTypography.labelSmall)
                        }
                        .foregroundStyle(Color.accentColor)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.accentColor.opacity(0.1))
                        )
                    }

                    actionTile(
                        title: "Ask AI",
                        icon: "sparkles",
                        action: {
                            onAskAi()
                        }
                    )
                }

                Divider()

                // Cross-References
                VStack(alignment: .leading, spacing: VerbumSpacing.sm) {
                    Text("CROSS-REFERENCES")
                        .font(VerbumTypography.labelMedium)
                        .tracking(1.2)
                        .foregroundStyle(Color.accentColor)

                    if isLoadingReferences {
                        ProgressView("Loading cross-references…")
                            .padding(.vertical, VerbumSpacing.sm)
                    } else if references.isEmpty {
                        Text("No cross-references indexed for this verse yet.")
                            .font(VerbumTypography.bodySmall)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, VerbumSpacing.xs)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 118), spacing: 8)], alignment: .leading, spacing: 8) {
                            ForEach(references) { reference in
                                let label = "\(reference.toBookName) \(reference.toChapter):\(reference.toVerseStart)"
                                    + (reference.toVerseEnd > reference.toVerseStart ? "–\(reference.toVerseEnd)" : "")
                                Button {
                                    onSelectReference(reference)
                                } label: {
                                    HStack(spacing: 4) {
                                        Text(label)
                                            .font(VerbumTypography.labelMedium)
                                            .lineLimit(1)
                                        Image(systemName: "arrow.up.right")
                                            .font(.system(size: 10, weight: .semibold))
                                    }
                                    .foregroundStyle(Color.primary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .frame(maxWidth: .infinity)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(Color.secondary.opacity(0.12))
                                    )
                                }
                            }
                        }
                    }
                }
            }
            .padding(VerbumSpacing.screenPadding)
        }
    }

    private func actionTile(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                Text(title)
                    .font(VerbumTypography.labelSmall)
            }
            .foregroundStyle(Color.accentColor)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.accentColor.opacity(0.1))
            )
        }
    }
}
