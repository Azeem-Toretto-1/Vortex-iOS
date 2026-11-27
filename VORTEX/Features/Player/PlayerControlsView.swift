import SwiftUI

/// Custom VORTEX playback controls overlay/panel with seek, 10s skip, speed selector, and fullscreen toggle.
struct PlayerControlsView: View {
    @ObservedObject var viewModel: PlayerViewModel
    let onToggleFullscreen: () -> Void

    @State private var isScrubbing = false
    @State private var scrubTime: TimeInterval = 0

    var body: some View {
        VortexCard(padding: VortexTheme.Spacing.md) {
            VStack(spacing: VortexTheme.Spacing.md) {
                seekSection
                transportControls
                secondaryControls
            }
        }
    }

    private var seekSection: some View {
        VStack(spacing: 6) {
            Slider(
                value: Binding(
                    get: { isScrubbing ? scrubTime : viewModel.currentTime },
                    set: { newValue in
                        scrubTime = newValue
                    }
                ),
                in: 0...max(viewModel.duration, 1),
                onEditingChanged: { editing in
                    isScrubbing = editing
                    if !editing {
                        viewModel.seek(to: scrubTime)
                    }
                }
            )
            .tint(VortexTheme.accent)
            .disabled(viewModel.duration <= 0)
            .accessibilityLabel("Playback position")

            HStack {
                Text(VortexFormatters.duration(isScrubbing ? scrubTime : viewModel.currentTime))
                    .font(VortexTheme.Typography.micro)
                    .foregroundStyle(VortexTheme.textSecondary)
                    .monospacedDigit()

                Spacer()

                Text(VortexFormatters.duration(viewModel.duration))
                    .font(VortexTheme.Typography.micro)
                    .foregroundStyle(VortexTheme.textSecondary)
                    .monospacedDigit()
            }
        }
    }

    private var transportControls: some View {
        HStack(spacing: 32) {
            Button {
                viewModel.skipBackward(seconds: 10)
            } label: {
                Image(systemName: "gobackward.10")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(VortexTheme.textPrimary)
                    .frame(width: 48, height: 48)
                    .background(VortexTheme.surfaceElevated)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(VortexTheme.border, lineWidth: 1))
            }
            .buttonStyle(VortexScaleButtonStyle(pressedScale: 0.92))
            .accessibilityLabel("Rewind 10 seconds")

            Button {
                viewModel.togglePlayPause()
            } label: {
                Image(systemName: viewModel.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 62, height: 62)
                    .background(VortexTheme.accent)
                    .clipShape(Circle())
                    .shadow(color: VortexTheme.accent.opacity(0.35), radius: 12, x: 0, y: 4)
            }
            .buttonStyle(VortexScaleButtonStyle(pressedScale: 0.92))
            .accessibilityLabel(viewModel.isPlaying ? "Pause" : "Play")

            Button {
                viewModel.skipForward(seconds: 10)
            } label: {
                Image(systemName: "goforward.10")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(VortexTheme.textPrimary)
                    .frame(width: 48, height: 48)
                    .background(VortexTheme.surfaceElevated)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(VortexTheme.border, lineWidth: 1))
            }
            .buttonStyle(VortexScaleButtonStyle(pressedScale: 0.92))
            .accessibilityLabel("Forward 10 seconds")
        }
    }

    private var secondaryControls: some View {
        HStack {
            Menu {
                ForEach(PlaybackSpeed.allCases) { speed in
                    Button {
                        viewModel.setPlaybackSpeed(speed)
                    } label: {
                        HStack {
                            Text(speed.label)
                            if viewModel.playbackSpeed == speed {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "speedometer")
                        .font(.system(size: 13, weight: .semibold))
                    Text(viewModel.playbackSpeed.label)
                        .font(VortexTheme.Typography.caption)
                }
                .foregroundStyle(VortexTheme.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(VortexTheme.surfaceElevated)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(VortexTheme.border, lineWidth: 1))
            }
            .accessibilityLabel("Playback speed \(viewModel.playbackSpeed.label)")

            Spacer()

            Button(action: onToggleFullscreen) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Fullscreen")
                        .font(VortexTheme.Typography.caption)
                }
                .foregroundStyle(VortexTheme.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(VortexTheme.surfaceElevated)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(VortexTheme.border, lineWidth: 1))
            }
            .buttonStyle(VortexScaleButtonStyle(pressedScale: 0.94))
            .accessibilityLabel("Enter fullscreen")
        }
    }
}
