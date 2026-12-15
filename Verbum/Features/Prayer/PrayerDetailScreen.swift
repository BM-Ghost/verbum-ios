import SwiftUI

struct PrayerDetailScreen: View {
    let prayer: Prayer
    var onOpenPassages: (([ScriptureTargetSegment]) -> Void)? = nil

    @ObservedObject private var progressStore = PrayerProgressStore.shared
    @Environment(\.verbumColors) private var colors

    @State private var languageMode: PrayerLanguageMode = .english
    @State private var fontSize: CGFloat = 19
    @State private var selectedNovenaDay: Int = 1
    @State private var hasMarkedPrayed = false

    // Scriptural Rosary interactive state
    @State private var selectedMysteryNumber: Int = 1
    @State private var activeBeadIndex: Int = 0 // 0...9 corresponds to Hail Mary 1...10
    @State private var rosaryDecadeViewMode: RosaryDecadeMode = .standard
    @State private var showOpeningPrayers = false
    @State private var showClosingPrayers = false
    @State private var completedMysteries: Set<Int> = []

    private enum PrayerLanguageMode: String, CaseIterable {
        case english = "English"
        case latin = "Latin"
        case both = "Both"
    }

    private enum RosaryDecadeMode: String, CaseIterable {
        case standard = "Standard"
        case beadByBead = "Verse per Bead"
    }

    private var novenaProgress: NovenaProgress {
        progressStore.progress(for: prayer.id)
    }

    private var activeNovenaDay: NovenaDay? {
        prayer.novenaDays.first(where: { $0.dayNumber == selectedNovenaDay }) ?? prayer.novenaDays.first
    }

    private var activeRosaryMystery: RosaryMystery? {
        prayer.rosaryMysteries.first(where: { $0.number == selectedMysteryNumber }) ?? prayer.rosaryMysteries.first
    }

    private var sharePayload: String {
        var result = "\(prayer.title)\n\n"
        if let mystery = activeRosaryMystery, prayer.isScripturalRosary {
            result += "\(ordinalLabel(mystery.number)) Mystery: \(mystery.title)\n"
            result += "Fruit of the Mystery: \(mystery.fruit)\n"
            result += "Scripture (\(mystery.scriptureRef)):\n\(mystery.scripturePassage)\n\n"
            result += "\(mystery.meditation)\n\n"
            result += mystery.closingPetition
        } else if let day = activeNovenaDay, prayer.isNovena {
            result += "Day \(day.dayNumber): \(day.title)\n"
            if !day.intention.isEmpty {
                result += "Intention: \(day.intention)\n\n"
            }
            result += "\(day.prayerText)"
            if let ref = day.scriptureRef {
                result += "\n(\(ref))"
            }
        } else {
            result += prayer.text
        }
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
                    HStack(spacing: 8) {
                        Text("\(prayer.category.emoji) \(prayer.category.displayName.uppercased())")
                            .font(VerbumTypography.labelMedium)
                            .tracking(1.2)
                            .foregroundStyle(colors.primary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(colors.primary.opacity(0.12)))

                        if let seasonRec = prayer.seasonRecommendation {
                            Text(seasonRec.displayName.uppercased())
                                .font(.system(size: 10, weight: .semibold))
                                .tracking(0.8)
                                .foregroundStyle(colors.onSurfaceVariant)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(colors.surfaceVariant.opacity(0.65)))
                        }
                    }

                    Text(prayer.title)
                        .font(ScriptureTypography.bookTitle)
                        .foregroundStyle(colors.onSurface)

                    if let source = prayer.source, source != "Traditional" {
                        Text("Source: \(source)")
                            .font(VerbumTypography.bodySmall)
                            .foregroundStyle(colors.onSurfaceVariant)
                    }
                }

                // Route to specialized devotional layout
                if prayer.isScripturalRosary {
                    rosarySection
                } else if prayer.isNovena && !prayer.novenaDays.isEmpty {
                    novenaSection
                } else {
                    standardPrayerSection
                }

                Spacer(minLength: VerbumSpacing.xxl)
            }
            .padding(VerbumSpacing.screenPadding)
        }
        .navigationTitle(prayer.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if prayer.isNovena {
                selectedNovenaDay = progressStore.progress(for: prayer.id).nextDayNumber
            }
            hasMarkedPrayed = progressStore.hasPrayedToday(prayer.id)
        }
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

    // MARK: - Interactive Scriptural Rosary Experience

    private var rosarySection: some View {
        VStack(alignment: .leading, spacing: VerbumSpacing.md) {
            // Opening Prayers (collapsible)
            collapsibleRosaryCard(
                title: "Opening Prayers",
                subtitle: "Sign of the Cross · Apostles' Creed · Our Father · 3 Hail Marys · Glory Be",
                isExpanded: $showOpeningPrayers
            ) {
                VStack(alignment: .leading, spacing: VerbumSpacing.sm) {
                    rosaryStepRow(label: "1. Sign of the Cross", body: "In the name of the Father, and of the Son, and of the Holy Spirit. Amen.")
                    rosaryStepRow(label: "2. Apostles' Creed", body: "I believe in God, the Father Almighty, Creator of heaven and earth, and in Jesus Christ, His only Son, our Lord, who was conceived by the Holy Spirit, born of the Virgin Mary, suffered under Pontius Pilate, was crucified, died and was buried; He descended into hell; on the third day He rose again from the dead; He ascended into heaven, and is seated at the right hand of God the Father Almighty; from there He will come to judge the living and the dead. I believe in the Holy Spirit, the holy Catholic Church, the communion of saints, the forgiveness of sins, the resurrection of the body, and life everlasting. Amen.")
                    rosaryStepRow(label: "3. Our Father", body: "Offer for the intentions of the Holy Father and the Church.")
                    rosaryStepRow(label: "4. Three Hail Marys", body: "For an increase in the theological virtues of Faith, Hope, and Charity.")
                    rosaryStepRow(label: "5. Glory Be", body: "Glory be to the Father, and to the Son, and to the Holy Spirit. As it was in the beginning, is now, and ever shall be, world without end. Amen.")
                }
            }

            // Mystery Selector + Progress
            VStack(alignment: .leading, spacing: VerbumSpacing.sm) {
                HStack {
                    Text("SCRIPTURAL MYSTERIES")
                        .font(VerbumTypography.labelMedium)
                        .tracking(1.3)
                        .foregroundStyle(colors.primary)
                    Spacer()
                    Text("\(completedMysteries.count) of \(prayer.rosaryMysteries.count) Decades")
                        .font(VerbumTypography.labelMedium)
                        .foregroundStyle(colors.onSurfaceVariant)
                }

                ProgressView(value: Double(completedMysteries.count), total: Double(max(1, prayer.rosaryMysteries.count)))
                    .tint(colors.primary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(prayer.rosaryMysteries) { mystery in
                            let isSelected = mystery.number == selectedMysteryNumber
                            let isDone = completedMysteries.contains(mystery.number)
                            Button {
                                withAnimation(.snappy) {
                                    selectedMysteryNumber = mystery.number
                                    activeBeadIndex = 0
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    if isDone {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 11))
                                    }
                                    Text("\(ordinalLabel(mystery.number))")
                                        .font(VerbumTypography.labelMedium)
                                }
                                .foregroundStyle(
                                    isSelected
                                        ? colors.onPrimary
                                        : (isDone ? colors.primary : colors.onSurface)
                                )
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(
                                    Capsule().fill(
                                        isSelected
                                            ? colors.primary
                                            : (isDone ? colors.primary.opacity(0.14) : colors.surfaceVariant.opacity(0.65))
                                    )
                                )
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            .padding(VerbumSpacing.md)
            .background(
                RoundedRectangle(cornerRadius: VerbumShapes.large)
                    .fill(colors.surfaceVariant.opacity(0.45))
            )

            // Active Mystery Detail Card
            if let mystery = activeRosaryMystery {
                VStack(alignment: .leading, spacing: VerbumSpacing.md) {
                    // Header row: Mystery ordinal + Fruit of the Mystery
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Text("\(ordinalLabel(mystery.number).uppercased()) MYSTERY")
                                .font(VerbumTypography.labelMedium)
                                .tracking(1.3)
                                .foregroundStyle(colors.primary)
                            Spacer()
                            Label(mystery.fruit, systemImage: "leaf.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(colors.primary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(colors.primary.opacity(0.1)))
                        }

                        Text(mystery.title)
                            .font(VerbumTypography.titleMedium)
                            .foregroundStyle(colors.onSurface)
                    }

                    // Primary Sacred Scripture Passage + Jump to Bible
                    VStack(alignment: .leading, spacing: VerbumSpacing.xs) {
                        HStack {
                            Label("SACRED SCRIPTURE", systemImage: "book.closed.fill")
                                .font(.system(size: 10, weight: .bold))
                                .tracking(1.1)
                                .foregroundStyle(colors.primary)
                            Spacer()
                            scriptureButton(reference: mystery.scriptureRef)
                        }

                        Text("\u{201C}\(mystery.scripturePassage)\u{201D}")
                            .font(.custom("EBGaramond-Italic", size: max(16, fontSize - 1)))
                            .lineSpacing(6)
                            .foregroundStyle(colors.onSurface)
                            .textSelection(.enabled)
                    }
                    .padding(VerbumSpacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: VerbumShapes.medium)
                            .fill(colors.primaryContainer.opacity(0.45))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: VerbumShapes.medium)
                            .stroke(colors.primary.opacity(0.14), lineWidth: 1)
                    )

                    // Contemplation
                    VStack(alignment: .leading, spacing: 4) {
                        Text("MEDITATION")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(1.1)
                            .foregroundStyle(colors.onSurfaceVariant)
                        Text(mystery.meditation)
                            .font(.custom("EBGaramond-Regular", size: fontSize))
                            .lineSpacing(7)
                            .foregroundStyle(colors.onSurface)
                    }

                    Divider()
                        .overlay(colors.onSurfaceVariant.opacity(0.12))

                    // Decade Prayer Guide (Standard Vatican/USCCB form + optional Scriptural Rosary beads)
                    VStack(alignment: .leading, spacing: VerbumSpacing.sm) {
                        Text("DECADE GUIDE")
                            .font(VerbumTypography.labelMedium)
                            .tracking(1.2)
                            .foregroundStyle(colors.primary)

                        Picker("Decade Mode", selection: $rosaryDecadeViewMode) {
                            ForEach(RosaryDecadeMode.allCases, id: \.self) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)

                        if rosaryDecadeViewMode == .standard {
                            standardDecadeView(mystery: mystery)
                        } else {
                            beadByBeadDecadeView(mystery: mystery)
                        }
                    }

                    // Closing Petition & Decade Completion
                    VStack(alignment: .leading, spacing: VerbumSpacing.sm) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("DECADE CLOSING · GLORY BE & FATIMA PRAYER")
                                .font(.system(size: 10, weight: .bold))
                                .tracking(1.0)
                                .foregroundStyle(colors.onSurfaceVariant)
                            Text(mystery.closingPetition)
                                .font(VerbumTypography.bodyMedium)
                                .italic()
                                .foregroundStyle(colors.onSurface)
                        }
                        .padding(VerbumSpacing.sm)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: VerbumShapes.medium)
                                .fill(colors.surfaceVariant.opacity(0.4))
                        )

                        let isDecadeComplete = completedMysteries.contains(mystery.number)
                        HStack(spacing: VerbumSpacing.sm) {
                            Button {
                                withAnimation(.snappy) {
                                    if isDecadeComplete {
                                        completedMysteries.remove(mystery.number)
                                    } else {
                                        completedMysteries.insert(mystery.number)
                                        if completedMysteries.count == prayer.rosaryMysteries.count {
                                            progressStore.recordPrayerOpened(prayerId: prayer.id)
                                            hasMarkedPrayed = true
                                        }
                                    }
                                }
                            } label: {
                                Label(
                                    isDecadeComplete ? "\(ordinalLabel(mystery.number)) Decade Prayed" : "Complete \(ordinalLabel(mystery.number)) Decade",
                                    systemImage: isDecadeComplete ? "checkmark.circle.fill" : "circle"
                                )
                                .font(VerbumTypography.labelLarge)
                                .foregroundStyle(isDecadeComplete ? colors.primary : colors.onPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(
                                    RoundedRectangle(cornerRadius: VerbumShapes.medium)
                                        .fill(isDecadeComplete ? colors.primary.opacity(0.14) : colors.primary)
                                )
                            }

                            if mystery.number < prayer.rosaryMysteries.count {
                                Button {
                                    withAnimation(.snappy) {
                                        completedMysteries.insert(mystery.number)
                                        selectedMysteryNumber = mystery.number + 1
                                        activeBeadIndex = 0
                                    }
                                } label: {
                                    Label("Next", systemImage: "arrow.right")
                                        .font(VerbumTypography.labelLarge)
                                        .foregroundStyle(colors.primary)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 12)
                                        .background(
                                            RoundedRectangle(cornerRadius: VerbumShapes.medium)
                                                .fill(colors.surfaceVariant.opacity(0.65))
                                        )
                                }
                            }
                        }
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
            }

            // Closing Prayers (collapsible)
            collapsibleRosaryCard(
                title: "Closing Prayers",
                subtitle: "Hail, Holy Queen (Salve Regina) · Concluding Rosary Collect",
                isExpanded: $showClosingPrayers
            ) {
                VStack(alignment: .leading, spacing: VerbumSpacing.sm) {
                    rosaryStepRow(
                        label: "Hail, Holy Queen (Salve Regina)",
                        body: "Hail, holy Queen, Mother of mercy, our life, our sweetness, and our hope. To thee do we cry, poor banished children of Eve. To thee do we send up our sighs, mourning and weeping in this valley of tears. Turn then, most gracious advocate, thine eyes of mercy toward us, and after this our exile, show unto us the blessed fruit of thy womb, Jesus. O clement, O loving, O sweet Virgin Mary.\n\nV. Pray for us, O holy Mother of God.\nR. That we may be made worthy of the promises of Christ."
                    )
                    rosaryStepRow(
                        label: "Concluding Prayer",
                        body: "O God, whose only-begotten Son, by His life, death, and resurrection, has purchased for us the rewards of eternal life, grant, we beseech Thee, that meditating upon these mysteries of the Most Holy Rosary of the Blessed Virgin Mary, we may imitate what they contain and obtain what they promise, through the same Christ our Lord. Amen."
                    )
                }
            }
        }
    }

    /// Standard liturgical/magisterial form (Rosarium Virginis Mariae §§29–33 & USCCB):
    /// Proclaim the primary Scripture passage above, pause briefly in silence, then pray
    /// 1 Our Father, 10 Hail Marys (optionally adding the traditional clausula after the name of Jesus),
    /// 1 Glory Be, and the Fatima Prayer.
    private func standardDecadeView(mystery: RosaryMystery) -> some View {
        let safeIndex = min(max(activeBeadIndex, 0), 9)

        return VStack(alignment: .leading, spacing: VerbumSpacing.sm) {
            Text("Standard form (Rosarium Virginis Mariae §§29–33): pause briefly in silence after the Scripture above, then pray 1 Our Father and 10 Hail Marys contemplating the mystery.")
                .font(VerbumTypography.bodySmall)
                .foregroundStyle(colors.onSurfaceVariant)

            // 10 interactive Hail Mary counter beads
            HStack(spacing: 6) {
                ForEach(0..<10, id: \.self) { idx in
                    let isCurrent = idx == safeIndex
                    let isPassed = idx < safeIndex
                    Button {
                        withAnimation(.snappy) { activeBeadIndex = idx }
                    } label: {
                        Text("\(idx + 1)")
                            .font(.system(size: 11, weight: isCurrent ? .bold : .medium))
                            .foregroundStyle(
                                isCurrent
                                    ? colors.onPrimary
                                    : (isPassed ? colors.primary : colors.onSurfaceVariant)
                            )
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                            .background(
                                Circle().fill(
                                    isCurrent
                                        ? colors.primary
                                        : (isPassed ? colors.primary.opacity(0.16) : colors.surfaceVariant.opacity(0.65))
                                )
                            )
                    }
                    .accessibilityLabel("Hail Mary \(idx + 1) of 10")
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("HAIL MARY \(safeIndex + 1) OF 10")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.0)
                    .foregroundStyle(colors.primary)

                if let clausula = mystery.clausula, !clausula.isEmpty {
                    Text("Hail Mary, full of grace, the Lord is with thee. Blessed art thou amongst women, and blessed is the fruit of thy womb, Jesus — \(clausula). Holy Mary, Mother of God, pray for us sinners, now and at the hour of our death. Amen.")
                        .font(.custom("EBGaramond-Regular", size: fontSize))
                        .lineSpacing(6)
                        .foregroundStyle(colors.onSurface)
                } else {
                    Text("Hail Mary, full of grace, the Lord is with thee. Blessed art thou amongst women, and blessed is the fruit of thy womb, Jesus. Holy Mary, Mother of God, pray for us sinners, now and at the hour of our death. Amen.")
                        .font(.custom("EBGaramond-Regular", size: fontSize))
                        .lineSpacing(6)
                        .foregroundStyle(colors.onSurface)
                }
            }
            .padding(VerbumSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: VerbumShapes.medium)
                    .fill(colors.surfaceVariant.opacity(0.38))
            )

            HStack(spacing: VerbumSpacing.sm) {
                Button {
                    withAnimation(.snappy) { activeBeadIndex = max(0, safeIndex - 1) }
                } label: {
                    Label("Previous", systemImage: "chevron.left")
                        .font(VerbumTypography.labelMedium)
                        .foregroundStyle(safeIndex > 0 ? colors.primary : colors.onSurfaceVariant.opacity(0.4))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(colors.surfaceVariant.opacity(0.55)))
                }
                .disabled(safeIndex == 0)

                Spacer()

                if safeIndex < 9 {
                    Button {
                        withAnimation(.snappy) { activeBeadIndex = safeIndex + 1 }
                    } label: {
                        Label("Next Hail Mary (\(safeIndex + 2)/10)", systemImage: "chevron.right")
                            .font(VerbumTypography.labelMedium)
                            .foregroundStyle(colors.onPrimary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(colors.primary))
                    }
                } else {
                    Text("10/10 — pray Glory Be & Fatima Prayer")
                        .font(VerbumTypography.labelMedium)
                        .foregroundStyle(colors.primary)
                }
            }
        }
    }

    private func beadByBeadDecadeView(mystery: RosaryMystery) -> some View {
        let safeIndex = min(max(activeBeadIndex, 0), max(0, mystery.decadeVerses.count - 1))
        let verse = mystery.decadeVerses.isEmpty ? mystery.scripturePassage : mystery.decadeVerses[safeIndex]

        return VStack(alignment: .leading, spacing: VerbumSpacing.sm) {
            Text("Optional Scriptural Rosary devotional aid: meditate on one verbatim Scripture verse before each Hail Mary.")
                .font(VerbumTypography.bodySmall)
                .foregroundStyle(colors.onSurfaceVariant)

            // 10 interactive bead dots
            HStack(spacing: 6) {
                ForEach(0..<mystery.decadeVerses.count, id: \.self) { idx in
                    let isCurrent = idx == safeIndex
                    let isPassed = idx < safeIndex
                    Button {
                        withAnimation(.snappy) { activeBeadIndex = idx }
                    } label: {
                        Text("\(idx + 1)")
                            .font(.system(size: 11, weight: isCurrent ? .bold : .medium))
                            .foregroundStyle(
                                isCurrent
                                    ? colors.onPrimary
                                    : (isPassed ? colors.primary : colors.onSurfaceVariant)
                            )
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                            .background(
                                Circle().fill(
                                    isCurrent
                                        ? colors.primary
                                        : (isPassed ? colors.primary.opacity(0.16) : colors.surfaceVariant.opacity(0.65))
                                )
                            )
                    }
                    .accessibilityLabel("Hail Mary bead \(idx + 1) of \(mystery.decadeVerses.count)")
                }
            }

            // Active Bead Scripture Verse
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("HAIL MARY \(safeIndex + 1) OF \(mystery.decadeVerses.count)")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1.0)
                        .foregroundStyle(colors.primary)
                    Spacer()
                    if let beadRef = extractTrailingReference(from: verse) {
                        scriptureButton(reference: beadRef)
                    }
                }

                Text(verse)
                    .font(.custom("EBGaramond-Regular", size: fontSize))
                    .lineSpacing(7)
                    .foregroundStyle(colors.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)

                Text("Hail Mary, full of grace, the Lord is with thee…")
                    .font(VerbumTypography.bodySmall)
                    .italic()
                    .foregroundStyle(colors.onSurfaceVariant)
                    .padding(.top, 2)
            }
            .padding(VerbumSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: VerbumShapes.medium)
                    .fill(colors.surfaceVariant.opacity(0.38))
            )

            // Bead stepping buttons
            HStack(spacing: VerbumSpacing.sm) {
                Button {
                    withAnimation(.snappy) {
                        activeBeadIndex = max(0, safeIndex - 1)
                    }
                } label: {
                    Label("Previous", systemImage: "chevron.left")
                        .font(VerbumTypography.labelMedium)
                        .foregroundStyle(safeIndex > 0 ? colors.primary : colors.onSurfaceVariant.opacity(0.4))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(colors.surfaceVariant.opacity(0.55)))
                }
                .disabled(safeIndex == 0)

                Spacer()

                if safeIndex < mystery.decadeVerses.count - 1 {
                    Button {
                        withAnimation(.snappy) {
                            activeBeadIndex = safeIndex + 1
                        }
                    } label: {
                        Label("Next Bead (\(safeIndex + 2)/\(mystery.decadeVerses.count))", systemImage: "chevron.right")
                            .font(VerbumTypography.labelMedium)
                            .foregroundStyle(colors.onPrimary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(colors.primary))
                    }
                } else {
                    Text("Decade complete — pray Glory Be")
                        .font(VerbumTypography.labelMedium)
                        .foregroundStyle(colors.primary)
                }
            }
        }
    }

    private func extractTrailingReference(from beadText: String) -> String? {
        guard let open = beadText.lastIndex(of: "("),
              let close = beadText.lastIndex(of: ")"),
              open < close else { return nil }
        let candidate = String(beadText[beadText.index(after: open)..<close])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return BibleRepository.resolveScriptureSegments(from: candidate).isEmpty ? nil : candidate
    }

    private func collapsibleRosaryCard<Content: View>(
        title: String,
        subtitle: String,
        isExpanded: Binding<Bool>,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: VerbumSpacing.sm) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isExpanded.wrappedValue.toggle()
                }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(VerbumTypography.titleSmall)
                            .foregroundStyle(colors.onSurface)
                        Text(subtitle)
                            .font(VerbumTypography.bodySmall)
                            .foregroundStyle(colors.onSurfaceVariant)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer()
                    Image(systemName: isExpanded.wrappedValue ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(colors.onSurfaceVariant)
                }
            }

            if isExpanded.wrappedValue {
                Divider()
                    .overlay(colors.onSurfaceVariant.opacity(0.12))
                content()
            }
        }
        .padding(VerbumSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: VerbumShapes.medium)
                .fill(colors.surfaceVariant.opacity(0.38))
        )
    }

    private func rosaryStepRow(label: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(VerbumTypography.labelMedium)
                .foregroundStyle(colors.primary)
            Text(body)
                .font(VerbumTypography.bodyMedium)
                .foregroundStyle(colors.onSurface)
                .lineSpacing(4)
        }
    }

    @ViewBuilder
    private func scriptureButton(reference: String) -> some View {
        let segments = BibleRepository.resolveScriptureSegments(from: reference)
        if let onOpenPassages, !segments.isEmpty {
            Button {
                onOpenPassages(segments)
            } label: {
                HStack(spacing: 4) {
                    Text(reference)
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 9, weight: .bold))
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(colors.primary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(colors.surface.opacity(0.85)))
                .overlay(Capsule().stroke(colors.primary.opacity(0.2), lineWidth: 1))
            }
            .accessibilityLabel("Read \(reference) in Bible")
        } else {
            Label(reference, systemImage: "book.closed.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(colors.primary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(colors.primary.opacity(0.1)))
        }
    }

    private func ordinalLabel(_ number: Int) -> String {
        switch number {
        case 1: return "1st"
        case 2: return "2nd"
        case 3: return "3rd"
        case 4: return "4th"
        case 5: return "5th"
        default: return "\(number)th"
        }
    }

    // MARK: - 9-Day Novena Experience

    private var novenaSection: some View {
        VStack(alignment: .leading, spacing: VerbumSpacing.md) {
            // Novena overview + progress tracker
            VStack(alignment: .leading, spacing: VerbumSpacing.sm) {
                HStack {
                    Text("NOVENA PROGRESS")
                        .font(VerbumTypography.labelMedium)
                        .tracking(1.3)
                        .foregroundStyle(colors.primary)
                    Spacer()
                    Text("\(novenaProgress.completedDays.count) of \(prayer.novenaDays.count) Days")
                        .font(VerbumTypography.labelMedium)
                        .foregroundStyle(colors.onSurfaceVariant)
                }

                ProgressView(value: Double(novenaProgress.completedDays.count), total: Double(max(1, prayer.novenaDays.count)))
                    .tint(colors.primary)

                // Day 1..9 pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(prayer.novenaDays) { day in
                            let isSelected = day.dayNumber == selectedNovenaDay
                            let isCompleted = novenaProgress.completedDays.contains(day.dayNumber)
                            Button {
                                withAnimation(.snappy) { selectedNovenaDay = day.dayNumber }
                            } label: {
                                HStack(spacing: 4) {
                                    if isCompleted {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 11))
                                    }
                                    Text("Day \(day.dayNumber)")
                                        .font(VerbumTypography.labelMedium)
                                }
                                .foregroundStyle(
                                    isSelected
                                        ? colors.onPrimary
                                        : (isCompleted ? colors.primary : colors.onSurface)
                                )
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(
                                    Capsule().fill(
                                        isSelected
                                            ? colors.primary
                                            : (isCompleted ? colors.primary.opacity(0.14) : colors.surfaceVariant.opacity(0.65))
                                    )
                                )
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            .padding(VerbumSpacing.md)
            .background(
                RoundedRectangle(cornerRadius: VerbumShapes.large)
                    .fill(colors.surfaceVariant.opacity(0.45))
            )

            // Active Day Card
            if let day = activeNovenaDay {
                let isDayCompleted = novenaProgress.completedDays.contains(day.dayNumber)

                VStack(alignment: .leading, spacing: VerbumSpacing.md) {
                    HStack {
                        Text("DAY \(day.dayNumber)")
                            .font(VerbumTypography.labelMedium)
                            .tracking(1.4)
                            .foregroundStyle(colors.primary)
                        Spacer()
                        if let ref = day.scriptureRef, !ref.isEmpty {
                            scriptureButton(reference: ref)
                        }
                    }

                    Text(day.title)
                        .font(VerbumTypography.titleMedium)
                        .foregroundStyle(colors.onSurface)

                    if !day.intention.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("DAILY INTENTION")
                                .font(.system(size: 10, weight: .bold))
                                .tracking(1.0)
                                .foregroundStyle(colors.onSurfaceVariant)
                            Text(day.intention)
                                .font(VerbumTypography.bodyMedium)
                                .italic()
                                .foregroundStyle(colors.onSurfaceVariant)
                        }
                        .padding(VerbumSpacing.sm)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: VerbumShapes.medium)
                                .fill(colors.surfaceVariant.opacity(0.4))
                        )
                    }

                    Text(day.prayerText)
                        .font(.custom("EBGaramond-Regular", size: fontSize))
                        .lineSpacing(8)
                        .foregroundStyle(colors.onSurface)
                        .textSelection(.enabled)

                    HStack(spacing: VerbumSpacing.sm) {
                        Button {
                            withAnimation(.snappy) {
                                progressStore.toggleNovenaDay(day.dayNumber, for: prayer.id)
                                hasMarkedPrayed = true
                            }
                        } label: {
                            Label(
                                isDayCompleted ? "Day \(day.dayNumber) Completed" : "Mark Day \(day.dayNumber) Complete",
                                systemImage: isDayCompleted ? "checkmark.circle.fill" : "circle"
                            )
                            .font(VerbumTypography.labelLarge)
                            .foregroundStyle(isDayCompleted ? colors.primary : colors.onPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(
                                RoundedRectangle(cornerRadius: VerbumShapes.medium)
                                    .fill(isDayCompleted ? colors.primary.opacity(0.14) : colors.primary)
                            )
                        }

                        if isDayCompleted && day.dayNumber < prayer.novenaDays.count {
                            Button {
                                withAnimation(.snappy) { selectedNovenaDay = day.dayNumber + 1 }
                            } label: {
                                Label("Next", systemImage: "arrow.right")
                                    .font(VerbumTypography.labelLarge)
                                    .foregroundStyle(colors.primary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 12)
                                    .background(
                                        RoundedRectangle(cornerRadius: VerbumShapes.medium)
                                            .fill(colors.surfaceVariant.opacity(0.65))
                                    )
                            }
                        }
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
            }

            // Traditional invocation / Latin motto
            VStack(alignment: .leading, spacing: VerbumSpacing.xs) {
                Text("ABOUT THIS NOVENA")
                    .font(VerbumTypography.labelMedium)
                    .tracking(1.2)
                    .foregroundStyle(colors.onSurfaceVariant)
                Text(prayer.text)
                    .font(VerbumTypography.bodyMedium)
                    .foregroundStyle(colors.onSurfaceVariant)
                if let latin = prayer.latinText {
                    Text(latin)
                        .font(.custom("EBGaramond-Italic", size: 17))
                        .foregroundStyle(colors.primary)
                        .padding(.top, 2)
                }
                if !novenaProgress.completedDays.isEmpty {
                    Button("Reset Novena Progress") {
                        withAnimation(.snappy) {
                            progressStore.resetNovena(prayer.id)
                            selectedNovenaDay = 1
                        }
                    }
                    .font(VerbumTypography.labelMedium)
                    .foregroundStyle(colors.onSurfaceVariant)
                    .padding(.top, 4)
                }
            }
            .padding(VerbumSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: VerbumShapes.medium)
                    .fill(colors.surfaceVariant.opacity(0.35))
            )
        }
    }

    // MARK: - Standard Prayer View

    private var standardPrayerSection: some View {
        VStack(alignment: .leading, spacing: VerbumSpacing.lg) {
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

            // Prayed Today action so engagement feeds back into local suggestions
            Button {
                withAnimation(.snappy) {
                    progressStore.recordPrayerOpened(prayerId: prayer.id)
                    hasMarkedPrayed = true
                }
            } label: {
                Label(
                    hasMarkedPrayed ? "Prayed Today" : "Mark as Prayed Today",
                    systemImage: hasMarkedPrayed ? "checkmark.circle.fill" : "hands.clap.fill"
                )
                .font(VerbumTypography.labelLarge)
                .foregroundStyle(hasMarkedPrayed ? colors.primary : colors.onPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(
                    RoundedRectangle(cornerRadius: VerbumShapes.medium)
                        .fill(hasMarkedPrayed ? colors.primary.opacity(0.14) : colors.primary)
                )
            }
        }
    }
}
