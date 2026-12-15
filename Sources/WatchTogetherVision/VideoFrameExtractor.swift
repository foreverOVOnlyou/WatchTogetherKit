import Foundation
import AVFoundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import WatchTogetherCore

public struct ExtractedVideoFrame: Sendable, Equatable {
    public let requestedTime: Double
    public let actualTime: Double
    public let jpegData: Data
    public let fingerprint: UInt64

    public init(requestedTime: Double, actualTime: Double, jpegData: Data, fingerprint: UInt64) {
        self.requestedTime = requestedTime
        self.actualTime = actualTime
        self.jpegData = jpegData
        self.fingerprint = fingerprint
    }
}

public enum FrameDeduplicator {
    /// Fast 64-bit FNV-1a sampled fingerprint for zero-allocation frame deduplication.
    public static func fingerprint(_ data: Data) -> UInt64 {
        var hash: UInt64 = 14695981039346656037
        let step = max(1, data.count / 256)
        var i = 0
        while i < data.count {
            hash ^= UInt64(data[i])
            hash = hash &* 1099511628211
            i += step
        }
        return hash
    }

    public static func isDuplicate(_ data: Data, comparedTo previousFingerprint: UInt64?) -> Bool {
        guard let previousFingerprint else { return false }
        return fingerprint(data) == previousFingerprint
    }
}

private struct SendableAssetBox: @unchecked Sendable {
    let asset: AVAsset
}

/// On-device, strictly anti-spoiler video frame extractor with compression, deduplication, and caching.
public actor VideoFrameExtractor {
    private var lastUploadedFingerprint: UInt64? = nil
    private var memoryCache: [Int: ExtractedVideoFrame] = [:]
    private let maxCacheEntries: Int

    public init(maxCacheEntries: Int = 24) {
        self.maxCacheEntries = max(4, maxCacheEntries)
    }

    public func reset() {
        lastUploadedFingerprint = nil
        memoryCache.removeAll()
    }

    /// Extracts up to `count` frames strictly at or before `currentTime`.
    /// Verifies BOTH requested time AND decoded `actualTime <= currentTime + 0.05` to prevent spoilers.
    public func extractFrames(
        from asset: AVAsset,
        upTo currentTime: Double,
        count: Int = 1,
        stepSeconds: Double = 2.0,
        maxDimension: CGFloat = 768,
        jpegQuality: CGFloat = 0.70,
        deduplicate: Bool = true
    ) async -> (frames: [ExtractedVideoFrame], skippedDuplicates: Int) {
        let safeCount = max(1, min(count, 4))
        let ceiling = max(0, currentTime)
        var targets: [Double] = []
        if safeCount == 1 {
            targets = [ceiling]
        } else {
            for idx in stride(from: safeCount - 1, through: 0, by: -1) {
                targets.append(max(0, ceiling - Double(idx) * stepSeconds))
            }
        }

        let assetBox = SendableAssetBox(asset: asset)
        var results: [ExtractedVideoFrame] = []
        var skipped = 0

        for target in targets {
            if Task.isCancelled { break }
            let cacheKey = Int(target * 2) // 0.5s bucket
            let frame: ExtractedVideoFrame?
            if let cached = memoryCache[cacheKey], cached.actualTime <= ceiling + 0.05 {
                frame = cached
            } else {
                if let (jpeg, actualSec) = await Self.decodeFrame(
                    from: assetBox,
                    at: target,
                    maxDimension: maxDimension,
                    jpegQuality: jpegQuality
                ), actualSec <= ceiling + 0.05 {
                    let fp = FrameDeduplicator.fingerprint(jpeg)
                    let extracted = ExtractedVideoFrame(
                        requestedTime: target,
                        actualTime: actualSec,
                        jpegData: jpeg,
                        fingerprint: fp
                    )
                    if memoryCache.count >= maxCacheEntries, let firstKey = memoryCache.keys.first {
                        memoryCache.removeValue(forKey: firstKey)
                    }
                    memoryCache[cacheKey] = extracted
                    frame = extracted
                } else {
                    frame = nil
                }
            }

            if let frame {
                if deduplicate, frame.fingerprint == lastUploadedFingerprint {
                    skipped += 1
                    continue
                }
                lastUploadedFingerprint = frame.fingerprint
                results.append(frame)
            }
        }

        return (results, skipped)
    }

    private nonisolated static func decodeFrame(
        from box: SendableAssetBox,
        at seconds: Double,
        maxDimension: CGFloat,
        jpegQuality: CGFloat
    ) async -> (Data, Double)? {
        let generator = AVAssetImageGenerator(asset: box.asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: maxDimension, height: maxDimension)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.5, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = .zero
        let cm = CMTime(seconds: seconds, preferredTimescale: 600)
        guard let (cgImage, actualCM) = try? await generator.image(at: cm),
              let jpeg = encodeJPEG(cgImage: cgImage, quality: jpegQuality) else {
            return nil
        }
        let actualSec = actualCM.seconds.isFinite ? actualCM.seconds : seconds
        return (jpeg, actualSec)
    }

    public static func encodeJPEG(cgImage: CGImage, quality: CGFloat = 0.72) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(dest, cgImage, options as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }
}
