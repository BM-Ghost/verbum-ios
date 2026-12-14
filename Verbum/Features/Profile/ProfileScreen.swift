import SwiftUI

struct ProfileScreen: View {
    @StateObject private var viewModel = ProfileViewModel()
    @Environment(\.verbumColors) private var colors

    let onBack: () -> Void
    let onSettings: () -> Void
    let onSignOut: () -> Void
    var onOpenBookmark: ((BibleBook, Int, Int) -> Void)? = nil

    @State private var showEditSheet = false
    @State private var draftName = ""
    @State private var draftBio = ""
    @State private var draftParish = ""
    @State private var draftFavoriteVerse = ""

    var body: some View {
        Group {
            switch viewModel.state {
            case .loading:
                VerbumLoadingView()
            case .error(let message):
                VerbumErrorView(message: message) { viewModel.loadProfile() }
            case .success(let profile):
                ScrollView {
                    VStack(spacing: VerbumSpacing.xl) {
                        // Avatar & identity
                        VStack(spacing: VerbumSpacing.sm) {
                            Circle()
                                .fill(colors.primaryContainer)
                                .frame(width: 84, height: 84)
                                .overlay(
                                    Text(String(profile.displayName.prefix(1)).uppercased())
                                        .font(ScriptureTypography.bookTitle)
                                        .foregroundStyle(colors.onPrimaryContainer)
                                )
                                .shadow(color: colors.primary.opacity(0.15), radius: 8, y: 4)

                            Text(profile.displayName)
                                .font(VerbumTypography.titleLarge)
                                .foregroundStyle(colors.onSurface)

                            if !profile.bio.isEmpty {
                                Text(profile.bio)
                                    .font(VerbumTypography.bodyMedium)
                                    .foregroundStyle(colors.onSurfaceVariant)
                                    .multilineTextAlignment(.center)
                            }

                            if let parish = profile.parish, !parish.isEmpty {
                                Label(parish, systemImage: "building.columns.fill")
                                    .font(VerbumTypography.labelMedium)
                                    .foregroundStyle(colors.primary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(colors.primaryContainer.opacity(0.5)))
                            }
                        }
                        .padding(.horizontal, VerbumSpacing.screenPadding)

                        // Real reading stats
                        HStack(spacing: VerbumSpacing.md) {
                            statCard(value: "\(profile.postsCount)", label: "Chapters", icon: "book.fill")
                            statCard(value: "\(profile.bookmarksCount)", label: "Bookmarks", icon: "bookmark.fill")
                            statCard(value: "\(profile.readingStreak)d", label: "Streak", icon: "flame.fill")
                        }
                        .padding(.horizontal, VerbumSpacing.screenPadding)

                        // Favorite verse
                        if let favorite = profile.favoriteVerse, !favorite.isEmpty {
                            VStack(alignment: .leading, spacing: VerbumSpacing.xs) {
                                Text("FAVORITE VERSE")
                                    .font(VerbumTypography.labelMedium)
                                    .tracking(1.3)
                                    .foregroundStyle(colors.primary)
                                Text(favorite)
                                    .font(ScriptureTypography.verseText)
                                    .italic()
                                    .foregroundStyle(colors.onSurface)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(VerbumSpacing.lg)
                            .background(
                                RoundedRectangle(cornerRadius: VerbumShapes.large)
                                    .fill(colors.surfaceVariant.opacity(0.45))
                            )
                            .padding(.horizontal, VerbumSpacing.screenPadding)
                        }

                        // Saved Bookmarks
                        VStack(alignment: .leading, spacing: VerbumSpacing.sm) {
                            Text("SAVED BOOKMARKS")
                                .font(VerbumTypography.labelMedium)
                                .tracking(1.3)
                                .foregroundStyle(colors.onSurfaceVariant)
                                .padding(.horizontal, VerbumSpacing.screenPadding)

                            if viewModel.bookmarks.isEmpty {
                                VStack(spacing: VerbumSpacing.xs) {
                                    Image(systemName: "bookmark")
                                        .font(.system(size: 24))
                                        .foregroundStyle(colors.onSurfaceVariant.opacity(0.5))
                                    Text("No bookmarked verses yet")
                                        .font(VerbumTypography.bodyMedium)
                                        .foregroundStyle(colors.onSurfaceVariant)
                                    Text("Tap any verse while reading Scripture to bookmark it here.")
                                        .font(VerbumTypography.bodySmall)
                                        .foregroundStyle(colors.onSurfaceVariant.opacity(0.75))
                                        .multilineTextAlignment(.center)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(VerbumSpacing.lg)
                                .background(
                                    RoundedRectangle(cornerRadius: VerbumShapes.large)
                                        .fill(colors.surfaceVariant.opacity(0.35))
                                )
                                .padding(.horizontal, VerbumSpacing.screenPadding)
                            } else {
                                VStack(spacing: VerbumSpacing.xs) {
                                    ForEach(viewModel.bookmarks) { item in
                                        Button {
                                            onOpenBookmark?(item.book, item.chapter, item.verse)
                                        } label: {
                                            HStack(alignment: .top, spacing: VerbumSpacing.sm) {
                                                VStack(alignment: .leading, spacing: 3) {
                                                    Text("\(item.book.name) \(item.chapter):\(item.verse)")
                                                        .font(VerbumTypography.labelLarge)
                                                        .foregroundStyle(colors.primary)
                                                    if !item.text.isEmpty {
                                                        Text(item.text)
                                                            .font(ScriptureTypography.verseText)
                                                            .foregroundStyle(colors.onSurface)
                                                            .lineLimit(2)
                                                            .multilineTextAlignment(.leading)
                                                    }
                                                }
                                                Spacer()
                                                Image(systemName: "chevron.right")
                                                    .font(.system(size: 12, weight: .semibold))
                                                    .foregroundStyle(colors.onSurfaceVariant.opacity(0.5))
                                                    .padding(.top, 4)
                                            }
                                            .padding(VerbumSpacing.md)
                                            .background(
                                                RoundedRectangle(cornerRadius: VerbumShapes.medium)
                                                    .fill(colors.surface)
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: VerbumShapes.medium)
                                                    .stroke(colors.onSurfaceVariant.opacity(0.08), lineWidth: 1)
                                            )
                                        }
                                    }
                                }
                                .padding(.horizontal, VerbumSpacing.screenPadding)
                            }
                        }

                        // Edit Profile CTA
                        VerbumOutlinedButtonView(text: "Edit Profile") {
                            draftName = profile.displayName
                            draftBio = profile.bio
                            draftParish = profile.parish ?? ""
                            draftFavoriteVerse = profile.favoriteVerse ?? ""
                            showEditSheet = true
                        }
                        .padding(.horizontal, VerbumSpacing.screenPadding)

                        // Joined date
                        HStack(spacing: 6) {
                            Image(systemName: "calendar")
                                .foregroundStyle(colors.onSurfaceVariant)
                            Text("Joined \(Date(timeIntervalSince1970: TimeInterval(profile.joinedDate)).formatted(.dateTime.month(.wide).year()))")
                                .font(VerbumTypography.bodySmall)
                                .foregroundStyle(colors.onSurfaceVariant)
                        }

                        Spacer(minLength: VerbumSpacing.xxl)
                    }
                    .padding(.vertical, VerbumSpacing.lg)
                }
            }
        }
        .navigationTitle("Profile")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            viewModel.loadProfile()
        }
        .sheet(isPresented: $showEditSheet) {
            NavigationStack {
                Form {
                    Section("Identity") {
                        TextField("Display Name", text: $draftName)
                        TextField("Bio", text: $draftBio)
                        TextField("Parish (optional)", text: $draftParish)
                    }
                    Section("Favorite Verse") {
                        TextField("e.g. John 1:1 — In the beginning…", text: $draftFavoriteVerse, axis: .vertical)
                            .lineLimit(2...4)
                    }
                }
                .navigationTitle("Edit Profile")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showEditSheet = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            viewModel.updateProfile(
                                displayName: draftName,
                                bio: draftBio,
                                parish: draftParish,
                                favoriteVerse: draftFavoriteVerse
                            )
                            showEditSheet = false
                        }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private func statCard(value: String, label: String, icon: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(colors.primary)
            Text(value)
                .font(VerbumTypography.titleMedium)
                .foregroundStyle(colors.onSurface)
            Text(label)
                .font(VerbumTypography.labelSmall)
                .foregroundStyle(colors.onSurfaceVariant)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, VerbumSpacing.md)
        .background(
            RoundedRectangle(cornerRadius: VerbumShapes.medium)
                .fill(colors.surfaceVariant.opacity(0.5))
        )
    }
}
