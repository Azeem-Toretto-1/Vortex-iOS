import SwiftUI

/// Subtle tactile press-scale interaction for VORTEX buttons and cards.
struct VortexScaleButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1.0)
            .opacity(configuration.isPressed ? 0.92 : 1.0)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

/// Reusable dark charcoal card container following VORTEX's layered dark visual language.
struct VortexCard<Content: View>: View {
    private let padding: CGFloat
    private let cornerRadius: CGFloat
    private let isElevated: Bool
    private let content: () -> Content

    init(
        padding: CGFloat = VortexTheme.Spacing.md,
        cornerRadius: CGFloat = VortexTheme.Radius.lg,
        isElevated: Bool = false,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.isElevated = isElevated
        self.content = content
    }

    var body: some View {
        content()
            .padding(padding)
            .background(isElevated ? VortexTheme.surfaceElevated : VortexTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.11),
                                VortexTheme.border
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.28), radius: 12, x: 0, y: 6)
    }
}
