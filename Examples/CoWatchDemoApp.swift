import SwiftUI
import WatchTogetherKit

/// Minimal 10-line Swift example proving zero-backend AI co-watching integration.
struct QuickCoWatchView: View {
    @StateObject private var session = WatchTogetherSession(
        resolvers: [BilibiliVideoResolver(), LocalVideoResolver(), RemoteVideoResolver()]
    )

    var body: some View {
        WatchTogetherPlayerView(session: session)
            .task { try? await session.open("https://b23.tv/QLENJxw") }
    }
}

/// Full interactive Example App supporting Bilibili, local MP4/MOV, public MP4/HLS,
/// private danmaku, live frame preview, and custom OpenAI-compatible AI configuration.
struct FullCoWatchDemoView: View {
    @StateObject private var session = WatchTogetherSession(
        resolvers: [BilibiliVideoResolver(), LocalVideoResolver(), RemoteVideoResolver()]
    )
    @State private var urlInput: String = "https://b23.tv/QLENJxw"
    @State private var endpointInput: String = "https://api.openai.com/v1/chat/completions"
    @State private var apiKeyInput: String = ""
    @State private var modelInput: String = "gpt-4o-mini"
    @State private var errorMessage: String? = nil

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack {
                    TextField("Paste Bilibili / MP4 / HLS / file:// URL", text: $urlInput)
                        .textFieldStyle(.roundedBorder)
                    Button("Load") {
                        Task {
                            errorMessage = nil
                            do { try await session.open(urlInput) }
                            catch { errorMessage = error.localizedDescription }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.horizontal)

                if let errorMessage {
                    Text(errorMessage).font(.caption).foregroundStyle(.red)
                }

                WatchTogetherPlayerView(session: session)

                HStack {
                    Text("Requests: \(session.usage.requestCount)")
                    Spacer()
                    Text("Frames: \(session.usage.frameCount) (Skipped: \(session.usage.skippedDuplicateFrames))")
                    Spacer()
                    Text(String(format: "Est: $%.4f", session.usage.spentUSD))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .padding(.horizontal)

                Form {
                    Section("Optional AI Provider (Non-AI playback works without a key)") {
                        TextField("Endpoint URL", text: $endpointInput)
                        SecureField("API Key", text: $apiKeyInput)
                        TextField("Model", text: $modelInput)
                        Button("Apply Provider") {
                            if let url = URL(string: endpointInput) {
                                session.provider = OpenAICompatibleProvider(
                                    endpoint: url,
                                    apiKey: apiKeyInput,
                                    model: modelInput
                                )
                            }
                        }
                    }
                }
            }
            .navigationTitle("WatchTogetherKit Demo")
        }
    }
}
