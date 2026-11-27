import SwiftUI

/// Electric purple primary action button with built-in loading, disabled states, and tactile press feedback.
struct VortexPrimaryButton: View {
    let title: String
    let systemImage: String?
    var isLoading: Bool = false
    var isDisabled: Bool = false
    let action: () -> Void

    init(
        _ title: String,
        systemImage: String? = nil,
        isLoading: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isLoading = isLoading
        self.isDisabled = isDisabled
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView()
                        .tint(.white)
                        .scaleEffect(0.9)
                } else if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 15, weight: .semibold))
                }

                Text(title)
                    .font(.system(size: 15, weight: .semibold))
            }
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                LinearGradient(
                    colors: [
                        VortexTheme.accent,
                        VortexTheme.accent.opacity(0.84)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: VortexTheme.Radius.md, style: .continuous))
            .shadow(
                color: (isDisabled || isLoading) ? .clear : VortexTheme.accent.opacity(0.3),
                radius: 10,
                x: 0,
                y: 4
            )
            .opacity(isDisabled || isLoading ? 0.52 : 1.0)
        }
        .buttonStyle(VortexScaleButtonStyle())
        .disabled(isDisabled || isLoading)
    }
}
