import SwiftUI

/// Clean iOS 16+ empty state component for lists and sections.
struct VortexEmptyStateView: View {
    let systemImage: String
    let title: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VortexCard(padding: VortexTheme.Spacing.xl) {
            VStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(VortexTheme.accentSoft)
                        .frame(width: 56, height: 56)

                    Image(systemName: systemImage)
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(VortexTheme.accent)
                }

                VStack(spacing: 6) {
                    Text(title)
                        .font(VortexTheme.Typography.sectionHeader)
                        .foregroundStyle(VortexTheme.textPrimary)

                    Text(message)
                        .font(VortexTheme.Typography.body)
                        .foregroundStyle(VortexTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(2)
                }

                if let actionTitle, let action {
                    Button(action: action) {
                        Text(actionTitle)
                            .font(VortexTheme.Typography.caption)
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            .background(VortexTheme.accent)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}
