import SwiftUI
import UIKit

/// Renders a cached video thumbnail image when available, or a sleek dark gradient fallback.
struct VideoThumbnailView: View {
    let title: String
    let durationSeconds: TimeInterval
    let quality: VideoQuality
    var thumbnailURL: URL? = nil
    var width: CGFloat? = nil
    var height: CGFloat = 92

    var body: some View {
        ZStack {
            if let thumbnailURL, let uiImage = UIImage(contentsOfFile: thumbnailURL.path) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: height)
                    .clipped()
                    .overlay(Color.black.opacity(0.22))
            } else {
                LinearGradient(
                    colors: [
                        VortexTheme.surfaceElevated,
                        Color(hex: "#1E1633"),
                        VortexTheme.surface
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }

            Image(systemName: "play.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.9))
                .frame(width: 40, height: 40)
                .background(Color.black.opacity(0.45))
                .clipShape(Circle())
                .overlay(
                    Circle()
                        .stroke(Color.white.opacity(0.18), lineWidth: 1)
                )

            VStack {
                HStack {
                    Text(quality.shortLabel)
                        .font(VortexTheme.Typography.micro)
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(VortexTheme.accent.opacity(0.85))
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    Spacer()
                }
                Spacer()
                HStack {
                    Spacer()
                    if durationSeconds > 0 {
                        Text(VortexFormatters.duration(durationSeconds))
                            .font(VortexTheme.Typography.micro)
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Color.black.opacity(0.72))
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
            }
            .padding(8)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: VortexTheme.Radius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: VortexTheme.Radius.md, style: .continuous)
                .stroke(VortexTheme.border, lineWidth: 1)
        )
        .accessibilityLabel("\(title), \(quality.displayName)")
    }
}
