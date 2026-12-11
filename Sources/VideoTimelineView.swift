import SwiftUI

struct CapCutTimelineView: View {
    @Binding var segments: [VideoClipSegment]
    @Binding var subtitles: [SubtitleOverlayItem]
    @Binding var audioTracks: [AudioTrackItem]
    let totalDuration: Double
    @Binding var currentTime: Double
    @Binding var selectedSegIdx: Int
    @Binding var selectedSubID: UUID?
    @Binding var selectedAudioID: UUID?
    @Binding var zoomScale: CGFloat
    let onSelectTransition: (Int, ClipTransitionType) -> Void
    let onScrub: (Double) -> Void
    let onCommitEditLive: () -> Void
    let onCommitEditEnd: () -> Void
    
    @State private var scrollOffsetX: CGFloat = 0
    @State private var showDragTimeTip: Bool = false
    @State private var dragTipSec: Double = 0
    @State private var baseZoom: CGFloat = 1.0
    @State private var dragInitialDouble: Double?
    @State private var showGuideLine: Bool = false
    @State private var guideLineX: CGFloat = 0
    
    private var pxPerSec: CGFloat { 42 * zoomScale }
    private let snapThresholdSec: Double = 0.12
    private let autoScrollEdge: CGFloat = 60
    private let autoScrollSpeed: CGFloat = 2.5
    
    // ✅ 抽出 helper，解決編譯類型檢查超時
    @ViewBuilder
    private func thumbnailStrip(for seg: VideoClipSegment, totalWidth: CGFloat) -> some View {
        if seg.thumbnails.isEmpty {
            Color.gray.opacity(0.35)
        } else {
            HStack(spacing:0) {
                ForEach(0..<seg.thumbnails.count,id:\.self) {i in
                    Image(uiImage:seg.thumbnails[i])
                        .resizable()
                        .scaledToFill()
                        .frame(width:totalWidth/CGFloat(seg.thumbnails.count),height:42)
                        .clipped()
                }
            }
        }
    }
    
    var body: some View {
        let dur = max(0.2, totalDuration)
        let contentW = max(320, CGFloat(dur) * pxPerSec + 40)
        let playheadX = CGFloat(min(1, max(0, currentTime / dur))) * (contentW - 40)
        let tickStep = dur > 120 ? 10 : (dur > 40 ? 5 : 2)
        
        ScrollView(.horizontal, showsIndicators: true) {
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing:0) {
                        ForEach(0...Int(dur/Double(tickStep)), id:\.self) { step in
                            Text("\(step*tickStep)s")
                                .font(.system(size:9,design:.monospaced))
                                .foregroundColor(.gray)
                                .frame(width:pxPerSec*CGFloat(tickStep),alignment:.leading)
                        }
                    }.frame(height:12)
                    
                    HStack(spacing:0) {
                        ForEach(Array($segments.enumerated()),id:\.element.id) { idx,$seg in
                            let segW = CGFloat(seg.duration)*pxPerSec
                            let isSel = selectedSegIdx == idx
                            ZStack(alignment:.trailing) {
                                HStack(spacing:0) {
                                    if isSel {
                                        Color.yellow.overlay(Text("⟷").font(.caption2).foregroundColor(.black))
                                            .frame(width:12,height:42)
                                            .highPriorityGesture(DragGesture(minimumDistance:0)
                                                .onChanged{v in
                                                    if dragInitialDouble == nil { dragInitialDouble = seg.trimStart }
                                                    showDragTimeTip=true; showGuideLine=true
                                                    let delta = Double(v.translation.width)/Double(pxPerSec)*seg.speed
                                                    seg.trimStart = max(0, min(seg.trimEnd-0.3, dragInitialDouble!+delta))
                                                    dragTipSec=seg.trimStart; guideLineX=CGFloat(dragTipSec)*pxPerSec
                                                    onCommitEditLive()
                                                }
                                                .onEnded{_ in dragInitialDouble=nil; showDragTimeTip=false; showGuideLine=false; onCommitEditEnd() })
                                    }
                                    
                                    thumbnailStrip(for: seg, totalWidth: segW)
                                        .frame(maxWidth:.infinity,maxHeight:.infinity)
                                        .contentShape(Rectangle())
                                        .onTapGesture{ selectedSegIdx=idx; selectedSubID=nil; selectedAudioID=nil }
                                    
                                    if isSel {
                                        Color.yellow.overlay(Text("⟷").font(.caption2).foregroundColor(.black))
                                            .