# WatchTogetherKit

**A native Swift 6 framework for AI-powered co-watching — on-device video frame extraction, synchronized AI interactions, private timeline danmaku, and zero self-hosted backend requirements.**

[中文文档 (README.zh-CN.md)](README.zh-CN.md)

## Why WatchTogetherKit?

- **Zero Backend, Zero Python, Zero MCP**: Runs 100% natively on Apple platforms (`AVFoundation`, `ImageIO`, `SwiftUI`).
- **Zero Third-Party Runtime Dependencies**: Pure Swift 6 strict concurrency.
- **Anti-Spoiler On-Device Vision**: Extracts compressed keyframes strictly at `actualTime <= currentTime` with FNV-1a frame deduplication.
- **Model-Agnostic AI**: Plug in OpenAI-compatible, Anthropic Messages, Google Gemini, or local multimodal models — or use playback & danmaku with **0 AI calls**.
- **Extensible Video Sources**: Built-in `LocalVideoResolver`, `RemoteVideoResolver` (MP4/HLS), and decoupled `BilibiliVideoResolver`.

## 10-Line Quick Start

```swift
import SwiftUI
import WatchTogetherKit

struct QuickCoWatchView: View {
    @StateObject private var session = WatchTogetherSession(
        resolvers: [BilibiliVideoResolver(), LocalVideoResolver(), RemoteVideoResolver()]
    )

    var body: some View {
        WatchTogetherPlayerView(session: session)
            .task { try? await session.open("https://b23.tv/QLENJxw") }
    }
}
```

## Installation (Swift Package Manager)

```swift
dependencies: [
    .package(url: "https://github.com/foreverOVOnlyou/WatchTogetherKit.git", from: "0.1.0")
]
```

## Architecture

| Module | Responsibility |
| :--- | :--- |
| `WatchTogetherCore` | `VideoResolver`, `VideoMetadata`, `SubtitleWindowFilter` (anti-spoiler), `WatchPermissions`, `WatchCostMode`, `WatchUsageStats` |
| `WatchTogetherPlayback` | Headless `WatchPlayerController` (`AVFoundation`) |
| `WatchTogetherVision` | `VideoFrameExtractor` (anti-spoiler `actualTime` check, JPEG compression, `FrameDeduplicator`, LRU cache) |
| `WatchTogetherDanmaku` | Standalone private `DanmakuTimelineStore` & `DanmakuOverlayView` |
| `WatchTogetherBilibili` | Decoupled public Bilibili resolver (`b23.tv`, `BV`, metadata, public stream & subtitles; never bypasses DRM/VIP) |
| `WatchTogetherAI` | `WatchAIProvider`, `OpenAICompatibleProvider`, 9 standardized `WatchAgentTool` definitions & `WatchTogetherSession` |
| `WatchTogetherUI` | Drop-in SwiftUI `WatchTogetherPlayerView` |

## Privacy & Platform Compliance

- All video frames and private danmaku stay on-device unless you explicitly send a prompt to your configured `WatchAIProvider`.
- Never bypasses DRM, VIP paywalls, login gates, or regional restrictions.
- Private danmaku is strictly local and never posted to external platforms.

## Acknowledgements

Inspired by the on-demand co-watching concepts popularized by community projects such as [BILITUBE-AI-mcp](https://github.com/Anko3o/BILITUBE-AI-mcp). All code in `WatchTogetherKit` is a 100% clean-room native Swift implementation written from scratch under the MIT License.

## License

MIT License. See [LICENSE](LICENSE).
