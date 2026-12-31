// Luma — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.
// Mixer adaptation of MainTabView and MainTabView+Tabs for local profiles.

#if os(iOS)
import Combine
import KodaCore
import SwiftUI
import UIKit

struct MainTabView: View {
    @Environment(AppModel.self) private var model
    @Environment(Player.self) private var player
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var homePath: [Route]
    @Binding var discoverPath: [Route]
    @Binding var radioPath: [Route]
    @Binding var libraryPath: [Route]
    @Binding var searchPath: [Route]
    @Binding var videosPath: [Route]
    @Binding var subscriptionsPath: [Route]
    @Binding var watchedPath: [Route]
    @Binding var videoSearchPath: [Route]
    @Binding var showsNowPlaying: Bool
    let showsVideoBar: Bool
    let playerTransition: Namespace.ID

    @State private var mountedTabs: Set<AppTab> = []
    @State private var keyboardShown = false

    private var items: [MixerTabItem] {
        if model.settings.mode == .music { return MixerTabItem.music }
        return MixerTabItem.video(subscriptions: model.roster.active.isSignedIn)
    }

    private var selection: AppTab {
        let tab = model.selectedTab
        if items.contains(where: { $0.id == tab }) { return tab }
        return model.settings.mode == .music ? .home : .videos
    }

    // Same spring for the page dissolve and the moving selection in Poster Lab.
    private var motion: Animation? {
        reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.8)
    }

    var body: some View {
        let current = selection
        ZStack {
            ForEach(items) { item in
                let active = item.id == current
                // Keep visits alive, including the query, path and scroll position. A video
                // page must actually disappear when left so it can release its playback surface.
                if active || (mountedTabs.contains(item.id) && !watchingVideo(on: item.id)) {
                    NavigationStack(path: path(for: item.id)) {
                        page(item.id).routeDestinations()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .opacity(active ? 1 : 0)
                    .transition(.opacity)
                    .allowsHitTesting(active)
                    .accessibilityHidden(!active)
                    .zIndex(active ? 1 : 0)
                }
            }
        }
        .animation(motion, value: current)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !model.isSelectingSongs && !keyboardShown && !watchingVideo(on: current) {
                VStack(spacing: 7) {
                    accessory
                    MixerTabBar(items: items, selected: current, select: self.select)
                        .animation(motion, value: current)
                }
                .frame(maxWidth: 580)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .transition(.opacity)
            }
        }
        .onChange(of: current, initial: true) { old, new in
            mountedTabs.insert(new)
            if old != new && keyboardShown {
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardShown = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardShown = false
        }
    }

    private func select(_ tab: AppTab) {
        if selection == tab {
            let stack = path(for: tab)
            if !stack.wrappedValue.isEmpty { stack.wrappedValue = [] }
            return
        }
        withAnimation(motion) { model.selectedTab = tab }
    }

    private func path(for tab: AppTab) -> Binding<[Route]> {
        switch tab {
        case .home: $homePath
        case .discover: $discoverPath
        case .radio: $radioPath
        case .library: $libraryPath
        case .search: $searchPath
        case .videos: $videosPath
        case .subscriptions: $subscriptionsPath
        case .watched: $watchedPath
        case .videoSearch: $videoSearchPath
        }
    }

    private func watchingVideo(on tab: AppTab) -> Bool {
        if case .video? = path(for: tab).wrappedValue.last { return true }
        return false
    }

    @ViewBuilder private func page(_ tab: AppTab) -> some View {
        switch tab {
        case .home:
            HomeView().frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { MixerMist().ignoresSafeArea() }
        case .discover:
            DiscoverView().frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { MixerSurface() }
        case .radio:
            RadioView().frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { MixerSurface() }
        case .library:
            LibraryView().frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { MixerMist().ignoresSafeArea() }
        case .search:
            SearchView().frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { MixerSurface() }
        case .videos: VideoHomeView(feed: model.videoFeed(.home))
        case .subscriptions: VideoHomeView(feed: model.videoFeed(.subscriptions))
        case .watched: VideoLibraryView()
        case .videoSearch: VideoSearchView()
        }
    }

    @ViewBuilder private var accessory: some View {
        if showsVideoBar {
            VideoMiniPlayer(playback: model.videos) {
                if let video = model.videos.current { model.open(.video(video)) }
            }
            .padding(.vertical, 6)
            .glassEffect(.regular, in: Capsule())
        } else if player.current != nil && model.settings.mode == .music {
            MiniPlayer { showsNowPlaying = true }
                .padding(.vertical, 6)
                .glassEffect(.regular, in: Capsule())
                .matchedTransitionSource(id: "player", in: playerTransition)
        }
    }
}
#endif
