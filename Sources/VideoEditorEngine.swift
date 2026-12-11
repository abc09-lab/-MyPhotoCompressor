import Foundation
import Photos
import AVFoundation
import UIKit

enum VideoEditorEngine {
    private final class ResumeGuard: @unchecked Sendable {
        private let lock = NSLock()
        private var hasResumed = false

        func tryConsume() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            guard !hasResumed else { return false }
            hasResumed = true
            return true
        }
    }

    static func loadAVAsset(for asset: PHAsset) async -> AVAsset? {
        let resumeGuard = ResumeGuard()
        return await withCheckedContinuation { cont in
            let opts = PHVideoRequestOptions()
            opts.isNetworkAccessAllowed = true
            PHImageManager.default().requestAVAsset(forVideo: asset, options: opts) { av, _, _ in
                guard resumeGuard.tryConsume() else { return }
                cont.resume(returning: av)
            }
        }
    }

    static func generateThumbnails(for avAsset: AVAsset, count: Int = 10) async -> [UIImage] {
        guard let dur = try? await avAsset.load(.duration) else { return [] }
        let total = CMTimeGetSeconds(dur); guard total > 0 else { return [] }
        let gen = AVAssetImageGenerator(asset: avAsset); gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 140, height: 140)
        var imgs: [UIImage] = []
        for i in 0..<count {
            let t = CMTime(seconds: total * Double(i) / Double(max(1, count)), preferredTimescale: 600)
            if let cg = try? await gen.image(at: t).image { imgs.append(UIImage(cgImage: cg)) }
        }
        return imgs
    }

    static func buildTrimmedComp(src: AVAsset, start: Double, end: Double, cutMiddle: Bool, speed: Double, mute: Bool, bgmURL: URL?) async -> AVMutableComposition? {
        guard let dur = try? await src.load(.duration) else { return nil }
        let total = CMTimeGetSeconds(dur)
        let s = CMTime(seconds: max(0, min(start, total - 0.2)), preferredTimescale: 600)
        let e = CMTime(seconds: max(CMTimeGetSeconds(s) + 0.2, min(end, total)), preferredTimescale: 600)
        let comp = AVMutableComposition()
        guard let vTrack = try? await src.loadTracks(withMediaType: .video).first,
              let compV = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { return nil }
        let compA = mute ? nil : comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        let aTrack = mute ? nil : (try? await src.loadTracks(withMediaType: .audio).first)

        let ranges = cutMiddle ? [CMTimeRange(start: .zero, end: s), CMTimeRange(start: e, end: dur)] : [CMTimeRange(start: s, end: e)]
        var cursor: CMTime = .zero
        for r in ranges where CMTimeGetSeconds(r.duration) > 0.05 {
            try? compV.insertTimeRange(r, of: vTrack, at: cursor)
            if let a = aTrack { try? compA?.insertTimeRange(r, of: a, at: cursor) }
            cursor = CMTimeAdd(cursor, r.duration)
        }
        if let pref = try? await vTrack.load(.preferredTransform) { compV.preferredTransform = pref }
        if speed != 1.0 && speed > 0 {
            comp.scaleTimeRange(CMTimeRange(start: .zero, duration: comp.duration), toDuration: CMTimeMultiplyByFloat64(comp.duration, multiplier: 1.0 / speed))
        }
        if let bgm = bgmURL, let bgmTrack = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid),
           let srcBgm = try? await AVURLAsset(url: bgm).loadTracks(withMediaType: .audio).first {
            try? bgmTrack.insertTimeRange(CMTimeRange(start: .zero, duration: comp.duration), of: srcBgm, at: .zero)
        }
        return comp
    }

    static func saveToPhotos(url: URL, date: Date?) async -> Bool {
        let ok = (try? await PHPhotoLibrary.shared().performChanges {
            let req = PHAssetCreationRequest.forAsset()
            req.addResource(with: .video, fileURL: url, options: nil)
            if let d = date { req.creationDate = d }
        }) != nil
        try? FileManager.default.removeItem(at: url)
        return ok
    }
}
