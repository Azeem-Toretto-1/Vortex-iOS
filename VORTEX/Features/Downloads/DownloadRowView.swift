import SwiftUI

/// Displays a single download item with status badge, progress bar, transfer speed, and 44pt+ accessible controls.
struct DownloadRowView: View {
    let task: DownloadTaskItem
    let onPause: () -> Void
    let onResume: () -> Void
    var onRetry: () -> Void = {}
    let onCancel: () -> Void

    var body: some View {
        VortexCard(isElevated: task.state == .downloading) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(task.title)
                            .font(VortexTheme.Typography.cardTitle)
                            .foregroundStyle(VortexTheme.textPrimary)
                            .lineLimit(2)

                        HStack(spacing: 8) {
                            Text(task.quality.shortLabel)
                                .font(VortexTheme.Typography.micro)
                                .foregroundStyle(VortexTheme.accent)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(VortexTheme.accentSoft)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                            HStack(spacing: 4) {
                                Image(systemName: statusIcon)
                                    .font(.system(size: 11, weight: .semibold))
                                Text(statusText)
                                    .font(VortexTheme.Typography.caption)
                            }
                            .foregroundStyle(statusColor)
                        }
                    }

                    Spacer()

                    controlButtons
                }

                if task.isActive {
                    VStack(spacing: 6) {
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(VortexTheme.background)
                                    .frame(height: 6)

                                Capsule()
                                    .fill(task.state == .paused ? VortexTheme.warning : VortexTheme.accent)
                                    .frame(
                                        width: max(6, geometry.size.width * CGFloat(min(1, max(0, task.progress)))),
                                        height: 6
                                    )
                            }
                        }
                        .frame(height: 6)
                        .accessibilityLabel("Download progress \(Int(task.progress * 100)) percent")

                        HStack {
                            Text(progressBytesText)
                                .font(VortexTheme.Typography.micro)
                                .foregroundStyle(VortexTheme.textSecondary)
                                .monospacedDigit()

                            Spacer()

                            if task.state == .downloading {
                                Text(VortexFormatters.speed(task.speedBytesPerSecond))
                                    .font(VortexTheme.Typography.micro)
                                    .foregroundStyle(VortexTheme.accent)
                                    .monospacedDigit()
                            } else {
                                Text("\(Int(task.progress * 100))%")
                                    .font(VortexTheme.Typography.micro)
                                    .foregroundStyle(VortexTheme.textSecondary)
                                    .monospacedDigit()
                            }
                        }
                    }
                } else if task.state == .completed && task.totalBytes > 0 {
                    HStack {
                        Text(VortexFormatters.fileSize(task.totalBytes))
                            .font(VortexTheme.Typography.micro)
                            .foregroundStyle(VortexTheme.textSecondary)
                        Spacer()
                        Text("Saved to Library")
                            .font(VortexTheme.Typography.micro)
                            .foregroundStyle(VortexTheme.success)
                    }
                } else if let errorMessage = task.errorMessage {
                    Text(errorMessage)
                        .font(VortexTheme.Typography.caption)
                        .foregroundStyle(VortexTheme.destructive)
                        .lineSpacing(2)
                }

                if let statusNotice = task.statusNotice {
                    Text(statusNotice)
                        .font(VortexTheme.Typography.micro)
                        .foregroundStyle(VortexTheme.textSecondary)
                        .lineSpacing(2)
                }
            }
        }
    }

    @ViewBuilder
    private var controlButtons: some View {
        HStack(spacing: 8) {
            if task.state == .downloading {
                iconButton(
                    systemName: "pause.fill",
                    tint: VortexTheme.textPrimary,
                    accessibilityLabel: "Pause \(task.title)",
                    action: onPause
                )
            } else if task.state == .paused {
                iconButton(
                    systemName: "play.fill",
                    tint: VortexTheme.accent,
                    accessibilityLabel: "Resume \(task.title)",
                    action: onResume
                )
            } else if task.state == .failed {
                iconButton(
                    systemName: "arrow.clockwise",
                    tint: VortexTheme.accent,
                    accessibilityLabel: "Retry \(task.title)",
                    action: onRetry
                )
            }

            if task.isActive || task.state == .failed {
                iconButton(
                    systemName: "xmark",
                    tint: VortexTheme.textSecondary,
                    accessibilityLabel: "Cancel \(task.title)",
                    action: onCancel
                )
            }
        }
    }

    private func iconButton(
        systemName: String,
        tint: Color,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(VortexTheme.surfaceElevated)
                .clipShape(Circle())
                .overlay(Circle().stroke(VortexTheme.border, lineWidth: 1))
        }
        .buttonStyle(VortexScaleButtonStyle(pressedScale: 0.92))
        .accessibilityLabel(accessibilityLabel)
    }

    private var statusIcon: String {
        switch task.state {
        case .queued: return "clock"
        case .downloading: return "arrow.down.circle.fill"
        case .paused: return "pause.circle.fill"
        case .completed: return "checkmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        case .cancelled: return "xmark.circle"
        }
    }

    private var statusText: String {
        switch task.state {
        case .queued: return "Queued"
        case .downloading: return "Downloading • \(Int(task.progress * 100))%"
        case .paused: return "Paused"
        case .completed: return "Completed"
        case .failed: return "Failed"
        case .cancelled: return "Cancelled"
        }
    }

    private var statusColor: Color {
        switch task.state {
        case .downloading: return VortexTheme.accent
        case .paused: return VortexTheme.warning
        case .completed: return VortexTheme.success
        case .failed: return VortexTheme.destructive
        case .queued, .cancelled: return VortexTheme.textSecondary
        }
    }

    private var progressBytesText: String {
        let written = VortexFormatters.fileSize(task.bytesWritten)
        if task.totalBytes > 0 {
            return "\(written) / \(VortexFormatters.fileSize(task.totalBytes))"
        }
        return written
    }
}
