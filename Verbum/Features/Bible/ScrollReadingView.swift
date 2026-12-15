import SwiftUI

struct ScrollReadingView: View {
    let chapterSections: [ChapterSection]
    let chapter: Int
    let totalChapters: Int
    let bookName: String
    let fontSize: CGFloat
    let typographyStyle: ReadingTypographyStyle
    let theme: ReadingTheme
    let isArticleMode: Bool
    let bookmarkedVerses: Set<String>
    let targetChapter: Int?
    let targetVerses: Set<Int>
    let targetVerseRange: (start: Int, end: Int)?
    let focusedTargetVerse: Int?
    let scrollTriggerCounter: Int
    let onTargetVerseConsumed: () -> Void
    let onVerseTap: (Verse) -> Void
    let onVisiblePositionChange: (Int, Int) -> Void
    let onReachEndOfLoadedChapters: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scrollOffset: CGFloat = 0        // positive points scrolled down from top
    @State private var contentHeight: CGFloat = 1
    @State private var viewportHeight: CGFloat = 500
    @State private var targetVerseVisible = false
    @State private var currentVisiblePosition: VersePosition = VersePosition(chapter: 1, verse: 1)

    init(
        chapterSections: [ChapterSection],
        chapter: Int,
        totalChapters: Int = 1,
        bookName: String,
        fontSize: CGFloat,
        typographyStyle: ReadingTypographyStyle,
        theme: ReadingTheme,
        isArticleMode: Bool = false,
        bookmarkedVerses: Set<String>,
        targetChapter: Int? = nil,
        targetVerses: Set<Int> = [],
        targetVerseRange: (start: Int, end: Int)? = nil,
        focusedTargetVerse: Int? = nil,
        scrollTriggerCounter: Int = 0,
        onTargetVerseConsumed: @escaping () -> Void = {},
        onVerseTap: @escaping (Verse) -> Void,
        onVisiblePositionChange: @escaping (Int, Int) -> Void = { _, _ in },
        onReachEndOfLoadedChapters: @escaping () -> Void = {}
    ) {
        self.chapterSections = chapterSections
        self.chapter = chapter
        self.totalChapters = totalChapters
        self.bookName = bookName
        self.fontSize = fontSize
        self.typographyStyle = typographyStyle
        self.theme = theme
        self.isArticleMode = isArticleMode
        self.bookmarkedVerses = bookmarkedVerses
        self.targetChapter = targetChapter
        self.targetVerses = targetVerses
        self.targetVerseRange = targetVerseRange
        self.focusedTargetVerse = focusedTargetVerse
        self.scrollTriggerCounter = scrollTriggerCounter
        self.onTargetVerseConsumed = onTargetVerseConsumed
        self.onVerseTap = onVerseTap
        self.onVisiblePositionChange = onVisiblePositionChange
        self.onReachEndOfLoadedChapters = onReachEndOfLoadedChapters
    }

    /// Continuous scroll progress (`0.0 ... 1.0`) across the entire book so the bottom roller
    /// stays rich while chapters remain ahead and finally empties at the end of the final chapter.
    private var scrollProgress: CGFloat {
        let scrollable = max(1, contentHeight - viewportHeight)
        let localFraction = min(max(scrollOffset / scrollable, 0), 1)

        guard totalChapters > 1 else { return localFraction }
        let firstLoaded = CGFloat(chapterSections.first?.chapter ?? chapter) - 1
        let lastLoaded = CGFloat(chapterSections.last?.chapter ?? chapter)
        let startFrac = firstLoaded / CGFloat(totalChapters)
        let endFrac = lastLoaded / CGFloat(totalChapters)
        return min(max(startFrac + (endFrac - startFrac) * localFraction, 0), 1)
    }

    private var topWoundRatio: CGFloat {
        0.05 + scrollProgress * 0.95
    }

    private var bottomWoundRatio: CGFloat {
        1.0 - scrollProgress * 0.95
    }

    /// Visibly swells from 22pt (slender rod) to 58pt (thick wound parchment bundle)
    private var topRollerHeight: CGFloat {
        22 + topWoundRatio * 36
    }

    /// Visibly shrinks from 58pt (full parchment bundle) down to 22pt (bare rod at end of book)
    private var bottomRollerHeight: CGFloat {
        22 + bottomWoundRatio * 36
    }

    /// Continuous radians of rotation directly coupled to scroll distance
    private var rollRadians: CGFloat {
        reduceMotion ? 0 : scrollOffset / 22.0
    }

    private var hasMoreChapters: Bool {
        (chapterSections.last?.chapter ?? chapter) < totalChapters
    }

    var body: some View {
        GeometryReader { outer in
            let isArticle = isArticleMode
            let effectiveTopHeight: CGFloat = isArticle ? 0 : topRollerHeight
            let effectiveBottomHeight: CGFloat = isArticle ? 0 : bottomRollerHeight
            let currentViewport = max(240, outer.size.height - effectiveTopHeight - effectiveBottomHeight)

            VStack(spacing: 0) {
                // TOP ROLLER — hidden in plain Article mode
                if !isArticle {
                    AncientScrollRoller(
                        isTop: true,
                        woundRatio: topWoundRatio,
                        rollAngle: rollRadians,
                        theme: theme
                    )
                    .frame(height: topRollerHeight)
                    .zIndex(2)
                    .accessibilityHidden(true)
                }

                // UNROLLED CONTINUOUS PARCHMENT SHEET (or clean web Article stream)
                ZStack {
                    ScrollViewReader { proxy in
                        scrollBody(currentViewport: currentViewport, proxy: proxy, isArticle: isArticle)
                    }

                    // Curved crease shadows — hidden in plain Article mode
                    if !isArticle {
                        ScrollRollerCreaseShadows(
                            shadowTint: theme.scrollShadowTint,
                            accent: theme.accentColor,
                            topIntensity: 0.4 + topWoundRatio * 0.5,
                            bottomIntensity: 0.4 + bottomWoundRatio * 0.5
                        )
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }

                    // Subtle side parchment edge shading (gives curved scroll depth)
                    if !isArticle && theme.showScrollDecor {
                        HStack(spacing: 0) {
                            LinearGradient(
                                colors: [theme.scrollShadowTint.opacity(0.14), .clear],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .frame(width: 14)

                            Spacer()

                            LinearGradient(
                                colors: [.clear, theme.scrollShadowTint.opacity(0.14)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .frame(width: 14)
                        }
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                }
                .clipped()
                .onAppear { viewportHeight = currentViewport }
                .onChange(of: currentViewport) { _, newValue in
                    viewportHeight = newValue
                }

                // BOTTOM ROLLER — hidden in plain Article mode
                if !isArticle {
                    AncientScrollRoller(
                        isTop: false,
                        woundRatio: bottomWoundRatio,
                        rollAngle: rollRadians,
                        theme: theme
                    )
                    .frame(height: bottomRollerHeight)
                    .zIndex(2)
                    .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.pageBackground)
            .overlay {
                if !isArticle && !reduceMotion && theme.showScrollDecor {
                    ScrollAmbientDust(accent: theme.accentColor)
                        .opacity(0.14)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: outer.size.width, height: outer.size.height)
        }
    }

    // MARK: - Continuous Multi-Chapter ScrollView with 120 FPS Geometry Tracking

    @ViewBuilder
    private func scrollBody(currentViewport: CGFloat, proxy: ScrollViewProxy, isArticle: Bool) -> some View {
        let lastLoadedChapter = chapterSections.last?.chapter
        let disableFold = reduceMotion || isArticle

        let baseScroll = ScrollView {
            LazyVStack(alignment: .leading, spacing: isArticle ? 10 : 14) {
                ForEach(chapterSections) { section in
                    // Chapter Header
                    if isArticle {
                        VStack(alignment: .leading, spacing: 6) {
                            if section.chapter != chapterSections.first?.chapter {
                                Divider()
                                    .padding(.vertical, 12)
                            }
                            Text("\(bookName) \(section.chapter)")
                                .font(VerbumTypography.headlineSmall)
                                .foregroundStyle(theme.chapterTitleColor)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, section.chapter == chapterSections.first?.chapter ? 8 : 4)
                        .padding(.bottom, 6)
                    } else {
                        VStack(spacing: 6) {
                            if section.chapter != chapterSections.first?.chapter {
                                ornamentalRule
                                    .padding(.top, 18)
                                    .padding(.bottom, 10)
                            }
                            Text(bookName.uppercased())
                                .font(VerbumTypography.labelMedium)
                                .tracking(2.4)
                                .foregroundStyle(theme.chapterTitleColor.opacity(0.8))
                            Text("CHAPTER \(section.chapter)")
                                .font(ScriptureTypography.bookTitle)
                                .foregroundStyle(theme.chapterTitleColor)
                            ornamentalRule
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)
                        .padding(.bottom, 10)
                        .visualEffect { [currentViewport, disableFold] content, geo in
                            Self.applyCylindricalFold(
                                content: content,
                                frame: geo.frame(in: .named("reader-scroll")),
                                viewportHeight: currentViewport,
                                reduceMotion: disableFold
                            )
                        }
                    }

                    // Verses of this chapter
                    ForEach(section.verses, id: \.id) { verse in
                        let isTargeted = isTargetVerse(verse)
                        let pos = VersePosition(chapter: section.chapter, verse: verse.verseNumber)
                        let isNearEndOfLastSection = section.chapter == lastLoadedChapter
                            && verse.verseNumber >= max(1, (section.verses.last?.verseNumber ?? 1) - 4)

                        Group {
                            if isArticle {
                                (
                                    Text("\(verse.verseNumber)\u{00A0}")
                                        .font(.system(size: max(11, fontSize * 0.62), weight: isTargeted ? .bold : .semibold))
                                        .baselineOffset(fontSize * 0.25)
                                        .foregroundColor(isTargeted ? theme.accentColor : theme.verseNumberColor)
                                    +
                                    Text(verse.text)
                                        .font(verseFont)
                                        .foregroundColor(theme.textColor)
                                )
                                .lineSpacing(verseLineSpacing)
                                .fixedSize(horizontal: false, vertical: true)
                            } else {
                                HStack(alignment: .top, spacing: 10) {
                                    Text("\(verse.verseNumber)")
                                        .font(VerbumTypography.labelSmall)
                                        .fontWeight(isTargeted ? .bold : .regular)
                                        .foregroundStyle(isTargeted ? theme.accentColor : theme.verseNumberColor)
                                        .frame(width: 24, alignment: .trailing)

                                    Text(verse.text)
                                        .font(verseFont)
                                        .lineSpacing(verseLineSpacing)
                                        .foregroundStyle(theme.textColor)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, isArticle ? 8 : VerbumSpacing.md)
                        .padding(.vertical, isArticle ? 4 : 8)
                        .background(
                            RoundedRectangle(cornerRadius: isArticle ? 8 : 12, style: .continuous)
                                .fill(verseBackground(verse))
                        )
                        .overlay(alignment: .leading) {
                            if isTargeted {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(theme.accentColor)
                                    .frame(width: 3)
                                    .padding(.vertical, 5)
                                    .padding(.leading, 3)
                            }
                        }
                        .visualEffect { [currentViewport, disableFold] content, geo in
                            Self.applyCylindricalFold(
                                content: content,
                                frame: geo.frame(in: .named("reader-scroll")),
                                viewportHeight: currentViewport,
                                reduceMotion: disableFold
                            )
                        }
                        .animation(
                            .easeInOut(duration: reduceMotion ? 0 : 0.25),
                            value: targetVerses
                        )
                        .contentShape(Rectangle())
                        .onTapGesture { onVerseTap(verse) }
                        .id(pos)
                        .onAppear {
                            if isNearEndOfLastSection && hasMoreChapters {
                                onReachEndOfLoadedChapters()
                            }
                        }
                        .background(
                            GeometryReader { geo in
                                Color.clear.preference(
                                    key: VerseFramePreferenceKey.self,
                                    value: [pos: geo.frame(in: .named("reader-scroll"))]
                                )
                            }
                        )
                    }
                }

                // Quiet ornamental flourish at the end of the entire book
                if !hasMoreChapters {
                    ornamentalRule
                        .frame(maxWidth: .infinity)
                        .padding(.top, 14)
                        .padding(.bottom, 28)
                }
            }
            .padding(.horizontal, VerbumSpacing.screenPadding)
            .padding(.vertical, VerbumSpacing.md)
            .background(
                GeometryReader { contentGeo in
                    Color.clear.preference(
                        key: ScrollMetricsPreferenceKey.self,
                        value: ScrollMetrics(
                            offsetY: max(0, -contentGeo.frame(in: .named("reader-scroll")).minY),
                            contentHeight: contentGeo.size.height,
                            containerHeight: currentViewport
                        )
                    )
                }
            )
        }
        .coordinateSpace(name: "reader-scroll")
        .task(id: scrollTriggerKey) {
            guard let focusVerse = resolvedFocusVerse else {
                targetVerseVisible = false
                return
            }
            let targetChap = targetChapter ?? chapter
            let hasTargetChapter = chapterSections.contains { $0.chapter == targetChap && !$0.verses.isEmpty }
            guard hasTargetChapter else { return }

            let targetPos = VersePosition(chapter: targetChap, verse: focusVerse)
            // Yield briefly so LazyVStack finishes initial layout before scrolling to offscreen verses
            try? await Task.sleep(nanoseconds: 60_000_000)
            guard !Task.isCancelled else { return }
            targetVerseVisible = true
            withAnimation(.easeInOut(duration: reduceMotion ? 0 : 0.35)) {
                proxy.scrollTo(targetPos, anchor: .center)
            }
        }
        .onPreferenceChange(VerseFramePreferenceKey.self) { frames in
            let screenMiddle = currentViewport / 2
            var closestPos: VersePosition?
            var closestDistance: CGFloat = .infinity
            for (pos, frame) in frames {
                let distance = abs(frame.midY - screenMiddle)
                if distance < closestDistance {
                    closestDistance = distance
                    closestPos = pos
                }
            }
            if let visiblePos = closestPos, visiblePos != currentVisiblePosition {
                currentVisiblePosition = visiblePos
                onVisiblePositionChange(visiblePos.chapter, visiblePos.verse)
            }
        }

        if #available(iOS 18.0, *) {
            baseScroll
                .onScrollGeometryChange(for: ScrollMetrics.self) { geo in
                    ScrollMetrics(
                        offsetY: max(0, geo.contentOffset.y + geo.contentInsets.top),
                        contentHeight: geo.contentSize.height,
                        containerHeight: geo.containerSize.height
                    )
                } action: { _, newMetrics in
                    scrollOffset = newMetrics.offsetY
                    if newMetrics.contentHeight > 0 {
                        contentHeight = newMetrics.contentHeight
                    }
                    if newMetrics.containerHeight > 0 {
                        viewportHeight = newMetrics.containerHeight
                    }
                    // Also trigger next chapter load if user scrolls within 350pt of bottom
                    if hasMoreChapters && newMetrics.contentHeight > 0 {
                        let distanceFromBottom = newMetrics.contentHeight - (newMetrics.offsetY + newMetrics.containerHeight)
                        if distanceFromBottom < 350 {
                            onReachEndOfLoadedChapters()
                        }
                    }
                }
        } else {
            baseScroll
                .onPreferenceChange(ScrollMetricsPreferenceKey.self) { metrics in
                    scrollOffset = metrics.offsetY
                    if metrics.contentHeight > 0 {
                        contentHeight = metrics.contentHeight
                    }
                    if hasMoreChapters && metrics.contentHeight > 0 {
                        let distanceFromBottom = metrics.contentHeight - (metrics.offsetY + currentViewport)
                        if distanceFromBottom < 350 {
                            onReachEndOfLoadedChapters()
                        }
                    }
                }
        }
    }

    // MARK: - 3D Cylindrical Fold Math (pure, Sendable-safe for visualEffect)

    nonisolated private static func applyCylindricalFold(
        content: EmptyVisualEffect,
        frame: CGRect,
        viewportHeight: CGFloat,
        reduceMotion: Bool
    ) -> some VisualEffect {
        guard !reduceMotion else {
            return content
                .rotation3DEffect(.zero, axis: (x: 1, y: 0, z: 0))
                .scaleEffect(x: 1, y: 1)
                .opacity(1)
        }

        let foldZone: CGFloat = 96
        let topDist = frame.minY
        let bottomDist = viewportHeight - frame.maxY

        var angle: Double = 0
        var scaleX: CGFloat = 1
        var scaleY: CGFloat = 1
        var opacity: Double = 1

        if topDist < foldZone {
            let t = min(max((foldZone - topDist) / foldZone, 0), 1)
            let eased = t * t
            angle = Double(eased * 66)
            scaleX = 1 - eased * 0.06
            scaleY = 1 - eased * 0.20
            opacity = Double(1 - eased * 0.68)
        } else if bottomDist < foldZone {
            let b = min(max((foldZone - bottomDist) / foldZone, 0), 1)
            let eased = b * b
            angle = Double(-eased * 66)
            scaleX = 1 - eased * 0.06
            scaleY = 1 - eased * 0.20
            opacity = Double(1 - eased * 0.68)
        }

        return content
            .rotation3DEffect(
                .degrees(angle),
                axis: (x: 1, y: 0, z: 0),
                anchor: angle >= 0 ? .bottom : .top,
                perspective: 0.42
            )
            .scaleEffect(x: scaleX, y: scaleY)
            .opacity(opacity)
    }

    // MARK: - Decorative Subviews

    private var ornamentalRule: some View {
        HStack(spacing: 10) {
            Rectangle()
                .fill(theme.accentColor.opacity(0.35))
                .frame(height: 1)
            Image(systemName: "diamond.fill")
                .font(.system(size: 7))
                .foregroundStyle(theme.accentColor.opacity(0.7))
            Rectangle()
                .fill(theme.accentColor.opacity(0.35))
                .frame(height: 1)
        }
        .frame(maxWidth: 180)
    }

    // MARK: - Helpers

    private var resolvedFocusVerse: Int? {
        focusedTargetVerse ?? targetVerses.sorted().first
    }

    private var scrollTriggerKey: String {
        let chap = targetChapter ?? chapter
        let focus = resolvedFocusVerse ?? 0
        let firstSectionCount = chapterSections.first?.verses.count ?? 0
        return "\(scrollTriggerCounter)_\(chap)_\(focus)_\(chapterSections.count)_\(firstSectionCount)"
    }

    private func isTargetVerse(_ verse: Verse) -> Bool {
        if let targetChapter, verse.chapter != targetChapter {
            return false
        }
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
        typographyStyle.lineSpacing(base: fontSize >= 22 ? 8 : 6)
    }
}

// MARK: - Physically-Rolling Ancient Scroll Cylinder

private struct AncientScrollRoller: View {
    let isTop: Bool
    let woundRatio: CGFloat
    let rollAngle: CGFloat
    let theme: ReadingTheme

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let knobWidth: CGFloat = theme.showScrollDecor ? 26 : 12
            let rollLeft = knobWidth
            let rollWidth = max(1, w - knobWidth * 2)

            // 1. Central wooden/brass spindle rod
            let rodHeight: CGFloat = 10
            let rodY = (h - rodHeight) / 2
            let rodRect = CGRect(x: 4, y: rodY, width: w - 8, height: rodHeight)
            context.fill(
                Path(roundedRect: rodRect, cornerRadius: 5),
                with: .linearGradient(
                    Gradient(colors: [
                        theme.accentColor.opacity(0.5),
                        theme.accentColor.opacity(0.9),
                        theme.scrollShadowTint.opacity(0.6)
                    ]),
                    startPoint: CGPoint(x: 0, y: rodY),
                    endPoint: CGPoint(x: 0, y: rodY + rodHeight)
                )
            )

            // 2. Turned wooden/gold end-knobs with rotating 3D fluted grooves
            if theme.showScrollDecor {
                let knobFlutes = 6
                for isLeft in [true, false] {
                    let finialX = isLeft ? 2.0 : (w - knobWidth + 2)
                    let finialW = knobWidth - 4
                    let finialH = min(h - 2, 26)
                    let finialY = (h - finialH) / 2
                    let finialRadius = finialH / 2
                    let finialCenterY = finialY + finialRadius
                    let finialRect = CGRect(x: finialX, y: finialY, width: finialW, height: finialH)

                    context.fill(
                        Path(roundedRect: finialRect, cornerRadius: 6),
                        with: .linearGradient(
                            Gradient(colors: [
                                theme.scrollShadowTint.opacity(0.45),
                                theme.decorativeHighlightTint.opacity(0.4),
                                theme.accentColor.opacity(0.92),
                                theme.scrollShadowTint.opacity(0.65)
                            ]),
                            startPoint: CGPoint(x: finialX, y: finialY),
                            endPoint: CGPoint(x: finialX, y: finialY + finialH)
                        )
                    )

                    for i in 0..<knobFlutes {
                        let base = (CGFloat(i) / CGFloat(knobFlutes)) * (.pi * 2)
                        let theta = wrapAngle(base - rollAngle)
                        if abs(theta) < .pi * 0.48 {
                            let y = finialCenterY + sin(theta) * (finialRadius - 2.5)
                            let facing = cos(theta)
                            let groove = Path(CGRect(x: finialX + 2.5, y: y - 0.9, width: finialW - 5, height: 1.8))
                            context.fill(groove, with: .color(theme.scrollShadowTint.opacity(0.42 * facing)))
                            let glint = Path(CGRect(x: finialX + 2.5, y: y + 0.9, width: finialW - 5, height: 0.9))
                            context.fill(glint, with: .color(theme.decorativeHighlightTint.opacity(0.5 * facing)))
                        }
                    }
                }
            }

            // 3. Main cylindrical wound parchment roll
            let cylinderHeight = max(14, h - 4)
            let cylinderY = isTop ? 2.0 : (h - cylinderHeight - 2.0)
            let radius = cylinderHeight / 2
            let centerY = cylinderY + radius
            let cylinderRect = CGRect(x: rollLeft, y: cylinderY, width: rollWidth, height: cylinderHeight)
            let cylinderPath = Path(roundedRect: cylinderRect, cornerRadius: radius * 0.85)

            context.fill(
                cylinderPath,
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: theme.scrollShadowTint.opacity(0.38), location: 0.0),
                        .init(color: theme.toolbarBackground, location: 0.16),
                        .init(color: theme.pageBackground, location: 0.34),
                        .init(color: theme.decorativeHighlightTint.opacity(0.65), location: 0.42),
                        .init(color: theme.pageBackground.opacity(0.95), location: 0.56),
                        .init(color: theme.toolbarBackground, location: 0.78),
                        .init(color: theme.scrollShadowTint.opacity(0.50), location: 1.0),
                    ]),
                    startPoint: CGPoint(x: w / 2, y: cylinderY),
                    endPoint: CGPoint(x: w / 2, y: cylinderY + cylinderHeight)
                )
            )

            // 4. Cylindrical projection of parchment wrap-seams rolling over the curved rod
            context.drawLayer { layer in
                layer.clip(to: cylinderPath)

                let bandCount = 8
                for i in 0..<bandCount {
                    let base = (CGFloat(i) / CGFloat(bandCount)) * (.pi * 2)
                    let theta = wrapAngle(base - rollAngle)
                    if abs(theta) < .pi * 0.49 {
                        let y = centerY + sin(theta) * (radius - 1)
                        let facing = cos(theta)
                        let bandHeight = max(0.8, 2.2 * facing)

                        if i % 2 == 0 {
                            let seamRect = CGRect(x: rollLeft + 4, y: y - bandHeight / 2, width: rollWidth - 8, height: bandHeight)
                            layer.fill(
                                Path(seamRect),
                                with: .color(theme.accentColor.opacity((0.20 + woundRatio * 0.22) * facing))
                            )
                            let rimHighlight = CGRect(x: rollLeft + 4, y: y + bandHeight / 2, width: rollWidth - 8, height: max(0.6, 1.1 * facing))
                            layer.fill(
                                Path(rimHighlight),
                                with: .color(theme.decorativeHighlightTint.opacity(0.38 * facing))
                            )
                        } else {
                            let softBandH = max(2.0, 5.5 * facing)
                            let softRect = CGRect(x: rollLeft + 6, y: y - softBandH / 2, width: rollWidth - 12, height: softBandH)
                            layer.fill(
                                Path(softRect),
                                with: .color(theme.scrollShadowTint.opacity((0.06 + woundRatio * 0.08) * facing))
                            )
                        }
                    }
                }
            }

            // 5. Spiral cross-section end-caps showing wound parchment layers
            let capWidth: CGFloat = min(13, 4.5 + woundRatio * 8.5)
            let ringCount = max(1, Int((1 + woundRatio * 4).rounded()))
            for capX in [rollLeft, rollLeft + rollWidth - capWidth] {
                let capRect = CGRect(x: capX, y: cylinderY + 1, width: capWidth, height: cylinderHeight - 2)
                context.fill(Path(ellipseIn: capRect), with: .color(theme.toolbarBackground))
                for r in 0..<ringCount {
                    let insetFrac = CGFloat(r) / CGFloat(ringCount + 1) * 0.42
                    let ringRect = capRect.insetBy(dx: capWidth * insetFrac, dy: cylinderHeight * insetFrac)
                    if ringRect.width > 1.5 && ringRect.height > 1.5 {
                        context.stroke(
                            Path(ellipseIn: ringRect),
                            with: .color(theme.accentColor.opacity(0.55 - insetFrac * 0.4)),
                            lineWidth: r == 0 ? 1.1 : 0.75
                        )
                    }
                }
            }

            // 6. Outer rim
            context.stroke(cylinderPath, with: .color(theme.accentColor.opacity(0.36)), lineWidth: 1)
        }
        .background(theme.toolbarBackground.opacity(0.35))
    }

    private func wrapAngle(_ angle: CGFloat) -> CGFloat {
        let twoPi = CGFloat.pi * 2
        var a = angle.truncatingRemainder(dividingBy: twoPi)
        if a > .pi { a -= twoPi }
        if a < -.pi { a += twoPi }
        return a
    }
}

// MARK: - Dynamic Roller Crease Shadows

private struct ScrollRollerCreaseShadows: View {
    let shadowTint: Color
    let accent: Color
    let topIntensity: CGFloat
    let bottomIntensity: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [
                    shadowTint.opacity(0.28 * topIntensity),
                    accent.opacity(0.08 * topIntensity),
                    .clear
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 36)

            Spacer(minLength: 0)

            LinearGradient(
                colors: [
                    .clear,
                    accent.opacity(0.08 * bottomIntensity),
                    shadowTint.opacity(0.28 * bottomIntensity)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 36)
        }
    }
}

// MARK: - Ambient dust particles

private struct ScrollAmbientDust: View {
    let accent: Color

    var body: some View {
        Canvas { context, size in
            for i in 0..<18 {
                let x = CGFloat((i * 37) % Int(size.width.rounded(.down).clamped(to: 1...800)))
                let y = CGFloat((i * 53) % Int(size.height.rounded(.down).clamped(to: 1...1600)))
                let radius = CGFloat((i % 4) + 1)
                let circle = Path(ellipseIn: CGRect(x: x, y: y, width: radius, height: radius))
                context.fill(circle, with: .color(accent.opacity(0.06)))
            }
        }
    }
}

// MARK: - Scroll Metrics & Preference Keys

private struct VersePosition: Hashable, Sendable {
    let chapter: Int
    let verse: Int
}

private struct ScrollMetrics: Equatable, Sendable {
    let offsetY: CGFloat
    let contentHeight: CGFloat
    let containerHeight: CGFloat
}

private struct ScrollMetricsPreferenceKey: PreferenceKey {
    static let defaultValue = ScrollMetrics(offsetY: 0, contentHeight: 1, containerHeight: 500)
    static func reduce(value: inout ScrollMetrics, nextValue: () -> ScrollMetrics) {
        value = nextValue()
    }
}

private struct VerseFramePreferenceKey: PreferenceKey {
    static let defaultValue: [VersePosition: CGRect] = [:]
    static func reduce(value: inout [VersePosition: CGRect], nextValue: () -> [VersePosition: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

private extension Comparable {
    func clamped(to limits: ClosedRange<Self>) -> Self {
        min(max(self, limits.lowerBound), limits.upperBound)
    }
}
