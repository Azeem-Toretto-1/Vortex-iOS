import SwiftUI

enum ShareExtensionState: Equatable {
    case loading
    case ready(URL)
    case selectURL([URL])
    case saved(URL)
    case unsupported(String)
}

/// SwiftUI interface hosted inside `VORTEXShareExtension`.
struct ShareExtensionView: View {
    let state: ShareExtensionState
    let onSendURL: (URL) -> Void
    let onDone: () -> Void
    let onCancel: () -> Void

    private let background = Color(red: 8/255, green: 8/255, blue: 8/255)
    private let surface = Color(red: 20/255, green: 20/255, blue: 20/255)
    private let accent = Color(red: 139/255, green: 92/255, blue: 246/255)

    var body: some View {
        ZStack {
            background.ignoresSafeArea()

            VStack(spacing: 20) {
                header

                switch state {
                case .loading:
                    ProgressView("Inspecting shared content...")
                        .tint(accent)
                        .foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity, minHeight: 140)
                        .background(surface)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                case .ready(let url):
                    singleURLCard(url)

                case .selectURL(let urls):
                    multipleURLsCard(urls)

                case .saved(let url):
                    savedCard(url)

                case .unsupported(let message):
                    unsupportedCard(message)
                }

                Spacer()
            }
            .padding(20)
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack {
            HStack(spacing: 10) {
                Image(systemName: "hurricane")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(accent)
                Text("VORTEX")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white)
                    .tracking(1.4)
            }
            Spacer()
            Button("Cancel", action: onCancel)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Color.gray)
        }
    }

    private func singleURLCard(_ url: URL) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(url.host ?? "Shared Link")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(accent)

                Text(url.absoluteString)
                    .font(.system(size: 14))
                    .foregroundStyle(Color.white)
                    .lineLimit(3)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(surface)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )

            Button {
                onSendURL(url)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.up.right.circle.fill")
                    Text("Send to VORTEX")
                }
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(accent)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private func multipleURLsCard(_ urls: [URL]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Multiple Links Found")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.white)

            Text("Select the link you want to analyze in VORTEX:")
                .font(.system(size: 13))
                .foregroundStyle(Color.gray)

            ScrollView {
                VStack(spacing: 10) {
                    ForEach(urls, id: \.absoluteString) { url in
                        Button {
                            onSendURL(url)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(url.host ?? "Link")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(accent)
                                    Text(url.absoluteString)
                                        .font(.system(size: 13))
                                        .foregroundStyle(Color.white)
                                        .lineLimit(2)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(Color.gray)
                            }
                            .padding(14)
                            .background(surface)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func unsupportedCard(_ message: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "link.badge.plus")
                .font(.system(size: 30))
                .foregroundStyle(accent)

            Text("No Supported URL")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.white)

            Text(message)
                .font(.system(size: 14))
                .foregroundStyle(Color.gray)
                .multilineTextAlignment(.center)

            Button("Close", action: onCancel)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 24)
                .padding(.vertical, 10)
                .background(surface)
                .clipShape(Capsule())
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(surface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func savedCard(_ url: URL) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 34))
                .foregroundStyle(accent)

            Text("Saved for VORTEX")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.white)

            Text("Open VORTEX to analyze and download \(url.host ?? "this link").")
                .font(.system(size: 14))
                .foregroundStyle(Color.gray)
                .multilineTextAlignment(.center)

            Button("Done", action: onDone)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(accent)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(surface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
