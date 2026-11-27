import Foundation
import SwiftUI

/// Persisted user preferences for VORTEX downloads and playback.
@MainActor
final class SettingsService: ObservableObject {
    private enum Keys {
        static let defaultQuality = "vortex.settings.defaultQuality"
        static let wifiOnlyDownloads = "vortex.settings.wifiOnlyDownloads"
        static let backgroundDownloads = "vortex.settings.backgroundDownloads"
        static let autoPlayNext = "vortex.settings.autoPlayNext"
    }

    @Published var defaultQuality: VideoQuality {
        didSet { UserDefaults.standard.set(defaultQuality.rawValue, forKey: Keys.defaultQuality) }
    }

    @Published var wifiOnlyDownloads: Bool {
        didSet { UserDefaults.standard.set(wifiOnlyDownloads, forKey: Keys.wifiOnlyDownloads) }
    }

    @Published var backgroundDownloadsEnabled: Bool {
        didSet { UserDefaults.standard.set(backgroundDownloadsEnabled, forKey: Keys.backgroundDownloads) }
    }

    @Published var autoPlayNext: Bool {
        didSet { UserDefaults.standard.set(autoPlayNext, forKey: Keys.autoPlayNext) }
    }

    init() {
        let savedQuality = UserDefaults.standard.string(forKey: Keys.defaultQuality)
        self.defaultQuality = savedQuality.flatMap(VideoQuality.init(rawValue:)) ?? .fullHD1080p

        if UserDefaults.standard.object(forKey: Keys.wifiOnlyDownloads) == nil {
            self.wifiOnlyDownloads = true
        } else {
            self.wifiOnlyDownloads = UserDefaults.standard.bool(forKey: Keys.wifiOnlyDownloads)
        }

        if UserDefaults.standard.object(forKey: Keys.backgroundDownloads) == nil {
            self.backgroundDownloadsEnabled = true
        } else {
            self.backgroundDownloadsEnabled = UserDefaults.standard.bool(forKey: Keys.backgroundDownloads)
        }

        self.autoPlayNext = UserDefaults.standard.bool(forKey: Keys.autoPlayNext)
    }
}
