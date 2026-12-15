import SwiftUI

struct MissalScreen: View {
    @ObservedObject private var viewModel: MissalViewModel
    @Environment(\.colorScheme) private var colorScheme

    var onOpenInBible: ((BibleBook, Int, [Int]) -> Void)? = nil
    var onReflectWithAI: ((String) -> Void)? = nil

    @State private var showDatePickerSheet = false

    private var activeSeason: LiturgicalSeason {
        viewModel.selectedSeason
    }

    private var colors: VerbumColorScheme {
        LiturgicalThemeEngine.colorScheme(for: activeSeason, isDark: colorScheme == .dark)
    }

    private static let shortWeekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE"
        return formatter
    }()

    init(
        viewModel: MissalViewModel? = nil,
        onOpenInBible: ((BibleBook, Int, [Int]) -> Void)? = nil,
        onReflectWithAI: ((String) -> Void)? = nil
    ) {
        self._viewModel = ObservedObject(wrappedValue: viewModel ?? MissalViewModel())
        self.onOpenInBible = onOpenInBible
        self.onReflectWithAI = onReflectWithAI
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
                .padding(.horizontal, VerbumSpacing.screenPadding)
                .padding(.top, VerbumSpacing.sm)
                .padding(.bottom, VerbumSpacing.xs)

            weekRibbon
                .padding(.horizontal, VerbumSpacing.screenPadding)
                .padding(.bottom, VerbumSpacing.sm)

            Divider()

            switch viewModel.state {
            case .loading:
                VerbumLoadingView(message: "Loading Mass readings…")
            case .error(let message):
                VerbumErrorView(message: message) { viewModel.loadReadings(forceRefresh: true) }
            case .success(let readings):
                readingsContent(readings)
            }
        }
        .background(colors.background.ignoresSafeArea())
        .environment(\.verbumColors, colors)
        .environment(\.liturgicalSeason, activeSeason)
        .tint(colors.primary)
        .animation(.easeInOut(duration: 0.3), value: activeSeason)
        .sheet(isPresented: $showDatePickerSheet) {
            datePickerSheet
                .environment(\.verbumColors, colors)
                .environment(\.liturgicalSeason, activeSeason)
                .tint(colors.primary)
        }
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.isTodaySelected ? "Today's Mass" : "Daily Missal")
                    .font(VerbumTypography.headlineSmall)
                    .foregroundStyle(colors.onSurface)
                Text("Lectionary & Liturgical Calendar")
                    .font(VerbumTypography.bodySmall)
                    .foregroundStyle(colors.onSurfaceVariant)
            }

            Spacer()

            HStack(spacing: 8) {
                if !viewModel.isTodaySelected {
                    Button {
                        withAnimation(.snappy) {
                            viewModel.goToToday()
                        }
                    } label: {
                        Text("Today")
                            .font(VerbumTypography.labelMedium)
                            .foregroundStyle(colors.primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(
                                Capsule().fill(colors.primary.opacity(0.12))
                            )
                    }
                }

                Button {
                    showDatePickerSheet = true
                } label: {
                    Image(systemName: "calendar")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(colors.primary)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(colors.surfaceVariant.opacity(0.65)))
                        .overlay(Circle().stroke(colors.primary.opacity(0.1), lineWidth: 1))
                }
                .accessibilityLabel("Pick a date")
            }
        }
    }

    // MARK: - 7-Day Liturgical Ribbon

    private var weekRibbon: some View {
        HStack(spacing: 4) {
            Button {
                withAnimation(.snappy) { viewModel.stepWeek(by: -1) }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .frame(width: 26, height: 44)
            }
            .accessibilityLabel("Previous week")

            ForEach(viewModel.weekDays, id: \.self) { dayDate in
                let isSelected = Calendar.current.isDate(dayDate, inSameDayAs: viewModel.selectedDate)
                let isToday = Calendar.current.isDateInToday(dayDate)
                let litDay = viewModel.liturgicalDay(for: dayDate)

                Button {
                    withAnimation(.snappy) { viewModel.selectDate(dayDate) }
                } label: {
                    VStack(spacing: 4) {
                        Text(Self.shortWeekdayFormatter.string(from: dayDate).uppercased())
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(isSelected ? colors.onPrimary.opacity(0.85) : colors.onSurfaceVariant)

                        Text("\(Calendar.current.component(.day, from: dayDate))")
                            .font(VerbumTypography.labelLarge)
                            .fontWeight(isSelected || isToday ? .bold : .medium)
                            .foregroundStyle(isSelected ? colors.onPrimary : colors.onSurface)

                        Circle()
                            .fill(liturgicalSwatchColor(litDay.liturgicalColor))
                            .frame(width: 6, height: 6)
                            .overlay(
                                Circle()
                                    .stroke(
                                        litDay.liturgicalColor == .white
                                            ? (isSelected ? colors.onPrimary.opacity(0.6) : colors.onSurfaceVariant.opacity(0.35))
                                            : Color.clear,
                                        lineWidth: 0.8
                                    )
                            )
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(
                                isSelected
                                    ? colors.primary
                                    : (isToday ? colors.primaryContainer.opacity(0.55) : Color.clear)
                            )
                    )
                }
            }

            Button {
                withAnimation(.snappy) { viewModel.stepWeek(by: 1) }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .frame(width: 26, height: 44)
            }
            .accessibilityLabel("Next week")
        }
    }

    // MARK: - Readings Scroll Content

    private func readingsContent(_ readings: DailyReadings) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: VerbumSpacing.md) {
                    // Authoritative Liturgical Day Banner
                    liturgicalBanner(readings)
                        .padding(.horizontal, VerbumSpacing.screenPadding)

                    // Quick Jump Pills when readings are present
                    if !readings.readings.isEmpty {
                        readingJumpBar(readings: readings, proxy: proxy)
                    }

                    // Notice banner (offline / out of 30-day window)
                    if let notice = readings.notice {
                        noticeCard(notice, hasReadings: !readings.readings.isEmpty)
                            .padding(.horizontal, VerbumSpacing.screenPadding)
                    }

                    // Reading Cards
                    ForEach(readings.readings) { reading in
                        let resolvedBible = viewModel.resolveBibleNavigation(for: reading.reference)
                        MissalReadingCardView(
                            readingType: reading.type.displayName,
                            reference: reading.reference,
                            text: reading.text,
                            icon: reading.type.icon,
                            accentColor: liturgicalAccent(for: readings.liturgicalColor),
                            onOpenInBible: resolvedBible.flatMap { target in
                                guard let onOpenInBible else { return nil }
                                return { onOpenInBible(target.book, target.chapter, target.verses) }
                            },
                            onReflectWithAI: onReflectWithAI.map { handler in
                                {
                                    handler("Help me reflect on today's \(reading.type.displayName) (\(reading.reference)):\n\n\"\(reading.text)\"")
                                }
                            }
                        )
                        .id(reading.id)
                        .padding(.horizontal, VerbumSpacing.screenPadding)
                    }

                    // Daily Patristic Reflection (expandable)
                    if let commentary = readings.commentary {
                        commentaryCard(commentary)
                            .id("daily_commentary")
                            .padding(.horizontal, VerbumSpacing.screenPadding)
                    }

                    Spacer(minLength: VerbumSpacing.xxl + VerbumSpacing.lg)
                }
                .padding(.top, VerbumSpacing.md)
            }
            .refreshable {
                await viewModel.refresh()
            }
        }
    }

    // MARK: - Liturgical Day Banner

    private func liturgicalBanner(_ readings: DailyReadings) -> some View {
        let swatch = liturgicalSwatchColor(readings.liturgicalColor)

        return VStack(alignment: .leading, spacing: VerbumSpacing.sm) {
            HStack(spacing: 8) {
                // Liturgical vestment color badge
                HStack(spacing: 6) {
                    Circle()
                        .fill(swatch)
                        .frame(width: 10, height: 10)
                        .overlay(
                            Circle()
                                .stroke(
                                    readings.liturgicalColor == .white ? colors.onSurfaceVariant.opacity(0.4) : Color.clear,
                                    lineWidth: 1
                                )
                        )
                    Text("\(readings.liturgicalColor.displayName) · \(readings.rank.rawValue)".uppercased())
                        .font(.system(size: 11, weight: .semibold))
                        .tracking(1.0)
                        .foregroundStyle(colors.onPrimaryContainer)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(colors.surface.opacity(0.75)))

                Spacer()

                if let cycle = liturgicalCycleLabel(readings) {
                    Text(cycle)
                        .font(VerbumTypography.labelSmall)
                        .foregroundStyle(colors.onPrimaryContainer.opacity(0.8))
                }
            }

            Text(readings.primaryTitle)
                .font(ScriptureTypography.bookTitle)
                .foregroundStyle(colors.onPrimaryContainer)
                .fixedSize(horizontal: false, vertical: true)

            if let ferialTitle = readings.liturgicalTitle {
                Text(ferialTitle)
                    .font(VerbumTypography.bodySmall)
                    .foregroundStyle(colors.onPrimaryContainer.opacity(0.82))
            }

            HStack(spacing: VerbumSpacing.sm) {
                Label(readings.season.displayName, systemImage: "sparkles")
                    .font(VerbumTypography.labelMedium)
                    .foregroundStyle(colors.onPrimaryContainer.opacity(0.85))
                Text("•")
                    .foregroundStyle(colors.onPrimaryContainer.opacity(0.45))
                Text(readings.date)
                    .font(VerbumTypography.bodySmall)
                    .foregroundStyle(colors.onPrimaryContainer.opacity(0.8))
                    .lineLimit(1)
            }

            if let saint = readings.saintOfDay,
               !saint.isEmpty,
               saint.caseInsensitiveCompare(readings.primaryTitle) != .orderedSame {
                Divider()
                    .overlay(colors.onPrimaryContainer.opacity(0.14))
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "cross.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(colors.onPrimaryContainer.opacity(0.7))
                        .padding(.top, 3)
                    Text(saint)
                        .font(VerbumTypography.bodySmall)
                        .foregroundStyle(colors.onPrimaryContainer.opacity(0.88))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(VerbumSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 22)
                .fill(
                    LinearGradient(
                        colors: [colors.primaryContainer, colors.primaryContainer.opacity(0.55)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .stroke(colors.primary.opacity(0.14), lineWidth: 1)
        )
        .shadow(color: colors.primary.opacity(0.1), radius: 8, y: 4)
    }

    // MARK: - Reading Jump Bar

    private func readingJumpBar(readings: DailyReadings, proxy: ScrollViewProxy) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(readings.readings) { reading in
                    Button {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            proxy.scrollTo(reading.id, anchor: .top)
                        }
                    } label: {
                        Label(reading.type.shortLabel, systemImage: reading.type.icon)
                            .font(VerbumTypography.labelMedium)
                            .foregroundStyle(colors.primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(
                                Capsule().fill(colors.surfaceVariant.opacity(0.75))
                            )
                            .overlay(
                                Capsule().stroke(colors.primary.opacity(0.14), lineWidth: 1)
                            )
                    }
                }

                if readings.commentary != nil {
                    Button {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            viewModel.isCommentaryExpanded = true
                            proxy.scrollTo("daily_commentary", anchor: .top)
                        }
                    } label: {
                        Label("Reflection", systemImage: "quote.opening")
                            .font(VerbumTypography.labelMedium)
                            .foregroundStyle(colors.primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(
                                Capsule().fill(colors.surfaceVariant.opacity(0.75))
                            )
                            .overlay(
                                Capsule().stroke(colors.primary.opacity(0.14), lineWidth: 1)
                            )
                    }
                }
            }
            .padding(.horizontal, VerbumSpacing.screenPadding)
        }
    }

    // MARK: - Daily Reflection Card

    private func commentaryCard(_ commentary: DailyCommentary) -> some View {
        VStack(alignment: .leading, spacing: VerbumSpacing.sm) {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) {
                    viewModel.isCommentaryExpanded.toggle()
                }
            } label: {
                HStack(spacing: VerbumSpacing.sm) {
                    ZStack {
                        Circle()
                            .fill(colors.primary.opacity(0.12))
                            .frame(width: 32, height: 32)
                        Image(systemName: "quote.opening")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(colors.primary)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("DAILY REFLECTION")
                            .font(VerbumTypography.labelMedium)
                            .tracking(1.3)
                            .foregroundStyle(colors.primary)
                        Text(commentary.title)
                            .font(VerbumTypography.titleSmall)
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(viewModel.isCommentaryExpanded ? nil : 2)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer()
                    Image(systemName: viewModel.isCommentaryExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(colors.onSurfaceVariant)
                }
            }

            if viewModel.isCommentaryExpanded {
                Divider()
                    .overlay(colors.onSurfaceVariant.opacity(0.12))

                if let author = commentary.author, !author.isEmpty {
                    Text(author)
                        .font(VerbumTypography.labelMedium)
                        .foregroundStyle(colors.onSurfaceVariant)
                }

                Text(commentary.text)
                    .font(ScriptureTypography.verseText)
                    .lineSpacing(7)
                    .foregroundStyle(colors.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)

                if let source = commentary.source, !source.isEmpty {
                    Text(source)
                        .font(VerbumTypography.bodySmall)
                        .italic()
                        .foregroundStyle(colors.onSurfaceVariant)
                        .padding(.top, 2)
                }
            }
        }
        .padding(VerbumSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: VerbumShapes.large)
                .fill(colors.surfaceVariant.opacity(0.45))
        )
        .overlay(
            RoundedRectangle(cornerRadius: VerbumShapes.large)
                .stroke(colors.primary.opacity(0.12), lineWidth: 1)
        )
    }

    // MARK: - Notice Card

    private func noticeCard(_ message: String, hasReadings: Bool) -> some View {
        VStack(alignment: .leading, spacing: VerbumSpacing.sm) {
            HStack(alignment: .top, spacing: VerbumSpacing.sm) {
                Image(systemName: hasReadings ? "icloud.slash" : "calendar.badge.clock")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(colors.primary)
                    .padding(.top, 2)
                Text(message)
                    .font(VerbumTypography.bodyMedium)
                    .foregroundStyle(colors.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !hasReadings && !viewModel.isTodaySelected {
                Button {
                    withAnimation(.snappy) { viewModel.goToToday() }
                } label: {
                    Text("Jump to Today's Mass")
                        .font(VerbumTypography.labelLarge)
                        .foregroundStyle(colors.onPrimary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(colors.primary))
                }
                .padding(.top, VerbumSpacing.xs)
            }
        }
        .padding(VerbumSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: VerbumShapes.large)
                .fill(colors.surfaceVariant.opacity(0.55))
        )
    }

    // MARK: - Date Picker Sheet

    private var datePickerSheet: some View {
        NavigationStack {
            VStack(spacing: VerbumSpacing.md) {
                DatePicker(
                    "Select Mass Date",
                    selection: Binding(
                        get: { viewModel.selectedDate },
                        set: { newDate in
                            viewModel.selectDate(newDate)
                            showDatePickerSheet = false
                        }
                    ),
                    displayedComponents: .date
                )
                .datePickerStyle(.graphical)
                .tint(colors.primary)
                .padding(.horizontal, VerbumSpacing.md)

                Text("Live Mass readings are available within 30 days of today; full liturgical calendar feasts are available for any year.")
                    .font(VerbumTypography.bodySmall)
                    .foregroundStyle(colors.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, VerbumSpacing.lg)

                Spacer()
            }
            .navigationTitle("Select Date")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { showDatePickerSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Today") {
                        viewModel.goToToday()
                        showDatePickerSheet = false
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: - Liturgical Color Helpers

    private func liturgicalCycleLabel(_ readings: DailyReadings) -> String? {
        var parts: [String] = []
        if let year = readings.liturgicalYear, !year.isEmpty {
            parts.append(year.capitalized)
        }
        if let week = readings.psalterWeek {
            let roman = ["I", "II", "III", "IV"]
            let label = (1...4).contains(week) ? roman[week - 1] : "\(week)"
            parts.append("Psalter \(label)")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func liturgicalSwatchColor(_ color: LiturgicalColor) -> Color {
        switch color {
        case .white: return .white
        case .red: return Color(hex: 0xFFC62828)
        case .green: return Color(hex: 0xFF2E7D32)
        case .violet: return Color(hex: 0xFF6A1B9A)
        case .rose: return Color(hex: 0xFFD81B60)
        case .gold: return Color(hex: 0xFFD4A017)
        case .black: return Color(hex: 0xFF212121)
        }
    }

    private func liturgicalAccent(for color: LiturgicalColor) -> Color {
        switch color {
        case .white, .gold: return colors.primary
        case .rose: return Color(hex: 0xFFD81B60)
        case .red: return Color(hex: 0xFFC62828)
        case .green: return Color(hex: 0xFF2E7D32)
        case .violet: return Color(hex: 0xFF6A1B9A)
        case .black: return colors.onSurface
        }
    }
}
