import SwiftUI

/// Library screen displaying offline videos with search, playback, and delete confirmation.
struct LibraryView: View {
    @ObservedObject var viewModel: LibraryViewModel
    let onPlayVideo: (VideoItem) -> Void
    @State private var pendingDeleteVideo: VideoItem?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: VortexTheme.Spacing.md) {
                header
                searchBar

                if viewModel.filteredVideos.isEmpty {
                    VortexEmptyStateView(
                        systemImage: "play.rectangle.on.rectangle",
                        title: viewModel.searchQuery.isEmpty ? "Library is Empty" : "No Matching Videos",
                        message: viewModel.searchQuery.isEmpty
                            ? "Downloaded videos will be stored here for offline viewing."
                            : "Try adjusting your search query."
                    )
                } else {
                    LazyVStack(spacing: VortexTheme.Spacing.sm) {
                        ForEach(viewModel.filteredVideos) { video in
                            LibraryVideoRow(
                                video: video,
                                thumbnailURL: viewModel.thumbnailURL(for: video),
                                playbackProgress: viewModel.playbackProgress(for: video),
                                isFileMissing: !video.isSample && !viewModel.isFileAvailable(for: video),
                                onPlay: { onPlayVideo(video) },
                                onDelete: { pendingDeleteVideo = video }
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, VortexTheme.Spacing.md)
            .padding(.top, VortexTheme.Spacing.sm)
            .padding(.bottom, VortexTheme.Spacing.bottomBarClearance)
        }
        .background(VortexTheme.background.ignoresSafeArea())
        .confirmationDialog(
            "Delete Video?",
            isPresented: Binding(
                get: { pendingDeleteVideo != nil },
                set: { if !$0 { pendingDeleteVideo = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let video = pendingDeleteVideo {
                    viewModel.deleteVideo(video)
                    pendingDeleteVideo = nil
                }
            }
            Button("Cancel", role: .cancel) {
                pendingDeleteVideo = nil
            }
        } message: {
            Text("This removes the video file from VORTEX offline storage.")
        }
    }

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Library")
                    .font(VortexTheme.Typography.screenTitle)
                    .foregroundStyle(VortexTheme.textPrimary)

                Text(subtitleText)
                    .font(VortexTheme.Typography.caption)
                    .foregroundStyle(VortexTheme.textSecondary)
            }
            Spacer()

            Menu {
                Picker("Sort By", selection: $viewModel.sortOrder) {
                    ForEach(LibrarySortOrder.allCases) { order in
                        Text(order.rawValue).tag(order)
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.arrow.down")
                    Text(viewModel.sortOrder.rawValue)
                }
                .font(VortexTheme.Typography.caption)
                .foregroundStyle(VortexTheme.accent)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(VortexTheme.surface)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(VortexTheme.border, lineWidth: 1))
            }
        }
    }

    private var subtitleText: String {
        let videoLabel = "\(viewModel.videoCount) offline video\(viewModel.videoCount == 1 ? "" : "s")"
        if viewModel.audioOnlyCount > 0 {
            return "\(videoLabel) • \(viewModel.audioOnlyCount) audio-only stored"
        }
        return videoLabel
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14))
                .foregroundStyle(VortexTheme.textSecondary)

            TextField("Search library...", text: $viewModel.searchQuery)
                .font(VortexTheme.Typography.body)
                .foregroundStyle(VortexTheme.textPrimary)
                .autocorrectionDisabled()
                .accessibilityLabel("Search offline videos")

            if !viewModel.searchQuery.isEmpty {
                Button {
                    viewModel.searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(VortexTheme.textMuted)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(VortexTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: VortexTheme.Radius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: VortexTheme.Radius.md, style: .continuous)
                .stroke(VortexTheme.border, lineWidth: 1)
        )
    }
}
