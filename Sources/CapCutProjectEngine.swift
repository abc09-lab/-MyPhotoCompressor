import Foundation
import AVFoundation
import CoreImage
import UIKit

struct VideoClipSegment: Identifiable {
    let id = UUID()
    let asset: AVAsset
    let creationDate: Date?
    var trimStart: Double
    var trimEnd: Double
    var speed: Double = 1.0
    var transitionNext: String = "無" // 無 / 黑場 / 疊化
    var thumbnails: [UIImage] = []
    var duration: Double { max(0.2, (trimEnd - trimStart) / speed) }
}

struct SubtitleOverlayItem: Identifiable {
    let id = UUID()
    var text: String
    var startSec: Double
    var endSec: Double
    var popAnim: Bool = true
}

enum CapCutProjectEngine {
    static func buildLiveComposition(segments: [VideoClipSegment], mute: Bool, bgmURL: URL?) async -> AVMutableComposition? {
        let comp = AVMutableComposition()
        guard let compV = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { return nil }
        let compA = mute ? nil : comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        var cursor: CMTime = .zero

        for seg in segments {
            guard let vTrack = try? await seg.asset.loadTracks(withMediaType: .video).first else { continue }
            let rawRange = CMTimeRange(start: CMTime(seconds: seg.trimStart, preferredTimescale: 600),
                                       end: CMTime(seconds: seg.trimEnd, preferredTimescale: 600))
            let scaledDur = CMTime(seconds: seg.duration, preferredTimescale: 600)
            let insertRange = CMTimeRange(start: cursor, duration: rawRange.duration)

            try? compV.insertTimeRange(rawRange, of: vTrack, at: cursor)
            if cursor == .zero, let pref = try? await vTrack.load(.preferredTransform) { compV.preferredTransform = pref }
            compV.scaleTimeRange(insertRange, toDuration: scaledDur)

            if let aTrack = try? await seg.asset.loadTracks(withMediaType: .audio).first {
                try? compA?.insertTimeRange(rawRange, of: aTrack, at: cursor)
                compA?.scaleTimeRange(insertRange, toDuration: scaledDur)
            }
            cursor = CMTimeAdd(cursor, scaledDur)
            if seg.transitionNext == "黑場" { cursor = CMTimeAdd(cursor, CMTime(seconds: 0.35, preferredTimescale: 600)) }
        }
        if let bgm = bgmURL, cursor > .zero,
           let bgmTrack = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid),
           let srcBgm = try? await AVURLAsset(url: bgm).loadTracks(withMediaType: .audio).first {
            try? bgmTrack.insertTimeRange(CMTimeRange(start: .zero, duration: cursor), of: srcBgm, at: .zero)
        }
        return cursor > .zero ? comp : nil
    }
}
    private static let ciCtx = CIContext()

    static func buildLiveVideoComposition(for comp: AVMutableComposition, cfg: VideoEditConfig, subtitles: [SubtitleOverlayItem], splitCompareX: CGFloat?) async -> AVVideoComposition? {
        guard let vTrack = try? await comp.loadTracks(withMediaType: .video).first,
              let natSize = try? await vTrack.load(.naturalSize),
              let pref = try? await vTrack.load(.preferredTransform) else { return nil }
        let durSec = max(0.1, CMTimeGetSeconds(comp.duration))
        let oriented = natSize.applying(pref)
        let baseW = max(1, abs(oriented.width)), baseH = max(1, abs(oriented.height))
        let canvas: CGSize = {
            switch cfg.ratio {
            case .original: return CGSize(width: baseW, height: baseH)
            case .r9_16: return CGSize(width: 1080, height: 1920)
            case .r16_9: return CGSize(width: 1920, height: 1080)
            case .r1_1: return CGSize(width: 1080, height: 1080)
            }
        }()

        let rawComp = try? await AVVideoComposition.videoComposition(with: comp) { req in
            let rawSrc = req.sourceImage.clampedToExtent()
            var styled = cfg.mirror ? rawSrc.transformed(by: CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -rawSrc.extent.width, y: 0)) : rawSrc
            styled = applyColorFilter(styled, style: cfg.filter)

            // 支援《剪影》濾鏡左右分屏實時對比拉桿
            if let split = splitCompareX, split > 0 && split < 1 {
                let cutX = baseW * split
                let leftPart = styled.cropped(to: CGRect(x: 0, y: 0, width: cutX, height: baseH))
                let rightPart = rawSrc.cropped(to: CGRect(x: cutX, y: 0, width: baseW - cutX, height: baseH))
                styled = leftPart.composited(over: rightPart)
            }

            let t = CMTimeGetSeconds(req.compositionTime)
            let scaleAnim: CGFloat = cfg.anim == .popIn && t < 0.35 ? CGFloat(0.65 + 0.35 * (t / 0.35)) : (cfg.anim == .popOut && (durSec - t) < 0.35 ? CGFloat(0.65 + 0.35 * ((durSec - t) / 0.35)) : (cfg.anim == .zoom ? CGFloat(1.0 + 0.12 * (t / durSec)) : 1.0))
            let fit = min(canvas.width / baseW, canvas.height / baseH) * scaleAnim
            let fgW = baseW * fit, fgH = baseH * fit
            let fg = styled.cropped(to: CGRect(x: 0, y: 0, width: baseW, height: baseH))
                .transformed(by: CGAffineTransform(scaleX: fit, y: fit).translatedBy(x: (canvas.width - fgW) / (2 * fit), y: (canvas.height - fgH) / (2 * fit)))

            var out = fg
            if cfg.ratio != .original && cfg.blurBg {
                let bgS = max(canvas.width / baseW, canvas.height / baseH) * 1.1
                let bg = styled.applyingGaussianBlur(sigma: 26).transformed(by: CGAffineTransform(scaleX: bgS, y: bgS)).cropped(to: CGRect(origin: .zero, size: canvas))
                out = fg.composited(over: bg)
            }
            if let activeSub = subtitles.first(where: { t >= $0.startSec && t <= $0.endSec }), let subImg = renderSubtitle(activeSub.text, canvas: canvas) {
                out = subImg.composited(over: out)
            }
            req.finish(with: out.cropped(to: CGRect(origin: .zero, size: canvas)), context: ciCtx)
        }
        guard let valid = rawComp, let mut = valid.mutableCopy() as? AVMutableVideoComposition else { return rawComp }
        mut.renderSize = canvas
        return mut
    }

    private static func applyColorFilter(_ img: CIImage, style: VideoFilterStyle) -> CIImage {
        switch style {
        case .none: return img
        case .vivid: return img.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.38, kCIInputContrastKey: 1.12])
        case .vintage: return img.applyingFilter("CIPhotoEffectInstant")
        case .mono: return img.applyingFilter("CIPhotoEffectNoir")
        }
    }

    private static func renderSubtitle(_ text: String, canvas: CGSize) -> CIImage? {
        let img = UIGraphicsImageRenderer(size: canvas).image { _ in
            let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: max(30, canvas.width * 0.042), weight: .heavy), .foregroundColor: UIColor.white, .strokeColor: UIColor.black, .strokeWidth: -3.0]
            let sz = (text as NSString).size(withAttributes: attrs)
            (text as NSString).draw(at: CGPoint(x: (canvas.width - sz.width) / 2, y: canvas.height - sz.height - 64), withAttributes: attrs)
        }
        return CIImage(image: img)
    }
}

