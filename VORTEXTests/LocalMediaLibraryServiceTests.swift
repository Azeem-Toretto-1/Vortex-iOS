import XCTest
@testable import VORTEX

@MainActor
final class LocalMediaLibraryServiceTests: XCTestCase {
    private var tempDirectoryURL: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDirectoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("VORTEXTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDirectoryURL, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDirectoryURL {
            try? FileManager.default.removeItem(at: tempDirectoryURL)
        }
        try super.tearDownWithError()
    }

    func testImportAndDeleteVideoPersistsAcrossReload() async throws {
        let sourceTempFile = tempDirectoryURL.appendingPathComponent("incoming.mp4")
        try Data("mock-video-bytes".utf8).write(to: sourceTempFile)

        let service = LocalMediaLibraryService(
            baseDirectoryURL: tempDirectoryURL.appendingPathComponent("Media", isDirectory: true),
            seedSamplesIfEmpty: false
        )
        XCTAssertTrue(service.videos.isEmpty)

        let imported = try await service.importDownloadedFile(
            from: sourceTempFile,
            title: "Test Offline Video",
            sourceURL: URL(string: "https://example.com/incoming.mp4")!,
            quality: .fullHD1080p
        )

        XCTAssertEqual(service.videos.count, 1)
        XCTAssertEqual(imported.title, "Test Offline Video")
        XCTAssertNotNil(service.localFileURL(for: imported))

        // Reload in a fresh service instance pointing to the same directory
        let reloadedService = LocalMediaLibraryService(
            baseDirectoryURL: tempDirectoryURL.appendingPathComponent("Media", isDirectory: true),
            seedSamplesIfEmpty: false
        )
        XCTAssertEqual(reloadedService.videos.count, 1)
        XCTAssertEqual(reloadedService.videos.first?.id, imported.id)

        try reloadedService.deleteVideo(id: imported.id)
        XCTAssertTrue(reloadedService.videos.isEmpty)
        XCTAssertNil(reloadedService.localFileURL(for: imported))
    }

    func testRemoveSampleVideosAndClearAllVideos() async throws {
        let mediaDir = tempDirectoryURL.appendingPathComponent("SeededMedia", isDirectory: true)
        let service = LocalMediaLibraryService(baseDirectoryURL: mediaDir, seedSamplesIfEmpty: true)
        XCTAssertFalse(service.videos.isEmpty)
        XCTAssertTrue(service.videos.allSatisfy(\.isSample))

        let sourceTempFile = tempDirectoryURL.appendingPathComponent("real.mp4")
        try Data("video-bytes".utf8).write(to: sourceTempFile)
        _ = try await service.importDownloadedFile(
            from: sourceTempFile,
            title: "Real Clip",
            sourceURL: URL(string: "https://example.com/real.mp4")!,
            quality: .unknown
        )

        service.removeSampleVideos()
        XCTAssertEqual(service.videos.count, 1)
        XCTAssertEqual(service.videos.first?.title, "Real Clip")

        try service.clearAllVideos()
        XCTAssertTrue(service.videos.isEmpty)
    }

    func testImportAudioOnlyPreservesMediaKindAndMetadataAcrossReload() async throws {
        let mediaDir = tempDirectoryURL.appendingPathComponent("AudioMedia", isDirectory: true)
        let sourceAudio = tempDirectoryURL.appendingPathComponent("track.m4a")
        try Data("mock-m4a-bytes".utf8).write(to: sourceAudio)

        let service = LocalMediaLibraryService(baseDirectoryURL: mediaDir, seedSamplesIfEmpty: false)
        let imported = try await service.importDownloadedFile(
            from: sourceAudio,
            title: "Audio Track",
            sourceURL: URL(string: "https://example.com/track.m4a")!,
            quality: .audioOnly
        )

        XCTAssertEqual(imported.mediaKind, .audio)
        XCTAssertTrue(imported.isAudioOnly)
        XCTAssertNil(imported.thumbnailFileName)
        XCTAssertNotNil(service.localFileURL(for: imported))

        let reloaded = LocalMediaLibraryService(baseDirectoryURL: mediaDir, seedSamplesIfEmpty: false)
        XCTAssertEqual(reloaded.videos.count, 1)
        XCTAssertEqual(reloaded.videos.first?.mediaKind, .audio)
        XCTAssertTrue(reloaded.videos.first?.isAudioOnly == true)
    }
}
