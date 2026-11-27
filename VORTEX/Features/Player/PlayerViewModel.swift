import Foundation
import UIKit
import AVKit
import AVFoundation
import MediaPlayer
import Combine

/// Supported playback speed multipliers in VORTEX's offline player.
enum PlaybackSpeed: Float, CaseIterable, Identifiable {
    case half = 0.5
    case threeQuarters = 0.75
    case normal = 1.0
    case oneAndQuarter = 1.25
    case oneAndHalf = 1.5
    case double = 2.0

    var id: Float { rawValue }

    var label: String {
        switch self {
        case .half: return "0.5x"
        case .threeQuarters: return "0.75x"
        case .normal: return "1x"
        case .oneAndQuarter: return "1.25x"
        case .oneAndHalf: return "1.5x"
        case .double: return "2x"
        }
    }
}

/// Manages `AVPlayer` lifecycle, custom transport controls, playback persistence,
/// `AVAudioSession`, lock-screen metadata, and error handling for offline videos.
@MainActor
final class PlayerViewModel: ObservableObject {
    @Published private(set) var player: AVPlayer?
    @Published private(set) var isPlaying: Bool = false
    @Published private(set) var currentTime: TimeInterval = 0
    @Published private(set) var duration: TimeInterval = 0
    @Published private(set) var playbackSpeed: PlaybackSpeed = .normal
    @Published private(set) var errorMessage: String?

    let video: VideoItem
    private let sessionOwnerID = UUID()
    private let mediaLibrary: MediaLibraryServiceProtocol
    private let progressStore: PlaybackProgressStoreProtocol
    private let onPlaybackEnded: (() -> Void)?

    private var timeObserverToken: Any?
    private let observers = ObserverRegistry()
    private var remoteCommandTargets: [(MPRemoteCommand, Any)] = []
    private var ticksSinceLastSave: Int = 0
    private var hasAppliedInitialSeek: Bool = false

    private final class ObserverRegistry {
        var itemStatusObservation: NSKeyValueObservation?
        var rateObservation: NSKeyValueObservation?
        var notificationTokens: [NSObjectProtocol] = []

        func removeAll() {
            itemStatusObservation?.invalidate()
            itemStatusObservation = nil
            rateObservation?.invalidate()
            rateObservation = nil
            for token in notificationTokens {
                NotificationCenter.default.removeObserver(token)
            }
            notificationTokens.removeAll()
        }

        deinit {
            removeAll()
        }
    }

    init(
        video: VideoItem,
        mediaLibrary: MediaLibraryServiceProtocol,
        progressStore: PlaybackProgressStoreProtocol,
        onPlaybackEnded: (() -> Void)? = nil
    ) {
        self.video = video
        self.mediaLibrary = mediaLibrary
        self.progressStore = progressStore
        self.onPlaybackEnded = onPlaybackEnded
        self.duration = max(0, video.durationSeconds)
        preparePlayer()
    }

    func preparePlayer() {
        cleanupObservers()

        guard !video.isAudioOnly else {
            player = nil
            isPlaying = false
            errorMessage = "Audio-only files cannot be opened in the video player."
            return
        }

        guard let fileURL = mediaLibrary.localFileURL(for: video) else {
            player = nil
            isPlaying = false
            errorMessage = video.isSample
                ? "This is a sample library entry. Download an authorized video file to play it offline."
                : VortexError.missingMediaFile.localizedDescription
            return
        }

        AudioSessionManager.activateForPlayback(ownerID: sessionOwnerID)

        let item = AVPlayerItem(url: fileURL)
        let avPlayer = AVPlayer(playerItem: item)
        self.player = avPlayer
        self.errorMessage = nil
        self.hasAppliedInitialSeek = false

        observePlayer(avPlayer, item: item)
        configureRemoteCommands()
        updateNowPlayingInfo()
    }

    func togglePlayPause() {
        guard let player else { return }
        if isPlaying {
            player.pause()
            persistCurrentProgress(isCompleted: false)
        } else {
            if duration > 0 && currentTime >= duration - 0.5 {
                seek(to: 0)
            }
            player.playImmediately(atRate: playbackSpeed.rawValue)
        }
        updateNowPlayingInfo()
    }

    func play() {
        guard let player, !isPlaying else { return }
        player.playImmediately(atRate: playbackSpeed.rawValue)
        updateNowPlayingInfo()
    }

    func pause() {
        player?.pause()
        persistCurrentProgress(isCompleted: false)
        updateNowPlayingInfo()
    }

    func skipForward(seconds: TimeInterval = 10) {
        seek(to: currentTime + seconds)
    }

    func skipBackward(seconds: TimeInterval = 10) {
        seek(to: currentTime - seconds)
    }

    func seek(to targetSeconds: TimeInterval) {
        let clamped = Self.clampedSeekTime(target: targetSeconds, duration: duration)
        currentTime = clamped
        let cmTime = CMTime(seconds: clamped, preferredTimescale: 600)
        player?.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in
                self?.persistCurrentProgress(isCompleted: false)
                self?.updateNowPlayingInfo()
            }
        }
    }

    func setPlaybackSpeed(_ speed: PlaybackSpeed) {
        playbackSpeed = speed
        if isPlaying {
            player?.rate = speed.rawValue
        }
        updateNowPlayingInfo()
    }

    func teardown() {
        persistCurrentProgress(isCompleted: false)
        cleanupObservers()
        clearRemoteCommands()
        if AudioSessionManager.isCurrentOwner(sessionOwnerID) {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        }
        player?.pause()
        player = nil
        isPlaying = false
        AudioSessionManager.deactivateIfOwner(sessionOwnerID)
    }

    static func clampedSeekTime(target: TimeInterval, duration: TimeInterval) -> TimeInterval {
        guard target.isFinite else { return 0 }
        let safeDuration = (duration.isFinite && duration > 0) ? duration : 0
        if safeDuration > 0 {
            return min(max(0, target), safeDuration)
        }
        return max(0, target)
    }

    // MARK: - Observers & Persistence

    private func observePlayer(_ avPlayer: AVPlayer, item: AVPlayerItem) {
        observers.itemStatusObservation = item.observe(\.status, options: [.new]) { [weak self] observedItem, _ in
            Task { @MainActor in
                self?.handleItemStatusChange(observedItem)
            }
        }

        observers.rateObservation = avPlayer.observe(\.rate, options: [.new]) { [weak self] observedPlayer, _ in
            Task { @MainActor in
                guard let self else { return }
                self.isPlaying = observedPlayer.rate > 0
                self.updateNowPlayingInfo()
            }
        }

        let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
        timeObserverToken = avPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor in
                guard let self else { return }
                let seconds = time.seconds
                if seconds.isFinite && seconds >= 0 {
                    self.currentTime = seconds
                }
                self.ticksSinceLastSave += 1
                if self.ticksSinceLastSave >= 4 {
                    self.ticksSinceLastSave = 0
                    self.persistCurrentProgress(isCompleted: false)
                }
            }
        }

        let endToken = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.isPlaying = false
                self.currentTime = self.duration
                self.persistCurrentProgress(isCompleted: true)
                self.updateNowPlayingInfo()
                self.onPlaybackEnded?()
            }
        }

        let failedToken = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] notification in
            let err = notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error
            Task { @MainActor in
                guard let self else { return }
                self.isPlaying = false
                self.errorMessage = Self.mapPlaybackError(err)
            }
        }

        let interruptionToken = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            let typeValue = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            Task { @MainActor in
                guard let self,
                      let typeValue,
                      let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
                if type == .began {
                    self.pause()
                }
            }
        }

        let routeToken = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            let reasonValue = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            Task { @MainActor in
                guard let self,
                      let reasonValue,
                      let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue) else { return }
                if reason == .oldDeviceUnavailable {
                    self.pause()
                }
            }
        }

        let resignToken = NotificationCenter.default.addObserver(
            forName: UIApplication.willResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.persistCurrentProgress(isCompleted: false)
            }
        }

        observers.notificationTokens = [
            endToken,
            failedToken,
            interruptionToken,
            routeToken,
            resignToken
        ]
    }

    private func handleItemStatusChange(_ item: AVPlayerItem) {
        switch item.status {
        case .readyToPlay:
            let itemDuration = item.duration.seconds
            if itemDuration.isFinite && itemDuration > 0 {
                duration = itemDuration
            }

            if !hasAppliedInitialSeek {
                hasAppliedInitialSeek = true
                if let resumeSeconds = progressStore.resumePosition(for: video.id) {
                    seek(to: resumeSeconds)
                }
            }
            play()

        case .failed:
            isPlaying = false
            errorMessage = Self.mapPlaybackError(item.error)

        case .unknown:
            break
        @unknown default:
            break
        }
    }

    private func persistCurrentProgress(isCompleted: Bool) {
        guard player != nil else { return }
        progressStore.saveProgress(
            videoID: video.id,
            positionSeconds: currentTime,
            durationSeconds: duration,
            isCompleted: isCompleted
        )
    }

    private func cleanupObservers() {
        if let token = timeObserverToken, let player {
            player.removeTimeObserver(token)
        }
        timeObserverToken = nil
        observers.removeAll()
    }

    // MARK: - Lock Screen & Remote Controls

    private func configureRemoteCommands() {
        clearRemoteCommands()
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.skipForwardCommand.isEnabled = true
        center.skipBackwardCommand.isEnabled = true
        center.changePlaybackPositionCommand.isEnabled = true

        let playTarget = center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.play() }
            return .success
        }
        let pauseTarget = center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        center.skipForwardCommand.preferredIntervals = [10]
        let forwardTarget = center.skipForwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.skipForward(seconds: 10) }
            return .success
        }
        center.skipBackwardCommand.preferredIntervals = [10]
        let backwardTarget = center.skipBackwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.skipBackward(seconds: 10) }
            return .success
        }
        let positionTarget = center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            Task { @MainActor in self?.seek(to: posEvent.positionTime) }
            return .success
        }

        remoteCommandTargets = [
            (center.playCommand, playTarget),
            (center.pauseCommand, pauseTarget),
            (center.skipForwardCommand, forwardTarget),
            (center.skipBackwardCommand, backwardTarget),
            (center.changePlaybackPositionCommand, positionTarget)
        ]
    }

    private func clearRemoteCommands() {
        for (command, target) in remoteCommandTargets {
            command.removeTarget(target)
        }
        remoteCommandTargets.removeAll()
    }

    private func updateNowPlayingInfo() {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: video.title,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(playbackSpeed.rawValue) : 0.0
        ]
        if duration > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = duration
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private static func mapPlaybackError(_ error: Error?) -> String {
        guard let error else {
            return "Playback failed due to an unknown media error."
        }
        if let avError = error as? AVError {
            switch avError.code {
            case .fileFormatNotRecognized, .decoderNotFound, .formatUnsupported:
                return "This media format or codec is not supported by AVPlayer on iOS."
            case .contentIsNotAuthorized, .contentIsProtected:
                return "This media file is protected and cannot be played."
            case .fileFailedToParse:
                return "The video file appears corrupted or incomplete."
            default:
                return avError.localizedDescription
            }
        }
        return error.localizedDescription
    }
}
