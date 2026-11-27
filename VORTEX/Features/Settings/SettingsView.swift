import SwiftUI

/// Settings screen for download preferences, default quality, storage info, and About VORTEX.
struct SettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel
    @State private var showClearAllConfirmation = false
    @State private var showClearDownloadHistoryConfirmation = false
    @State private var showClearPendingLinksConfirmation = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: VortexTheme.Spacing.lg) {
                header
                downloadPreferencesSection
                playbackPreferencesSection
                defaultQualitySection
                storageSection
                aboutSection
            }
            .padding(.horizontal, VortexTheme.Spacing.md)
            .padding(.top, VortexTheme.Spacing.sm)
            .padding(.bottom, VortexTheme.Spacing.bottomBarClearance)
        }
        .background(VortexTheme.background.ignoresSafeArea())
        .onAppear {
            viewModel.refreshStorage()
        }
        .confirmationDialog(
            "Clear Offline Library?",
            isPresented: $showClearAllConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete All Videos & Progress", role: .destructive) {
                viewModel.clearAllOfflineMedia()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently deletes all downloaded media files, thumbnails, library records, and playback progress. Active downloads and download history are not affected.")
        }
        .confirmationDialog(
            "Clear Download History?",
            isPresented: $showClearDownloadHistoryConfirmation,
            titleVisibility: .visible
        ) {
            Button("Clear Download History", role: .destructive) {
                viewModel.clearDownloadHistory()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes completed, failed, and cancelled transfer records. Active downloads and saved Library videos are preserved.")
        }
        .confirmationDialog(
            "Clear Pending Shared Links?",
            isPresented: $showClearPendingLinksConfirmation,
            titleVisibility: .visible
        ) {
            Button("Clear Shared Links", role: .destructive) {
                viewModel.clearPendingSharedLinks()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes queued links from the Share Extension that have not yet been analyzed.")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Settings")
                .font(VortexTheme.Typography.screenTitle)
                .foregroundStyle(VortexTheme.textPrimary)

            Text("Preferences, storage, and application details")
                .font(VortexTheme.Typography.caption)
                .foregroundStyle(VortexTheme.textSecondary)
        }
    }

    private var downloadPreferencesSection: some View {
        VStack(alignment: .leading, spacing: VortexTheme.Spacing.sm) {
            sectionTitle("Download Preferences")

            VortexCard {
                VStack(spacing: 14) {
                    toggleRow(
                        title: "Wi-Fi Only Downloads",
                        subtitle: "Pause automatic transfers on cellular data",
                        isOn: $viewModel.settings.wifiOnlyDownloads
                    )

                    Divider().background(VortexTheme.border)

                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Background Transfers")
                                .font(VortexTheme.Typography.cardTitle)
                                .foregroundStyle(VortexTheme.textPrimary)
                            Text("Managed by iOS Background URLSession so active transfers survive app suspension")
                                .font(VortexTheme.Typography.caption)
                                .foregroundStyle(VortexTheme.textSecondary)
                        }
                        Spacer()
                        Text("Always On")
                            .font(VortexTheme.Typography.caption)
                            .foregroundStyle(VortexTheme.accent)
                    }
                }
            }
        }
    }

    private var playbackPreferencesSection: some View {
        VStack(alignment: .leading, spacing: VortexTheme.Spacing.sm) {
            sectionTitle("Playback Preferences")

            VortexCard {
                toggleRow(
                    title: "Auto-Play Next",
                    subtitle: "Automatically play the next video in Library",
                    isOn: $viewModel.settings.autoPlayNext
                )
            }
        }
    }

    private var defaultQualitySection: some View {
        VStack(alignment: .leading, spacing: VortexTheme.Spacing.sm) {
            sectionTitle("Default Video Quality")

            VortexCard {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Preferred Resolution")
                            .font(VortexTheme.Typography.cardTitle)
                            .foregroundStyle(VortexTheme.textPrimary)
                        Text("Applied when analyzing compatible sources")
                            .font(VortexTheme.Typography.caption)
                            .foregroundStyle(VortexTheme.textSecondary)
                    }

                    Spacer()

                    Picker("Default Quality", selection: $viewModel.settings.defaultQuality) {
                        ForEach(VideoQuality.selectableCases) { quality in
                            Text(quality.shortLabel).tag(quality)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(VortexTheme.accent)
                }
            }
        }
    }

    private var storageSection: some View {
        VStack(alignment: .leading, spacing: VortexTheme.Spacing.sm) {
            sectionTitle("Storage Information")

            VortexCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("VORTEX Offline Media")
                            .font(VortexTheme.Typography.cardTitle)
                            .foregroundStyle(VortexTheme.textPrimary)
                        Spacer()
                        Text(VortexFormatters.fileSize(viewModel.storageOverview.vortexUsedBytes))
                            .font(VortexTheme.Typography.cardTitle)
                            .foregroundStyle(VortexTheme.accent)
                    }

                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(VortexTheme.background)
                                .frame(height: 8)

                            Capsule()
                                .fill(VortexTheme.accent)
                                .frame(
                                    width: max(8, geometry.size.width * CGFloat(viewModel.storageOverview.usedPercentageOfDevice)),
                                    height: 8
                                )
                        }
                    }
                    .frame(height: 8)

                    HStack {
                        Text("Available on iPhone")
                            .font(VortexTheme.Typography.caption)
                            .foregroundStyle(VortexTheme.textSecondary)
                        Spacer()
                        Text(VortexFormatters.fileSize(viewModel.storageOverview.deviceAvailableBytes))
                            .font(VortexTheme.Typography.caption)
                            .foregroundStyle(VortexTheme.textPrimary)
                    }

                    if viewModel.hasSampleVideos || viewModel.totalVideosCount > 0 || viewModel.hasPlaybackHistory || viewModel.hasDownloadHistory || viewModel.hasPendingSharedLinks {
                        Divider().background(VortexTheme.border)

                        VStack(spacing: VortexTheme.Spacing.sm) {
                            if viewModel.hasSampleVideos || viewModel.hasPlaybackHistory {
                                HStack(spacing: VortexTheme.Spacing.sm) {
                                    if viewModel.hasSampleVideos {
                                        Button {
                                            viewModel.removeSampleVideos()
                                        } label: {
                                            Text("Remove Samples")
                                                .font(VortexTheme.Typography.caption)
                                                .foregroundStyle(VortexTheme.textPrimary)
                                                .frame(maxWidth: .infinity, minHeight: 44)
                                                .background(VortexTheme.surfaceElevated)
                                                .clipShape(RoundedRectangle(cornerRadius: VortexTheme.Radius.sm, style: .continuous))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: VortexTheme.Radius.sm, style: .continuous)
                                                        .stroke(VortexTheme.border, lineWidth: 1)
                                                )
                                        }
                                        .buttonStyle(VortexScaleButtonStyle())
                                    }

                                    if viewModel.hasPlaybackHistory {
                                        Button {
                                            viewModel.clearPlaybackHistory()
                                        } label: {
                                            Text("Clear History")
                                                .font(VortexTheme.Typography.caption)
                                                .foregroundStyle(VortexTheme.textPrimary)
                                                .frame(maxWidth: .infinity, minHeight: 44)
                                                .background(VortexTheme.surfaceElevated)
                                                .clipShape(RoundedRectangle(cornerRadius: VortexTheme.Radius.sm, style: .continuous))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: VortexTheme.Radius.sm, style: .continuous)
                                                        .stroke(VortexTheme.border, lineWidth: 1)
                                                )
                                        }
                                        .buttonStyle(VortexScaleButtonStyle())
                                    }
                                }
                            }

                            if viewModel.hasDownloadHistory || viewModel.hasPendingSharedLinks {
                                HStack(spacing: VortexTheme.Spacing.sm) {
                                    if viewModel.hasDownloadHistory {
                                        Button {
                                            showClearDownloadHistoryConfirmation = true
                                        } label: {
                                            Text("Clear Download History")
                                                .font(VortexTheme.Typography.caption)
                                                .foregroundStyle(VortexTheme.textPrimary)
                                                .frame(maxWidth: .infinity, minHeight: 44)
                                                .background(VortexTheme.surfaceElevated)
                                                .clipShape(RoundedRectangle(cornerRadius: VortexTheme.Radius.sm, style: .continuous))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: VortexTheme.Radius.sm, style: .continuous)
                                                        .stroke(VortexTheme.border, lineWidth: 1)
                                                )
                                        }
                                        .buttonStyle(VortexScaleButtonStyle())
                                    }

                                    if viewModel.hasPendingSharedLinks {
                                        Button {
                                            showClearPendingLinksConfirmation = true
                                        } label: {
                                            Text("Clear Shared Links")
                                                .font(VortexTheme.Typography.caption)
                                                .foregroundStyle(VortexTheme.textPrimary)
                                                .frame(maxWidth: .infinity, minHeight: 44)
                                                .background(VortexTheme.surfaceElevated)
                                                .clipShape(RoundedRectangle(cornerRadius: VortexTheme.Radius.sm, style: .continuous))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: VortexTheme.Radius.sm, style: .continuous)
                                                        .stroke(VortexTheme.border, lineWidth: 1)
                                                )
                                        }
                                        .buttonStyle(VortexScaleButtonStyle())
                                    }
                                }
                            }

                            if viewModel.totalVideosCount > 0 {
                                Button {
                                    showClearAllConfirmation = true
                                } label: {
                                    Text("Clear Offline Library")
                                        .font(VortexTheme.Typography.caption)
                                        .foregroundStyle(VortexTheme.destructive)
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .background(VortexTheme.destructive.opacity(0.12))
                                        .clipShape(RoundedRectangle(cornerRadius: VortexTheme.Radius.sm, style: .continuous))
                                }
                                .buttonStyle(VortexScaleButtonStyle())
                            }
                        }
                    }
                }
            }
        }
    }

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: VortexTheme.Spacing.sm) {
            sectionTitle("About VORTEX")

            VortexCard {
                VStack(spacing: 12) {
                    infoRow(label: "Application", value: "VORTEX")
                    Divider().background(VortexTheme.border)
                    infoRow(label: "Version", value: viewModel.appVersionDisplay)
                    Divider().background(VortexTheme.border)
                    infoRow(label: "Target Platform", value: "iOS 16.0+")
                    Divider().background(VortexTheme.border)
                    infoRow(label: "Playback Engine", value: "AVKit / AVFoundation")
                }
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(VortexTheme.Typography.sectionHeader)
            .foregroundStyle(VortexTheme.textPrimary)
    }

    private func toggleRow(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(VortexTheme.Typography.cardTitle)
                    .foregroundStyle(VortexTheme.textPrimary)
                Text(subtitle)
                    .font(VortexTheme.Typography.caption)
                    .foregroundStyle(VortexTheme.textSecondary)
            }
        }
        .tint(VortexTheme.accent)
    }

    private func infoRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(VortexTheme.Typography.body)
                .foregroundStyle(VortexTheme.textSecondary)
            Spacer()
            Text(value)
                .font(VortexTheme.Typography.cardTitle)
                .foregroundStyle(VortexTheme.textPrimary)
        }
    }
}
