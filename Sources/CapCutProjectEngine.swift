import Foundation
import AVFoundation
import CoreImage
import UIKit

enum ClipTransitionType: String, CaseIterable {
    case none = "無", dissolve = "疊化", black = "黑場", popIn = "彈入", popOut = "彈出"
}

enum SubtitleColorOption: String, CaseIterable {
    case white = "白字", yellow = "黃字", red = "紅字", cyan = "青字"
    var uiColor: UIColor {
        switch self {
        case .white: return .white; case .yellow: return .systemYellow
        case .red: return .systemRed; case .cyan: return .cyan
        }
    }
}

struct VideoClipSegment: Identifiable {
    let id = UUID()
    let asset: AVAsset
    let creationDate: Date?
    var maxAssetDuration: Double = 60.0
    var trimStart: Double
    var trimEnd: Double
    var speed: Double = 1.0
    var filter: VideoFilterStyle = .none
    var mirror: Bool = false
    var transitionNext: ClipTransitionType = .none
    var thumbnails: [UIImage] = []
    var duration: Double { max(0.2, (trimEnd - trimStart) / speed) }
}

struct SubtitleOverlayItem: Identifiable {
    let id = UUID()
    var text: String
    var startSec: Double
    var endSec: Double
    var fontSize: CGFloat = 38
    var color: SubtitleColorOption = .white
    var posX: CGFloat = 0.5 // 0.0~1.0 畫面相對座標
    var posY: CGFloat = 0.85
}

struct AudioTrackItem: Identifiable {
    let id = UUID()
    let name: String
    let url: URL
    var startSec: Double
    var durationSec: Double
    var volume: Float = 1.0
}

struct EditorSnapshot {
    let segments: [VideoClipSegment]
    let subtitles: [SubtitleOverlayItem]
    let audioTracks: [AudioTrackItem]
}
enum CapCutProjectEngine {
    private static let ciCtx = CIContext()

    struct SegmentWindow {
        let seg: VideoClipSegment
        let trackID: CMPersistentTrackID
        let startSec: Double
        let endSec: Double
        let isDissolveIn: Bool
    }

    static func buildComposition(segments: [VideoClipSegment], muteOriginal: Bool, originalVol: Float, audioTracks: [AudioTrackItem]) async -> (AVMutableComposition, AVAudioMix?, [SegmentWindow])? {
        let comp = AVMutableComposition()
        guard let trackA = comp.addMutableTrack(withMediaType: .video, preferredTrackID: 1),
              let trackB = comp.addMutableTrack(withMediaType: .video, preferredTrackID: 2) else { return nil }
        let vTracks = [trackA, trackB]
        let aTracks = muteOriginal ? [] : [comp.addMutableTrack(withMediaType: .audio, preferredTrackID: 3), comp.addMutableTrack(withMediaType: .audio, preferredTrackID: 4)].compactMap { $0 }
        var audioParams: [AVMutableAudioMixInputParameters] = []
        var trackRamps: [CMPersistentTrackID: [(CMTimeRange, Float, Float)]] = [:]
        var windows: [SegmentWindow] = []
        var cursor: CMTime = .zero
        var totalEnd: CMTime = .zero

        for (idx, seg) in segments.enumerated() {
            guard let vTrack = try? await seg.asset.loadTracks(withMediaType: .video).first else { continue }
            let targetV = vTracks[idx % 2]
            let prevTrans = idx > 0 ? segments[idx - 1].transitionNext : .none
            let overlap = (prevTrans == .dissolve && seg.duration > 0.7) ? 0.5 : 0.0
            if overlap > 0 { cursor = CMTimeSubtract(cursor, CMTime(seconds: overlap, preferredTimescale: 600)) }

            let rawRange = CMTimeRange(start: CMTime(seconds: seg.trimStart, preferredTimescale: 600), end: CMTime(seconds: seg.trimEnd, preferredTimescale: 600))
            let scaledDur = CMTime(seconds: seg.duration, preferredTimescale: 600)
            let insertRange = CMTimeRange(start: cursor, duration: rawRange.duration)

            try? targetV.insertTimeRange(rawRange, of: vTrack, at: cursor)
            if idx == 0, let pref = try? await vTrack.load(.preferredTransform) { trackA.preferredTransform = pref; trackB.preferredTransform = pref }
            targetV.scaleTimeRange(insertRange, toDuration: scaledDur)

            if aTracks.count == 2, let aTrack = try? await seg.asset.loadTracks(withMediaType: .audio).first {
                let targetA = aTracks[idx % 2]
                try? targetA.insertTimeRange(rawRange, of: aTrack, at: cursor)
                targetA.scaleTimeRange(insertRange, toDuration: scaledDur)
                if overlap > 0 {
                    let prevA = aTracks[(idx - 1) % 2]
                    let rampRange = CMTimeRange(start: cursor, duration: CMTime(seconds: overlap, preferredTimescale: 600))
                    trackRamps[prevA.trackID, default: []].append((rampRange, originalVol, 0))
                    trackRamps[targetA.trackID, default: []].append((rampRange, 0, originalVol))
                }
            }
            let sSec = CMTimeGetSeconds(cursor)
            cursor = CMTimeAdd(cursor, scaledDur)
            windows.append(SegmentWindow(seg: seg, trackID: targetV.trackID, startSec: sSec, endSec: CMTimeGetSeconds(cursor), isDissolveIn: overlap > 0))
            let sSec = CMTimeGetSeconds(cursor)
            cursor = CMTimeAdd(cursor, scaledDur)
            let eSec = CMTimeGetSeconds(cursor)
            windows.append(SegmentWindow(seg: seg, trackID: targetV.trackID, startSec: sSec, endSec: eSec, isDissolveIn: overlap > 0))
            if seg.transitionNext == .black {
                let blackRange = CMTimeRange(start: cursor, duration: CMTime(seconds: 0.35, preferredTimescale: 600))
                for trk in aTracks { trackRamps[trk.trackID, default: []].append((blackRange, 0, 0)) }
                cursor = CMTimeAdd(cursor, CMTime(seconds: 0.35, preferredTimescale: 600))
            }
            totalEnd = max(totalEnd, cursor)
        }

        for aTrk in aTracks {
            let p = AVMutableAudioMixInputParameters(track: aTrk); p.setVolume(originalVol, at: .zero)
            for (r, sVol, eVol) in trackRamps[aTrk.trackID] ?? [] {
                p.setVolumeRamp(fromStartVolume: sVol, toEndVolume: eVol, timeRange: r)
                if eVol == 0 { p.setVolume(originalVol, at: CMTimeAdd(r.start, r.duration)) }
            }
            audioParams.append(p)
        }
        for item in audioTracks {
            let avAudio = AVURLAsset(url: item.url)
            guard let srcTrack = try? await avAudio.loadTracks(withMediaType: .audio).first, let dur = try? await avAudio.load(.duration),
                  let track = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { continue }
            let playDur = min(CMTimeGetSeconds(dur), min(max(0.2, CMTimeGetSeconds(totalEnd) - item.startSec), item.durationSec))
            try? track.insertTimeRange(CMTimeRange(start: .zero, duration: CMTime(seconds: playDur, preferredTimescale: 600)), of: srcTrack, at: CMTime(seconds: item.startSec, preferredTimescale: 600))
            let p = AVMutableAudioMixInputParameters(track: track); p.setVolume(item.volume, at: .zero); audioParams.append(p)
        }
        let mix = AVMutableAudioMix(); mix.inputParameters = audioParams
        return totalEnd > .zero ? (comp, mix, windows) : nil
    }
    static func buildUnifiedVideoComposition(for comp: AVMutableComposition, windows: [SegmentWindow], ratio: VideoAspectRatio, blurBg: Bool, subtitles: [SubtitleOverlayItem], splitCompareX: CGFloat?) async -> AVVideoComposition? {
        guard let vTrack = try? await comp.loadTracks(withMediaType: .video).first,
              let natSize = try? await vTrack.load(.naturalSize),
              let pref = try? await vTrack.load(.preferredTransform) else { return nil }
        let oriented = natSize.applying(pref)
        let baseW = max(1, abs(oriented.width)), baseH = max(1, abs(oriented.height))
        let canvas: CGSize = {
            switch ratio {
            case .original: return CGSize(width: baseW, height: baseH)
            case .r9_16: return CGSize(width: 1080, height: 1920)
            case .r16_9: return CGSize(width: 1920, height: 1080)
            case .r1_1: return CGSize(width: 1080, height: 1080)
            }
        }()

        let rawComp = try? await AVVideoComposition.videoComposition(with: comp) { req in
            let t = CMTimeGetSeconds(req.compositionTime)
            let activeWins = windows.filter { t >= $0.startSec && t < $0.endSec }

            // 1. 黑場空白區直接輸出純黑畫面（解決黑場錯位問題）
            guard let topWin = activeWins.last else {
                var black = CIImage(color: .black).cropped(to: CGRect(origin: .zero, size: canvas))
                for sub in subtitles where t >= sub.startSec && t <= sub.endSec {
                    if let sImg = renderSubtitle(sub, canvas: canvas) { black = sImg.composited(over: black) }
                }
                req.finish(with: black, context: ciCtx); return
            }

            // 2. 雙軌交疊區：同時合成前段淡出（prevWin）＋後段淡入（topWin）
            var styled = processFrame(req.sourceImage(byTrackID: topWin.trackID), win: topWin, baseW: baseW, baseH: baseH)
            if activeWins.count >= 2, let prevWin = activeWins.first, topWin.isDissolveIn {
                let p = CGFloat(max(0, min(1, (t - topWin.startSec) / 0.5)))
                let prevStyled = processFrame(req.sourceImage(byTrackID: prevWin.trackID), win: prevWin, baseW: baseW, baseH: baseH)
                let fgAlpha = styled.applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: p)])
                styled = fgAlpha.composited(over: prevStyled)
            } else {
                let localT = t - topWin.startSec
                let prevTrans = windows.firstIndex(where: { $0.seg.id == topWin.seg.id }).flatMap { $0 > 0 ? windows[$0 - 1].seg.transitionNext : nil } ?? .none
                if localT < 0.45 && (prevTrans == .popIn || prevTrans == .popOut) {
                    let p = CGFloat(max(0, min(1, localT / 0.45)))
                    let sc = prevTrans == .popIn ? (0.65 + 0.35 * p) : (1.35 - 0.35 * p)
                    styled = styled.transformed(by: CGAffineTransform(translationX: baseW * (1 - sc) / 2, y: baseH * (1 - sc) / 2).scaledBy(x: sc, y: sc))
                }
            }

            if let split = splitCompareX, split > 0 && split < 1 {
                let rawTop = req.sourceImage(byTrackID: topWin.trackID).clampedToExtent()
                let cutX = baseW * split
                styled = styled.cropped(to: CGRect(x: 0, y: 0, width: cutX, height: baseH)).composited(over: rawTop.cropped(to: CGRect(x: cutX, y: 0, width: baseW - cutX, height: baseH)))
            }

            let fit = min(canvas.width / baseW, canvas.height / baseH)
            let fgW = baseW * fit, fgH = baseH * fit
            let fg = styled.cropped(to: CGRect(x: 0, y: 0, width: baseW, height: baseH))
                .transformed(by: CGAffineTransform(scaleX: fit, y: fit).translatedBy(x: (canvas.width - fgW) / (2 * fit), y: (canvas.height - fgH) / (2 * fit)))
            var out = fg
            if ratio != .original && blurBg {
                let bgS = max(canvas.width / baseW, canvas.height / baseH) * 1.1
                let bg = styled.applyingGaussianBlur(sigma: 26).transformed(by: CGAffineTransform(scaleX: bgS, y: bgS)).cropped(to: CGRect(origin: .zero, size: canvas))
                out = fg.composited(over: bg)
            }
            for sub in subtitles where t >= sub.startSec && t <= sub.endSec {
                if let subImg = renderSubtitle(sub, canvas: canvas) { out = subImg.composited(over: out) }
            }
            req.finish(with: out.cropped(to: CGRect(origin: .zero, size: canvas)), context: ciCtx)
        }
        guard let valid = rawComp, let mut = valid.mutableCopy() as? AVMutableVideoComposition else { return rawComp }
        mut.renderSize = canvas; return mut
    }

    private static func processFrame(_ raw: CIImage, win: SegmentWindow, baseW: CGFloat, baseH: CGFloat) -> CIImage {
        var img = raw.clampedToExtent()
        if win.seg.mirror { img = img.transformed(by: CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -img.extent.width, y: 0)) }
        switch win.seg.filter {
        case .none: return img
        case .vivid: return img.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.38, kCIInputContrastKey: 1.12])
        case .vintage: return img.applyingFilter("CIPhotoEffectInstant")
        case .mono: return img.applyingFilter("CIPhotoEffectNoir")
        }
    }

    private static func renderSubtitle(_ sub: SubtitleOverlayItem, canvas: CGSize) -> CIImage? {
        let img = UIGraphicsImageRenderer(size: canvas).image { _ in
            let scale = canvas.width / 390.0
            let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: sub.fontSize * scale * 0.55, weight: .heavy), .foregroundColor: sub.color.uiColor, .strokeColor: UIColor.black, .strokeWidth: -3.5]
            let sz = (sub.text as NSString).size(withAttributes: attrs)
            let x = max(12, min(canvas.width - sz.width - 12, canvas.width * sub.posX - sz.width / 2))
            let y = max(12, min(canvas.height - sz.height - 12, canvas.height * sub.posY - sz.height / 2))
            (sub.text as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: attrs)
        }
        return CIImage(image: img)
    }
}
