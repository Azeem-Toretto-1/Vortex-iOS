import SwiftUI
import AVKit
import AVFoundation

/// Lightweight `AVPlayerLayer` surface for custom inline VORTEX playback controls.
private struct VortexVideoSurfaceView: UIViewRepresentable {
    let player: AVPlayer?

    func makeUIView(context: Context) -> PlayerLayerUIView {
        let view = PlayerLayerUIView()
        view.playerLayer?.videoGravity = .resizeAspect
        view.playerLayer?.player = player
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ uiView: PlayerLayerUIView, context: Context) {
        if uiView.playerLayer?.player !== player {
            uiView.playerLayer?.player = player
        }
    }

    final class PlayerLayerUIView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer? { layer as? AVPlayerLayer }
    }
}

/// Native `AVPlayerViewController` wrapper used for system fullscreen presentation.
private struct FullscreenAVPlayerRepresentable: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.showsPlaybackControls = true
        controller.allowsPictureInPicturePlayback = false
        return controller
    }

    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {
        if uiViewController.player !== player {
            uiViewController.player = player
        }
    }
}

/// Full-featured VORTEX offline video player with custom controls, persistence, and native fullscreen.
struct VideoPlayerView: View {
    @StateObject private var viewModel: PlayerViewModel
    @State private var isFullscreenPresented = false
    @Environment(\.dismiss) private var dismiss

    init(
        video: VideoItem,
        mediaLibrary: MediaLibraryServiceProtocol,
        progressStore: PlaybackProgressStoreProtocol,
        onPlaybackEnded: (() -> Void)? = nil
    ) {
        _viewModel = StateObject(
            wrappedValue: PlayerViewModel(
                video: video,
                mediaLibrary: mediaLibrary,
                progressStore: progressStore,
                onPlaybackEnded: onPlaybackEnded
            )
        )
    }

    var body: some View {
        ZStack {
            VortexTheme.background.ignoresSafeArea()

            VStack(spacing: VortexTheme.Spacing.md) {
                headerBar

                if let player = viewModel.player, viewModel.errorMessage == nil {
                    VortexVideoSurfaceView(player: isFullscreenPresented ? nil : player)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: VortexTheme.Radius.lg, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: VortexTheme.Radius.lg, style: .continuous)
                                .stroke(VortexTheme.border, lineWidth: 1)
                        )
                        .onTapGesture {
                            viewModel.togglePlayPause()
                        }

                    PlayerControlsView(
                        viewModel: viewModel,
                        onToggleFullscreen: { isFullscreenPresented = true }
                    )
                } else {
                    VortexEmptyStateView(
                        systemImage: "film.stack",
                        title: "Media Unavailable",
                        message: viewModel.errorMessage ?? "Unable to load local video."
                    )
                }

                metadataCard

                Spacer()
            }
            .padding(VortexTheme.Spacing.md)
        }
        .fullScreenCover(isPresented: $isFullscreenPresented) {
            if let player = viewModel.player {
                FullscreenAVPlayerRepresentable(player: player)
                    .ignoresSafeArea()
            }
        }
        .onDisappear {
            viewModel.teardown()
        }
    }

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("NOW PLAYING")
                    .font(VortexTheme.Typography.micro)
                    .foregroundStyle(VortexTheme.accent)
                    .tracking(1.1)

                Text(viewModel.video.title)
                    .font(VortexTheme.Typography.sectionHeader)
                    .foregroundStyle(VortexTheme.textPrimary)
                    .lineLimit(1)
            }

            Spacer()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(VortexTheme.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(VortexTheme.surface)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(VortexTheme.border, lineWidth: 1))
            }
            .buttonStyle(VortexScaleButtonStyle(pressedScale: 0.92))
            .accessibilityLabel("Close player")
        }
    }

    private var metadataCard: some View {
        VortexCard {
            HStack(spacing: VortexTheme.Spacing.md) {
                metadataStat(label: "Quality", value: viewModel.video.quality.shortLabel)
                Divider().background(VortexTheme.border).frame(height: 28)
                metadataStat(label: "Duration", value: VortexFormatters.duration(viewModel.duration))
                Divider().background(VortexTheme.border).frame(height: 28)
                metadataStat(label: "Size", value: VortexFormatters.fileSize(viewModel.video.fileSizeBytes))
                Divider().background(VortexTheme.border).frame(height: 28)
                metadataStat(label: "Progress", value: progressPercentText)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var progressPercentText: String {
        guard viewModel.duration > 0 else { return "0%" }
        let pct = Int(min(100, max(0, (viewModel.currentTime / viewModel.duration) * 100)).rounded())
        return "\(pct)%"
    }

    private func metadataStat(label: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(label)
                .font(VortexTheme.Typography.micro)
                .foregroundStyle(VortexTheme.textSecondary)
            Text(value)
                .font(VortexTheme.Typography.cardTitle)
                .foregroundStyle(VortexTheme.textPrimary)
        }
        .frame(maxWidth: .infinity)
    }
}
