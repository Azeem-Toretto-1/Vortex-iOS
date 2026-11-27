import SwiftUI

/// Downloads screen displaying active transfers, network status, and completed downloads.
struct DownloadsView: View {
    @ObservedObject var viewModel: DownloadsViewModel
    let onGoHome: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: VortexTheme.Spacing.lg) {
                header

                if let networkNotice = viewModel.networkNotice {
                    VortexCard(padding: 12, isElevated: true) {
                        HStack(spacing: 10) {
                            Image(systemName: "wifi.exclamationmark")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(VortexTheme.warning)
                            Text(networkNotice)
                                .font(VortexTheme.Typography.caption)
                                .foregroundStyle(VortexTheme.textSecondary)
                                .lineSpacing(2)
                        }
                    }
                }

                if viewModel.activeDownloads.isEmpty && viewModel.completedDownloads.isEmpty {
                    VortexEmptyStateView(
                        systemImage: "arrow.down.circle",
                        title: "No Active Downloads",
                        message: "Paste an authorized video URL on the Home tab to start a background download.",
                        actionTitle: "Add Video URL",
                        action: onGoHome
                    )
                } else {
                    if !viewModel.activeDownloads.isEmpty {
                        activeSection
                    }

                    if !viewModel.completedDownloads.isEmpty {
                        completedSection
                    }
                }
            }
            .padding(.horizontal, VortexTheme.Spacing.md)
            .padding(.top, VortexTheme.Spacing.sm)
            .padding(.bottom, VortexTheme.Spacing.bottomBarClearance)
        }
        .background(VortexTheme.background.ignoresSafeArea())
        .animation(reduceMotion ? nil : VortexTheme.springSmooth, value: viewModel.activeDownloads.count)
        .animation(reduceMotion ? nil : VortexTheme.springSmooth, value: viewModel.completedDownloads.count)
    }

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Downloads")
                    .font(VortexTheme.Typography.screenTitle)
                    .foregroundStyle(VortexTheme.textPrimary)

                Text("Background URLSession transfer queue")
                    .font(VortexTheme.Typography.caption)
                    .foregroundStyle(VortexTheme.textSecondary)
            }

            Spacer()

            if !viewModel.activeDownloads.isEmpty {
                Text("\(viewModel.activeDownloads.count) ACTIVE")
                    .font(VortexTheme.Typography.micro)
                    .foregroundStyle(VortexTheme.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(VortexTheme.accentSoft)
                    .clipShape(Capsule())
            }
        }
    }

    private var activeSection: some View {
        VStack(alignment: .leading, spacing: VortexTheme.Spacing.sm) {
            Text("Active (\(viewModel.activeDownloads.count))")
                .font(VortexTheme.Typography.sectionHeader)
                .foregroundStyle(VortexTheme.textPrimary)

            LazyVStack(spacing: VortexTheme.Spacing.sm) {
                ForEach(viewModel.activeDownloads) { task in
                    DownloadRowView(
                        task: task,
                        onPause: { viewModel.pause(id: task.id) },
                        onResume: { viewModel.resume(id: task.id) },
                        onCancel: { viewModel.cancel(id: task.id) }
                    )
                }
            }
        }
    }

    private var completedSection: some View {
        VStack(alignment: .leading, spacing: VortexTheme.Spacing.sm) {
            HStack {
                Text("Completed (\(viewModel.completedDownloads.count))")
                    .font(VortexTheme.Typography.sectionHeader)
                    .foregroundStyle(VortexTheme.textPrimary)

                Spacer()

                Button("Clear") {
                    viewModel.clearCompleted()
                }
                .font(VortexTheme.Typography.caption)
                .foregroundStyle(VortexTheme.accent)
                .frame(minWidth: 44, minHeight: 32)
                .accessibilityLabel("Clear completed and failed downloads")
            }

            LazyVStack(spacing: VortexTheme.Spacing.sm) {
                ForEach(viewModel.completedDownloads) { task in
                    DownloadRowView(
                        task: task,
                        onPause: {},
                        onResume: {},
                        onRetry: { viewModel.retry(id: task.id) },
                        onCancel: { viewModel.cancel(id: task.id) }
                    )
                }
            }
        }
    }
}
