import Foundation
import AVFoundation

/// Configures `AVAudioSession` for offline video playback with owner tracking
/// so tearing down one player never deactivates an active session owned by another.
@MainActor
enum AudioSessionManager {
    private static var activeOwnerID: UUID?

    static func activateForPlayback(ownerID: UUID) {
        activeOwnerID = ownerID
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .moviePlayback, options: [])
            try session.setActive(true)
        } catch {
            // Non-fatal: AVPlayer will still attempt playback with system defaults.
        }
    }

    static func isCurrentOwner(_ ownerID: UUID) -> Bool {
        activeOwnerID == ownerID
    }

    static func deactivateIfOwner(_ ownerID: UUID) {
        guard activeOwnerID == ownerID else { return }
        activeOwnerID = nil
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }
}
