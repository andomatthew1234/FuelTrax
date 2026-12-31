import SwiftUI
import MapKit
import CoreImage.CIFilterBuiltins
import FuelCore
import FuelIntegrations

// MARK: - Socials Main Tab

struct SocialsTabView: View {
    @EnvironmentObject private var store: GarageStore
    @EnvironmentObject private var runtime: FuelRuntime
    @ObservedObject var social: SocialStore
    @ObservedObject var tracking: TrackingController
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showProfileMenu = false
    @State private var selectedFriend: SocialFriend?
    @State private var showComposer = false
    @State private var activeCommentsPostID: UUID?
    @State private var expandedPost: SocialPost?
    @State private var showFindFriends = false
    @State private var showPublicProfile = false
    @State private var showManageFriends = false
    @State private var showSocialNotifications = false
    @State private var showSocialSettings = false
    @State private var showSplitBalances = false
    @State private var viewedFriendFullProfile: SocialFriend?
    @State private var activeProfileMenuItem: ProfileMenuItem = .publicProfile
    @Namespace private var morphNS

    private var cardBackground: Color {
        colorScheme == .dark ? Color(red: 0.10, green: 0.11, blue: 0.106) : Color(.secondarySystemGroupedBackground)
    }

    private var cardBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.11) : Color.primary.opacity(0.09)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            if !social.isSignedIn {
                SocialAuthView(social: social)
            } else {
                signedInContent
            }
        }
        .background(Color(.systemGroupedBackground))
        .sheet(isPresented: $showFindFriends) {
            FindFriendsSheet(social: social)
        }
        .sheet(isPresented: $showPublicProfile) {
            PublicProfileSheet(social: social, friend: nil)
        }
        .sheet(item: $viewedFriendFullProfile) { friend in
            PublicProfileSheet(social: social, friend: friend)
        }
        .sheet(isPresented: $showManageFriends) {
            ManageFriendsSheet(social: social)
        }
        .sheet(isPresented: $showSocialNotifications) {
            NavigationStack {
                AlertSettings()
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showSocialNotifications = false } } }
            }
        }
        .sheet(isPresented: $showSocialSettings) {
            SocialSettingsSheet(social: social)
        }
        .sheet(isPresented: $showSplitBalances) {
            SplitBalancesSheet()
        }
        .sheet(item: $expandedPost) { post in
            PostDetailSheet(post: post)
        }
    }

    private var signedInContent: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                // Top Friends & Profile Ring Bar
                topRingBar
                    .padding(.top, 8)
                    .padding(.bottom, 10)

                ZStack(alignment: .top) {
                    // Main Socials Posts Feed
                    ScrollView {
                        VStack(spacing: 12) {
                            ForEach(social.visiblePosts) { post in
                                SocialPostCard(
                                    post: post,
                                    cardBackground: cardBackground,
                                    cardBorder: cardBorder,
                                    onOpenComments: {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        withAnimation(.interactiveSpring(response: 0.36, dampingFraction: 0.84)) {
                                            activeCommentsPostID = post.id
                                        }
                                    },
                                    onSeeMore: {
                                        expandedPost = post
                                    }
                                )
                            }
                        }
                        .frame(maxWidth: InstrumentLayout.readingWidth)
                        .padding(.horizontal, InstrumentLayout.pageInset)
                        .padding(.bottom, 88)
                        .frame(maxWidth: .infinity)
                    }

                    // Full-Page Editorial Dossier Friend Profile (FP4)
                    if let friend = selectedFriend {
                        FriendEditorialProfileView(
                            friend: friend,
                            social: social,
                            onToggleFollow: {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                social.toggleFollow(friendID: friend.id)
                                if let refreshed = social.friends.first(where: { $0.id == friend.id }) {
                                    selectedFriend = refreshed
                                }
                            },
                            onBlock: {
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                social.toggleBlock(friendID: friend.id)
                                withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                                    selectedFriend = nil
                                }
                            },
                            onStartShareDrive: {
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                social.startShareDrive(with: friend)
                                selectedFriend = nil
                                withAnimation(.snappy(duration: 0.30)) {
                                    runtime.historySection = .shareDrive
                                }
                            },
                            onOpenSplits: {
                                showSplitBalances = true
                            },
                            onOpenPost: { post in
                                expandedPost = post
                            }
                        )
                        .id(friend.id)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                        .zIndex(5)
                    }
                }
            }

            // Dimmed Backdrop (stays mounted for silky fade in/out)
            Color.black.opacity(showProfileMenu ? 0.48 : 0)
                .ignoresSafeArea()
                .allowsHitTesting(showProfileMenu)
                .onTapGesture {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.80)) {
                        showProfileMenu = false
                    }
                }
                .animation(.easeInOut(duration: 0.28), value: showProfileMenu)
                .zIndex(7)

            // Persistent Single-Container Morph: 52x52 Yellow Circle <-> 318x402 Obsidian Glass + Yellow Spine
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ProfileMorphMenuCard(
                        isOpen: $showProfileMenu,
                        handle: social.account?.handle ?? "@driver",
                        friendsCount: social.visibleFriends.count,
                        owedToMeAUD: social.totalOwedToMe,
                        isShareDriveActive: social.activeShareDrive != nil,
                        activeItem: $activeProfileMenuItem,
                        onToggle: {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            withAnimation(.spring(response: 0.44, dampingFraction: 0.78)) {
                                selectedFriend = nil
                                showComposer = false
                                showProfileMenu.toggle()
                            }
                        },
                        onSelect: { item in
                            withAnimation(.spring(response: 0.40, dampingFraction: 0.82)) {
                                showProfileMenu = false
                            }
                            switch item {
                            case .publicProfile: showPublicProfile = true
                            case .manageFriends: showManageFriends = true
                            case .notifications: showSocialNotifications = true
                            case .settingsPrivacy: showSocialSettings = true
                            case .shareDrive:
                                if social.activeShareDrive == nil {
                                    social.startShareDrive()
                                }
                                withAnimation(.snappy(duration: 0.30)) {
                                    runtime.historySection = .shareDrive
                                }
                            case .splits: showSplitBalances = true
                            }
                        }
                    )
                    Spacer(minLength: 0)
                }
                .padding(.leading, InstrumentLayout.pageInset)
                .padding(.top, 8)
                Spacer(minLength: 0)
            }
            .zIndex(8)

            // Post Something Splash Composer Overlay — Splashes Upward, Yellow X Sits Directly On Top
            if showComposer {
                Color.black.opacity(0.36)
                    .ignoresSafeArea()
                    .onTapGesture {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
                            showComposer = false
                        }
                    }
                    .transition(.opacity)
                    .zIndex(8)

                PostComposerOverlay(
                    social: social,
                    recentTrips: Array(store.trips.prefix(6)),
                    vehicles: store.vehicles,
                    morphNS: morphNS,
                    onClose: {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
                            showComposer = false
                        }
                    }
                )
                .padding(.horizontal, InstrumentLayout.pageInset)
                .padding(.top, 84)
                .padding(.bottom, 8)
                .transition(.asymmetric(
                    insertion: .scale(scale: 0.14, anchor: .bottom).combined(with: .opacity),
                    removal: .scale(scale: 0.16, anchor: .bottom).combined(with: .opacity)
                ))
                .zIndex(9)
            }

            // Floating YouTube Shorts–Style Comments Sheet (Screen 3)
            if let postID = activeCommentsPostID,
               let post = social.posts.first(where: { $0.id == postID }) {
                Color.black.opacity(0.38)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.interactiveSpring(response: 0.34, dampingFraction: 0.84)) {
                            activeCommentsPostID = nil
                        }
                    }
                    .transition(.opacity)
                    .zIndex(12)

                SocialCommentsOverlay(
                    post: post,
                    social: social,
                    onClose: {
                        withAnimation(.interactiveSpring(response: 0.34, dampingFraction: 0.84)) {
                            activeCommentsPostID = nil
                        }
                    }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(13)
            }

            // Floating Bottom-Center + / X Button (Sits Directly On Top of the Yellow Post Card)
            if activeCommentsPostID == nil && selectedFriend == nil {
                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.80)) {
                        showProfileMenu = false
                        selectedFriend = nil
                        showComposer.toggle()
                    }
                } label: {
                    ZStack {
                        if !showComposer {
                            Circle()
                                .fill(Color.fuelYellow)
                                .matchedGeometryEffect(id: "composerSplash", in: morphNS)
                        } else {
                            Circle()
                                .fill(Color.fuelYellow)
                        }
                        Image(systemName: "plus")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(Color.fuelInk)
                            .rotationEffect(.degrees(showComposer ? 45 : 0))
                    }
                    .frame(width: 54, height: 54)
                    .overlay(
                        Circle()
                            .strokeBorder(showComposer ? Color.fuelInk : Color.fuelInk.opacity(0.22), lineWidth: showComposer ? 2.2 : 1)
                    )
                    .shadow(color: .black.opacity(showComposer ? 0.18 : 0.32), radius: showComposer ? 6 : 10, y: 4)
                }
                .buttonStyle(.plain)
                .padding(.bottom, 18)
                .zIndex(11)
                .accessibilityLabel(showComposer ? "Close composer" : "Create post or share a drive")
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.82), value: showProfileMenu)
        .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.82), value: selectedFriend?.id)
        .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.82), value: showComposer)
        .animation(reduceMotion ? nil : .interactiveSpring(response: 0.36, dampingFraction: 0.84), value: activeCommentsPostID)
    }

    // MARK: Top Ring Bar (Profile Hamburger | Friends | Find Friends or Close)

    private var topRingBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                // 1. Placeholder spacer for the persistent morphing yellow Profile circle (exact 52x52 alignment)
                VStack(spacing: 5) {
                    Color.clear
                        .frame(width: 52, height: 52)
                    Text("Profile")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .opacity(showProfileMenu ? 0 : 1)
                        .animation(.easeOut(duration: 0.18), value: showProfileMenu)
                }

                // 2. Friends Ring
                ForEach(social.visibleFriends) { friend in
                    let isSelected = selectedFriend?.id == friend.id
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                            showProfileMenu = false
                            showComposer = false
                            selectedFriend = isSelected ? nil : friend
                        }
                    } label: {
                        VStack(spacing: 5) {
                            ZStack {
                                Circle()
                                    .fill(Color.fuelYellow.opacity(0.20))
                                    .frame(width: 50, height: 50)
                                Image(systemName: "person.fill")
                                    .font(.title3)
                                    .foregroundStyle(Color.fuelYellow)
                            }
                            .overlay(
                                Circle()
                                    .strokeBorder(isSelected ? Color.fuelYellow : Color.primary.opacity(0.14), lineWidth: isSelected ? 3 : 1)
                            )
                            .scaleEffect(isSelected ? 1.06 : 1.0)

                            Text(friend.name)
                                .font(.caption2.weight(isSelected ? .bold : .medium))
                                .foregroundStyle(isSelected ? .primary : .secondary)
                                .lineLimit(1)
                        }
                        .frame(width: 56)
                    }
                    .buttonStyle(.plain)
                }

                // 3. Find Friends / Back (Fixed 64pt width so circle NEVER shifts horizontally!)
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    if selectedFriend != nil {
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                            selectedFriend = nil
                        }
                    } else {
                        showFindFriends = true
                    }
                } label: {
                    VStack(spacing: 5) {
                        ZStack {
                            Circle()
                                .fill(selectedFriend != nil ? Color.primary.opacity(0.14) : cardBackground)
                                .frame(width: 50, height: 50)
                                .overlay(Circle().strokeBorder(selectedFriend != nil ? Color.primary.opacity(0.22) : cardBorder, lineWidth: 1))
                            Image(systemName: selectedFriend != nil ? "xmark" : "magnifyingglass")
                                .font(.body.weight(.bold))
                                .foregroundStyle(selectedFriend != nil ? .primary : Color.fuelYellow)
                                .contentTransition(.symbolEffect(.replace))
                        }
                        Text(selectedFriend != nil ? "Back" : "Find")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(width: 56)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, InstrumentLayout.pageInset)
        }
    }
}

// MARK: - Sign In / Create Account View (Firebase Auth)

private struct SocialAuthView: View {
    @ObservedObject var social: SocialStore
    @Environment(\.colorScheme) private var colorScheme

    @State private var isSignUp = true
    @State private var displayName = ""
    @State private var email = ""
    @State private var password = ""

    private var cardBackground: Color {
        colorScheme == .dark ? Color(red: 0.10, green: 0.11, blue: 0.106) : Color(.secondarySystemGroupedBackground)
    }

    private var cardBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.11) : Color.primary.opacity(0.09)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Hero Intro
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Image(systemName: "person.2.wave.2.fill")
                            .font(.title2.weight(.bold))
                            .foregroundStyle(Color.fuelInk)
                            .frame(width: 44, height: 44)
                            .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("FuelTrax Socials")
                                .font(.title3.weight(.bold))
                                .foregroundStyle(.white)
                            Text("Share drives, comment & cruise with ShareDrive")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.72))
                        }
                    }

                    HStack(spacing: 6) {
                        Circle()
                            .fill(social.firebaseConfig.isConfigured ? Color.fuelApproveGreen : Color.fuelYellow)
                            .frame(width: 7, height: 7)
                        Text(social.firebaseConfig.isConfigured
                             ? "Connected to Firebase Cloud"
                             : "Local Social Mode · Add FirebaseConfig.plist keys to sync cloud")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.white.opacity(0.68))
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.fuelInk, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.fuelYellow.opacity(0.32), lineWidth: 1))

                // Mode Switcher
                Picker("Account Mode", selection: $isSignUp) {
                    Text("Create Account").tag(true)
                    Text("Log In").tag(false)
                }
                .pickerStyle(.segmented)

                // Credentials Card
                VStack(spacing: 12) {
                    if isSignUp {
                        authField("Display Name", text: $displayName, icon: "person.fill", isSecure: false)
                    }
                    authField("Email", text: $email, icon: "envelope.fill", isSecure: false)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.emailAddress)
                    authField("Password (6+ characters)", text: $password, icon: "lock.fill", isSecure: true)
                }
                .padding(14)
                .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))

                if let err = social.authError {
                    Text(err)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.red)
                        .padding(.horizontal, 4)
                }

                Button {
                    Task {
                        if isSignUp {
                            _ = await social.signUp(email: email, password: password, displayName: displayName)
                        } else {
                            _ = await social.signIn(email: email, password: password)
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        if social.isAuthenticating {
                            ProgressView().tint(Color.fuelInk)
                        }
                        Text(isSignUp ? "Sign Up for FuelTrax Socials" : "Log In")
                            .font(.headline.weight(.bold))
                    }
                    .foregroundStyle(Color.fuelInk)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(social.isAuthenticating)
            }
            .frame(maxWidth: InstrumentLayout.readingWidth)
            .padding(.horizontal, InstrumentLayout.pageInset)
            .padding(.top, 14)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
    }

    private func authField(_ placeholder: String, text: Binding<String>, icon: String, isSecure: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(Color.fuelYellow)
                .frame(width: 20)
            if isSecure {
                SecureField(placeholder, text: text)
                    .textFieldStyle(.plain)
            } else {
                TextField(placeholder, text: text)
                    .textFieldStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - Social Post Card

private struct SocialPostCard: View {
    let post: SocialPost
    let cardBackground: Color
    let cardBorder: Color
    let onOpenComments: () -> Void
    let onSeeMore: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header: Avatar left | Title middle | Timestamp right
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(Color.fuelYellow.opacity(0.22))
                        .frame(width: 32, height: 32)
                    Image(systemName: post.kind == .shareDriveRecap ? "person.2.fill" : "person.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.fuelYellow)
                }

                Text(post.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                Spacer(minLength: 4)

                Text(relativeStamp(post.createdAt))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            // Body: Media/Map Preview on left + Comments & See More on right
            HStack(spacing: 10) {
                if post.kind == .sharedDrive || post.kind == .shareDriveRecap {
                    driveMapPreview
                } else {
                    Text(post.bodyText)
                        .font(.caption)
                        .foregroundStyle(.primary)
                        .lineLimit(3)
                        .padding(12)
                        .frame(maxWidth: .infinity, minHeight: 78, alignment: .topLeading)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                VStack(spacing: 8) {
                    Button(action: onOpenComments) {
                        VStack(spacing: 2) {
                            Image(systemName: "bubble.left.and.bubble.right.fill")
                                .font(.caption.weight(.bold))
                            Text(post.comments.isEmpty ? "Comments" : "\(post.comments.count)")
                                .font(.caption2.weight(.bold))
                        }
                        .foregroundStyle(Color.fuelInk)
                        .frame(width: 72, height: 36)
                        .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button(action: onSeeMore) {
                        Text("See More")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.primary)
                            .frame(width: 72, height: 34)
                            .background(Color.primary.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }

    private var driveMapPreview: some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.11, green: 0.16, blue: 0.14), Color(red: 0.08, green: 0.10, blue: 0.09)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            // Stylized route trace
            GeometryReader { geo in
                Path { path in
                    path.move(to: CGPoint(x: geo.size.width * 0.14, y: geo.size.height * 0.72))
                    path.addCurve(
                        to: CGPoint(x: geo.size.width * 0.84, y: geo.size.height * 0.28),
                        control1: CGPoint(x: geo.size.width * 0.42, y: geo.size.height * 0.25),
                        control2: CGPoint(x: geo.size.width * 0.62, y: geo.size.height * 0.78)
                    )
                }
                .stroke(Color.fuelYellow, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
            }

            HStack(spacing: 6) {
                if let km = post.distanceKM {
                    Text(String(format: "%.0f km", km))
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(0.65), in: Capsule())
                }
                if let cost = post.costAUD {
                    Text(FuelFormat.money(cost))
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(Color.fuelYellow)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(0.65), in: Capsule())
                }
            }
            .padding(8)
        }
        .frame(maxWidth: .infinity, minHeight: 78, maxHeight: 82)
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
    }

    private func relativeStamp(_ date: Date) -> String {
        let secs = max(0, Int(Date().timeIntervalSince(date)))
        if secs < 60 { return "now" }
        if secs < 3600 { return "\(secs / 60)m" }
        if secs < 86400 { return "\(secs / 3600)h" }
        return "\(secs / 86400)d"
    }
}

// MARK: - Unique Satisfying 3-Bar Hamburger ↔ X Morph Icon

private struct MorphingHamburgerIcon: View {
    let isOpen: Bool

    var body: some View {
        ZStack {
            Capsule()
                .fill(Color.fuelInk)
                .frame(width: 19, height: 2.5)
                .offset(y: isOpen ? 0 : -5.5)
                .rotationEffect(.degrees(isOpen ? 45 : 0))

            Capsule()
                .fill(Color.fuelInk)
                .frame(width: isOpen ? 0 : 14, height: 2.5)
                .offset(x: isOpen ? 0 : -2.5)
                .opacity(isOpen ? 0 : 1)

            Capsule()
                .fill(Color.fuelInk)
                .frame(width: 19, height: 2.5)
                .offset(y: isOpen ? 0 : 5.5)
                .rotationEffect(.degrees(isOpen ? -45 : 0))
        }
        .frame(width: 24, height: 24)
        .animation(.spring(response: 0.34, dampingFraction: 0.72), value: isOpen)
    }
}

// MARK: - Design 2: Obsidian Glass + Yellow Spine Profile Menu

private enum ProfileMenuItem: Int, CaseIterable, Identifiable {
    case publicProfile = 0
    case manageFriends = 1
    case notifications = 2   // Ordered ABOVE Settings & Privacy as specified
    case settingsPrivacy = 3
    case shareDrive = 4
    case splits = 5

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .publicProfile: return "My Public Profile"
        case .manageFriends: return "Manage Friends"
        case .notifications: return "Notifications"
        case .settingsPrivacy: return "Settings & Privacy"
        case .shareDrive: return "ShareDrive"
        case .splits: return "Splits"
        }
    }

    var isGreenAccent: Bool { self == .splits }
}

/// Custom bespoke vector icon set drawn in SwiftUI for Design 2.
private struct ProfileMenuCustomIcon: View {
    let item: ProfileMenuItem
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let s = min(w, h) / 24.0
            let stroke = StrokeStyle(lineWidth: 1.9, lineCap: .round, lineJoin: .round)

            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }

            switch item {
            case .publicProfile:
                // Driver Ring: outer subtle ring + head + shoulders
                let ring = Path(ellipseIn: CGRect(x: 2.5 * s, y: 2.5 * s, width: 19 * s, height: 19 * s))
                ctx.stroke(ring, with: .color(color.opacity(0.35)), style: stroke)
                let head = Path(ellipseIn: CGRect(x: 8.5 * s, y: 5.2 * s, width: 7 * s, height: 7 * s))
                ctx.stroke(head, with: .color(color), style: stroke)
                var shoulders = Path()
                shoulders.addArc(center: pt(12, 20.2), radius: 6.2 * s, startAngle: .degrees(205), endAngle: .degrees(335), clockwise: false)
                ctx.stroke(shoulders, with: .color(color), style: stroke)

            case .manageFriends:
                // Crew Silhouettes
                let h1 = Path(ellipseIn: CGRect(x: 6 * s, y: 5.5 * s, width: 6 * s, height: 6 * s))
                ctx.stroke(h1, with: .color(color), style: stroke)
                var b1 = Path()
                b1.addArc(center: pt(9, 19.5), radius: 5.4 * s, startAngle: .degrees(195), endAngle: .degrees(345), clockwise: false)
                ctx.stroke(b1, with: .color(color), style: stroke)
                let h2 = Path(ellipseIn: CGRect(x: 14.3 * s, y: 7.2 * s, width: 4.8 * s, height: 4.8 * s))
                ctx.stroke(h2, with: .color(color), style: stroke)
                var b2 = Path()
                b2.addArc(center: pt(16.8, 19.2), radius: 4.3 * s, startAngle: .degrees(240), endAngle: .degrees(345), clockwise: false)
                ctx.stroke(b2, with: .color(color), style: stroke)

            case .notifications:
                // Alert Bell + Live Dot
                var bell = Path()
                bell.move(to: pt(6, 15.5))
                bell.addLine(to: pt(6, 10))
                bell.addArc(center: pt(12, 10), radius: 6 * s, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                bell.addLine(to: pt(18, 15.5))
                bell.addLine(to: pt(20, 17.5))
                bell.addLine(to: pt(4, 17.5))
                bell.closeSubpath()
                ctx.stroke(bell, with: .color(color), style: stroke)
                var clapper = Path()
                clapper.addArc(center: pt(12, 19.5), radius: 1.8 * s, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
                ctx.stroke(clapper, with: .color(color), style: stroke)
                let dot = Path(ellipseIn: CGRect(x: 16.5 * s, y: 3.5 * s, width: 4.5 * s, height: 4.5 * s))
                ctx.fill(dot, with: .color(color))

            case .settingsPrivacy:
                // Shield + Precision Dial
                var shield = Path()
                shield.move(to: pt(12, 3))
                shield.addLine(to: pt(19, 6))
                shield.addLine(to: pt(19, 12))
                shield.addQuadCurve(to: pt(12, 21), control: pt(19, 17.8))
                shield.addQuadCurve(to: pt(5, 12), control: pt(5, 17.8))
                shield.addLine(to: pt(5, 6))
                shield.closeSubpath()
                ctx.stroke(shield, with: .color(color), style: stroke)
                let dial = Path(ellipseIn: CGRect(x: 9.6 * s, y: 9.2 * s, width: 4.8 * s, height: 4.8 * s))
                ctx.stroke(dial, with: .color(color), style: stroke)

            case .shareDrive:
                // Convoy Car + Radar Arcs
                var cabin = Path()
                cabin.move(to: pt(5.5, 14.5))
                cabin.addLine(to: pt(7, 10.5))
                cabin.addLine(to: pt(17, 10.5))
                cabin.addLine(to: pt(18.5, 14.5))
                ctx.stroke(cabin, with: .color(color), style: stroke)
                let body = Path(roundedRect: CGRect(x: 4 * s, y: 14 * s, width: 16 * s, height: 4.8 * s), cornerRadius: 1.6 * s)
                ctx.stroke(body, with: .color(color), style: stroke)
                var arc1 = Path()
                arc1.addArc(center: pt(12, 10.5), radius: 4.2 * s, startAngle: .degrees(220), endAngle: .degrees(320), clockwise: false)
                ctx.stroke(arc1, with: .color(color), style: stroke)
                var arc2 = Path()
                arc2.addArc(center: pt(12, 10.5), radius: 7.2 * s, startAngle: .degrees(225), endAngle: .degrees(315), clockwise: false)
                ctx.stroke(arc2, with: .color(color.opacity(0.55)), style: stroke)

            case .splits:
                // Split Fork Arrows
                var fork = Path()
                fork.move(to: pt(12, 20.5))
                fork.addLine(to: pt(12, 12.2))
                fork.addLine(to: pt(5.5, 5.5))
                fork.move(to: pt(12, 12.2))
                fork.addLine(to: pt(18.5, 5.5))
                // Left arrowhead
                fork.move(to: pt(5.5, 9.5))
                fork.addLine(to: pt(5.5, 5.5))
                fork.addLine(to: pt(9.5, 5.5))
                // Right arrowhead
                fork.move(to: pt(14.5, 5.5))
                fork.addLine(to: pt(18.5, 5.5))
                fork.addLine(to: pt(18.5, 9.5))
                ctx.stroke(fork, with: .color(color), style: stroke)
            }
        }
        .frame(width: 18, height: 18)
    }
}

private struct ProfileMorphMenuCard: View {
    @Binding var isOpen: Bool
    let handle: String
    let friendsCount: Int
    let owedToMeAUD: Double
    let isShareDriveActive: Bool
    @Binding var activeItem: ProfileMenuItem
    let onToggle: () -> Void
    let onSelect: (ProfileMenuItem) -> Void

    @State private var clickingItem: ProfileMenuItem?
    @State private var sweepProgress: CGFloat = 0

    private let closedSize: CGFloat = 52
    private let rowHeight: CGFloat = 54
    private let rowSpacing: CGFloat = 10
    private let topPad: CGFloat = 14
    private let accentGreen = Color(red: 0.24, green: 0.84, blue: 0.44)

    /// Exact vertical center of the given item so the small black spine line aligns dead-center.
    private func notchOffsetY(for item: ProfileMenuItem) -> CGFloat {
        topPad + CGFloat(item.rawValue) * (rowHeight + rowSpacing) + (rowHeight / 2) - 12
    }

    var body: some View {
        let expandedWidth = min(318, UIScreen.main.bounds.width - 32)
        let expandedHeight = topPad * 2 + CGFloat(ProfileMenuItem.allCases.count) * rowHeight + CGFloat(ProfileMenuItem.allCases.count - 1) * rowSpacing
        let currentWidth: CGFloat = isOpen ? expandedWidth : closedSize
        let currentHeight: CGFloat = isOpen ? expandedHeight : closedSize
        let currentRadius: CGFloat = isOpen ? 28 : (closedSize / 2)

        ZStack(alignment: .topLeading) {
            // Right Obsidian Glass Panel (fixed full inner layout, smoothly uncovered as container expands!)
            VStack(spacing: rowSpacing) {
                ForEach(ProfileMenuItem.allCases) { item in
                    obsidianRow(item)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, topPad)
            .frame(width: expandedWidth - closedSize, height: expandedHeight, alignment: .topLeading)
            .offset(x: closedSize + (isOpen ? 0 : -12))
            .opacity(isOpen ? 1 : 0)
            .allowsHitTesting(isOpen)
            .animation(
                isOpen
                    ? .spring(response: 0.38, dampingFraction: 0.82).delay(0.08)
                    : .easeOut(duration: 0.14),
                value: isOpen
            )

            // Left Signature Yellow Spine (52pt wide — stretches seamlessly downward from the 52x52 circle!)
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 0) {
                    Button(action: onToggle) {
                        ZStack {
                            Circle()
                                .fill(Color.fuelInk.opacity(isOpen ? 0.11 : 0))
                                .frame(width: 38, height: 38)
                            MorphingHamburgerIcon(isOpen: isOpen)
                        }
                        .frame(width: closedSize, height: closedSize)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isOpen ? "Close profile menu" : "Open profile menu")

                    Spacer(minLength: 0)

                    Text("PROFILE")
                        .font(.system(size: 11, weight: .black))
                        .tracking(3.2)
                        .foregroundStyle(Color.fuelInk.opacity(0.72))
                        .rotationEffect(.degrees(-90))
                        .fixedSize()
                        .opacity(isOpen ? 1 : 0)

                    Spacer(minLength: 0)

                    Circle()
                        .fill(Color.fuelInk.opacity(0.65))
                        .frame(width: 7, height: 7)
                        .padding(.bottom, 16)
                        .opacity(isOpen ? 1 : 0)
                }
                .frame(width: closedSize, height: currentHeight, alignment: .top)
                .background(Color.fuelYellow)

                // Small black indicator line on the current active page/row
                Capsule()
                    .fill(Color.fuelInk)
                    .frame(width: 5, height: 24)
                    .offset(x: 2.5, y: notchOffsetY(for: activeItem))
                    .opacity(isOpen ? 1 : 0)
                    .scaleEffect(y: isOpen ? 1 : 0.3)
                    .animation(.spring(response: 0.34, dampingFraction: 0.72), value: activeItem)
                    .animation(.spring(response: 0.34, dampingFraction: 0.78).delay(isOpen ? 0.12 : 0), value: isOpen)
            }
            .frame(width: closedSize, height: currentHeight, alignment: .top)
        }
        .frame(width: currentWidth, height: currentHeight, alignment: .topLeading)
        .background(isOpen ? Color(red: 0.075, green: 0.082, blue: 0.078).opacity(0.97) : Color.fuelYellow)
        .clipShape(RoundedRectangle(cornerRadius: currentRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: currentRadius, style: .continuous)
                .strokeBorder(Color.fuelYellow.opacity(isOpen ? 0.38 : 0.55), lineWidth: isOpen ? 1.2 : 1)
        )
        .shadow(color: .black.opacity(isOpen ? 0.58 : 0.32), radius: isOpen ? 28 : 10, y: isOpen ? 12 : 4)
        .onChange(of: isOpen) { _, opened in
            if opened && isShareDriveActive {
                activeItem = .shareDrive
            }
        }
    }

    private func obsidianRow(_ item: ProfileMenuItem) -> some View {
        let isClicking = clickingItem == item
        let isCurrent = activeItem == item
        let isGreen = item.isGreenAccent
        let accent: Color = isGreen ? accentGreen : Color.fuelYellow
        let badgeFill: Color = isClicking ? accent : accent.opacity(isGreen ? 0.18 : 0.14)
        let iconColor: Color = isClicking ? Color.fuelInk : accent
        let rowFill: Color = isClicking
            ? accent.opacity(0.14)
            : (isGreen ? accentGreen.opacity(0.09) : Color.white.opacity(isCurrent ? 0.08 : 0.05))
        let rowBorder: Color = isClicking
            ? accent.opacity(0.85)
            : (isGreen ? accentGreen.opacity(0.32) : Color.white.opacity(isCurrent ? 0.20 : 0.10))
        let rowBorderWidth: CGFloat = isClicking ? 1.4 : 1.0
        let chevColor: Color = isClicking ? accent : Color.white.opacity(0.38)
        let badgeScale: CGFloat = isClicking ? 1.16 : 1.0
        let badgeTilt: Double = isClicking ? -7.0 : 0.0
        let rowScale: CGFloat = isClicking ? 0.955 : 1.0

        return Button {
            guard clickingItem == nil else { return }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            sweepProgress = 0
            withAnimation(.spring(response: 0.26, dampingFraction: 0.68)) {
                activeItem = item
                clickingItem = item
            }
            withAnimation(.easeOut(duration: 0.28)) {
                sweepProgress = 1
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) {
                clickingItem = nil
                onSelect(item)
            }
        } label: {
            ZStack(alignment: .leading) {
                if isClicking {
                    GeometryReader { geo in
                        LinearGradient(
                            colors: [accent.opacity(0.34), accent.opacity(0.10), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: geo.size.width * 1.15)
                        .offset(x: -geo.size.width + (geo.size.width * 1.25 * sweepProgress))
                    }
                    .allowsHitTesting(false)
                }

                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(badgeFill)
                            .frame(width: 34, height: 34)
                        ProfileMenuCustomIcon(item: item, color: iconColor)
                    }
                    .scaleEffect(badgeScale)
                    .rotationEffect(.degrees(badgeTilt))

                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.title)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.88)
                        if item == .publicProfile {
                            Text(handle)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.48))
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 4)

                    rowTrailingMetadata(for: item)

                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(chevColor)
                        .offset(x: isClicking ? 5 : 0)
                }
                .padding(.horizontal, 12)
            }
            .frame(height: rowHeight)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(rowFill))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(rowBorder, lineWidth: rowBorderWidth))
            .scaleEffect(rowScale)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func rowTrailingMetadata(for item: ProfileMenuItem) -> some View {
        if item == .manageFriends && friendsCount > 0 {
            Text("\(friendsCount)")
                .font(.caption2.weight(.bold).monospacedDigit())
                .foregroundStyle(.white.opacity(0.82))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Color.white.opacity(0.12), in: Capsule())
        } else if item == .shareDrive {
            Text(isShareDriveActive ? "Live" : "Start")
                .font(.caption2.weight(.heavy))
                .foregroundStyle(isShareDriveActive ? accentGreen : Color.fuelYellow)
        } else if item == .splits {
            Text(owedToMeAUD > 0.005 ? "+\(FuelFormat.money(owedToMeAUD))" : "Balances")
                .font(.caption2.weight(.heavy).monospacedDigit())
                .foregroundStyle(accentGreen)
        }
    }
}

// MARK: - Screen 3: Floating YouTube Shorts–Style Comments Sheet

private struct SocialCommentsOverlay: View {
    let post: SocialPost
    @ObservedObject var social: SocialStore
    let onClose: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    @State private var draft = ""
    @State private var replyingToID: UUID?
    @State private var replyingToAuthor: String?
    @State private var expandedReplies: Set<UUID> = []
    @State private var dragOffset: CGFloat = 0

    private var sortedComments: [SocialComment] {
        post.comments.sorted {
            if $0.likes != $1.likes { return $0.likes > $1.likes }
            return $0.createdAt > $1.createdAt
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Swipe-down grabber bar + Header
            VStack(spacing: 8) {
                Capsule()
                    .fill(Color.secondary.opacity(0.45))
                    .frame(width: 44, height: 5)
                    .padding(.top, 10)

                HStack {
                    Text("Comments")
                        .font(.headline)
                    Text("\(post.comments.count)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 30, height: 30)
                            .background(Color.primary.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 6)
            }
            .contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 10)
                    .onChanged { value in
                        if value.translation.height > 0 { dragOffset = value.translation.height }
                    }
                    .onEnded { value in
                        if value.translation.height > 65 || value.predictedEndTranslation.height > 130 {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            onClose()
                        } else {
                            withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) { dragOffset = 0 }
                        }
                    }
            )

            Divider()

            ScrollView {
                if sortedComments.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "bubble.left.and.bubble.right")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                        Text("No comments yet")
                            .font(.subheadline.weight(.semibold))
                        Text("Be the first to say something!")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 44)
                } else {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(sortedComments) { comment in
                            commentRow(comment)
                        }
                    }
                    .padding(16)
                }
            }
            .frame(maxHeight: 340)

            Divider()

            // Reply indicator + Write a comment bar
            VStack(spacing: 6) {
                if let author = replyingToAuthor {
                    HStack {
                        Text("Replying to \(author)")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.fuelYellow)
                        Spacer()
                        Button("Cancel") {
                            replyingToID = nil
                            replyingToAuthor = nil
                        }
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 16)
                }

                HStack(spacing: 8) {
                    TextField("Write a comment...", text: $draft)
                        .textFieldStyle(.plain)
                        .font(.subheadline)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Color.primary.opacity(0.08), in: Capsule())

                    if !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            social.addComment(to: post.id, text: draft, replyingTo: replyingToID)
                            draft = ""
                            replyingToID = nil
                            replyingToAuthor = nil
                        } label: {
                            Image(systemName: "arrow.up")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color.fuelInk)
                                .frame(width: 38, height: 38)
                                .background(Color.fuelYellow, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .animation(.snappy(duration: 0.2), value: draft.isEmpty)
            }
        }
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
        .shadow(color: .black.opacity(0.32), radius: 20, y: -4)
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
        .offset(y: max(0, dragOffset))
    }

    private func commentRow(_ comment: SocialComment) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                Circle()
                    .fill(Color.fuelYellow.opacity(0.22))
                    .frame(width: 32, height: 32)
                    .overlay(Image(systemName: "person.fill").font(.caption).foregroundStyle(Color.fuelYellow))

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(comment.authorName)
                            .font(.caption.weight(.bold))
                        if !comment.isFriend {
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                social.followCommentAuthor(postID: post.id, commentID: comment.id)
                            } label: {
                                Text("+ FOLLOW")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(Color.fuelInk)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.fuelYellow, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                        Button("Reply") {
                            replyingToID = comment.id
                            replyingToAuthor = comment.authorName
                        }
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    }

                    Text(comment.text)
                        .font(.subheadline)
                        .foregroundStyle(.primary)

                    HStack(spacing: 12) {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            social.toggleLike(postID: post.id, commentID: comment.id)
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: comment.likedByMe ? "heart.fill" : "heart")
                                    .foregroundStyle(comment.likedByMe ? Color.red : .secondary)
                                if comment.likes > 0 {
                                    Text("\(comment.likes)")
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .font(.caption2.weight(.semibold))
                        }
                        .buttonStyle(.plain)

                        Text("Double-tap to like · Triple-tap to reply")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.top, 2)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(count: 3) {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                replyingToID = comment.id
                replyingToAuthor = comment.authorName
            }
            .onTapGesture(count: 2) {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                social.toggleLike(postID: post.id, commentID: comment.id)
            }

            // Show top reply directly below, with "Show more replies" button
            if !comment.replies.isEmpty {
                let isExpanded = expandedReplies.contains(comment.id)
                let shownReplies = isExpanded ? comment.replies : Array(comment.replies.prefix(1))

                VStack(alignment: .leading, spacing: 6) {
                    ForEach(shownReplies) { reply in
                        HStack(alignment: .top, spacing: 8) {
                            Rectangle()
                                .fill(Color.primary.opacity(0.18))
                                .frame(width: 2)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(reply.authorName)
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.secondary)
                                Text(reply.text)
                                    .font(.caption)
                            }
                        }
                    }

                    if comment.replies.count > 1 && !isExpanded {
                        Button("Show \(comment.replies.count - 1) more \(comment.replies.count == 2 ? "reply" : "replies")") {
                            expandedReplies.insert(comment.id)
                        }
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color.fuelYellow)
                        .padding(.leading, 10)
                    }
                }
                .padding(.leading, 40)
            }
        }
    }
}

// MARK: - Screen 4: Post Something Composer Overlay

private struct PostComposerOverlay: View {
    @ObservedObject var social: SocialStore
    let recentTrips: [Trip]
    let vehicles: [Vehicle]
    let morphNS: Namespace.ID
    let onClose: () -> Void

    @State private var postText = ""
    @State private var selectedTripID: UUID?

    private var selectedTrip: Trip? {
        recentTrips.first { $0.id == selectedTripID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Post something")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Color.fuelInk)
                Spacer()
                Button("Share") {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    let carName = selectedTrip.flatMap { t in vehicles.first { $0.id == t.vehicleID }?.name }
                    let eff: Double? = {
                        guard let km = selectedTrip?.km, km > 0, let l = selectedTrip?.litres, l > 0 else { return nil }
                        return (l / km) * 100
                    }()
                    social.createPost(
                        text: postText,
                        attachedDistanceKM: selectedTrip?.km,
                        attachedCostAUD: selectedTrip?.cost,
                        attachedEfficiency: eff,
                        vehicleName: carName
                    )
                    onClose()
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color.fuelYellow)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.fuelInk, in: Capsule())
                .disabled(postText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && selectedTrip == nil)
                .opacity(postText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && selectedTrip == nil ? 0.45 : 1)
            }

            TextEditor(text: $postText)
                .scrollContentBackground(.hidden)
                .font(.body)
                .foregroundStyle(Color.fuelInk)
                .frame(minHeight: 140, maxHeight: .infinity)
                .padding(12)
                .background(Color.white.opacity(0.45), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(alignment: .topLeading) {
                    if postText.isEmpty {
                        Text("Share a drive update, fuel tip, or road trip...")
                            .font(.subheadline)
                            .foregroundStyle(Color.fuelInk.opacity(0.45))
                            .padding(.top, 20)
                            .padding(.leading, 17)
                            .allowsHitTesting(false)
                    }
                }

            if !recentTrips.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Attach a recent drive (optional)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.fuelInk.opacity(0.75))

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(recentTrips) { trip in
                                let picked = selectedTripID == trip.id
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    selectedTripID = picked ? nil : trip.id
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(trip.tag.isEmpty ? (vehicles.first { $0.id == trip.vehicleID }?.name ?? "Drive") : trip.tag)
                                            .font(.caption.weight(.bold))
                                            .lineLimit(1)
                                        Text("\(trip.km.map { FuelFormat.number($0) + " km" } ?? "—") · \(trip.cost.map(FuelFormat.money) ?? "—")")
                                            .font(.caption2.monospacedDigit())
                                            .opacity(0.8)
                                    }
                                    .foregroundStyle(picked ? Color.fuelYellow : Color.fuelInk)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(picked ? Color.fuelInk : Color.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }

            // Reserve clean space for the outlined yellow X sitting on top at the bottom center
            Spacer(minLength: 62)
        }
        .padding(.horizontal, 18)
        .padding(.top, 20)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color.fuelYellow)
                .matchedGeometryEffect(id: "composerSplash", in: morphNS)
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Color.white.opacity(0.30), lineWidth: 1))
                .shadow(color: .black.opacity(0.38), radius: 22, y: 8)
        }
    }
}

// MARK: - Screen 5: Full-Page Friend Profile — FP4 Editorial Dossier

private struct FriendEditorialProfileView: View {
    let friend: SocialFriend
    @ObservedObject var social: SocialStore
    let onToggleFollow: () -> Void
    let onBlock: () -> Void
    let onStartShareDrive: () -> Void
    let onOpenSplits: () -> Void
    let onOpenPost: (SocialPost) -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var accentGreen: Color {
        colorScheme == .dark
            ? Color(red: 0.24, green: 0.84, blue: 0.44)
            : Color(red: 0.08, green: 0.56, blue: 0.25)
    }

    private var isLiveStatus: Bool {
        let lower = friend.status.lowercased()
        return lower.contains("driv") || lower.contains("online")
    }

    private var friendBalance: Double {
        social.personBalances().first(where: { $0.id == friend.id || $0.name.caseInsensitiveCompare(friend.name) == .orderedSame })?.netAUD ?? 0
    }

    private var friendPosts: [SocialPost] {
        social.visiblePosts.filter { post in
            post.authorID == friend.id
            || post.authorName.caseInsensitiveCompare(friend.name) == .orderedSame
            || post.coAuthorName?.caseInsensitiveCompare(friend.name) == .orderedSame
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Divider()

                // Editorial Header: Big Name + Status + Following Pill + ••• Menu
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(friend.name)
                            .font(.system(size: 32, weight: .bold))
                            .tracking(-0.5)
                            .foregroundStyle(.primary)

                        HStack(spacing: 6) {
                            Text(friend.handle)
                                .foregroundStyle(.secondary)
                            Text("·")
                                .foregroundStyle(.tertiary)
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(isLiveStatus ? accentGreen : Color.secondary.opacity(0.6))
                                    .frame(width: 7, height: 7)
                                Text(friend.status)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(isLiveStatus ? accentGreen : .secondary)
                            }
                        }
                        .font(.subheadline)
                    }

                    Spacer(minLength: 8)

                    HStack(spacing: 8) {
                        Button(action: onToggleFollow) {
                            Text(friend.isFollowing ? "Following" : "Follow")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(friend.isFollowing ? .primary : Color.fuelInk)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(
                                    friend.isFollowing ? Color.primary.opacity(0.10) : Color.fuelYellow,
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)

                        Menu {
                            Button(action: onToggleFollow) {
                                Label(friend.isFollowing ? "Unfollow \(friend.name)" : "Follow \(friend.name)",
                                      systemImage: friend.isFollowing ? "person.badge.minus" : "person.badge.plus")
                            }
                            Button(role: .destructive, action: onBlock) {
                                Label("Block \(friend.name)", systemImage: "hand.raised.fill")
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.primary)
                                .frame(width: 34, height: 34)
                                .background(Color.primary.opacity(0.09), in: Circle())
                        }
                    }
                    .padding(.top, 4)
                }

                // Hairline 3-Column Stat Bar
                VStack(spacing: 0) {
                    Divider()
                    HStack(spacing: 0) {
                        statColumn(value: "\(Int(friend.totalKm)) km", label: "Tracked", color: .primary)
                        Spacer(minLength: 8)
                        statColumn(value: friend.latestVehicle, label: "Primary car", color: .primary)
                        Spacer(minLength: 8)
                        Button(action: onOpenSplits) {
                            statColumn(
                                value: splitValueText,
                                label: "Splits",
                                color: friendBalance > 0.005 ? accentGreen : (friendBalance < -0.005 ? .orange : .secondary),
                                alignment: .trailing
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 16)
                    Divider()
                }

                // Single Crisp Yellow Primary CTA
                Button(action: onStartShareDrive) {
                    Label("Start ShareDrive with \(friend.name)", systemImage: "car.2.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.fuelInk)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)

                // Minimalist Activity Section
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("ACTIVITY")
                            .font(.caption2.weight(.bold))
                            .tracking(1.1)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("Joined \(friend.joinedDaysAgo)d ago")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }

                    if friendPosts.isEmpty {
                        Text("No shared drives from \(friend.name) yet.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 12)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(friendPosts.enumerated()), id: \.element.id) { idx, post in
                                Button {
                                    onOpenPost(post)
                                } label: {
                                    HStack(alignment: .center, spacing: 12) {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(post.title)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            HStack(spacing: 6) {
                                                if let km = post.distanceKM {
                                                    Text("\(FuelFormat.number(km)) km")
                                                }
                                                if let eff = post.efficiencyLPer100 {
                                                    Text("·")
                                                    Text(String(format: "%.1f L/100", eff))
                                                }
                                                Text("·")
                                                Text(post.createdAt, style: .relative)
                                            }
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        if let cost = post.costAUD {
                                            Text(FuelFormat.money(cost))
                                                .font(.fuelReading(.subheadline, weight: .bold))
                                                .foregroundStyle(.primary)
                                        }
                                        Image(systemName: "chevron.right")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(.tertiary)
                                    }
                                    .padding(.vertical, 13)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if idx < friendPosts.count - 1 {
                                    Divider()
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, InstrumentLayout.pageInset)
            .padding(.bottom, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
    }

    private var splitValueText: String {
        if friendBalance > 0.005 { return "+\(FuelFormat.money(friendBalance))" }
        if friendBalance < -0.005 { return "-\(FuelFormat.money(abs(friendBalance)))" }
        return "Settled"
    }

    private func statColumn(value: String, label: String, color: Color, alignment: HorizontalAlignment = .leading) -> some View {
        VStack(alignment: alignment, spacing: 3) {
            Text(value)
                .font(.fuelReading(.headline, weight: .bold))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Screen 6: Live ShareDrive Tab

struct ShareDriveTabView: View {
    @EnvironmentObject private var runtime: FuelRuntime
    @ObservedObject var social: SocialStore
    @ObservedObject var tracking: TrackingController
    @Environment(\.colorScheme) private var colorScheme

    @State private var showAddParticipant = false
    @State private var showSplitBill = false
    @State private var cameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: -37.8136, longitude: 144.9631),
            latitudinalMeters: 4_500,
            longitudinalMeters: 4_500
        )
    )

    private var cardBackground: Color {
        colorScheme == .dark ? Color(red: 0.10, green: 0.11, blue: 0.106) : Color(.secondarySystemGroupedBackground)
    }

    private var cardBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.11) : Color.primary.opacity(0.09)
    }

    var body: some View {
        if let session = social.activeShareDrive {
            let activeTrip = runtime.activeTrip()
            let emptySlots = max(0, ShareDriveSession.maxOtherParticipants - session.participantIDs.count)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Top ShareDrive Ring: Leave X | Participants (hold to remove) | + Add slots
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            // Leave ShareDrive X
                            Button {
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                social.leaveAndFinishShareDrive(
                                    recordedKM: activeTrip?.km ?? 0,
                                    recordedCostAUD: activeTrip?.cost ?? 0
                                )
                                withAnimation(.snappy(duration: 0.28)) {
                                    runtime.historySection = .socials
                                }
                            } label: {
                                VStack(spacing: 5) {
                                    Circle()
                                        .fill(Color.red.opacity(0.88))
                                        .frame(width: 50, height: 50)
                                        .overlay(Image(systemName: "xmark").font(.body.weight(.bold)).foregroundStyle(.white))
                                    Text("Leave")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .buttonStyle(.plain)

                            // Active Participants (hold to remove)
                            ForEach(Array(zip(session.participantIDs, session.participantNames)), id: \.0) { pid, name in
                                VStack(spacing: 5) {
                                    Circle()
                                        .fill(Color.fuelYellow)
                                        .frame(width: 50, height: 50)
                                        .overlay(Image(systemName: "person.fill").font(.title3).foregroundStyle(Color.fuelInk))
                                    Text(name)
                                        .font(.caption2.weight(.semibold))
                                        .lineLimit(1)
                                }
                                .frame(width: 54)
                                .contextMenu {
                                    Button(role: .destructive) {
                                        social.removeParticipantFromShareDrive(id: pid)
                                    } label: {
                                        Label("Remove \(name)", systemImage: "person.badge.minus")
                                    }
                                }
                            }

                            // + Add slots (up to 4 others / 5 total)
                            ForEach(0..<emptySlots, id: \.self) { _ in
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    showAddParticipant = true
                                } label: {
                                    VStack(spacing: 5) {
                                        Circle()
                                            .fill(cardBackground)
                                            .frame(width: 50, height: 50)
                                            .overlay(Circle().strokeBorder(Color.fuelYellow.opacity(0.55), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
                                            .overlay(Image(systemName: "plus").font(.body.weight(.bold)).foregroundStyle(Color.fuelYellow))
                                        Text("Add")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 4)
                    }

                    // Live Map of ShareDrive
                    Map(position: $cameraPosition) {
                        UserAnnotation()
                    }
                    .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
                    .frame(height: 230)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
                    .overlay(alignment: .topLeading) {
                        HStack(spacing: 6) {
                            Circle().fill(Color.fuelApproveGreen).frame(width: 7, height: 7)
                            Text("LIVE SHAREDRIVE · \(session.participantIDs.count + 1) PEOPLE")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.fuelInk.opacity(0.88), in: Capsule())
                        .padding(10)
                    }

                    // 2-Column Live Telemetry: Fuel Cost Price + Convoy Stats
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("FUEL COST")
                                .font(.caption2.weight(.bold))
                                .tracking(0.8)
                                .foregroundStyle(.secondary)
                            Text(activeTrip?.cost.map(FuelFormat.money) ?? FuelFormat.money(session.estimatedFuelCostAUD))
                                .font(.fuelReading(.title2, weight: .bold))
                                .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.primary)
                            Text("Your live spend")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
                        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.fuelYellow.opacity(0.35), lineWidth: 1))

                        VStack(alignment: .leading, spacing: 6) {
                            Text("CONVOY")
                                .font(.caption2.weight(.bold))
                                .tracking(0.8)
                                .foregroundStyle(.secondary)
                            Text(activeTrip?.km.map { FuelFormat.number($0) + " km" } ?? "0.0 km")
                                .font(.fuelReading(.title2, weight: .bold))
                            Text("Code: \(session.code)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
                        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
                    }

                    // Quick Add Friends / QR / AirDrop Button + Split Bill Button
                    HStack(spacing: 10) {
                        Button {
                            showAddParticipant = true
                        } label: {
                            Label("Invite / QR", systemImage: "qrcode")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.primary)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
                        }
                        .buttonStyle(.plain)

                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            showSplitBill = true
                        } label: {
                            Label("Split Bill", systemImage: "person.2.fill")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color.fuelInk)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    .sheet(isPresented: $showSplitBill) {
                        let people = Array(zip(session.participantIDs, session.participantNames)).map { (id: $0.0, name: $0.1) }
                        TripSplitSheet(
                            tripID: activeTrip?.id,
                            defaultTitle: "ShareDrive (\(session.participantIDs.count + 1) people)",
                            defaultFuelCost: activeTrip?.cost ?? session.estimatedFuelCostAUD,
                            distanceKM: activeTrip?.km ?? session.totalDistanceKM,
                            preselectedPeople: people
                        )
                    }
                }
                .frame(maxWidth: InstrumentLayout.readingWidth)
                .padding(.horizontal, InstrumentLayout.pageInset)
                .padding(.top, 8)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity)
            }
            .background(Color(.systemGroupedBackground))
            .onAppear {
                if let loc = tracking.latestAvailableLocation {
                    cameraPosition = .region(MKCoordinateRegion(center: loc.coordinate, latitudinalMeters: 3_500, longitudinalMeters: 3_500))
                }
            }
            .sheet(isPresented: $showAddParticipant) {
                AddShareDriveParticipantSheet(social: social, session: session)
            }
        }
    }
}

// MARK: - Add to ShareDrive Sheet (Friends List + QR Code + AirDrop)

private struct AddShareDriveParticipantSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var social: SocialStore
    let session: ShareDriveSession

    private var qrImage: UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(session.inviteURLString.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    var body: some View {
        NavigationStack {
            List {
                // QR Code + AirDrop Section
                Section("Scan QR or AirDrop") {
                    VStack(spacing: 12) {
                        if let qrImage {
                            Image(uiImage: qrImage)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 170, height: 170)
                                .padding(12)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        Text("Join Code: \(session.code)")
                            .font(.headline.monospacedDigit())
                        ShareLink(
                            item: URL(string: session.inviteURLString)!,
                            subject: Text("Join my FuelTrax ShareDrive"),
                            message: Text("Join my live ShareDrive on FuelTrax (code: \(session.code))")
                        ) {
                            Label("AirDrop / Share Invite", systemImage: "airplayaudio")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color.fuelInk)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }

                // Friends Picker Section
                Section("Invite Friends (up to 4)") {
                    ForEach(social.visibleFriends) { friend in
                        let alreadyAdded = session.participantIDs.contains(friend.id)
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            if alreadyAdded {
                                social.removeParticipantFromShareDrive(id: friend.id)
                            } else {
                                social.addParticipantToShareDrive(friend)
                            }
                        } label: {
                            HStack {
                                Text(friend.name)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text(friend.handle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                if alreadyAdded {
                                    Label("Added", systemImage: "checkmark.circle.fill")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(Color.fuelApproveGreen)
                                } else {
                                    Text("Add")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(Color.fuelAction)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Add to ShareDrive")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Supporting Social Sheets (Find Friends, Manage Friends, Public Profile, Social Settings, Post Detail)

private struct FindFriendsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var social: SocialStore
    @State private var query = ""

    var body: some View {
        NavigationStack {
            List {
                let candidates = (social.discoverablePeople + social.friends.filter { !$0.isFollowing && !$0.isBlocked })
                    .filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.handle.localizedCaseInsensitiveContains(query) }
                ForEach(candidates) { person in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(person.name).font(.headline)
                            Text("\(person.handle) · \(person.latestVehicle)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Add") {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            social.toggleFollow(friendID: person.id)
                        }
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.fuelYellow, in: Capsule())
                        .foregroundStyle(Color.fuelInk)
                        .buttonStyle(.plain)
                    }
                }
            }
            .searchable(text: $query, prompt: "Search name or @handle")
            .navigationTitle("Find Friends")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

private struct ManageFriendsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var social: SocialStore

    var body: some View {
        NavigationStack {
            List {
                ForEach(social.friends) { friend in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(friend.name).font(.headline)
                            Text(friend.isBlocked ? "Blocked" : friend.handle)
                                .font(.caption)
                                .foregroundStyle(friend.isBlocked ? .red : .secondary)
                        }
                        Spacer()
                        Button(friend.isFollowing ? "Unfollow" : "Follow") {
                            social.toggleFollow(friendID: friend.id)
                        }
                        .font(.caption.weight(.semibold))
                    }
                }
            }
            .navigationTitle("Manage Friends")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

private struct PublicProfileSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var social: SocialStore
    let friend: SocialFriend?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(friend?.name ?? social.account?.displayName ?? "Driver")
                            .font(.title2.bold())
                        Text(friend?.handle ?? social.account?.handle ?? "@driver")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                Section("Recent Activity") {
                    let targetID = friend?.id ?? social.account?.uid
                    let matching = social.visiblePosts.filter { $0.authorID == targetID }
                    if matching.isEmpty {
                        Text("No shared posts yet.").foregroundStyle(.secondary)
                    } else {
                        ForEach(matching) { post in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(post.title).font(.subheadline.weight(.semibold))
                                if !post.bodyText.isEmpty {
                                    Text(post.bodyText).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(friend == nil ? "My Public Profile" : friend!.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

private struct SocialSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var social: SocialStore

    var body: some View {
        NavigationStack {
            List {
                if let account = social.account {
                    Section("Account") {
                        LabeledContent("Name", value: account.displayName)
                        LabeledContent("Email", value: account.email)
                        LabeledContent("Backend", value: account.isCloudBacked ? "Firebase Cloud" : "Local Preview")
                    }
                }
                Section {
                    Button("Sign Out", role: .destructive) {
                        social.signOut()
                        dismiss()
                    }
                }
            }
            .navigationTitle("Settings & Privacy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

private struct PostDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let post: SocialPost

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(post.title).font(.title3.bold())
                    if !post.bodyText.isEmpty {
                        Text(post.bodyText).font(.body)
                    }
                    if post.distanceKM != nil || post.costAUD != nil || post.efficiencyLPer100 != nil {
                        HStack(spacing: 12) {
                            if let km = post.distanceKM {
                                statBox("Distance", String(format: "%.1f km", km))
                            }
                            if let cost = post.costAUD {
                                statBox("Fuel Cost", FuelFormat.money(cost))
                            }
                            if let eff = post.efficiencyLPer100 {
                                statBox("Economy", String(format: "%.1f L/100", eff))
                            }
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle("Post Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func statBox(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.headline.monospacedDigit())
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
