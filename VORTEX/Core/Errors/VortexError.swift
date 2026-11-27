import Foundation

/// Typed errors surfaced across VORTEX services and view models.
enum VortexError: LocalizedError, Equatable {
    case emptyURL
    case invalidURL
    case unsupportedScheme
    case unsupportedSource(String)
    case networkTimeout
    case serverUnavailable(String)
    case httpError(statusCode: Int)
    case insufficientStorage
    case duplicateDownload
    case downloadInterrupted
    case missingMediaFile
    case downloadFailed(String)
    case storageUnavailable

    var errorDescription: String? {
        switch self {
        case .emptyURL:
            return "Please enter a video URL to analyze."
        case .invalidURL:
            return "The URL format appears invalid. Check the link and try again."
        case .unsupportedScheme:
            return "Only secure HTTPS or HTTP links are supported."
        case .unsupportedSource(let reason):
            return reason
        case .networkTimeout:
            return "The request timed out while contacting the server."
        case .serverUnavailable(let reason):
            return reason
        case .httpError(let statusCode):
            return "The server returned an unexpected HTTP status (\(statusCode))."
        case .insufficientStorage:
            return "Not enough free storage space is available on this iPhone."
        case .duplicateDownload:
            return "This media file is already in your active download queue."
        case .downloadInterrupted:
            return "The download was interrupted before completion."
        case .missingMediaFile:
            return "The local video file could not be found on this device."
        case .downloadFailed(let message):
            return message
        case .storageUnavailable:
            return "Unable to access local app storage."
        }
    }
}
