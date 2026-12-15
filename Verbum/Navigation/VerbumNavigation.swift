import SwiftUI

enum VerbumTab: String, CaseIterable {
    case home, bible, missal, prayer, community

    var title: String {
        switch self {
        case .home: return "Home"
        case .bible: return "Bible"
        case .missal: return "Missal"
        case .prayer: return "Prayer"
        case .community: return "Community"
        }
    }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .bible: return "book.fill"
        case .missal: return "building.columns.fill"
        case .prayer: return "hands.clap.fill"
        case .community: return "person.3.fill"
        }
    }
}

struct VerbumNavigation: View {
    @State private var selectedTab: VerbumTab = .home
    @State private var showAiChat = false
    @State private var showCreatePost = false
    @State private var homePath = NavigationPath()
    @State private var biblePath = NavigationPath()
    @State private var missalPath = NavigationPath()
    @State private var prayerPath = NavigationPath()
    @StateObject private var communityViewModel = CommunityViewModel()
    @StateObject private var missalViewModel = MissalViewModel()
    @State private var aiInitialPrompt: String?

    @EnvironmentObject private var seasonalState: SeasonalState
    @Environment(\.verbumColors) private var defaultColors
    @Environment(\.colorScheme) private var colorScheme

    /// Adapts tab bar & FAB accent color while browsing another liturgical season in the Missal,
    /// and automatically reverts to the default current season color as soon as the user exits Missal.
    private var activeColors: VerbumColorScheme {
        if selectedTab == .missal && missalPath.isEmpty {
            return LiturgicalThemeEngine.colorScheme(for: missalViewModel.selectedSeason, isDark: colorScheme == .dark)
        }
        return defaultColors
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                NavigationStack(path: $homePath) {
                    HomeScreen(
                        onNavigateToBible: { selectedTab = .bible },
                        onContinueReading: { bookId, chapter, verse in
                            guard let book = BibleRepository.allBooks.first(where: { $0.id == bookId }) else { return }
                            homePath.append(VerbumRoute.bibleReaderAt(book, chapter: chapter, verse: verse))
                        },
                        onNavigateToMissal: { selectedTab = .missal },
                        onNavigateToAiChat: { showAiChat = true },
                        onNavigateToPrayer: { selectedTab = .prayer },
                        onOpenPrayer: { prayer in
                            homePath.append(VerbumRoute.prayerDetail(prayer))
                        },
                        onNavigateToProfile: { homePath.append(VerbumRoute.profile) },
                        onNavigateToCommunity: { selectedTab = .community },
                        onNavigateToCalendar: { homePath.append(VerbumRoute.calendar) }
                    )
                    .navigationDestination(for: VerbumRoute.self) { route in
                        routeDestination(route, path: $homePath)
                    }
                }
                .tabItem {
                    Label(VerbumTab.home.title, systemImage: VerbumTab.home.icon)
                }
                .tag(VerbumTab.home)

                NavigationStack(path: $biblePath) {
                    BibleScreen(onSelectBook: { book, chapter, verse, verses in
                        if let verses = verses, !verses.isEmpty {
                            // Group multiple search results into sequential navigable segments, starting at the tapped verse
                            let segments = ScriptureTargetSegment.from(verses: verses)
                            let startIndex = segments.firstIndex(where: {
                                $0.bookId == book.id
                                    && (chapter == nil || $0.chapter == chapter)
                                    && (verse == nil || $0.verses.contains(verse ?? -1))
                            }) ?? 0
                            biblePath.append(VerbumRoute.bibleReaderPassages(segments, startIndex: startIndex))
                        } else if let chapter = chapter, let verse = verse {
                            biblePath.append(VerbumRoute.bibleReaderAt(book, chapter: chapter, verse: verse))
                        } else {
                            biblePath.append(VerbumRoute.bibleReader(book))
                        }
                    })
                    .navigationDestination(for: VerbumRoute.self) { route in
                        routeDestination(route, path: $biblePath)
                    }
                }
                .tabItem {
                    Label(VerbumTab.bible.title, systemImage: VerbumTab.bible.icon)
                }
                .tag(VerbumTab.bible)

                NavigationStack(path: $missalPath) {
                    MissalScreen(
                        viewModel: missalViewModel,
                        onOpenInBible: { book, chapter, verses in
                            let segments = ScriptureTargetSegment.grouped(book: book, chapter: chapter, verses: verses)
                            missalPath.append(VerbumRoute.bibleReaderPassages(segments, startIndex: 0))
                        },
                        onReflectWithAI: { prompt in
                            aiInitialPrompt = prompt
                            showAiChat = true
                        }
                    )
                    .navigationDestination(for: VerbumRoute.self) { route in
                        routeDestination(route, path: $missalPath)
                    }
                }
                .tabItem {
                    Label(VerbumTab.missal.title, systemImage: VerbumTab.missal.icon)
                }
                .tag(VerbumTab.missal)

                NavigationStack(path: $prayerPath) {
                    PrayerScreen(onSelectPrayer: { prayer in
                        prayerPath.append(VerbumRoute.prayerDetail(prayer))
                    })
                    .navigationDestination(for: VerbumRoute.self) { route in
                        routeDestination(route, path: $prayerPath)
                    }
                }
                .tabItem {
                    Label(VerbumTab.prayer.title, systemImage: VerbumTab.prayer.icon)
                }
                .tag(VerbumTab.prayer)

                NavigationStack {
                    CommunityFeedScreen(
                        viewModel: communityViewModel,
                        onCreatePost: { showCreatePost = true }
                    )
                }
                .tabItem {
                    Label(VerbumTab.community.title, systemImage: VerbumTab.community.icon)
                }
                .tag(VerbumTab.community)
            }
            .tint(activeColors.primary)

            // AI FAB
            Button { showAiChat = true } label: {
                Image(systemName: "sparkles")
                    .font(VerbumTypography.headlineSmall)
                    .foregroundStyle(activeColors.onPrimary)
                    .frame(width: 56, height: 56)
                    .background(
                        Circle().fill(activeColors.primary)
                            .shadow(color: activeColors.primary.opacity(0.3), radius: 8, y: 4)
                    )
            }
            .offset(y: -30)
        }
        .animation(.easeInOut(duration: 0.3), value: missalViewModel.selectedSeason)
        .animation(.easeInOut(duration: 0.25), value: selectedTab)
        .onChange(of: selectedTab) { oldTab, newTab in
            // When exiting the Missal tab, restore Missal to today's default liturgical season.
            if oldTab == .missal && newTab != .missal && !missalViewModel.isTodaySelected {
                missalViewModel.goToToday()
            }
        }
        .sheet(isPresented: $showAiChat) {
            NavigationStack {
                AiChatScreen(initialPrompt: aiInitialPrompt)
            }
            .environment(\.verbumColors, activeColors)
            .tint(activeColors.primary)
        }
        .onChange(of: showAiChat) { _, newValue in
            if !newValue {
                aiInitialPrompt = nil
            }
        }
        .sheet(isPresented: $showCreatePost) {
            CreatePostScreen { verseReference, verseText, reflection, tags in
                communityViewModel.createPost(
                    verseReference: verseReference,
                    verseText: verseText,
                    reflection: reflection,
                    tags: tags
                )
            }
        }
    }

    @ViewBuilder
    private func routeDestination(_ route: VerbumRoute, path: Binding<NavigationPath>) -> some View {
        switch route {
        case .bibleReader(let book):
            BibleReaderScreen(book: book) { context in
                aiInitialPrompt = context
                showAiChat = true
            } onBookSwitchNeeded: { newBook, chapter, verses in
                path.wrappedValue.append(VerbumRoute.bibleReaderRange(newBook, chapter: chapter, verses: verses))
            } onPassageSwitchNeeded: { allSegments, nextIndex in
                replaceTopRoute(in: path, with: .bibleReaderPassages(allSegments, startIndex: nextIndex))
            }
        case .bibleReaderAt(let book, let chapter, let verse):
            BibleReaderScreen(book: book, initialChapter: chapter, initialVerse: verse) { context in
                aiInitialPrompt = context
                showAiChat = true
            } onBookSwitchNeeded: { newBook, chapter, verses in
                path.wrappedValue.append(VerbumRoute.bibleReaderRange(newBook, chapter: chapter, verses: verses))
            } onPassageSwitchNeeded: { allSegments, nextIndex in
                replaceTopRoute(in: path, with: .bibleReaderPassages(allSegments, startIndex: nextIndex))
            }
        case .bibleReaderRange(let book, let chapter, let verses):
            BibleReaderScreen(book: book, initialChapter: chapter, initialTargetVerses: verses) { context in
                aiInitialPrompt = context
                showAiChat = true
            } onBookSwitchNeeded: { newBook, chapter, verses in
                path.wrappedValue.append(VerbumRoute.bibleReaderRange(newBook, chapter: chapter, verses: verses))
            } onPassageSwitchNeeded: { segments, nextIndex in
                replaceTopRoute(in: path, with: .bibleReaderPassages(segments, startIndex: nextIndex))
            }
        case .bibleReaderPassages(let segments, let startIndex):
            if let active = segments.indices.contains(startIndex) ? segments[startIndex] : segments.first,
               let targetBook = BibleRepository.allBooks.first(where: { $0.id == active.bookId }) {
                BibleReaderScreen(
                    book: targetBook,
                    initialChapter: active.chapter,
                    initialSegments: segments,
                    initialSegmentIndex: startIndex
                ) { context in
                    aiInitialPrompt = context
                    showAiChat = true
                } onBookSwitchNeeded: { newBook, chapter, verses in
                    path.wrappedValue.append(VerbumRoute.bibleReaderRange(newBook, chapter: chapter, verses: verses))
                } onPassageSwitchNeeded: { allSegments, nextIndex in
                    replaceTopRoute(in: path, with: .bibleReaderPassages(allSegments, startIndex: nextIndex))
                }
            }
        case .bibleReaderWithVerses(let book, let initialChapter, let verses):
            BibleReaderScreen(book: book, initialChapter: initialChapter, initialVerses: verses) { context in
                aiInitialPrompt = context
                showAiChat = true
            } onBookSwitchNeeded: { newBook, chapter, targetVerses in
                path.wrappedValue.append(VerbumRoute.bibleReaderRange(newBook, chapter: chapter, verses: targetVerses))
            } onPassageSwitchNeeded: { allSegments, nextIndex in
                replaceTopRoute(in: path, with: .bibleReaderPassages(allSegments, startIndex: nextIndex))
            }
        case .prayerDetail(let prayer):
            PrayerDetailScreen(
                prayer: prayer,
                onOpenPassages: { segments in
                    guard !segments.isEmpty else { return }
                    // Push onto the CURRENT tab's navigation stack so exiting the Bible
                    // returns directly to this exact Rosary mystery / Novena day.
                    path.wrappedValue.append(VerbumRoute.bibleReaderPassages(segments, startIndex: 0))
                }
            )
        case .aiChat(let prompt):
            AiChatScreen(initialPrompt: prompt)
        case .profile:
            ProfileScreen(
                onBack: {
                    if !path.wrappedValue.isEmpty { path.wrappedValue.removeLast() }
                },
                onSettings: {},
                onSignOut: {
                    if !path.wrappedValue.isEmpty { path.wrappedValue.removeLast() }
                },
                onOpenBookmark: { book, chapter, verse in
                    // Push onto the current stack so exiting the Bible returns directly to Profile Bookmarks.
                    path.wrappedValue.append(VerbumRoute.bibleReaderAt(book, chapter: chapter, verse: verse))
                }
            )
        case .calendar:
            LiturgicalCalendarScreen { selectedDate in
                missalViewModel.selectDate(selectedDate)
                if !path.wrappedValue.isEmpty { path.wrappedValue.removeLast() }
                selectedTab = .missal
            }
        case .auth:
            AuthScreen(onAuthenticated: {
                if !path.wrappedValue.isEmpty { path.wrappedValue.removeLast() }
            })
        }
    }

    /// Replaces the top Bible reader on `path` when stepping across books via Next/Previous passage,
    /// so exiting the Bible still pops directly back to the screen the user came from (Rosary, Missal, Home, Profile, or Bible Search).
    private func replaceTopRoute(in path: Binding<NavigationPath>, with route: VerbumRoute) {
        if !path.wrappedValue.isEmpty {
            path.wrappedValue.removeLast()
        }
        path.wrappedValue.append(route)
    }
}

enum VerbumRoute: Hashable {
    case bibleReader(BibleBook)
    case bibleReaderAt(BibleBook, chapter: Int, verse: Int)
    case bibleReaderRange(BibleBook, chapter: Int, verses: [Int])
    case bibleReaderPassages([ScriptureTargetSegment], startIndex: Int)
    case bibleReaderWithVerses(BibleBook, initialChapter: Int, verses: [Verse])
    case prayerDetail(Prayer)
    case aiChat(String)
    case profile
    case calendar
    case auth
}
