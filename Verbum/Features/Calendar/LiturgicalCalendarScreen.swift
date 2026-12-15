import SwiftUI

struct LiturgicalCalendarScreen: View {
    @StateObject private var viewModel = CalendarViewModel()
    @Environment(\.colorScheme) private var colorScheme

    var onOpenMissalForDate: ((Date) -> Void)? = nil

    private let weekdaySymbols = Calendar.current.shortStandaloneWeekdaySymbols

    private var activeSeason: LiturgicalSeason {
        viewModel.selectedDay.season
    }

    private var colors: VerbumColorScheme {
        LiturgicalThemeEngine.colorScheme(for: activeSeason, isDark: colorScheme == .dark)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: VerbumSpacing.lg) {
                // Month navigation
                HStack {
                    Button { viewModel.previousMonth() } label: {
                        Image(systemName: "chevron.left")
                            .foregroundStyle(colors.primary)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(colors.surfaceVariant.opacity(0.6)))
                    }
                    .accessibilityLabel("Previous month")

                    Spacer()

                    HStack(spacing: 6) {
                        Text(viewModel.monthTitle)
                            .font(VerbumTypography.headlineSmall)
                        if viewModel.isLoadingCalendar {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(colors.primary)
                        }
                    }

                    Spacer()

                    Button { viewModel.nextMonth() } label: {
                        Image(systemName: "chevron.right")
                            .foregroundStyle(colors.primary)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(colors.surfaceVariant.opacity(0.6)))
                    }
                    .accessibilityLabel("Next month")
                }
                .padding(.horizontal, VerbumSpacing.screenPadding)

                HStack(spacing: 0) {
                    ForEach(weekdaySymbols, id: \.self) { symbol in
                        Text(symbol.uppercased())
                            .font(VerbumTypography.labelSmall)
                            .foregroundStyle(colors.onSurfaceVariant)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, VerbumSpacing.screenPadding)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: VerbumSpacing.xs), count: 7), spacing: VerbumSpacing.xs) {
                    ForEach(viewModel.monthDays, id: \.self) { dayDate in
                        let litDay = viewModel.getLiturgicalDay(for: dayDate)
                        let isSelected = Calendar.current.isDate(dayDate, inSameDayAs: viewModel.selectedDate)
                        let isToday = Calendar.current.isDateInToday(dayDate)
                        let inCurrentMonth = Calendar.current.isDate(dayDate, equalTo: viewModel.selectedDate, toGranularity: .month)

                        Button {
                            viewModel.selectDate(dayDate)
                        } label: {
                            VStack(spacing: 4) {
                                Text("\(Calendar.current.component(.day, from: dayDate))")
                                    .font(VerbumTypography.bodyMedium)
                                    .fontWeight(isSelected || isToday ? .bold : .regular)
                                    .foregroundStyle(
                                        isSelected ? colors.onPrimary :
                                            (inCurrentMonth ? colors.onSurface : colors.onSurfaceVariant.opacity(0.45))
                                    )
                                Circle()
                                    .fill(liturgicalSwiftColor(litDay.liturgicalColor))
                                    .frame(width: 6, height: 6)
                                    .overlay(
                                        Circle()
                                            .stroke(
                                                litDay.liturgicalColor == .white
                                                    ? (isSelected ? colors.onPrimary.opacity(0.6) : colors.onSurfaceVariant.opacity(0.4))
                                                    : Color.clear,
                                                lineWidth: 0.8
                                            )
                                    )
                                    .opacity(inCurrentMonth ? 1 : 0.45)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: VerbumShapes.medium)
                                    .fill(isSelected ? colors.primary : (isToday ? colors.primaryContainer.opacity(0.55) : Color.clear))
                            )
                        }
                    }
                }
                .padding(.horizontal, VerbumSpacing.screenPadding)

                Divider()

                // Selected day details
                VStack(alignment: .leading, spacing: VerbumSpacing.md) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(liturgicalSwiftColor(viewModel.selectedDay.liturgicalColor))
                            .frame(width: 12, height: 12)
                            .overlay(
                                Circle()
                                    .stroke(
                                        viewModel.selectedDay.liturgicalColor == .white ? colors.onSurfaceVariant.opacity(0.4) : Color.clear,
                                        lineWidth: 1
                                    )
                            )
                        Text("\(viewModel.selectedDay.liturgicalColor.displayName) · \(viewModel.selectedDay.season.displayName)")
                            .font(VerbumTypography.bodyMedium)
                            .foregroundStyle(colors.primary)

                        Spacer()

                        if let psalter = viewModel.selectedDay.psalterWeek {
                            let roman = ["I", "II", "III", "IV"]
                            let label = (1...4).contains(psalter) ? roman[psalter - 1] : "\(psalter)"
                            Text("Psalter \(label)")
                                .font(VerbumTypography.labelSmall)
                                .foregroundStyle(colors.onSurfaceVariant)
                        }
                    }

                    Text(viewModel.selectedDay.celebration)
                        .font(ScriptureTypography.bookTitle)
                        .foregroundStyle(colors.onSurface)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: VerbumSpacing.md) {
                        HStack(spacing: 6) {
                            Image(systemName: "star.fill")
                                .font(VerbumTypography.labelSmall)
                                .foregroundStyle(colors.primary)
                            Text(viewModel.selectedDay.rank.rawValue)
                                .font(VerbumTypography.bodySmall)
                                .foregroundStyle(colors.onSurfaceVariant)
                        }

                        if let year = viewModel.selectedDay.liturgicalYear, !year.isEmpty {
                            Text("•")
                                .foregroundStyle(colors.onSurfaceVariant.opacity(0.5))
                            Text(year.capitalized)
                                .font(VerbumTypography.bodySmall)
                                .foregroundStyle(colors.onSurfaceVariant)
                        }
                    }

                    if let saint = viewModel.selectedDay.saintOfDay,
                       saint.caseInsensitiveCompare(viewModel.selectedDay.celebration) != .orderedSame {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "person.fill")
                                .font(VerbumTypography.labelSmall)
                                .foregroundStyle(colors.primary)
                                .padding(.top, 2)
                            Text(saint)
                                .font(VerbumTypography.bodyMedium)
                                .foregroundStyle(colors.onSurface)
                        }
                    }

                    if !viewModel.selectedDay.optionalMemorials.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("ALSO COMMEMORATED")
                                .font(VerbumTypography.labelSmall)
                                .tracking(1.1)
                                .foregroundStyle(colors.onSurfaceVariant)
                            ForEach(viewModel.selectedDay.optionalMemorials, id: \.self) { memorial in
                                Text("• \(memorial)")
                                    .font(VerbumTypography.bodySmall)
                                    .foregroundStyle(colors.onSurface.opacity(0.85))
                            }
                        }
                        .padding(.top, 2)
                    }

                    if let onOpenMissalForDate {
                        Button {
                            onOpenMissalForDate(viewModel.selectedDate)
                        } label: {
                            HStack {
                                Label("Read Mass Readings", systemImage: "building.columns.fill")
                                    .font(VerbumTypography.labelLarge)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .semibold))
                            }
                            .foregroundStyle(colors.onPrimary)
                            .padding(.horizontal, VerbumSpacing.md)
                            .padding(.vertical, 12)
                            .background(
                                RoundedRectangle(cornerRadius: VerbumShapes.medium)
                                    .fill(colors.primary)
                            )
                        }
                        .padding(.top, VerbumSpacing.xs)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(VerbumSpacing.lg)
                .background(
                    RoundedRectangle(cornerRadius: VerbumShapes.large)
                        .fill(colors.surfaceVariant.opacity(0.5))
                )
                .padding(.horizontal, VerbumSpacing.screenPadding)
            }
            .padding(.vertical, VerbumSpacing.lg)
        }
        .navigationTitle("Liturgical Calendar")
        .navigationBarTitleDisplayMode(.inline)
        .background(colors.background.ignoresSafeArea())
        .environment(\.verbumColors, colors)
        .environment(\.liturgicalSeason, activeSeason)
        .tint(colors.primary)
        .animation(.easeInOut(duration: 0.3), value: activeSeason)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Today") {
                    viewModel.goToToday()
                }
                .font(VerbumTypography.labelLarge)
            }
        }
    }

    private func liturgicalSwiftColor(_ color: LiturgicalColor) -> Color {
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
}
