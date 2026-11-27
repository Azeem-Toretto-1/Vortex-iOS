import SwiftUI

/// Custom floating bottom navigation bar with electric purple active state, download badge, and Reduce Motion support.
struct VortexNavigationBar: View {
    @Binding var selectedTab: AppTab
    let activeDownloadsCount: Int
    @Namespace private var tabNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases) { tab in
                let isSelected = selectedTab == tab

                Button {
                    if reduceMotion {
                        selectedTab = tab
                    } else {
                        withAnimation(VortexTheme.springSmooth) {
                            selectedTab = tab
                        }
                    }
                } label: {
                    VStack(spacing: 4) {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: isSelected ? tab.selectedSystemImage : tab.systemImage)
                                .font(.system(size: 19, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? VortexTheme.accent : VortexTheme.textSecondary)
                                .frame(height: 22)

                            if tab == .downloads && activeDownloadsCount > 0 {
                                Text("\(min(activeDownloadsCount, 99))")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(Color.white)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(VortexTheme.accent)
                                    .clipShape(Capsule())
                                    .offset(x: 10, y: -5)
                            }
                        }

                        Text(tab.title)
                            .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? VortexTheme.textPrimary : VortexTheme.textSecondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .padding(.vertical, 8)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: VortexTheme.Radius.md, style: .continuous)
                                .fill(VortexTheme.accentSoft)
                                .matchedGeometryEffect(id: "ActiveTabHighlight", in: tabNamespace)
                        }
                    }
                }
                .buttonStyle(VortexScaleButtonStyle(pressedScale: 0.96))
                .accessibilityLabel(tabAccessibilityLabel(tab))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial)
        .background(VortexTheme.surface.opacity(0.88))
        .clipShape(RoundedRectangle(cornerRadius: VortexTheme.Radius.xl, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: VortexTheme.Radius.xl, style: .continuous)
                .stroke(VortexTheme.border, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.45), radius: 18, x: 0, y: 8)
        .padding(.horizontal, VortexTheme.Spacing.md)
        .padding(.bottom, 8)
    }

    private func tabAccessibilityLabel(_ tab: AppTab) -> String {
        if tab == .downloads && activeDownloadsCount > 0 {
            return "\(tab.title), \(activeDownloadsCount) active"
        }
        return tab.title
    }
}
