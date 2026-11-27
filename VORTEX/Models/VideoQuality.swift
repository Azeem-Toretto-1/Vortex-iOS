import Foundation

/// Supported video quality tiers for download preferences and source selection.
enum VideoQuality: String, CaseIterable, Codable, Identifiable, Hashable {
    case uhd4k = "2160p"
    case fullHD1080p = "1080p"
    case hd720p = "720p"
    case sd480p = "480p"
    case audioOnly = "Audio"
    case unknown = "Unknown"

    var id: String { rawValue }

    /// Quality tiers available as user defaults in Settings.
    static var selectableCases: [VideoQuality] {
        [.uhd4k, .fullHD1080p, .hd720p, .sd480p, .audioOnly]
    }

    var displayName: String {
        switch self {
        case .uhd4k: return "4K Ultra HD (2160p)"
        case .fullHD1080p: return "Full HD (1080p)"
        case .hd720p: return "HD (720p)"
        case .sd480p: return "SD (480p)"
        case .audioOnly: return "Audio Only (M4A)"
        case .unknown: return "Original Source (Unverified Quality)"
        }
    }

    var shortLabel: String {
        switch self {
        case .unknown: return "Source"
        default: return rawValue
        }
    }
}
