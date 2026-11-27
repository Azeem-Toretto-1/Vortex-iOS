import UIKit

/// Bridges iOS background `URLSession` wakeup events to `URLSessionDownloadService`.
@MainActor
final class VortexAppDelegate: NSObject, UIApplicationDelegate {
    private static var backgroundCompletionHandlers: [String: () -> Void] = [:]

    func application(
        _ application: UIApplication,
        handleEventsForBackgroundURLSession identifier: String,
        completionHandler: @escaping () -> Void
    ) {
        Self.backgroundCompletionHandlers[identifier] = completionHandler
    }

    static func consumeBackgroundCompletionHandler(for identifier: String) -> (() -> Void)? {
        backgroundCompletionHandlers.removeValue(forKey: identifier)
    }
}
