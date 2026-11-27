import SwiftUI

/// Home screen featuring VORTEX branding, URL analyzer, recent downloads, and quick access.
struct HomeView: View {
    @ObservedObject var viewModel: HomeViewModel
    let onOpenDownloads: () -> Void
    let onOpenLibrary: () -> Void
    let onPlayVideo: (VideoItem) -> Void

    @FocusState private var isURLFieldFocused: Bool

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: VortexTheme.Spacing.lg) {
                brandHeader
                welcomeSection
                urlAnalyzerCard

                if viewModel.isAnalyzing {
                    analyzingStateCard
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }

                if let result = viewModel.analysisResult {
                    analysisResultCard(result)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }

                quickDownloadsBanner
                recentVideosSection
            }
            .padding(.horizontal, VortexTheme.Spacing.md)
            .padding(.top, VortexTheme.Spacing.sm)
            .padding(.bottom, VortexTheme.Spacing.bottomBarClearance)
        }
        .background(VortexTheme.background.ignoresSafeArea())
        .animation(VortexTheme.springSmooth, value: viewModel.analysisResult?.id)
        .animation(VortexTheme.springSmooth, value: viewModel.isAnalyzing)
        .animation(VortexTheme.easeQuick, value: viewModel.errorMessage)
    }

    // MARK: - Header & Welcome

    private var brandHeader: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [VortexTheme.accent.opacity(0.28), VortexTheme.accentSoft],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 38, height: 38)
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(VortexTheme.accent.opacity(0.35), lineWidth: 1)
                    )

                Image(systemName: "hurricane")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(VortexTheme.accent)
            }

            Text("VORTEX")
                .font(VortexTheme.Typography.brandTitle)
                .foregroundStyle(VortexTheme.textPrimary)
                .tracking(1.8)

            Spacer()

            Text("OFFLINE")
                .font(VortexTheme.Typography.micro)
                .foregroundStyle(VortexTheme.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(VortexTheme.accentSoft)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(VortexTheme.accent.opacity(0.25), lineWidth: 1))
        }
    }

    private var welcomeSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Ready for Offline Viewing")
                .font(VortexTheme.Typography.screenTitle)
                .foregroundStyle(VortexTheme.textPrimary)

            Text("Paste a direct media link to save for offline playback, or an Internet Archive / Vimeo URL to inspect metadata.")
                .font(VortexTheme.Typography.body)
                .foregroundStyle(VortexTheme.textSecondary)
                .lineSpacing(3)
        }
    }

    // MARK: - URL Input & Analysis

    private var urlAnalyzerCard: some View {
        VortexCard {
            VStack(alignment: .leading, spacing: VortexTheme.Spacing.md) {
                HStack(spacing: 10) {
                    Image(systemName: "link")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(isURLFieldFocused ? VortexTheme.accent : VortexTheme.textSecondary)

                    TextField("https://example.com/video.mp4", text: $viewModel.urlInput)
                        .font(VortexTheme.Typography.body)
                        .foregroundStyle(VortexTheme.textPrimary)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($isURLFieldFocused)
                        .submitLabel(.go)
                        .onSubmit {
                            Task { await viewModel.analyzeURL() }
                        }

                    if !viewModel.urlInput.isEmpty {
                        Button {
                            viewModel.clearInput()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 16))
                                .foregroundStyle(VortexTheme.textMuted)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: 50)
                .background(VortexTheme.background)
                .clipShape(RoundedRectangle(cornerRadius: VortexTheme.Radius.md, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: VortexTheme.Radius.md, style: .continuous)
                        .stroke(isURLFieldFocused ? VortexTheme.borderFocused : VortexTheme.border, lineWidth: 1)
                )

                if let errorMessage = viewModel.errorMessage {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 13))
                            .padding(.top, 2)
                        Text(errorMessage)
                            .font(VortexTheme.Typography.caption)
                            .lineSpacing(2)
                        Spacer(minLength: 4)
                    }
                    .foregroundStyle(VortexTheme.destructive)
                    .padding(10)
                    .background(VortexTheme.destructive.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: VortexTheme.Radius.sm, style: .continuous))
                }

                HStack(spacing: VortexTheme.Spacing.sm) {
                    Button {
                        viewModel.pasteFromClipboard()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "doc.on.clipboard")
                            Text("Paste")
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(VortexTheme.textPrimary)
                        .frame(height: 50)
                        .padding(.horizontal, 18)
                        .background(VortexTheme.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: VortexTheme.Radius.md, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: VortexTheme.Radius.md, style: .continuous)
                                .stroke(VortexTheme.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(VortexScaleButtonStyle())

                    VortexPrimaryButton(
                        "Analyze",
                        systemImage: "sparkles",
                        isLoading: viewModel.isAnalyzing,
                        isDisabled: viewModel.urlInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ) {
                        isURLFieldFocused = false
                        Task { await viewModel.analyzeURL() }
                    }
                }
            }
        }
    }

    private var analyzingStateCard: some View {
        VortexCard(isElevated: true) {
            HStack(spacing: 14) {
                ProgressView()
                    .tint(VortexTheme.accent)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Inspecting Media Source")
                        .font(VortexTheme.Typography.cardTitle)
                        .foregroundStyle(VortexTheme.textPrimary)
                    Text("Validating headers, format compatibility, and available variants...")
                        .font(VortexTheme.Typography.caption)
                        .foregroundStyle(VortexTheme.textSecondary)
                }

                Spacer()
            }
        }
    }

    private func analysisResultCard(_ result: VideoAnalysisResult) -> some View {
        VortexCard(isElevated: true) {
            VStack(alignment: .leading, spacing: VortexTheme.Spacing.md) {
                if let thumbnailURL = result.thumbnailURL {
                    ZStack(alignment: .bottomTrailing) {
                        AsyncImage(url: thumbnailURL) { phase in
                            switch phase {
                            case .success(let image):
                                image
                                    .resizable()
                                    .scaledToFill()
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 168)
                                    .clipped()
                            case .empty:
                                RoundedRectangle(cornerRadius: VortexTheme.Radius.md, style: .continuous)
                                    .fill(VortexTheme.background)
                                    .frame(height: 168)
                                    .overlay(ProgressView().tint(VortexTheme.accent))
                            case .failure:
                                EmptyView()
                            @unknown default:
                                EmptyView()
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: VortexTheme.Radius.md, style: .continuous))

                        if let duration = result.estimatedDurationSeconds, duration > 0 {
                            Text(VortexFormatters.duration(duration))
                                .font(VortexTheme.Typography.micro)
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.black.opacity(0.75))
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .padding(8)
                        }
                    }
                }

                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text(result.platformName.uppercased())
                                .font(VortexTheme.Typography.micro)
                                .foregroundStyle(VortexTheme.accent)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(VortexTheme.accentSoft)
                                .clipShape(Capsule())

                            if !result.isDownloadEligible {
                                Text("METADATA ONLY")
                                    .font(VortexTheme.Typography.micro)
                                    .foregroundStyle(VortexTheme.warning)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(VortexTheme.warning.opacity(0.15))
                                    .clipShape(Capsule())
                            } else if result.hasVerifiedQuality {
                                Text("VERIFIED")
                                    .font(VortexTheme.Typography.micro)
                                    .foregroundStyle(VortexTheme.success)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(VortexTheme.success.opacity(0.15))
                                    .clipShape(Capsule())
                            }
                        }

                        Text(result.suggestedTitle)
                            .font(VortexTheme.Typography.sectionHeader)
                            .foregroundStyle(VortexTheme.textPrimary)
                        Text(result.hostDisplayName)
                            .font(VortexTheme.Typography.caption)
                            .foregroundStyle(VortexTheme.textSecondary)
                    }

                    Spacer()

                    if let size = result.fileSize(for: viewModel.selectedQuality) {
                        Text(VortexFormatters.fileSize(size))
                            .font(VortexTheme.Typography.caption)
                            .foregroundStyle(VortexTheme.textPrimary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(VortexTheme.background)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(VortexTheme.border, lineWidth: 1))
                    }
                }

                Text(result.authorizationNote)
                    .font(VortexTheme.Typography.caption)
                    .foregroundStyle(result.isDownloadEligible ? VortexTheme.textSecondary : VortexTheme.warning)
                    .lineSpacing(2)

                if let compatibilityNote = result.formatCompatibilityNote {
                    Text(compatibilityNote)
                        .font(VortexTheme.Typography.caption)
                        .foregroundStyle(
                            result.sourceURL.pathExtension.lowercased() == "webm"
                            ? VortexTheme.warning
                            : VortexTheme.textSecondary
                        )
                        .lineSpacing(2)
                }

                if result.isDownloadEligible && !result.availableQualities.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(result.hasVerifiedQuality ? "Select Verified Quality" : "Available Source (Quality Unverified)")
                            .font(VortexTheme.Typography.caption)
                            .foregroundStyle(VortexTheme.textSecondary)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(result.availableQualities) { quality in
                                    let isSelected = viewModel.selectedQuality == quality
                                    Button {
                                        viewModel.selectedQuality = quality
                                    } label: {
                                        Text(quality.shortLabel)
                                            .font(VortexTheme.Typography.caption)
                                            .foregroundStyle(isSelected ? Color.white : VortexTheme.textSecondary)
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 8)
                                            .background(isSelected ? VortexTheme.accent : VortexTheme.background)
                                            .clipShape(Capsule())
                                            .overlay(
                                                Capsule()
                                                    .stroke(isSelected ? VortexTheme.accent : VortexTheme.border, lineWidth: 1)
                                            )
                                    }
                                    .buttonStyle(VortexScaleButtonStyle())
                                }
                            }
                        }
                    }

                    VortexPrimaryButton("Queue Download", systemImage: "arrow.down.circle.fill") {
                        if viewModel.startDownload() {
                            onOpenDownloads()
                        }
                    }
                } else if !result.isDownloadEligible && !result.availableQualities.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Detected Variants (Metadata Only)")
                            .font(VortexTheme.Typography.caption)
                            .foregroundStyle(VortexTheme.textSecondary)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(result.availableQualities) { quality in
                                    Text(quality.shortLabel)
                                        .font(VortexTheme.Typography.caption)
                                        .foregroundStyle(VortexTheme.textSecondary)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                        .background(VortexTheme.background)
                                        .clipShape(Capsule())
                                        .overlay(
                                            Capsule()
                                                .stroke(VortexTheme.border, lineWidth: 1)
                                        )
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Quick Access & Recent Videos

    private var quickDownloadsBanner: some View {
        Button(action: onOpenDownloads) {
            VortexCard {
                HStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(VortexTheme.accentSoft)
                            .frame(width: 44, height: 44)

                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 20))
                            .foregroundStyle(VortexTheme.accent)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Download Queue")
                            .font(VortexTheme.Typography.cardTitle)
                            .foregroundStyle(VortexTheme.textPrimary)

                        Text(
                            viewModel.activeDownloadsCount > 0
                            ? "\(viewModel.activeDownloadsCount) active download\(viewModel.activeDownloadsCount == 1 ? "" : "s") in progress"
                            : "View active and completed transfers"
                        )
                        .font(VortexTheme.Typography.caption)
                        .foregroundStyle(VortexTheme.textSecondary)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(VortexTheme.textMuted)
                }
            }
        }
        .buttonStyle(VortexScaleButtonStyle())
    }

    private var recentVideosSection: some View {
        VStack(alignment: .leading, spacing: VortexTheme.Spacing.sm) {
            HStack {
                Text("Recently Downloaded")
                    .font(VortexTheme.Typography.sectionHeader)
                    .foregroundStyle(VortexTheme.textPrimary)

                Spacer()

                Button("See All", action: onOpenLibrary)
                    .font(VortexTheme.Typography.caption)
                    .foregroundStyle(VortexTheme.accent)
            }

            if viewModel.recentVideos.isEmpty {
                VortexEmptyStateView(
                    systemImage: "tray",
                    title: "No Recent Videos",
                    message: "Videos you download will appear here for instant offline playback."
                )
            } else {
                VStack(spacing: VortexTheme.Spacing.sm) {
                    ForEach(viewModel.recentVideos) { video in
                        Button {
                            onPlayVideo(video)
                        } label: {
                            VortexCard(padding: 12) {
                                HStack(spacing: 12) {
                                    VideoThumbnailView(
                                        title: video.title,
                                        durationSeconds: video.durationSeconds,
                                        quality: video.quality,
                                        thumbnailURL: viewModel.thumbnailURL(for: video),
                                        width: 112,
                                        height: 68
                                    )

                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(video.title)
                                            .font(VortexTheme.Typography.cardTitle)
                                            .foregroundStyle(VortexTheme.textPrimary)
                                            .lineLimit(2)

                                        HStack(spacing: 8) {
                                            Text(VortexFormatters.fileSize(video.fileSizeBytes))
                                            Text("•")
                                            Text(VortexFormatters.duration(video.durationSeconds))
                                        }
                                        .font(VortexTheme.Typography.caption)
                                        .foregroundStyle(VortexTheme.textSecondary)
                                    }

                                    Spacer()
                                }
                            }
                        }
                        .buttonStyle(VortexScaleButtonStyle())
                    }
                }
            }
        }
    }
}
