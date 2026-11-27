import SwiftUI

/// Card row representing a downloaded video in the Library with Play and Delete actions.
struct LibraryVideoRow: View {
    let video: VideoItem
    var thumbnailURL: URL? = nil
    var playbackProgress: PlaybackProgressRecord? = nil
    var isFileMissing: Bool = false
    let onPlay: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VortexCard(padding: 12) {
            HStack(spacing: 12) {
                Button(action: onPlay) {
                    VideoThumbnailView(
                        title: video.title,
                        durationSeconds: video.durationSeconds,
                        quality: video.quality,
                        thumbnailURL: thumbnailURL,
                        width: 122,
                        height: 76
                    )
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 6) {
                    Text(video.title)
                        .font(VortexTheme.Typography.cardTitle)
                        .foregroundStyle(VortexTheme.textPrimary)
                        .lineLimit(2)

                    HStack(spacing: 6) {
                        Text(VortexFormatters.duration(video.durationSeconds))
                        Text("•")
                        Text(VortexFormatters.fileSize(video.fileSizeBytes))
                    }
                    .font(VortexTheme.Typography.caption)
                    .foregroundStyle(VortexTheme.textSecondary)

                    if video.isSample {
                        Text("SAMPLE ITEM")
                            .font(VortexTheme.Typography.micro)
                            .foregroundStyle(VortexTheme.textMuted)
                    } else if isFileMissing {
                        Text("FILE MISSING")
                            .font(VortexTheme.Typography.micro)
                            .foregroundStyle(VortexTheme.destructive)
                    } else if let playbackProgress, playbackProgress.progressFraction > 0 {
                        VStack(alignment: .leading, spacing: 4) {
                            GeometryReader { geometry in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(VortexTheme.background)
                                        .frame(height: 4)
                                    Capsule()
                                        .fill(playbackProgress.isCompleted ? VortexTheme.success : VortexTheme.accent)
                                        .frame(
                                            width: max(4, geometry.size.width * CGFloat(playbackProgress.progressFraction)),
                                            height: 4
                                        )
                                }
                            }
                            .frame(height: 4)

                            Text(
                                playbackProgress.isCompleted
                                ? "Watched"
                                : "\(Int((playbackProgress.progressFraction * 100).rounded()))% watched"
                            )
                            .font(VortexTheme.Typography.micro)
                            .foregroundStyle(playbackProgress.isCompleted ? VortexTheme.success : VortexTheme.accent)
                        }
                    }
                }

                Spacer(minLength: 4)

                VStack(spacing: 8) {
                    Button(action: onPlay) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color.white)
                            .frame(width: 44, height: 44)
                            .background(VortexTheme.accent)
                            .clipShape(Circle())
                    }
                    .buttonStyle(VortexScaleButtonStyle(pressedScale: 0.92))
                    .accessibilityLabel("Play \(video.title)")

                    Button(action: onDelete) {
                        Image(systemName: "trash")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(VortexTheme.destructive)
                            .frame(width: 44, height: 44)
                            .background(VortexTheme.surfaceElevated)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(VortexTheme.border, lineWidth: 1))
                    }
                    .buttonStyle(VortexScaleButtonStyle(pressedScale: 0.92))
                    .accessibilityLabel("Delete \(video.title)")
                }
            }
        }
    }
}
