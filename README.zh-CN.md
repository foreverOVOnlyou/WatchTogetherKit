# WatchTogetherKit

**原生 Swift 6 AI 共同观影框架 —— 端侧视频抽帧、防剧透字幕同步、私人时间轴弹幕，零自建后端、零第三方运行时依赖。**

[English README](README.md)

## 核心特性

- **零服务端 / 零 Python / 零 MCP**：完全基于 Apple 原生框架（`AVFoundation`、`ImageIO`、`SwiftUI`）本地运行。
- **10 行 Swift 快速接入**：提供开箱即用的 `WatchTogetherSession` 与 `WatchTogetherPlayerView`，同时也支持 Headless 独立调用。
- **端侧防剧透视觉理解**：严格校验解码帧时间戳 `actualTime <= currentTime`，内置帧去重与本地 JPEG 压缩，避免重复上传相同画面。
- **模型无关 & 源无关**：内置 `LocalVideoResolver`、`RemoteVideoResolver`（MP4/HLS）与解耦的 `BilibiliVideoResolver`；不配置 AI 时可作为纯本地播放器使用（0 次模型请求）。
- **合规边界**：绝不绕过 DRM、会员、登录或地区限制；私人弹幕仅存于本地，不向外部平台发布。

## 10 行代码快速上手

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

## 致谢与许可

设计理念受到开源社区项目（如 [BILITUBE-AI-mcp](https://github.com/Anko3o/BILITUBE-AI-mcp) 的按需看屏与私人弹幕思路）的启发。本仓库全部代码为 100% 独立编写的原生 Swift 洁净室实现，采用 **MIT License** 发布。
