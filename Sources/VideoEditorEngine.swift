import Foundation
import Photos
import AVFoundation

enum VideoEditorEngine {
    static func trimAndSpeedVideo(asset: PHAsset, startSec: Double, endSec: Double, speed: Double) async -> Bool {
        let avAsset: AVAsset? = await withCheckedContinuation { cont in
            let opts = PHVideoRequestOptions(); opts.isNetworkAccessAllowed = true
            PHImageManager.default().requestAVAsset(forVideo: asset, options: opts) { av, _, _ in cont.resume(returning: av) }
        }
        guard let src = avAsset, let duration = try? await src.load(.duration) else { return false }
        let totalSecs = CMTimeGetSeconds(duration)
        let sTime = CMTime(seconds: max(0, min(startSec, totalSecs - 0.5)), preferredTimescale: 600)
        let eTime = CMTime(seconds: max(CMTimeGetSeconds(sTime) + 0.5, min(endSec, totalSecs)), preferredTimescale: 600)
        let range = CMTimeRange(start: sTime, end: eTime)

        let comp = AVMutableComposition()
        guard let vTrack = try? await src.loadTracks(withMediaType: .video).first,
              let compV = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { return false }
        try? compV.insertTimeRange(range, of: vTrack, at: .zero)
        if let pref = try? await vTrack.load(.preferredTransform) { compV.preferredTransform = pref }

        if let aTrack = try? await src.loadTracks(withMediaType: .audio).first,
           let compA = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try? compA.insertTimeRange(range, of: aTrack, at: .zero)
        }

        if speed != 1.0 && speed > 0 {
            let scaledDur = CMTimeMultiplyByFloat64(comp.duration, multiplier: 1.0 / speed)
            comp.scaleTimeRange(CMTimeRange(start: .zero, duration: comp.duration), toDuration: scaledDur)
        }

        return await exportComposition(comp, creationDate: asset.creationDate)
    }

    static func mergeVideos(items: [MediaItem]) async -> Bool {
        let comp = AVMutableComposition()
        guard let compV = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { return false }
        let compA = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        var cursor: CMTime = .zero

        for item in items where item.isVideo {
            let avAsset: AVAsset? = await withCheckedContinuation { cont in
                let opts = PHVideoRequestOptions(); opts.isNetworkAccessAllowed = true
                PHImageManager.default().requestAVAsset(forVideo: item.asset, options: opts) { av, _, _ in cont.resume(returning: av) }
            }
            guard let src = avAsset, let dur = try? await src.load(.duration),
                  let vTrack = try? await src.loadTracks(withMediaType: .video).first else { continue }
            let range = CMTimeRange(start: .zero, duration: dur)
            try? compV.insertTimeRange(range, of: vTrack, at: cursor)
            if cursor == .zero, let pref = try? await vTrack.load(.preferredTransform) { compV.preferredTransform = pref }
            if let aTrack = try? await src.loadTracks(withMediaType: .audio).first {
                try? compA?.insertTimeRange(range, of: aTrack, at: cursor)
            }
            cursor = CMTimeAdd(cursor, dur)
        }
        return cursor > .zero ? await exportComposition(comp, creationDate: Date()) : false
    }

    private static func exportComposition(_ comp: AVMutableComposition, creationDate: Date?) async -> Bool {
        guard let session = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetHighestQuality) else { return false }
        let outURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        session.outputURL = outURL; session.outputFileType = .mp4
        await session.export()
        guard session.status == .completed else { return false }
        let saved = (try? await PHPhotoLibrary.shared().performChanges {
            let req = PHAssetCreationRequest.forAsset()
            req.addResource(with: .video, fileURL: outURL, options: nil)
            if let d = creationDate { req.creationDate = d }
        }) != nil
        try? FileManager.default.removeItem(at: outURL)
        return saved
    }
}
