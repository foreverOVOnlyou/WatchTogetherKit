import Foundation
import SwiftUI
import WatchTogetherCore

public enum DanmakuPosition: String, Codable, CaseIterable, Sendable {
    case scrolling
    case top
    case bottom
}

public struct DanmakuItem: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let videoID: String
    public let timestampSeconds: Double
    public let senderName: String
    public let isUser: Bool
    public let text: String
    public let position: DanmakuPosition
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        videoID: String,
        timestampSeconds: Double,
        senderName: String,
        isUser: Bool,
        text: String,
        position: DanmakuPosition = .scrolling,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.videoID = videoID
        self.timestampSeconds = max(0, timestampSeconds)
        self.senderName = senderName
        self.isUser = isUser
        self.text = text
        self.position = position
        self.createdAt = createdAt
    }
}

public struct DanmakuConfiguration: Codable, Hashable, Sendable {
    public var isVisible: Bool
    public var fontSize: Double
    public var opacity: Double
    public var maxTracks: Int
    public var displayDurationSeconds: Double

    public init(
        isVisible: Bool = true,
        fontSize: Double = 14,
        opacity: Double = 0.88,
        maxTracks: Int = 5,
        displayDurationSeconds: Double = 5.0
    ) {
        self.isVisible = isVisible
        self.fontSize = fontSize
        self.opacity = opacity
        self.maxTracks = max(1, maxTracks)
        self.displayDurationSeconds = max(1.0, displayDurationSeconds)
    }
}

/// Standalone private timeline danmaku engine (strictly local, never published to external video platforms).
@MainActor
public final class DanmakuTimelineStore: ObservableObject {
    @Published public private(set) var itemsByVideo: [String: [DanmakuItem]] = [:]
    @Published public var configuration: DanmakuConfiguration = DanmakuConfiguration()

    public init() {}

    public func add(_ item: DanmakuItem) {
        var list = itemsByVideo[item.videoID] ?? []
        list.append(item)
        list.sort { $0.timestampSeconds < $1.timestampSeconds }
        itemsByVideo[item.videoID] = list
    }

    public func items(for videoID: String) -> [DanmakuItem] {
        itemsByVideo[videoID] ?? []
    }

    /// Returns items visible at `currentTime` with deterministic non-colliding track assignment.
    public func activeTracks(for videoID: String, at currentTime: Double) -> [(track: Int, item: DanmakuItem)] {
        guard configuration.isVisible else { return [] }
        let window = configuration.displayDurationSeconds
        let visible = items(for: videoID).filter { item in
            let elapsed = currentTime - item.timestampSeconds
            return elapsed >= 0 && elapsed <= window
        }
        return visible.enumerated().map { idx, item in
            (track: idx % configuration.maxTracks, item: item)
        }
    }

    public func exportJSON() throws -> Data {
        try JSONEncoder().encode(itemsByVideo)
    }

    public func importJSON(_ data: Data) throws {
        itemsByVideo = try JSONDecoder().decode([String: [DanmakuItem]].self, from: data)
    }
}

public struct DanmakuOverlayView: View {
    public let activeItems: [(track: Int, item: DanmakuItem)]
    public let configuration: DanmakuConfiguration

    public init(activeItems: [(track: Int, item: DanmakuItem)], configuration: DanmakuConfiguration) {
        self.activeItems = activeItems
        self.configuration = configuration
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(activeItems.prefix(configuration.maxTracks), id: \.item.id) { entry in
                HStack(spacing: 5) {
                    Text(entry.item.senderName)
                        .font(.system(size: max(10, configuration.fontSize - 3), weight: .semibold))
                        .foregroundStyle(entry.item.isUser ? Color.cyan : Color(red: 1.0, green: 0.68, blue: 0.78))
                    Text(entry.item.text)
                        .font(.system(size: configuration.fontSize, weight: .medium))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(Color.black.opacity(0.45), in: Capsule())
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
        .opacity(configuration.opacity)
        .allowsHitTesting(false)
    }
}
