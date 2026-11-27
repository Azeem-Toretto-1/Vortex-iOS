import Foundation
import AVFoundation
import UIKit

/// Contract for generating and loading cached local video thumbnails.
protocol ThumbnailServiceProtocol {
    func generateThumbnail(for videoURL: URL, id: UUID) async -> String?
    func thumbnailURL(for fileName: String?) -> URL?
    func deleteThumbnail(fileName: String?)
}

/// Generates JPEG thumbnails from local video assets using `AVAssetImageGenerator`.
final class AVThumbnailService: ThumbnailServiceProtocol {
    private let fileManager: FileManager
    private let thumbnailsDirectoryURL: URL

    init(fileManager: FileManager = .default, baseMediaDirectory: URL? = nil) {
        self.fileManager = fileManager
        let baseDir = baseMediaDirectory ?? fileManager
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VortexMedia", isDirectory: true)
        self.thumbnailsDirectoryURL = baseDir.appendingPathComponent("Thumbnails", isDirectory: true)
        ensureDirectoryExists()
    }

    func generateThumbnail(for videoURL: URL, id: UUID) async -> String? {
        ensureDirectoryExists()
        let asset = AVURLAsset(url: videoURL)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 640, height: 360)

        let durationSeconds = (try? await asset.load(.duration).seconds) ?? 0
        let targetSecond = durationSeconds > 2 ? min(2.0, durationSeconds * 0.1) : 0.0
        let time = CMTime(seconds: max(0, targetSecond), preferredTimescale: 600)

        do {
            let cgImage = try await generator.image(at: time).image
            let uiImage = UIImage(cgImage: cgImage)
            guard let jpegData = uiImage.jpegData(compressionQuality: 0.78) else { return nil }

            let fileName = "\(id.uuidString).jpg"
            let destinationURL = thumbnailsDirectoryURL.appendingPathComponent(fileName)
            try jpegData.write(to: destinationURL, options: .atomic)
            return fileName
        } catch {
            return nil
        }
    }

    func thumbnailURL(for fileName: String?) -> URL? {
        guard let fileName, !fileName.isEmpty else { return nil }
        let url = thumbnailsDirectoryURL.appendingPathComponent(fileName)
        return fileManager.fileExists(atPath: url.path) ? url : nil
    }

    func deleteThumbnail(fileName: String?) {
        guard let url = thumbnailURL(for: fileName) else { return }
        try? fileManager.removeItem(at: url)
    }

    private func ensureDirectoryExists() {
        if !fileManager.fileExists(atPath: thumbnailsDirectoryURL.path) {
            try? fileManager.createDirectory(at: thumbnailsDirectoryURL, withIntermediateDirectories: true)
        }
    }
}
