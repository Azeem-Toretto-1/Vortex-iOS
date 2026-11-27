import Foundation

/// Snapshot of device and VORTEX app storage metrics.
struct StorageOverview: Equatable {
    let vortexUsedBytes: Int64
    let deviceAvailableBytes: Int64
    let deviceTotalBytes: Int64

    var usedPercentageOfDevice: Double {
        guard deviceTotalBytes > 0 else { return 0 }
        return min(1.0, Double(vortexUsedBytes) / Double(deviceTotalBytes))
    }
}

/// Contract for querying local app and device storage metrics.
protocol StorageServiceProtocol {
    func currentOverview() -> StorageOverview
}

final class LocalStorageService: StorageServiceProtocol {
    private let fileManager: FileManager

    init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    func currentOverview() -> StorageOverview {
        let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let mediaURL = documentsURL.appendingPathComponent("VortexMedia", isDirectory: true)

        let vortexBytes = directorySize(at: mediaURL)
        let systemAttributes = try? fileManager.attributesOfFileSystem(forPath: documentsURL.path)
        let freeBytes = (systemAttributes?[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
        let totalBytes = (systemAttributes?[.systemSize] as? NSNumber)?.int64Value ?? 0

        return StorageOverview(
            vortexUsedBytes: vortexBytes,
            deviceAvailableBytes: freeBytes,
            deviceTotalBytes: totalBytes
        )
    }

    private func directorySize(at url: URL) -> Int64 {
        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return 0
        }

        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                  values.isRegularFile == true,
                  let size = values.fileSize else { continue }
            total += Int64(size)
        }
        return total
    }
}
