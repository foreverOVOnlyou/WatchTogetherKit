import Foundation

// MARK: - Core Video Source Protocols

public struct VideoPage: Codable, Hashable, Sendable, Identifiable {
    public var id: String { "\(page)-\(partID)" }
    public let page: Int
    public let partID: String
    public let title: String
    public let durationSeconds: Double

    public init(page: Int, partID: String, title: String, durationSeconds: Double) {
        self.page = page
        self.partID = partID
        self.title = title
        self.durationSeconds = durationSeconds
    }
}

public struct VideoMetadata: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let sourceName: String
    public let title: String
    public let author: String?
    public let description: String?
    public let durationSeconds: Double
    public let coverURL: URL?
    public let originalURL: URL
    public let pages: [VideoPage]

    public init(
        id: String,
        sourceName: String,
        title: String,
        author: String? = nil,
        description: String? = nil,
        durationSeconds: Double = 0,
        coverURL: URL? = nil,
        originalURL: URL,
        pages: [VideoPage] = []
    ) {
        self.id = id
        self.sourceName = sourceName
        self.title = title
        self.author = author
        self.description = description
        self.durationSeconds = durationSeconds
        self.coverURL = coverURL
        self.originalURL = originalURL
        self.pages = pages
    }

    public var formattedDuration: String {
        let total = max(0, Int(durationSeconds))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }
}

public struct VideoPlaybackResource: Hashable, Sendable {
    public let metadata: VideoMetadata
    public let streamURL: URL
    public let httpHeaders: [String: String]
    public let subtitles: [SubtitleCue]

    public init(
        metadata: VideoMetadata,
        streamURL: URL,
        httpHeaders: [String: String] = [:],
        subtitles: [SubtitleCue] = []
    ) {
        self.metadata = metadata
        self.streamURL = streamURL
        self.httpHeaders = httpHeaders
        self.subtitles = subtitles
    }
}

public struct SubtitleCue: Codable, Hashable, Sendable, Identifiable {
    public var id: String { "\(start)-\(end)-\(text.hashValue)" }
    public let start: Double
    public let end: Double
    public let text: String

    public init(start: Double, end: Double, text: String) {
        self.start = start
        self.end = end
        self.text = text
    }
}

public enum VideoResolutionError: Error, LocalizedError, Sendable, Equatable {
    case unsupportedInput
    case restricted(String)
    case networkFailure(String)
    case missingStream(String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedInput: return "Unsupported video URL or identifier."
        case .restricted(let reason): return reason
        case .networkFailure(let reason): return reason
        case .missingStream(let reason): return reason
        }
    }
}

public protocol VideoResolver: Sendable {
    var sourceName: String { get }
    func canResolve(_ input: String) -> Bool
    func resolve(_ input: String) async throws -> VideoPlaybackResource
}

public protocol SubtitleProvider: Sendable {
    func fetchSubtitles(for metadata: VideoMetadata) async -> [SubtitleCue]
}

// MARK: - Built-in Universal Sources (Local & Remote MP4/HLS)

public struct LocalVideoResolver: VideoResolver {
    public let sourceName = "Local"

    public init() {}

    public func canResolve(_ input: String) -> Bool {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasPrefix("file://") || trimmed.hasPrefix("/")
    }

    public func resolve(_ input: String) async throws -> VideoPlaybackResource {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let url: URL
        if trimmed.hasPrefix("file://"), let parsed = URL(string: trimmed) {
            url = parsed
        } else {
            url = URL(fileURLWithPath: trimmed)
        }
        let title = url.deletingPathExtension().lastPathComponent
        let meta = VideoMetadata(
            id: "local:\(url.lastPathComponent)",
            sourceName: sourceName,
            title: title.isEmpty ? "Local Video" : title,
            originalURL: url
        )
        return VideoPlaybackResource(metadata: meta, streamURL: url)
    }
}

public struct RemoteVideoResolver: VideoResolver {
    public let sourceName = "Remote"

    public init() {}

    public func canResolve(_ input: String) -> Bool {
        guard let url = URL(string: input.trimmingCharacters(in: .whitespacesAndNewlines)),
              ["https", "http"].contains(url.scheme?.lowercased() ?? "") else { return false }
        let ext = url.pathExtension.lowercased()
        return ["mp4", "m3u8", "mov", "m4v"].contains(ext)
    }

    public func resolve(_ input: String) async throws -> VideoPlaybackResource {
        guard let url = URL(string: input.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw VideoResolutionError.unsupportedInput
        }
        let title = url.deletingPathExtension().lastPathComponent
        let meta = VideoMetadata(
            id: "remote:\(url.absoluteString.hashValue)",
            sourceName: sourceName,
            title: title.isEmpty ? "Remote Video" : title,
            originalURL: url
        )
        return VideoPlaybackResource(metadata: meta, streamURL: url)
    }
}

public struct CompositeVideoResolver: Sendable {
    public let resolvers: [any VideoResolver]

    public init(resolvers: [any VideoResolver]) {
        self.resolvers = resolvers
    }

    public func resolve(_ input: String) async throws -> VideoPlaybackResource {
        for resolver in resolvers where resolver.canResolve(input) {
            return try await resolver.resolve(input)
        }
        throw VideoResolutionError.unsupportedInput
    }
}

// MARK: - Anti-Spoiler Subtitle Filter

public enum SubtitleWindowFilter {
    /// Strictly anti-spoiler: only returns cues whose `end` timestamp is <= `currentTime`.
    public static func recentCues(
        from cues: [SubtitleCue],
        currentTime: Double,
        windowSeconds: Double = 30
    ) -> [SubtitleCue] {
        let lowerBound = max(0, currentTime - max(0, windowSeconds))
        return cues.filter { $0.end <= currentTime && $0.end >= lowerBound }
    }
}

// MARK: - Permissions, Cost Modes & Usage Tracking

public enum WatchCostMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case economy
    case standard
    case immersive

    public var id: String { rawValue }

    public var maxFramesPerLook: Int {
        switch self {
        case .economy: return 1
        case .standard: return 2
        case .immersive: return 3
        }
    }

    public var allowsBackgroundAutoTrigger: Bool {
        self != .economy
    }
}

public struct WatchPermissions: Codable, Hashable, Sendable {
    public var allowPrivateDanmaku: Bool
    public var allowPlayerControl: Bool

    public init(allowPrivateDanmaku: Bool = true, allowPlayerControl: Bool = false) {
        self.allowPrivateDanmaku = allowPrivateDanmaku
        self.allowPlayerControl = allowPlayerControl
    }
}

public struct WatchUsageStats: Codable, Hashable, Sendable {
    public var budgetLimitUSD: Double
    public var spentUSD: Double
    public var requestCount: Int
    public var frameCount: Int
    public var skippedDuplicateFrames: Int
    public var inputTokens: Int
    public var cachedTokens: Int
    public var outputTokens: Int

    public init(budgetLimitUSD: Double = 1.0) {
        self.budgetLimitUSD = budgetLimitUSD
        self.spentUSD = 0
        self.requestCount = 0
        self.frameCount = 0
        self.skippedDuplicateFrames = 0
        self.inputTokens = 0
        self.cachedTokens = 0
        self.outputTokens = 0
    }

    public var isBudgetExceeded: Bool {
        budgetLimitUSD > 0 && spentUSD >= budgetLimitUSD
    }

    public mutating func record(
        inputTokens: Int,
        cachedTokens: Int,
        outputTokens: Int,
        framesSent: Int,
        estimatedCostUSD: Double
    ) {
        requestCount += 1
        frameCount += framesSent
        self.inputTokens += inputTokens
        self.cachedTokens += cachedTokens
        self.outputTokens += outputTokens
        spentUSD += max(0, estimatedCostUSD)
    }
}
