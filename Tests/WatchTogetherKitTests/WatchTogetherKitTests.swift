import Foundation
import Testing
@testable import WatchTogetherKit

@Suite("WatchTogetherKit Offline Regression Suite")
struct WatchTogetherKitTests {

    @Test("Bilibili link and BV extraction")
    func testBilibiliExtraction() {
        let resolver = BilibiliVideoResolver()
        #expect(resolver.canResolve("https://b23.tv/QLENJxw"))
        #expect(resolver.canResolve("BV1jZau6TEM5"))
        #expect(!resolver.canResolve("https://example.com/video.mp4"))
        #expect(BilibiliVideoResolver.extractBVID(from: "Check out BV1jZau6TEM5!") == "BV1jZau6TEM5")
    }

    @Test("Local and Remote video resolvers")
    func testUniversalResolvers() async throws {
        let composite = CompositeVideoResolver(resolvers: [
            LocalVideoResolver(),
            RemoteVideoResolver(),
            BilibiliVideoResolver()
        ])
        let local = try await composite.resolve("file:///tmp/sample.mp4")
        #expect(local.metadata.sourceName == "Local")
        #expect(local.metadata.title == "sample")

        let remote = try await composite.resolve("https://cdn.example.com/demo/stream.m3u8")
        #expect(remote.metadata.sourceName == "Remote")
        #expect(remote.streamURL.absoluteString == "https://cdn.example.com/demo/stream.m3u8")
    }

    @Test("Anti-spoiler subtitle filtering strictly excludes future cues")
    func testAntiSpoilerSubtitles() {
        let cues = [
            SubtitleCue(start: 5, end: 10, text: "Past cue"),
            SubtitleCue(start: 20, end: 25, text: "Current cue"),
            SubtitleCue(start: 26, end: 30, text: "Future spoiler")
        ]
        let visible = SubtitleWindowFilter.recentCues(from: cues, currentTime: 25, windowSeconds: 20)
        #expect(visible.count == 2)
        #expect(!visible.contains(where: { $0.text.contains("spoiler") }))
    }

    @Test("Frame deduplicator skips identical frames and passes distinct frames")
    func testFrameDeduplication() {
        let frameA = Data(repeating: 0xAA, count: 8192)
        let frameB = Data(repeating: 0x55, count: 8192)
        let fpA = FrameDeduplicator.fingerprint(frameA)
        #expect(FrameDeduplicator.isDuplicate(frameA, comparedTo: fpA))
        #expect(!FrameDeduplicator.isDuplicate(frameB, comparedTo: fpA))
    }

    @Test("Tool permission guard enforces danmaku and player control permissions")
    func testPermissionGuard() {
        let locked = WatchPermissions(allowPrivateDanmaku: false, allowPlayerControl: false)
        if case .success = WatchAgentToolGuard.validate(WatchAgentToolCall(name: .pauseVideo), permissions: locked) {
            Issue.record("pauseVideo should be blocked when allowPlayerControl is false")
        }
        if case .success = WatchAgentToolGuard.validate(WatchAgentToolCall(name: .sendPrivateDanmaku, text: "hi"), permissions: locked) {
            Issue.record("sendPrivateDanmaku should be blocked when allowPrivateDanmaku is false")
        }
        if case .failure = WatchAgentToolGuard.validate(WatchAgentToolCall(name: .getWatchStatus), permissions: locked) {
            Issue.record("getWatchStatus should remain allowed")
        }
    }

    @Test("Private danmaku timeline sync, track allocation, and JSON persistence")
    @MainActor
    func testDanmakuEngine() throws {
        let store = DanmakuTimelineStore()
        store.add(DanmakuItem(videoID: "v1", timestampSeconds: 10, senderName: "Me", isUser: true, text: "Nice!"))
        store.add(DanmakuItem(videoID: "v1", timestampSeconds: 12, senderName: "AI", isUser: false, text: "Whoa"))
        store.add(DanmakuItem(videoID: "v1", timestampSeconds: 40, senderName: "AI", isUser: false, text: "Later"))

        let active = store.activeTracks(for: "v1", at: 13)
        #expect(active.count == 2)
        #expect(active[0].track != active[1].track)

        let data = try store.exportJSON()
        let restored = DanmakuTimelineStore()
        try restored.importJSON(data)
        #expect(restored.items(for: "v1").count == 3)
    }

    @Test("Budget enforcement and mock AI provider integration")
    @MainActor
    func testSessionWithMockProviderAndZeroCostWithoutProvider() async {
        struct MockAI: WatchAIProvider {
            func complete(_ request: WatchAIRequest) async throws -> WatchAIResponse {
                WatchAIResponse(
                    text: "Mock reaction",
                    usage: WatchAIUsage(inputTokens: 120, cachedTokens: 60, outputTokens: 20)
                )
            }
        }

        let session = WatchTogetherSession(provider: nil)
        await session.askCompanion("Hello", lookAtScreen: false)
        #expect(session.usage.requestCount == 0)

        session.provider = MockAI()
        await session.askCompanion("What do you think?", lookAtScreen: false)
        #expect(session.usage.requestCount == 1)
        #expect(session.messages.last?.text == "Mock reaction")
    }
}
