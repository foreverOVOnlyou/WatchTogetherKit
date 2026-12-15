import Foundation
import WatchTogetherCore

/// Decoupled Bilibili public video resolver. Never bypasses DRM, VIP, login, or regional restrictions.
public struct BilibiliVideoResolver: VideoResolver {
    public let sourceName = "Bilibili"

    public static let allowedHosts: Set<String> = [
        "b23.tv", "www.b23.tv",
        "bili2233.cn", "www.bili2233.cn",
        "bilibili.com", "www.bilibili.com", "m.bilibili.com"
    ]

    public static let defaultUserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
    public static let defaultReferer = "https://www.bilibili.com/"

    public init() {}

    public func canResolve(_ input: String) -> Bool {
        Self.extractBVID(from: input) != nil || Self.extractURL(from: input) != nil
    }

    public static func extractBVID(from text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: #"\b(BV1[0-9A-Za-z]{9})\b"#),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }

    public static func extractURL(from text: String) -> URL? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return nil
        }
        for match in detector.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard var comps = match.url.flatMap({ URLComponents(url: $0, resolvingAgainstBaseURL: false) }),
                  comps.user == nil, comps.password == nil, comps.port == nil,
                  let host = comps.host?.lowercased(),
                  allowedHosts.contains(host),
                  ["https", "http"].contains(comps.scheme?.lowercased() ?? "") else { continue }
            comps.scheme = "https"
            comps.fragment = nil
            if let url = comps.url { return url }
        }
        return nil
    }

    public func resolve(_ input: String) async throws -> VideoPlaybackResource {
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }

        var bvid = Self.extractBVID(from: input)
        let inputURL = Self.extractURL(from: input)
        var page = 1

        if let inputURL, let comps = URLComponents(url: inputURL, resolvingAgainstBaseURL: false),
           let pStr = comps.queryItems?.first(where: { $0.name == "p" })?.value,
           let pInt = Int(pStr), pInt > 0 {
            page = pInt
        }

        // Resolve b23.tv / bili2233.cn short links
        if bvid == nil, let inputURL {
            var req = URLRequest(url: inputURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
            req.setValue(Self.defaultUserAgent, forHTTPHeaderField: "User-Agent")
            req.setValue(Self.defaultReferer, forHTTPHeaderField: "Referer")
            let (_, resp) = try await session.data(for: req)
            if let finalURL = resp.url {
                bvid = Self.extractBVID(from: finalURL.absoluteString)
                if let comps = URLComponents(url: finalURL, resolvingAgainstBaseURL: false),
                   let pStr = comps.queryItems?.first(where: { $0.name == "p" })?.value,
                   let pInt = Int(pStr), pInt > 0 {
                    page = pInt
                }
            }
        }

        guard let bvid else { throw VideoResolutionError.unsupportedInput }

        // Fetch public metadata
        guard let viewURL = URL(string: "https://api.bilibili.com/x/web-interface/view?bvid=\(bvid)") else {
            throw VideoResolutionError.unsupportedInput
        }
        var viewReq = URLRequest(url: viewURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        viewReq.setValue(Self.defaultUserAgent, forHTTPHeaderField: "User-Agent")
        viewReq.setValue(Self.defaultReferer, forHTTPHeaderField: "Referer")

        let (viewData, _) = try await session.data(for: viewReq)
        guard let root = try JSONSerialization.jsonObject(with: viewData) as? [String: Any],
              (root["code"] as? Int) == 0,
              let info = root["data"] as? [String: Any] else {
            throw VideoResolutionError.restricted("Bilibili video metadata is unavailable or restricted.")
        }

        let title = (info["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? bvid
        let author = (info["owner"] as? [String: Any])?["name"] as? String
        let desc = (info["desc"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let duration = Double((info["duration"] as? Int) ?? 0)
        let defaultCID = (info["cid"] as? NSNumber)?.int64Value
        var picStr = (info["pic"] as? String) ?? ""
        if picStr.hasPrefix("http://") { picStr = "https://" + picStr.dropFirst("http://".count) }

        var pages: [VideoPage] = []
        if let rawPages = info["pages"] as? [[String: Any]] {
            for row in rawPages {
                if let p = row["page"] as? Int, let c = (row["cid"] as? NSNumber)?.int64Value {
                    pages.append(VideoPage(
                        page: p,
                        partID: String(c),
                        title: (row["part"] as? String) ?? "P\(p)",
                        durationSeconds: Double((row["duration"] as? Int) ?? 0)
                    ))
                }
            }
        }
        let cid = pages.first(where: { $0.page == page }).flatMap { Int64($0.partID) } ?? defaultCID
        guard let cid else {
            throw VideoResolutionError.missingStream("Missing video part identifier (cid).")
        }

        // Fetch public progressive MP4 stream (no VIP/DRM bypass)
        guard let playURL = URL(string: "https://api.bilibili.com/x/player/playurl?bvid=\(bvid)&cid=\(cid)&qn=64&fnval=1&platform=html5&high_quality=1") else {
            throw VideoResolutionError.missingStream("Invalid playurl endpoint.")
        }
        var playReq = URLRequest(url: playURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        playReq.setValue(Self.defaultUserAgent, forHTTPHeaderField: "User-Agent")
        playReq.setValue(Self.defaultReferer, forHTTPHeaderField: "Referer")

        let (playData, _) = try await session.data(for: playReq)
        guard let playRoot = try JSONSerialization.jsonObject(with: playData) as? [String: Any],
              (playRoot["code"] as? Int) == 0,
              let playInfo = playRoot["data"] as? [String: Any],
              let durl = playInfo["durl"] as? [[String: Any]],
              let streamStr = durl.first?["url"] as? String,
              let streamURL = URL(string: streamStr) else {
            throw VideoResolutionError.restricted("No public progressive stream available (may require login, VIP, or DRM).")
        }

        // Fetch public subtitles if available
        let subtitles = await fetchPublicSubtitles(session: session, bvid: bvid, cid: cid)

        let canonicalURL = URL(string: "https://www.bilibili.com/video/\(bvid)")!
        let metadata = VideoMetadata(
            id: "bili:\(bvid):p\(page)",
            sourceName: sourceName,
            title: title,
            author: author,
            description: desc?.isEmpty == true ? nil : desc,
            durationSeconds: duration,
            coverURL: URL(string: picStr),
            originalURL: canonicalURL,
            pages: pages
        )

        return VideoPlaybackResource(
            metadata: metadata,
            streamURL: streamURL,
            httpHeaders: [
                "Referer": Self.defaultReferer,
                "User-Agent": Self.defaultUserAgent
            ],
            subtitles: subtitles
        )
    }

    private func fetchPublicSubtitles(session: URLSession, bvid: String, cid: Int64) async -> [SubtitleCue] {
        guard let url = URL(string: "https://api.bilibili.com/x/player/v2?bvid=\(bvid)&cid=\(cid)") else { return [] }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        req.setValue(Self.defaultUserAgent, forHTTPHeaderField: "User-Agent")
        req.setValue(Self.defaultReferer, forHTTPHeaderField: "Referer")
        guard let (data, _) = try? await session.data(for: req),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (root["code"] as? Int) == 0,
              let info = root["data"] as? [String: Any],
              let subObj = info["subtitle"] as? [String: Any],
              let list = subObj["subtitles"] as? [[String: Any]],
              var subURLStr = list.first?["subtitle_url"] as? String, !subURLStr.isEmpty else { return [] }
        if subURLStr.hasPrefix("//") { subURLStr = "https:" + subURLStr }
        guard let subURL = URL(string: subURLStr) else { return [] }
        var subReq = URLRequest(url: subURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        subReq.setValue(Self.defaultUserAgent, forHTTPHeaderField: "User-Agent")
        guard let (subData, _) = try? await session.data(for: subReq),
              let subRoot = try? JSONSerialization.jsonObject(with: subData) as? [String: Any],
              let body = subRoot["body"] as? [[String: Any]] else { return [] }
        return body.compactMap { row in
            guard let from = (row["from"] as? NSNumber)?.doubleValue,
                  let to = (row["to"] as? NSNumber)?.doubleValue,
                  let content = row["content"] as? String, !content.isEmpty else { return nil }
            return SubtitleCue(start: from, end: to, text: content)
        }
    }
}
