import Foundation

/// Top-level tabs presented in the custom VORTEX bottom navigation bar.
enum AppTab: String, CaseIterable, Identifiable {
    case home
    case downloads
    case library
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Home"
        case .downloads: return "Downloads"
        case .library: return "Library"
        case .settings: return "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .home: return "house"
        case .downloads: return "arrow.down.circle"
        case .library: return "play.rectangle.on.rectangle"
        case .settings: return "gearshape"
        }
    }

    var selectedSystemImage: String {
        switch self {
        case .home: return "house.fill"
        case .downloads: return "arrow.down.circle.fill"
        case .library: return "play.rectangle.on.rectangle.fill"
        case .settings: return "gearshape.fill"
        }
    }
}
