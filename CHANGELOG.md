# Changelog

## 0.1.0 (2026-12-15)
- Initial clean-room Swift 6 release of `WatchTogetherKit`.
- Modular SPM targets: `Core`, `Playback`, `Vision`, `Danmaku`, `Bilibili`, `AI`, `UI`, and umbrella `WatchTogetherKit`.
- 10-line Swift `WatchTogetherSession` + `WatchTogetherPlayerView` DX.
- Anti-spoiler frame extraction (`actualTime <= currentTime`), frame deduplication, private timeline danmaku, and model-agnostic AI provider protocol.
