import SwiftUI
import AVKit
import WatchTogetherCore
import WatchTogetherPlayback
import WatchTogetherDanmaku
import WatchTogetherAI

/// Drop-in SwiftUI co-watching player with private danmaku overlay and on-demand AI frame understanding.
public struct WatchTogetherPlayerView: View {
    @ObservedObject public var session: WatchTogetherSession
    @State private var inputText: String = ""

    public init(session: WatchTogetherSession) {
        self.session = session
    }

    public var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Color.black
                if let avPlayer = session.player.player {
                    VideoPlayer(player: avPlayer)
                } else {
                    Text("No video loaded")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.6))
                }

                if let videoID = session.player.resource?.metadata.id {
                    DanmakuOverlayView(
                        activeItems: session.danmaku.activeTracks(for: videoID, at: session.player.currentTime),
                        configuration: session.danmaku.configuration
                    )
                }
            }
            .frame(height: 220)

            HStack(spacing: 10) {
                TextField("Chat with \(session.companionName)…", text: $inputText)
                    .textFieldStyle(.roundedBorder)
                Button {
                    let query = inputText
                    inputText = ""
                    Task { await session.askCompanion(query, lookAtScreen: true) }
                } label: {
                    Image(systemName: "eye.fill")
                }
                .disabled(session.isThinking)
            }
            .padding(12)
        }
    }
}
