import SwiftUI
import UIKit

struct CodexReadingView: View {
    let verses: [Verse]
    let chapter: Int
    let totalChapters: Int
    let bookName: String
    let fontSize: CGFloat
    let typographyStyle: ReadingTypographyStyle
    let theme: ReadingTheme
    let bookmarkedVerses: Set<String>
    var targetVerses: Set<Int> = []
    var targetVerseRange: (start: Int, end: Int)? = nil
    var focusedTargetVerse: Int? = nil
    var scrollTriggerCounter: Int = 0
    let onVerseTap: (Verse) -> Void
    let onChapterChange: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var currentPageIndex: Int = 0
    @State private var openAtLastPageOnNextChapterLoad = false

    // 3D Page-Flip Animation State
    @State private var isTurning = false
    @State private var turnDirection: TurnDirection = .forward
    @State private var flipProgress: CGFloat = 0       // 0.0 (flat) → 1.0 (fully turned 180°)
    @State private var isAnimatingCompletion = false

    private enum TurnDirection {
        case forward   // Right-to-left: turning currentPage over to reveal nextPage underneath
        case backward  // Left-to-right: pulling previousPage back from left spine over currentPage
    }

    var body: some View {
        GeometryReader { proxy in
            let spineWidth: CGFloat = theme.showBookBinding ? 20 : 8
            let stackWidth: CGFloat = theme.showBookBinding ? 12 : 6
            let pageWidth = max(220, proxy.size.width - spineWidth - stackWidth - 8)
            let pageHeight = max(320, proxy.size.height - 16)
            let pages = paginate(verses: verses, pageWidth: pageWidth, pageHeight: pageHeight)
            let safeIndex = min(max(currentPageIndex, 0), max(0, pages.count - 1))
            let remainingRatio = pages.count > 1
                ? CGFloat(pages.count - 1 - safeIndex) / CGFloat(pages.count - 1)
                : 0.5

            HStack(spacing: 0) {
                // Left Leather Spine
                CodexSpine(
                    accent: theme.accentColor,
                    highlight: theme.decorativeHighlightTint,
                    shadowTint: theme.codexShadowTint,
                    ornate: theme.showBookBinding
                )
                .frame(width: spineWidth)
                .accessibilityHidden(true)

                // Book Pages Stage (Underneath Page + 3D Flapping Top Leaf)
                ZStack {
                    if isTurning && !reduceMotion {
                        // Layer 1 (Bottom): destination page revealed as the turning leaf lifts away
                        let baseIndex: Int = {
                            if turnDirection == .forward {
                                return min(safeIndex + 1, max(0, pages.count - 1))
                            } else {
                                return safeIndex
                            }
                        }()

                        let basePage = pages.indices.contains(baseIndex) ? pages[baseIndex] : []
                        let isChapterJumpPreview = (turnDirection == .forward && safeIndex == pages.count - 1)
                            || (turnDirection == .backward && safeIndex == 0)

                        Group {
                            if isChapterJumpPreview {
                                chapterBoundaryPage(
                                    nextChapter: turnDirection == .forward ? chapter + 1 : chapter - 1
                                )
                            } else {
                                bookPageContent(
                                    pageVerses: basePage,
                                    pageIndex: baseIndex,
                                    totalPages: pages.count,
                                    isInteractive: false
                                )
                            }
                        }
                        .overlay(
                            // Dynamic sweeping cast shadow from the overhead turning page
                            LinearGradient(
                                colors: [
                                    theme.codexShadowTint.opacity(Double(sin(flipProgress * .pi) * 0.36)),
                                    theme.codexShadowTint.opacity(Double(sin(flipProgress * .pi) * 0.14)),
                                    .clear
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .allowsHitTesting(false)
                        )

                        // Layer 2 (Top): the physical 3D turning leaf hinged at the left spine
                        let leafIndex: Int = {
                            if turnDirection == .forward {
                                return safeIndex
                            } else {
                                return max(0, safeIndex - 1)
                            }
                        }()
                        let leafVerses = pages.indices.contains(leafIndex) ? pages[leafIndex] : []
                        let effectiveProgress = turnDirection == .forward ? flipProgress : (1.0 - flipProgress)
                        let angleDegrees = Double(-effectiveProgress * 180.0)
                        let showingBackFace = effectiveProgress > 0.5

                        ZStack {
                            if !showingBackFace {
                                bookPageContent(
                                    pageVerses: leafVerses,
                                    pageIndex: leafIndex,
                                    totalPages: pages.count,
                                    isInteractive: false
                                )
                            } else {
                                // Warm translucent parchment reverse side of the turned leaf (no mirrored text!)
                                CodexPageBackFace(theme: theme, progress: effectiveProgress)
                            }

                            // Curved specular sheen & page flex shading as leaf bends through 3D arc
                            PageFlexLightingOverlay(
                                progress: effectiveProgress,
                                highlight: theme.decorativeHighlightTint,
                                shadowTint: theme.codexShadowTint
                            )
                            .allowsHitTesting(false)
                        }
                        .scaleEffect(y: 1.0 - sin(effectiveProgress * .pi) * 0.025, anchor: .center)
                        .rotation3DEffect(
                            .degrees(angleDegrees),
                            axis: (x: 0, y: 1, z: 0),
                            anchor: .leading,
                            anchorZ: 0,
                            perspective: 0.42
                        )
                        .shadow(
                            color: theme.codexShadowTint.opacity(Double(sin(effectiveProgress * .pi) * 0.32)),
                            radius: 14,
                            x: effectiveProgress < 0.5 ? -8 : 8,
                            y: 4
                        )
                    } else {
                        // Resting flat page
                        let currentVerses = pages.indices.contains(safeIndex) ? pages[safeIndex] : []
                        bookPageContent(
                            pageVerses: currentVerses,
                            pageIndex: safeIndex,
                            totalPages: pages.count,
                            isInteractive: true
                        )
                        .transition(.opacity)
                    }

                    // Persistent curved binding gutter shadow along the left edge
                    HStack(spacing: 0) {
                        LinearGradient(
                            colors: [
                                theme.codexShadowTint.opacity(0.24),
                                theme.codexShadowTint.opacity(0.08),
                                .clear
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: 24)
                        Spacer()
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)

                    if theme.showBookBinding {
                        CodexGildedEdges(color: theme.codexGildedEdgeColor)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .background(theme.pageBackground)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle())
                .simultaneousGesture(
                    pageTurnDragGesture(
                        containerWidth: pageWidth,
                        safeIndex: safeIndex,
                        totalPages: pages.count
                    )
                )

                // Right Stacked Gilded Page Edges (thickness reflects remaining pages!)
                CodexPageEdgeStack(
                    remainingRatio: remainingRatio,
                    theme: theme
                )
                .frame(width: stackWidth)
                .accessibilityHidden(true)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 8)
            .background(theme.toolbarBackground.opacity(0.45))
            .onAppear {
                syncInitialPage(pages: pages)
            }
            .onChange(of: chapter) { _, _ in
                syncChapterChange(pages: pages)
            }
            .onChange(of: verses.count) { _, _ in
                syncChapterChange(pages: pages)
            }
            .onChange(of: targetVerses) { _, _ in
                jumpToTargetVersePage(pages: pages)
            }
            .onChange(of: scrollTriggerCounter) { _, _ in
                jumpToTargetVersePage(pages: pages)
            }
            .onChange(of: pages.count) { _, newCount in
                if currentPageIndex >= newCount {
                    currentPageIndex = max(0, newCount - 1)
                }
            }
        }
    }

    // MARK: - Book Page Layout

    private func bookPageContent(
        pageVerses: [Verse],
        pageIndex: Int,
        totalPages: Int,
        isInteractive: Bool
    ) -> some View {
        VStack(spacing: 0) {
            // Running Header (traditional printed Bible header — keeps folio clear of center AI button)
            HStack(alignment: .firstTextBaseline) {
                Text("\(bookName.uppercased()) \(chapter)")
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(1.6)
                    .foregroundStyle(theme.chapterTitleColor.opacity(0.82))
                Spacer()
                Text("p. \(pageIndex + 1) / \(max(1, totalPages))")
                    .font(.system(size: 10.5, weight: .medium, design: .serif))
                    .foregroundStyle(theme.chapterTitleColor.opacity(0.75))
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 6)

            Rectangle()
                .fill(theme.accentColor.opacity(0.22))
                .frame(height: 0.75)
                .padding(.horizontal, 16)

            // Full-page printed Bible text (inline superscript verse numbers, fills edge-to-edge)
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    if pageIndex == 0 {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("Chapter \(chapter)")
                                .font(VerbumTypography.titleLarge)
                                .foregroundStyle(theme.chapterTitleColor)
                            Spacer()
                            Text("\(bookName) · \(chapter) of \(totalChapters)")
                                .font(VerbumTypography.labelSmall)
                                .foregroundStyle(theme.textColor.opacity(0.55))
                        }
                        .padding(.horizontal, 6)
                        .padding(.bottom, 4)
                    }

                    ForEach(pageVerses, id: \.id) { verse in
                        let isTargeted = isTargetVerse(verse)
                        (
                            Text("\(verse.verseNumber)\u{00A0}")
                                .font(.system(size: max(10, fontSize * 0.60), weight: isTargeted ? .bold : .semibold, design: .serif))
                                .baselineOffset(fontSize * 0.26)
                                .foregroundColor(isTargeted ? theme.accentColor : theme.verseNumberColor)
                            +
                            Text(verse.text)
                                .font(verseFont)
                                .foregroundColor(theme.textColor)
                        )
                        .lineSpacing(verseLineSpacing)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(verseBackground(verse))
                        )
                        .overlay(alignment: .leading) {
                            if isTargeted {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(theme.accentColor)
                                    .frame(width: 3)
                                    .padding(.vertical, 3)
                                    .padding(.leading, 1)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if isInteractive {
                                onVerseTap(verse)
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 6)
            }
            .scrollIndicators(.hidden)

            // Minimal corner Prev / Next controls (kept clear of center floating AI button)
            Rectangle()
                .fill(theme.accentColor.opacity(0.16))
                .frame(height: 0.75)
                .padding(.horizontal, 16)

            HStack {
                let canGoPrev = pageIndex > 0 || chapter > 1
                Button {
                    guard isInteractive, canGoPrev else { return }
                    triggerAnimatedTurn(direction: .backward, safeIndex: pageIndex, totalPages: totalPages)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .semibold))
                        Text(pageIndex == 0 && chapter > 1 ? "Ch. \(chapter - 1)" : "Prev")
                            .font(VerbumTypography.labelSmall)
                    }
                    .foregroundStyle(canGoPrev ? theme.accentColor : theme.textColor.opacity(0.25))
                    .padding(.vertical, 5)
                    .padding(.horizontal, 6)
                }
                .disabled(!canGoPrev || !isInteractive)

                Spacer()

                let canGoNext = pageIndex < totalPages - 1 || chapter < totalChapters
                Button {
                    guard isInteractive, canGoNext else { return }
                    triggerAnimatedTurn(direction: .forward, safeIndex: pageIndex, totalPages: totalPages)
                } label: {
                    HStack(spacing: 4) {
                        Text(pageIndex == totalPages - 1 && chapter < totalChapters ? "Ch. \(chapter + 1)" : "Next")
                            .font(VerbumTypography.labelSmall)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(canGoNext ? theme.accentColor : theme.textColor.opacity(0.25))
                    .padding(.vertical, 5)
                    .padding(.horizontal, 6)
                }
                .disabled(!canGoNext || !isInteractive)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.pageBackground)
    }

    private func chapterBoundaryPage(nextChapter: Int) -> some View {
        VStack(spacing: 12) {
            Spacer()
            Text(bookName.uppercased())
                .font(VerbumTypography.labelMedium)
                .tracking(2.2)
                .foregroundStyle(theme.chapterTitleColor.opacity(0.75))
            Text("Chapter \(nextChapter)")
                .font(ScriptureTypography.bookTitle)
                .foregroundStyle(theme.chapterTitleColor)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.pageBackground)
    }

    // MARK: - Interactive 3D Drag & Programmatic Page Flip

    private func pageTurnDragGesture(
        containerWidth: CGFloat,
        safeIndex: Int,
        totalPages: Int
    ) -> some Gesture {
        DragGesture(minimumDistance: 14)
            .onChanged { value in
                guard !isAnimatingCompletion else { return }
                // Ignore predominantly vertical scroll gestures
                guard abs(value.translation.width) > abs(value.translation.height) * 1.15 else { return }

                let dx = value.translation.width
                if dx < 0 {
                    let canGoNext = safeIndex < totalPages - 1 || chapter < totalChapters
                    guard canGoNext else { return }
                    turnDirection = .forward
                    isTurning = true
                    flipProgress = min(max(-dx / max(containerWidth * 0.85, 1), 0), 0.96)
                } else if dx > 0 {
                    let canGoPrev = safeIndex > 0 || chapter > 1
                    guard canGoPrev else { return }
                    turnDirection = .backward
                    isTurning = true
                    flipProgress = min(max(dx / max(containerWidth * 0.85, 1), 0), 0.96)
                }
            }
            .onEnded { value in
                guard isTurning, !isAnimatingCompletion else { return }
                let velocityCommit = abs(value.predictedEndTranslation.width) > containerWidth * 0.45
                let shouldCommit = flipProgress > 0.24 || velocityCommit

                if shouldCommit {
                    finishTurn(direction: turnDirection, safeIndex: safeIndex, totalPages: totalPages)
                } else {
                    // Flutter page smoothly back down
                    isAnimatingCompletion = true
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                        flipProgress = 0
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
                        isTurning = false
                        isAnimatingCompletion = false
                    }
                }
            }
    }

    private func triggerAnimatedTurn(direction: TurnDirection, safeIndex: Int, totalPages: Int) {
        guard !isAnimatingCompletion else { return }
        if reduceMotion {
            applyPageIndexChange(direction: direction, safeIndex: safeIndex, totalPages: totalPages)
            return
        }
        turnDirection = direction
        flipProgress = 0.02
        isTurning = true
        finishTurn(direction: direction, safeIndex: safeIndex, totalPages: totalPages)
    }

    private func finishTurn(direction: TurnDirection, safeIndex: Int, totalPages: Int) {
        isAnimatingCompletion = true
        let duration: Double = reduceMotion ? 0.14 : 0.42

        let haptic = UIImpactFeedbackGenerator(style: .light)
        haptic.impactOccurred(intensity: 0.7)

        withAnimation(.easeInOut(duration: duration)) {
            flipProgress = 1.0
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            applyPageIndexChange(direction: direction, safeIndex: safeIndex, totalPages: totalPages)
            isTurning = false
            flipProgress = 0
            isAnimatingCompletion = false
        }
    }

    private func applyPageIndexChange(direction: TurnDirection, safeIndex: Int, totalPages: Int) {
        switch direction {
        case .forward:
            if safeIndex < totalPages - 1 {
                currentPageIndex = safeIndex + 1
            } else if chapter < totalChapters {
                openAtLastPageOnNextChapterLoad = false
                currentPageIndex = 0
                onChapterChange(chapter + 1)
            }
        case .backward:
            if safeIndex > 0 {
                currentPageIndex = safeIndex - 1
            } else if chapter > 1 {
                openAtLastPageOnNextChapterLoad = true
                onChapterChange(chapter - 1)
            }
        }
    }

    // MARK: - Pagination & Target Synchronization

    /// Splits the chapter's verses into full printed-book pages using exact `UIFont` bounding-rect
    /// text measurement so each page fills cleanly from top margin to bottom footer without big blank gaps.
    private func paginate(verses: [Verse], pageWidth: CGFloat, pageHeight: CGFloat) -> [[Verse]] {
        guard !verses.isEmpty else { return [[]] }

        // Exact available body area (pageHeight minus top header ~30pt, footer ~36pt, vertical padding ~14pt)
        let usableHeight = max(240, pageHeight - 82)
        // Exact text column width (pageWidth minus outer horizontal padding 24pt + inner verse padding 12pt)
        let usableTextWidth = max(160, pageWidth - 36)

        let uiFont = resolvedUIFont(size: fontSize)
        let numFont = UIFont.systemFont(ofSize: max(10, fontSize * 0.60), weight: .semibold)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = verseLineSpacing
        paragraphStyle.lineBreakMode = .byWordWrapping

        let bodyAttributes: [NSAttributedString.Key: Any] = [
            .font: uiFont,
            .paragraphStyle: paragraphStyle
        ]
        let numAttributes: [NSAttributedString.Key: Any] = [
            .font: numFont,
            .paragraphStyle: paragraphStyle
        ]

        let constraint = CGSize(width: usableTextWidth, height: .greatestFiniteMagnitude)
        let perVerseChrome: CGFloat = 10 // 6pt vertical padding + 4pt VStack spacing

        var result: [[Verse]] = []
        var currentBatch: [Verse] = []
        // Page 1 reserves compact space for the chapter title line (~36pt)
        var usedHeight: CGFloat = 36

        for verse in verses {
            let attributed = NSMutableAttributedString(string: "\(verse.verseNumber)\u{00A0}", attributes: numAttributes)
            attributed.append(NSAttributedString(string: verse.text, attributes: bodyAttributes))

            let measured = attributed.boundingRect(
                with: constraint,
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            )
            let verseHeight = ceil(measured.height) + perVerseChrome

            if !currentBatch.isEmpty && usedHeight + verseHeight > usableHeight {
                result.append(currentBatch)
                currentBatch = [verse]
                usedHeight = verseHeight
            } else {
                currentBatch.append(verse)
                usedHeight += verseHeight
            }
        }

        if !currentBatch.isEmpty {
            result.append(currentBatch)
        }
        return result.isEmpty ? [[]] : result
    }

    private func resolvedUIFont(size: CGFloat) -> UIFont {
        switch typographyStyle {
        case .scripture:
            for name in ["CormorantGaramond-Regular", "Cormorant Garamond Regular", "EBGaramond-Regular"] {
                if let font = UIFont(name: name, size: size) {
                    return font
                }
            }
            if let descriptor = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .body).withDesign(.serif) {
                return UIFont(descriptor: descriptor, size: size)
            }
            return UIFont.systemFont(ofSize: size)
        case .liturgical:
            if let descriptor = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .body).withDesign(.serif) {
                return UIFont(descriptor: descriptor, size: size)
            }
            return UIFont.systemFont(ofSize: size)
        case .clean:
            if let descriptor = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .body).withDesign(.rounded) {
                return UIFont(descriptor: descriptor, size: size)
            }
            return UIFont.systemFont(ofSize: size)
        }
    }

    private func syncInitialPage(pages: [[Verse]]) {
        if !targetVerses.isEmpty {
            jumpToTargetVersePage(pages: pages)
        } else {
            currentPageIndex = 0
        }
    }

    private func syncChapterChange(pages: [[Verse]]) {
        if openAtLastPageOnNextChapterLoad {
            openAtLastPageOnNextChapterLoad = false
            currentPageIndex = max(0, pages.count - 1)
        } else if !targetVerses.isEmpty {
            jumpToTargetVersePage(pages: pages)
        } else {
            currentPageIndex = 0
        }
    }

    private func jumpToTargetVersePage(pages: [[Verse]]) {
        guard let firstTarget = focusedTargetVerse ?? targetVerses.sorted().first else { return }
        if let idx = pages.firstIndex(where: { page in
            page.contains(where: { $0.verseNumber == firstTarget })
        }) {
            currentPageIndex = idx
        }
    }

    // MARK: - Highlight & Typography Helpers

    private func isTargetVerse(_ verse: Verse) -> Bool {
        if targetVerses.contains(verse.verseNumber) {
            return true
        }
        if let range = targetVerseRange, verse.verseNumber >= range.start && verse.verseNumber <= range.end {
            return true
        }
        return false
    }

    private func verseBackground(_ verse: Verse) -> Color {
        if isTargetVerse(verse) {
            return theme.accentColor.opacity(0.24)
        }
        if bookmarkedVerses.contains(verse.id) {
            return theme.accentColor.opacity(0.14)
        }
        return .clear
    }

    private var verseFont: Font {
        typographyStyle.readingFont(size: fontSize)
    }

    private var verseLineSpacing: CGFloat {
        typographyStyle.lineSpacing(base: fontSize >= 22 ? 5 : 3.5)
    }
}

// MARK: - Book Binding Spine (Raised Nerves & Leather Shading)

private struct CodexSpine: View {
    let accent: Color
    let highlight: Color
    let shadowTint: Color
    let ornate: Bool

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height

            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(
                    Gradient(colors: [
                        shadowTint.opacity(ornate ? 0.55 : 0.18),
                        accent.opacity(ornate ? 0.72 : 0.35),
                        accent.opacity(ornate ? 0.88 : 0.45),
                        shadowTint.opacity(ornate ? 0.65 : 0.25)
                    ]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: w, y: 0)
                )
            )

            if ornate {
                // Raised bookbinding bands (nerves)
                let bandPositions: [CGFloat] = [0.14, 0.32, 0.5, 0.68, 0.86]
                for frac in bandPositions {
                    let y = h * frac
                    let bandRect = CGRect(x: 1, y: y - 4, width: w - 2, height: 8)
                    context.fill(
                        Path(roundedRect: bandRect, cornerRadius: 2),
                        with: .linearGradient(
                            Gradient(colors: [
                                highlight.opacity(0.28),
                                accent.opacity(0.95),
                                shadowTint.opacity(0.5)
                            ]),
                            startPoint: CGPoint(x: 0, y: bandRect.minY),
                            endPoint: CGPoint(x: 0, y: bandRect.maxY)
                        )
                    )
                }
            }
        }
    }
}

// MARK: - Right Stacked Page Edges (Shrinks Visually as You Turn Pages)

private struct CodexPageEdgeStack: View {
    let remainingRatio: CGFloat
    let theme: ReadingTheme

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let activeWidth = max(3, w * (0.35 + remainingRatio * 0.65))

            // Background deckle base
            let baseRect = CGRect(x: 0, y: 4, width: activeWidth, height: h - 8)
            context.fill(
                Path(roundedRect: baseRect, cornerRadius: 2),
                with: .linearGradient(
                    Gradient(colors: [
                        theme.pageBackground,
                        theme.toolbarBackground,
                        theme.codexGildedEdgeColor.opacity(theme.showBookBinding ? 0.55 : 0.22)
                    ]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: activeWidth, y: 0)
                )
            )

            // Crisp individual paper leaf lines
            let leafCount = max(3, Int((3 + remainingRatio * 5).rounded()))
            for i in 1..<leafCount {
                let x = (CGFloat(i) / CGFloat(leafCount)) * activeWidth
                let line = Path(CGRect(x: x, y: 6, width: 0.6, height: h - 12))
                context.fill(line, with: .color(theme.codexShadowTint.opacity(0.18)))
            }
        }
    }
}

// MARK: - Reverse Side of Turning Leaf (Shown Past 90° Instead of Mirrored Text)

private struct CodexPageBackFace: View {
    let theme: ReadingTheme
    let progress: CGFloat

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    theme.toolbarBackground,
                    theme.pageBackground.opacity(0.94),
                    theme.toolbarBackground.opacity(0.85)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )

            // Faint translucent reverse-side lines mimicking thin Bible paper
            VStack(alignment: .leading, spacing: 14) {
                ForEach(0..<14, id: \.self) { row in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(theme.textColor.opacity(0.045))
                        .frame(width: row % 3 == 0 ? 170 : 230, height: 6)
                }
            }
            .padding(28)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(theme.accentColor.opacity(0.16), lineWidth: 1)
        )
    }
}

// MARK: - Moving Specular Sheen & Shading Across Turning Page

private struct PageFlexLightingOverlay: View {
    let progress: CGFloat
    let highlight: Color
    let shadowTint: Color

    var body: some View {
        let arc = sin(progress * .pi) // 0 at flat, 1 at 90° vertical peak
        let sheenPos = min(max(progress, 0.08), 0.92)

        LinearGradient(
            gradient: Gradient(stops: [
                .init(color: shadowTint.opacity(Double(arc * 0.22)), location: 0.0),
                .init(color: .clear, location: max(0.05, sheenPos - 0.22)),
                .init(color: highlight.opacity(Double(arc * 0.26)), location: sheenPos),
                .init(color: shadowTint.opacity(Double(arc * 0.18)), location: min(0.98, sheenPos + 0.24)),
                .init(color: shadowTint.opacity(Double(arc * 0.30)), location: 1.0)
            ]),
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}

// MARK: - Top & Bottom Gilded Page Trim

private struct CodexGildedEdges: View {
    let color: Color

    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [
                    color.opacity(0.16),
                    color.opacity(0.45),
                    color.opacity(0.24)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(height: 2.5)

            Spacer(minLength: 0)

            LinearGradient(
                colors: [
                    color.opacity(0.14),
                    color.opacity(0.38),
                    color.opacity(0.18)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(height: 2.5)
        }
    }
}
