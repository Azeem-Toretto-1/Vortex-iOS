import SwiftUI

/// Root navigation shell hosting the four VORTEX tabs, custom bottom bar, and video player modal.
struct MainTabView: View {
    @ObservedObject var container: AppContainer
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedTab: AppTab = .home
    @State private var activeVideo: VideoItem?

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch selectedTab {
                case .home:
                    HomeView(
                        viewModel: container.homeViewModel,
                        onOpenDownloads: {
                            selectTab(.downloads)
                        },
                        onOpenLibrary: {
                            selectTab(.library)
                        },
                        onPlayVideo: { video in
                            activeVideo = video
                        }
                    )

                case .downloads:
                    DownloadsView(
                        viewModel: container.downloadsViewModel,
                        onGoHome: {
                            selectTab(.home)
                        }
                    )

                case .library:
                    LibraryView(
                        viewModel: container.libraryViewModel,
                        onPlayVideo: { video in
                            activeVideo = video
                        }
                    )

                case .settings:
                    SettingsView(viewModel: container.settingsViewModel)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VortexNavigationBar(
                selectedTab: $selectedTab,
                activeDownloadsCount: container.downloadsViewModel.activeDownloads.count
            )
        }
        .background(VortexTheme.background.ignoresSafeArea())
        .fullScreenCover(item: $activeVideo) { video in
            VideoPlayerView(
                video: video,
                mediaLibrary: container.mediaLibraryService,
                progressStore: container.playbackProgressStore,
                onPlaybackEnded: {
                    advanceToNextPlayableVideoIfEnabled(after: video)
                }
            )
            .id(video.id)
        }
        .onOpenURL { incomingURL in
            handleIncomingURL(incomingURL)
        }
        .onAppear {
            consumePendingSharedURLIfAny()
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .active {
                consumePendingSharedURLIfAny()
            }
        }
    }

    private func handleIncomingURL(_ incomingURL: URL) {
        let resolvedURL = VortexAppGroup.extractSharedURL(fromDeepLink: incomingURL)
            ?? SharedURLExtractor.validatedHTTPURL(from: incomingURL)
        guard let resolvedURL else { return }
        if let pending = VortexAppGroup.peekNextPendingRequest(),
           pending.urlString == resolvedURL.absoluteString {
            routePendingShareRequestToHome(pending)
        } else {
            selectedTab = .home
            Task {
                await container.homeViewModel.handleIncomingSharedURL(resolvedURL)
            }
        }
    }

    private func consumePendingSharedURLIfAny() {
        guard let pending = VortexAppGroup.peekNextPendingRequest() else { return }
        routePendingShareRequestToHome(pending)
    }

    private func routePendingShareRequestToHome(_ request: VortexAppGroup.PendingShareRequest) {
        selectTab(.home)
        Task {
            await container.homeViewModel.handlePendingShareRequest(request)
        }
    }

    private func selectTab(_ tab: AppTab) {
        if reduceMotion {
            selectedTab = tab
        } else {
            withAnimation(VortexTheme.springSmooth) {
                selectedTab = tab
            }
        }
    }

    private func advanceToNextPlayableVideoIfEnabled(after currentVideo: VideoItem) {
        guard container.settingsService.autoPlayNext else { return }
        let playableVideos = container.mediaLibraryService.videos.filter {
            !$0.isAudioOnly && container.mediaLibraryService.localFileURL(for: $0) != nil
        }
        guard let currentIndex = playableVideos.firstIndex(where: { $0.id == currentVideo.id }) else { return }
        let nextIndex = playableVideos.index(after: currentIndex)
        guard nextIndex < playableVideos.endIndex else { return }
        activeVideo = playableVideos[nextIndex]
    }
}
