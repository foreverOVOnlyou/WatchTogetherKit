import Foundation
import AVFoundation
import Combine
import WatchTogetherCore

public enum PlaybackState: Equatable, Sendable {
    case idle
    case loading
    case playing
    case paused
    case failed(String)
}

public struct PlaybackSnapshot: Codable, Equatable, Sendable {
    public let videoID: String
    public let title: String
    public let currentTime: Double
    public let duration: Double
    public let isPlaying: Bool
    public let playbackRate: Float

    public init(
        videoID: String,
        title: String,
        currentTime: Double,
        duration: Double,
        isPlaying: Bool,
        playbackRate: Float
    ) {
        self.videoID = videoID
        self.title = title
        self.currentTime = currentTime
        self.duration = duration
        self.isPlaying = isPlaying
        self.playbackRate = playbackRate
    }
}

/// Headless AVFoundation playback controller. Usable with or without WatchTogetherUI / WatchTogetherAI.
@MainActor
public final class WatchPlayerController: ObservableObject {
    @Published public private(set) var state: PlaybackState = .idle
    @Published public private(set) var resource: VideoPlaybackResource? = nil
    @Published public private(set) var currentTime: Double = 0
    @Published public private(set) var duration: Double = 0
    @Published public private(set) var playbackRate: Float = 1.0
    @Published public private(set) var player: AVPlayer? = nil

    public private(set) var asset: AVURLAsset? = nil
    private var timeObserver: Any? = nil

    public init() {}

    public var isPlaying: Bool { state == .playing }

    public var snapshot: PlaybackSnapshot? {
        guard let resource else { return nil }
        return PlaybackSnapshot(
            videoID: resource.metadata.id,
            title: resource.metadata.title,
            currentTime: currentTime,
            duration: duration,
            isPlaying: isPlaying,
            playbackRate: playbackRate
        )
    }

    public func load(_ resource: VideoPlaybackResource, startAt seconds: Double = 0, autoPlay: Bool = true) async {
        stop()
        self.resource = resource
        self.duration = resource.metadata.durationSeconds
        self.currentTime = max(0, seconds)
        self.state = .loading

        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif

        let options: [String: Any] = resource.httpHeaders.isEmpty
            ? [:]
            : ["AVURLAssetHTTPHeaderFieldsKey": resource.httpHeaders]
        let urlAsset = AVURLAsset(url: resource.streamURL, options: options)
        self.asset = urlAsset

        let item = AVPlayerItem(asset: urlAsset)
        let avPlayer = AVPlayer(playerItem: item)
        self.player = avPlayer

        if seconds > 0.5 {
            await avPlayer.seek(to: CMTime(seconds: seconds, preferredTimescale: 600))
        }

        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        self.timeObserver = avPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor in
                guard let self else { return }
                let secs = time.seconds
                guard secs.isFinite, secs >= 0 else { return }
                self.currentTime = secs
                if let itemDur = self.player?.currentItem?.duration.seconds, itemDur.isFinite, itemDur > 0 {
                    self.duration = itemDur
                }
            }
        }

        if autoPlay {
            play()
        } else {
            state = .paused
        }
    }

    public func play() {
        guard let player else { return }
        player.play()
        player.rate = playbackRate
        state = .playing
    }

    public func pause() {
        player?.pause()
        if player != nil { state = .paused }
    }

    public func togglePlayPause() {
        isPlaying ? pause() : play()
    }

    public func seek(to seconds: Double) {
        let clamped = max(0, min(seconds, max(duration, 1)))
        player?.seek(to: CMTime(seconds: clamped, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = clamped
    }

    public func setRate(_ rate: Float) {
        let clamped = max(0.5, min(rate, 2.0))
        playbackRate = clamped
        if isPlaying { player?.rate = clamped }
    }

    public func recentSubtitles(windowSeconds: Double = 30) -> [SubtitleCue] {
        guard let resource else { return [] }
        return SubtitleWindowFilter.recentCues(
            from: resource.subtitles,
            currentTime: currentTime,
            windowSeconds: windowSeconds
        )
    }

    public func stop() {
        if let timeObserver, let player {
            player.removeTimeObserver(timeObserver)
        }
        timeObserver = nil
        player?.pause()
        player = nil
        asset = nil
        state = .idle
    }
}
