import Foundation
import AVFoundation
import CoreImage
import UIKit
import Photos

// ✅ 加上 Codable，供 ClipAutoDraft 草稿序列化使用
enum VideoAspectRatio: String, CaseIterable, Codable {
    case original = "原比例", r9_16 = "9:16", r16_9 = "16:9", r1_1 = "1:1"
}

enum VideoAnimStyle: String, CaseIterable {
    case none = "無動畫", popIn = "彈入", popOut = "彈出", zoom = "推進"
}

// ✅ 加上 Codable
enum VideoFilterStyle: String, CaseIterable, Codable {
    case none = "原色", vivid = "鮮明", vintage = "復古", mono = "黑白"
}

struct VideoEditConfig {
    var ratio: VideoAspectRatio = .original
    var blurBg: Bool = true
    var anim: VideoAnimStyle = .none
    var filter: VideoFilterStyle = .none
    var mirror: Bool = false
    var watermark: String = ""
}

enum VideoEffectsEngine {
    private static let ctx = CIContext()
    
    static func makeVideoComposition(for asset: AVAsset, cfg: VideoEditConfig) async -> AVVideoComposition? {
        guard let vTrack = try? await asset.loadTracks(withMediaType: .video).first,
              let natSize = try? await vTrack.load(.naturalSize),
              let pref = try? await vTrack.load(.preferredTransform) else { return nil }
        
        let durSec = max(0.1, CMTimeGetSeconds((try? await asset.load(.duration)) ?? .zero))
        let oriented = natSize.applying(pref)
        let baseW = abs(oriented.width), baseH = abs(oriented.height)
        
        let targetSize: CGSize = {
            switch cfg.ratio {
            case .original: return CGSize(width: baseW, height: baseH)
            case .r9_16: return CGSize(width: 1080, height: 1920)
            case .r16_9: return CGSize(width: 1920, height: 1080)
            case .r1_1: return CGSize(width: 1080, height: 1080)
            }
        }()
        
        let comp = try? await AVVideoComposition.videoComposition(with: asset) { req in
            var src = req.sourceImage.clampedToExtent()
            if cfg.mirror {
                src = src.transformed(by: CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -src.extent.width, y: 0))
            }
            src = applyFilter(src, style: cfg.filter)
            
            let t = CMTimeGetSeconds(req.compositionTime)
            let progress = min(1.0, max(0.0, t / durSec))
            let animScale: CGFloat = {
                switch cfg.anim {
                case .none: return 1.0
                case .popIn: return t < 0.4 ? CGFloat(0.6 + 0.4 * (t / 0.4)) : 1.0
                case .popOut: return (durSec - t) < 0.4 ? CGFloat(0.6 + 0.4 * ((durSec - t) / 0.4)) : 1.0
                case .zoom: return CGFloat(1.0 + 0.15 * progress)
                }
            }()
            
            let fitScale = min(targetSize.width / baseW, targetSize.height / baseH) * animScale
            let fgW = baseW * fitScale, fgH = baseH * fitScale
            let fg = src.cropped(to: CGRect(x: 0, y: 0, width: baseW, height: baseH))
                .transformed(by: CGAffineTransform(scaleX: fitScale, y: fitScale)
                    .translatedBy(x: (targetSize.width - fgW) / (2 * fitScale), y: (targetSize.height - fgH) / (2 * fitScale)))
            
            var output = fg
            if cfg.ratio != .original && cfg.blurBg {
                let bgScale = max(targetSize.width / baseW, targetSize.height / baseH) * 1.1
                let bg = src.applyingGaussianBlur(sigma: 28)
                    .transformed(by: CGAffineTransform(scaleX: bgScale, y: bgScale))
                    .cropped(to: CGRect(origin: .zero, size: targetSize))
                output = fg.composited(over: bg)
            }
            
            if !cfg.watermark.isEmpty, let wm = renderTextImage(cfg.watermark, canvas: targetSize) {
                output = wm.composited(over: output)
            }
            req.finish(with: output.cropped(to: CGRect(origin: .zero, size: targetSize)), context: ctx)
        }
        
        guard let rawComp = comp, let mutableComp = rawComp.mutableCopy() as? AVMutableVideoComposition else { return comp }
        mutableComp.renderSize = targetSize
        return mutableComp
    }
    
    private static func applyFilter(_ img: CIImage, style: VideoFilterStyle) -> CIImage {
        switch style {
        case .none: return img
        case .vivid: return img.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.35, kCIInputContrastKey: 1.1])
        case .vintage: return img.applyingFilter("CIPhotoEffectInstant")
        case .mono: return img.applyingFilter("CIPhotoEffectNoir")
        }
    }
    
    private static func renderTextImage(_ text: String, canvas: CGSize) -> CIImage? {
        let renderer = UIGraphicsImageRenderer(size: canvas)
        let uiImg = renderer.image { _ in
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: max(28, canvas.width * 0.036), weight: .bold),
                .foregroundColor: UIColor.white.withAlphaComponent(0.9),
                .shadow: {
                    let s = NSShadow()
                    s.shadowBlurRadius = 6
                    s.shadowColor = UIColor.black.withAlphaComponent(0.7)
                    return s
                }()
            ]
            let size = (text as NSString).size(withAttributes: attrs)
            (text as NSString).draw(at: CGPoint(x: (canvas.width - size.width) / 2, y: canvas.height - size.height - 48), withAttributes: attrs)
        }
        return CIImage(image: uiImg)
    }

    // ✅ 重寫 exportFinal：返回 String?（PHAsset localIdentifier），配合剪片頁送入壓縮器
    static func exportFinal(comp: AVMutableComposition, videoComp: AVVideoComposition?, date: Date?) async -> String? {
        guard let session = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetHighestQuality) else { return nil }
        let outURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        session.outputURL = outURL
        session.outputFileType = .mp4
        session.videoComposition = videoComp
        await session.export()
        
        guard session.status == .completed else {
            try? FileManager.default.removeItem(at: outURL)
            return nil
        }
        
        // 寫入相簿，保留原日期，拿回 localIdentifier
        var assetLocalId: String?
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let req = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: outURL)
                req?.creationDate = date
                assetLocalId = req?.placeholderForCreatedAsset?.localIdentifier
            }
        } catch {
            try? FileManager.default.removeItem(at: outURL)
            return nil
        }
        
        try? FileManager.default.removeItem(at: outURL)
        return assetLocalId
    }
    
    static func mergeWithTransition(items: [MediaItem], fadeBlack: Bool) async -> String? {
        let comp = AVMutableComposition()
        guard let compV = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { return nil }
        let compA = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        var cursor: CMTime = .zero
        
        for item in items where item.isVideo {
            guard let src = await VideoEditorEngine.loadAVAsset(for: item.asset),
                  let dur = try? await src.load(.duration),
                  let vTrack = try? await src.loadTracks(withMediaType: .video).first else { continue }
            
            let range = CMTimeRange(start: .zero, duration: dur)
            try? compV.insertTimeRange(range, of: vTrack, at: cursor)
            if cursor == .zero, let pref = try? await vTrack.load(.preferredTransform) {
                compV.preferredTransform = pref
            }
            if let aTrack = try? await src.loadTracks(withMediaType: .audio).first {
                try? compA?.insertTimeRange(range, of: aTrack, at: cursor)
            }
            cursor = CMTimeAdd(cursor, dur)
            if fadeBlack {
                cursor = CMTimeAdd(cursor, CMTime(seconds: 0.4, preferredTimescale: 600))
            }
        }
        guard cursor > .zero else { return nil }
        return await exportFinal(comp: comp, videoComp: nil, date: Date())
    }
}