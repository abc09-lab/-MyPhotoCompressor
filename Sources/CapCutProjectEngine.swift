import Foundation
import AVFoundation
import CoreImage
import UIKit
enum ClipTransitionType: String, CaseIterable, Codable {
    case none = "無", dissolve = "疊化", black = "黑場", popIn = "彈入", popOut = "彈出"
}
enum SubtitleColorOption: String, CaseIterable, Codable {
    case white = "白字", yellow = "黃字", red = "紅字", cyan = "青字"
    var uiColor: UIColor {
        switch self {
        case .white: return .white
        case .yellow: return .systemYellow
        case .red: return .systemRed
        case .cyan: return .cyan
        }
    }
}
struct SubtitleOverlayItem: Identifiable, Codable {
    let id = UUID()
    var text: String
    var startSec: Double
    var endSec: Double
    var fontSize: CGFloat = 38
    var color: SubtitleColorOption = .white
    var posX: CGFloat = 0.5
    var posY: CGFloat = 0.85
}
// MARK: BatchB 局部馬賽克模型
struct MosaicOverlayItem: Identifiable, Codable {
    var id = UUID()
    var startSec: Double
    var endSec: Double
    var posX: CGFloat = 0.5
    var posY: CGFloat = 0.5
    var widthRatio: CGFloat = 0.28
    var heightRatio: CGFloat = 0.16
    var pixelScale: CGFloat = 24
}
struct VideoClipSegment: Identifiable {
    var id = UUID()
    let phAssetLocalId: String
    let asset: AVAsset
    let creationDate: Date?
    var maxAssetDuration: Double = 60.0
    var trimStart: Double
    var trimEnd: Double
    var speed: Double = 1.0
    var filter: VideoFilterStyle = .none
    var filterIntensity: Double = 1.0
    var mirror: Bool = false
    var transitionNext: ClipTransitionType = .none
    var thumbnails: [UIImage] = []
    var duration: Double { max(0.2, (trimEnd - trimStart) / speed) }
}
struct AudioTrackItem: Identifiable {
    let id = UUID()
    let name: String
    let url: URL
    let sandboxFileName: String
    var startSec: Double
    var durationSec: Double
    var volume: Float = 1.0
    var fadeInSec: Double = 0.0
    var fadeOutSec: Double = 0.0
}
struct EditorSnapshot {
    let segments: [VideoClipSegment]
    let subtitles: [SubtitleOverlayItem]
    let audioTracks: [AudioTrackItem]
    let mosaics: [MosaicOverlayItem]
}
enum CapCutProjectEngine {
    private static let ciCtx = CIContext(options: [.useSoftwareRenderer: false])
    
    struct SegmentWindow {
        let seg: VideoClipSegment
        let trackID: CMPersistentTrackID
        let startSec: Double
        let endSec: Double
        let isDissolveIn: Bool
    }
    
    static func buildComposition(segments: [VideoClipSegment], muteOriginal: Bool, originalVol: Float, audioTracks: [AudioTrackItem]) async throws -> (AVMutableComposition, AVAudioMix?, [SegmentWindow]) {
        let comp = AVMutableComposition()
        guard let mainVideoTrack = comp.addMutableTrack(withMediaType: .video, preferredTrackID: 1) else {
            throw NSError(domain: "CapCutProjectEngine", code: -1, userInfo: [NSLocalizedDescriptionKey: "無法建立主視頻軌"])
        }
        let mainAudioTrack = muteOriginal ? nil : comp.addMutableTrack(withMediaType: .audio, preferredTrackID: 2)
        var audioParams: [AVMutableAudioMixInputParameters] = []
        var trackRamps: [CMPersistentTrackID: [(CMTimeRange, Float, Float)]] = [:]
        var windows: [SegmentWindow] = []
        var cursor: CMTime = .zero
        var totalEnd: CMTime = .zero
        
        for (idx, seg) in segments.enumerated() {
            guard let vTrack = try await seg.asset.loadTracks(withMediaType: .video).first else {
                throw NSError(domain: "CapCutProjectEngine", code: -2, userInfo: [NSLocalizedDescriptionKey: "片段讀取視頻軌失敗"])
            }
            let prevTrans = idx > 0 ? segments[idx - 1].transitionNext : .none
            let overlapSec = (prevTrans == .dissolve && seg.duration > 0.7) ? 0.5 : 0.0
            let isDissolveIn = overlapSec > 0
            if overlapSec > 0 { cursor = CMTimeSubtract(cursor, CMTime(seconds: overlapSec, preferredTimescale: 600)) }
            
            let rawRange = CMTimeRange(start: CMTime(seconds: seg.trimStart, preferredTimescale: 600), end: CMTime(seconds: seg.trimEnd, preferredTimescale: 600))
            let scaledDur = CMTime(seconds: seg.duration, preferredTimescale: 600)
            let insertRange = CMTimeRange(start: cursor, duration: rawRange.duration)
            
            try mainVideoTrack.insertTimeRange(rawRange, of: vTrack, at: cursor)
            if idx == 0 {
                let pref = try await vTrack.load(.preferredTransform)
                mainVideoTrack.preferredTransform = pref
            }
            try mainVideoTrack.scaleTimeRange(insertRange, toDuration: scaledDur)
            
            if let aTrk = mainAudioTrack, let srcAudio = try await seg.asset.loadTracks(withMediaType: .audio).first {
                try aTrk.insertTimeRange(rawRange, of: srcAudio, at: cursor)
                try aTrk.scaleTimeRange(insertRange, toDuration: scaledDur)
                if isDissolveIn {
                    let rampRange = CMTimeRange(start: cursor, duration: CMTime(seconds: overlapSec, preferredTimescale: 600))
                    trackRamps[aTrk.trackID, default: []].append((rampRange, originalVol, 0))
                }
            }
            
            let sSec = CMTimeGetSeconds(cursor)
            cursor = CMTimeAdd(cursor, scaledDur)
            windows.append(SegmentWindow(seg: seg, trackID: mainVideoTrack.trackID, startSec: sSec, endSec: CMTimeGetSeconds(cursor), isDissolveIn: isDissolveIn))
            
            if seg.transitionNext == .black {
                let blackRange = CMTimeRange(start: cursor, duration: CMTime(seconds: 0.35, preferredTimescale: 600))
                if let aTrk = mainAudioTrack {
                    trackRamps[aTrk.trackID, default: []].append((blackRange, 0, 0))
                }
                cursor = CMTimeAdd(cursor, CMTime(seconds: 0.35, preferredTimescale: 600))
            }
            totalEnd = max(totalEnd, cursor)
        }
        
        if let aTrk = mainAudioTrack {
            let p = AVMutableAudioMixInputParameters(track: aTrk)
            p.setVolume(originalVol, at: .zero)
            for (r, sVol, eVol) in trackRamps[aTrk.trackID] ?? [] {
                p.setVolumeRamp(fromStartVolume: sVol, toEndVolume: eVol, timeRange: r)
                if eVol == 0 { p.setVolume(originalVol, at: CMTimeAdd(r.start, r.duration)) }
            }
            audioParams.append(p)
        }
        
        for item in audioTracks {
            let avAudio = AVURLAsset(url: item.url)
            guard let srcTrack = try await avAudio.loadTracks(withMediaType: .audio).first else { continue }
            let dur = try await avAudio.load(.duration)
            guard let track = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { continue }
            
            let playDur = min(CMTimeGetSeconds(dur), min(max(0.2, CMTimeGetSeconds(totalEnd) - item.startSec), item.durationSec))
            let insertCM = CMTime(seconds: item.startSec, preferredTimescale: 600)
            try track.insertTimeRange(CMTimeRange(start: .zero, duration: CMTime(seconds: playDur, preferredTimescale: 600)), of: srcTrack, at: insertCM)
            
            let p = AVMutableAudioMixInputParameters(track: track)
            p.setVolume(item.volume, at: insertCM)
            if item.fadeInSec > 0.01 {
                let fadeInR = CMTimeRange(start: insertCM, duration: CMTime(seconds: item.fadeInSec, preferredTimescale: 600))
                p.setVolumeRamp(fromStartVolume: 0, toEndVolume: item.volume, timeRange: fadeInR)
            }
            if item.fadeOutSec > 0.01 {
                let fadeOutStart = CMTimeAdd(insertCM, CMTime(seconds: playDur - item.fadeOutSec, preferredTimescale: 600))
                let fadeOutR = CMTimeRange(start: fadeOutStart, duration: CMTime(seconds: item.fadeOutSec, preferredTimescale: 600))
                p.setVolumeRamp(fromStartVolume: item.volume, toEndVolume: 0, timeRange: fadeOutR)
            }
            audioParams.append(p)
        }
        
        let mix = AVMutableAudioMix()
        mix.inputParameters = audioParams
        
        guard totalEnd > .zero else {
            throw NSError(domain: "CapCutEngine", code: 2, userInfo: [NSLocalizedDescriptionKey: "無有效影片片段"])
        }
        return (comp, mix, windows)
    }
    
    static func buildUnifiedVideoComposition(for comp: AVMutableComposition, windows: [SegmentWindow], ratio: VideoAspectRatio, blurBg: Bool, subtitles: [SubtitleOverlayItem], mosaics: [MosaicOverlayItem] = [], splitCompareX: CGFloat?, isPreview: Bool) async throws -> AVVideoComposition {
        guard let vTrack = try await comp.loadTracks(withMediaType: .video).first else {
            throw NSError(domain: "CapCutProjectEngine", code: -3, userInfo: [NSLocalizedDescriptionKey: "讀取視頻軌元數據失敗"])
        }
        let natSize = try await vTrack.load(.naturalSize)
        let pref = try await vTrack.load(.preferredTransform)
        
        let oriented = natSize.applying(pref)
        let baseW = max(1, abs(oriented.width)), baseH = max(1, abs(oriented.height))
        var canvas: CGSize = {
            switch ratio {
            case .original: return CGSize(width: baseW, height: baseH)
            case .r9_16: return CGSize(width: 1080, height: 1920)
            case .r16_9: return CGSize(width: 1920, height: 1080)
            case .r1_1: return CGSize(width: 1080, height: 1080)
            }
        }()
        if isPreview {
            let maxPreviewSide: CGFloat = 960
            let scale = min(1.0, maxPreviewSide / max(canvas.width, canvas.height))
            canvas = CGSize(width: canvas.width * scale, height: canvas.height * scale)
        }
        
        let rawComp = try await AVVideoComposition.videoComposition(with: comp) { req in
            let t = CMTimeGetSeconds(req.compositionTime)
            let activeWins = windows.filter { t >= $0.startSec && t < $0.endSec }
            guard let topWin = activeWins.last else {
                var black = CIImage(color: .black).cropped(to: CGRect(origin: .zero, size: canvas))
                for mos in mosaics where t >= mos.startSec && t <= mos.endSec {
                    black = applyMosaic(mos, to: black, canvas: canvas)
                }
                if !isPreview {
                    for sub in subtitles where t >= sub.startSec && t <= sub.endSec {
                        if let sImg = renderSubtitle(sub, canvas: canvas) { black = sImg.composited(over: black) }
                    }
                }
                req.finish(with: black, context: ciCtx)
                return
            }
            var styled = processFrame(req.sourceImage, win: topWin, baseW: baseW, baseH: baseH)
            let localT = t - topWin.startSec
            let prevTrans = windows.firstIndex(where: { $0.seg.id == topWin.seg.id }).flatMap { $0 > 0 ? windows[$0 - 1].seg.transitionNext : nil } ?? .none
            if localT < 0.45 && (prevTrans == .popIn || prevTrans == .popOut || topWin.isDissolveIn) {
                let p = CGFloat(max(0, min(1, localT / 0.45)))
                if topWin.isDissolveIn {
                    styled = styled.applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x:0,y:0,z:0,w:p)])
                } else {
                    let sc = prevTrans == .popIn ? (0.65+0.35*p) : (1.35-0.35*p)
                    styled = styled.transformed(by:CGAffineTransform(translationX:baseW*(1-sc)/2,y:baseH*(1-sc)/2).scaledBy(x:sc,y:sc))
                }
            }
            if let split = splitCompareX, split>0, split<1 {
                let rawTop = req.sourceImage.clampedToExtent()
                let cutX = baseW * split
                styled = styled.cropped(to:CGRect(x:0,y:0,width:cutX,height:baseH)).composited(over:rawTop.cropped(to:CGRect(x:cutX,y:0,width:baseW-cutX,height:baseH)))
            }
            let fit = min(canvas.width/baseW, canvas.height/baseH)
            let fgW = baseW*fit, fgH = baseH*fit
            let fg = styled.cropped(to:CGRect(x:0,y:0,width:baseW,height:baseH)).transformed(by:CGAffineTransform(scaleX:fit,y:fit).translatedBy(x:(canvas.width-fgW)/(2*fit),y:(canvas.height-fgH)/(2*fit)))
            var out = fg
            if ratio != .original && blurBg {
                let bgS = max(canvas.width/baseW, canvas.height/baseH)*1.1
                let bg = styled.applyingGaussianBlur(sigma:26).transformed(by:CGAffineTransform(scaleX:bgS,y:bgS)).cropped(to:CGRect(origin:.zero,size:canvas))
                out = fg.composited(over:bg)
            }
            for mos in mosaics where t >= mos.startSec && t <= mos.endSec {
                out = applyMosaic(mos, to: out, canvas: canvas)
            }
            if !isPreview {
                for sub in subtitles where t >= sub.startSec && t <= sub.endSec {
                    if let subImg = renderSubtitle(sub, canvas:canvas) { out = subImg.composited(over:out) }
                }
            }
            req.finish(with:out.cropped(to:CGRect(origin:.zero,size:canvas)), context:ciCtx)
        }
        guard let mut = rawComp.mutableCopy() as? AVMutableVideoComposition else {
            throw NSError(domain:"CapCutProjectEngine",code:-4,userInfo:[NSLocalizedDescriptionKey:"複製VideoComposition失敗"])
        }
        mut.renderSize = canvas
        return mut
    }
    
    private static func processFrame(_ raw:CIImage, win:SegmentWindow, baseW:CGFloat, baseH:CGFloat) -> CIImage {
        var img = raw.clampedToExtent()
        if win.seg.mirror {
            img = img.transformed(by:CGAffineTransform(scaleX:-1,y:1).translatedBy(x:-img.extent.width,y:0))
        }
        let intensity = win.seg.filterIntensity
        switch win.seg.filter {
        case .none: return img
        case .vivid:
            let base = img.applyingFilter("CIColorControls", parameters:[kCIInputSaturationKey:1.38,kCIInputContrastKey:1.12])
            return base.applyingFilter("CIBlendWithMask", parameters:[kCIInputMaskImageKey:CIImage(color:CIColor(red:intensity,green:intensity,blue:intensity)).cropped(to:img.extent)])
        case .vintage:
            let base = img.applyingFilter("CIPhotoEffectInstant")
            return base.applyingFilter("CIBlendWithMask", parameters:[kCIInputMaskImageKey:CIImage(color:CIColor(red:intensity,green:intensity,blue:intensity)).cropped(to:img.extent)])
        case .mono:
            let base = img.applyingFilter("CIPhotoEffectNoir")
            return base.applyingFilter("CIBlendWithMask", parameters:[kCIInputMaskImageKey:CIImage(color:CIColor(red:intensity,green:intensity,blue:intensity)).cropped(to:img.extent)])
        }
    }
    
    private static func renderSubtitle(_ sub:SubtitleOverlayItem, canvas:CGSize) -> CIImage? {
        let img = UIGraphicsImageRenderer(size:canvas).image { _ in
            let scale = canvas.width / 390.0
            let attrs:[NSAttributedString.Key:Any] = [
                .font:UIFont.systemFont(ofSize:sub.fontSize*scale*0.55,weight:.heavy),
                .foregroundColor:sub.color.uiColor,
                .strokeColor:UIColor.black,
                .strokeWidth:-3.5
            ]
            let sz = (sub.text as NSString).size(withAttributes:attrs)
            let x = max(12,min(canvas.width-sz.width-12,canvas.width*sub.posX-sz.width/2))
            let y = max(12,min(canvas.height-sz.height-12,canvas.height*sub.posY-sz.height/2))
            (sub.text as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:attrs)
        }
        return CIImage(image:img)
    }
    
    private static func applyMosaic(_ mos: MosaicOverlayItem, to img: CIImage, canvas: CGSize) -> CIImage {
        let w = max(20, canvas.width * mos.widthRatio)
        let h = max(20, canvas.height * mos.heightRatio)
        let cx = canvas.width * mos.posX
        let cy = canvas.height * (1.0 - mos.posY)
        let rect = CGRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h).intersection(CGRect(origin: .zero, size: canvas))
        guard !rect.isEmpty else { return img }
        let scale = max(8, mos.pixelScale * (canvas.width / 390.0))
        let pixellated = img.clampedToExtent()
            .applyingFilter("CIPixellate", parameters: [kCIInputScaleKey: scale])
            .cropped(to: rect)
        return pixellated.composited(over: img)
    }
}
extension UIImpactFeedbackGenerator {
    static func tapticSnap() {
        let gen = UIImpactFeedbackGenerator(style:.light)
        gen.impactOccurred()
    }
}
extension Double {
    func fmtTimeString() -> String {
        let total = Int(self)
        let h = total / 3600
        let m = (total%3600)/60
        let sec = self.truncatingRemainder(dividingBy:60)
        return h>0 ? String(format:"%d:%02d:%04.1f",h,m,sec) : String(format:"%02d:%04.1f",m,sec)
    }
}
actor EditorTaskQueue {
    private var pendingTask: Task<Void,Never>?
    func enqueue(_ block:@escaping () async -> Void) {
        pendingTask?.cancel()
        pendingTask = Task { await block() }
    }
}