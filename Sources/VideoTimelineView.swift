import SwiftUI

struct CapCutTimelineView: View {
    @Binding var segments: [VideoClipSegment]
    @Binding var subtitles: [SubtitleOverlayItem]
    @Binding var mosaics: [MosaicOverlayItem]
    @Binding var audioTracks: [AudioTrackItem]
    
    let totalDuration: Double
    @Binding var currentTime: Double
    
    @Binding var selectedSegIdx: Int
    @Binding var selectedSubID: UUID?
    @Binding var selectedMosaicID: UUID?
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
    
    @State private var editingSubID: UUID? = nil
    @State private var editingSubText: String = ""
    @State private var showSubEditAlert: Bool = false
    
    private var pxPerSec: CGFloat { 42 * zoomScale }
    private let snapThresholdSec: Double = 0.12
    private let autoScrollEdge: CGFloat = 60
    private let autoScrollSpeed: CGFloat = 2.5
    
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
        let trackW = CGFloat(dur) * pxPerSec
        let contentW = max(320, trackW + 40)
        let playheadX = CGFloat(min(dur, max(0, currentTime))) * pxPerSec
        let tickStep = dur > 120 ? 10 : (dur > 40 ? 5 : 2)
        
        ScrollView(.horizontal, showsIndicators: true) {
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 0) {
                        ForEach(0...Int(dur / Double(tickStep)), id: \.self) { step in
                            Text("\(step * tickStep)s")
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundColor(.gray)
                                .frame(width: pxPerSec * CGFloat(tickStep), alignment: .leading)
                        }
                    }
                    .frame(height: 12)
                    
                    HStack(spacing: 0) {
                        ForEach(Array($segments.enumerated()), id: \.element.id) { idx, $seg in
                            let segW = max(12, CGFloat(seg.duration) * pxPerSec)
                            let isSel = selectedSegIdx == idx
                            ZStack(alignment: .trailing) {
                                thumbnailStrip(for: seg, totalWidth: segW)
                                    .frame(width: segW, height: 42)
                                    .cornerRadius(6)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        selectedSegIdx = idx; selectedSubID = nil; selectedMosaicID = nil; selectedAudioID = nil
                                    }
                                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(isSel ? Color.yellow : Color.white.opacity(0.18), lineWidth: isSel ? 2 : 0.8))
                                    .overlay(alignment: .leading) {
                                        if isSel {
                                            Capsule().fill(Color.yellow).frame(width: 12, height: 34)
                                                .overlay(Text("‹").font(.caption2.bold()).foregroundColor(.black))
                                                .offset(x: -5)
                                                .highPriorityGesture(DragGesture(minimumDistance: 0)
                                                    .onChanged { v in
                                                        if dragInitialDouble == nil { dragInitialDouble = seg.trimStart }
                                                        showDragTimeTip = true; showGuideLine = true
                                                        let delta = Double(v.translation.width) / Double(pxPerSec) * seg.speed
                                                        seg.trimStart = max(0, min(seg.trimEnd - 0.3, dragInitialDouble! + delta))
                                                        dragTipSec = seg.trimStart; guideLineX = CGFloat(dragTipSec) * pxPerSec
                                                        // BatchA：拖動左手柄同步跳到片段開頭時間
                                                        let segStartOnTimeline = segments.prefix(idx).reduce(0.0) { $0 + $1.duration }
                                                        currentTime = segStartOnTimeline
                                                        onScrub(segStartOnTimeline)
                                                        onCommitEditLive()
                                                    }
                                                    .onEnded { _ in dragInitialDouble = nil; showDragTimeTip = false; showGuideLine = false; onCommitEditEnd() })
                                        }
                                    }
                                    .overlay(alignment: .trailing) {
                                        if isSel {
                                            Capsule().fill(Color.yellow).frame(width: 12, height: 34)
                                                .overlay(Text("›").font(.caption2.bold()).foregroundColor(.black))
                                                .offset(x: 5)
                                                .highPriorityGesture(DragGesture(minimumDistance: 0)
                                                    .onChanged { v in
                                                        if dragInitialDouble == nil { dragInitialDouble = seg.trimEnd }
                                                        showDragTimeTip = true; showGuideLine = true
                                                        let delta = Double(v.translation.width) / Double(pxPerSec) * seg.speed
                                                        seg.trimEnd = max(seg.trimStart + 0.3, min(seg.maxAssetDuration, dragInitialDouble! + delta))
                                                        dragTipSec = seg.trimEnd; guideLineX = CGFloat(dragTipSec) * pxPerSec
                                                        // BatchA：拖動右手柄同步跳到片段結尾時間
                                                        let segEndOnTimeline = segments.prefix(idx + 1).reduce(0.0) { $0 + $1.duration }
                                                        currentTime = segEndOnTimeline
                                                        onScrub(segEndOnTimeline)
                                                        onCommitEditLive()
                                                    }
                                                    .onEnded { _ in dragInitialDouble = nil; showDragTimeTip = false; showGuideLine = false; onCommitEditEnd() })
                                        }
                                    }
                                    .shadow(color: isSel ? .yellow.opacity(0.45) : .clear, radius: 5)
                                
                                if idx < segments.count - 1 {
                                    Menu {
                                        ForEach(ClipTransitionType.allCases, id: \.self) { t in
                                            Button { onSelectTransition(idx, t) } label: {
                                                HStack { Text(t.rawValue); if seg.transitionNext == t { Image(systemName: "checkmark") } }
                                            }
                                        }
                                    } label: {
                                        if seg.transitionNext == .none {
                                            Circle().fill(Color.black.opacity(0.85)).frame(width: 24, height: 24)
                                                .overlay(Circle().stroke(Color.white.opacity(0.65), lineWidth: 1.2))
                                                .overlay(Image(systemName: "plus").font(.system(size: 11, weight: .bold)).foregroundColor(.white))
                                        } else {
                                            Text(seg.transitionNext.rawValue).font(.system(size: 10, weight: .bold)).foregroundColor(.black)
                                                .padding(.horizontal, 7).padding(.vertical, 4).background(Color.cyan).clipShape(Capsule())
                                        }
                                    }
                                    .frame(width: 28, height: 28).contentShape(Circle()).offset(x: 14)
                                    .zIndex(Double(segments.count - idx))
                                }
                            }
                        }
                    }
                    subtitleTrackRow(dur: dur)
                    mosaicTrackRow(dur: dur)
                    audioTrackRow(dur: dur)
                }
                .padding(.top, 14)
                .padding(.trailing, 40)
                
                if showGuideLine {
                    Rectangle()
                        .fill(Color.gray.opacity(0.4))
                        .frame(width: 1, height: 180)
                        .offset(x: guideLineX)
                }
                
                VStack(spacing: 0) {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 14, height: 14)
                    Rectangle()
                        .fill(Color.red)
                        .frame(width: 2.5, height: 140)
                }
                .offset(x: max(0, playheadX - 7))
                .highPriorityGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { val in
                            showDragTimeTip = true
                            showGuideLine = true
                            dragTipSec = Double(max(0, min(trackW, val.location.x)) / max(1, pxPerSec))
                            var rawSec = dragTipSec
                            
                            var snapPoints: [Double] = [0.0]
                            var acc = 0.0
                            for s in segments {
                                acc += s.duration
                                snapPoints.append(acc)
                            }
                            snapPoints += subtitles.flatMap { [$0.startSec, $0.endSec] }
                            snapPoints += mosaics.flatMap { [$0.startSec, $0.endSec] }
                            snapPoints += audioTracks.flatMap { [$0.startSec, $0.startSec + $0.durationSec] }
                            
                            for pt in snapPoints {
                                if abs(rawSec - pt) < snapThresholdSec {
                                    rawSec = pt
                                    UIImpactFeedbackGenerator().impactOccurred()
                                    dragTipSec = rawSec
                                    break
                                }
                            }
                            
                            currentTime = rawSec
                            onScrub(rawSec)
                            guideLineX = CGFloat(rawSec) * pxPerSec
                            
                            let locX = val.location.x
                            if locX < autoScrollEdge {
                                scrollOffsetX -= autoScrollSpeed
                            } else if locX > contentW - autoScrollEdge {
                                scrollOffsetX += autoScrollSpeed
                            }
                        }
                        .onEnded { _ in
                            showDragTimeTip = false
                            showGuideLine = false
                        }
                )
                
                if showDragTimeTip {
                    Text(dragTipSec.fmtTimeString())
                        .font(.caption.bold().monospacedDigit())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .foregroundColor(.white)
                        .background(Color.black.opacity(0.82), in: Capsule())
                        .offset(x: playheadX, y: -32)
                }
            }
            .frame(width: contentW, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { loc in
                let sec = Double(max(0, min(trackW, loc.x)) / max(1, pxPerSec))
                currentTime = sec
                onScrub(sec)
            }
        }
        .frame(height: 160)
        .gesture(
            MagnificationGesture()
                .onChanged { val in
                    zoomScale = max(0.5, min(3.0, baseZoom * val))
                }
                .onEnded { _ in
                    baseZoom = zoomScale
                }
        )
        .alert("編輯字幕文字", isPresented: $showSubEditAlert) {
            TextField("輸入字幕內容", text: $editingSubText)
            Button("取消", role: .cancel) {}
            Button("儲存") {
                if let id = editingSubID, let idx = subtitles.firstIndex(where: { $0.id == id }) {
                    let txt = editingSubText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !txt.isEmpty { subtitles[idx].text = txt; onCommitEditEnd() }
                }
            }
        }
    }
    
    private func subtitleTrackRow(dur: Double) -> some View {
        ZStack(alignment: .leading) {
            Color.white.opacity(0.04)
                .frame(height: 24)
                .cornerRadius(4)
            ForEach($subtitles) { $sub in
                let w = CGFloat(sub.endSec - sub.startSec) * pxPerSec
                let isSel = selectedSubID == sub.id
                HStack(spacing: 0) {
                    if isSel {
                        Color.white
                            .overlay(Text("⟷").font(.system(size: 8)))
                            .frame(width: 12, height: 24)
                            .highPriorityGesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { v in
                                        if dragInitialDouble == nil {
                                            dragInitialDouble = sub.startSec
                                        }
                                        showDragTimeTip = true
                                        showGuideLine = true
                                        let delta = Double(v.translation.width) / Double(pxPerSec)
                                        sub.startSec = max(0, min(sub.endSec - 0.4, dragInitialDouble! + delta))
                                        dragTipSec = sub.startSec; guideLineX = CGFloat(dragTipSec) * pxPerSec
                                        onCommitEditLive()
                                    }
                                    .onEnded { _ in
                                        dragInitialDouble = nil; showDragTimeTip = false; showGuideLine = false; onCommitEditEnd()
                                    }
                            )
                    }
                    Text("T \(sub.text)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectedSubID = sub.id
                            selectedMosaicID = nil
                            selectedAudioID = nil
                        }
                        .onLongPressGesture {
                            selectedSubID = sub.id
                            editingSubID = sub.id
                            editingSubText = sub.text
                            showSubEditAlert = true
                        }
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { v in
                                    if dragInitialDouble == nil {
                                        dragInitialDouble = sub.startSec
                                    }
                                    showDragTimeTip = true
                                    showGuideLine = true
                                    let span = sub.endSec - sub.startSec
                                    let delta = Double(v.translation.width) / Double(pxPerSec)
                                    let newS = max(0, min(dur - span, dragInitialDouble! + delta))
                                    sub.startSec = newS
                                    sub.endSec = newS + span
                                    dragTipSec = newS; guideLineX = CGFloat(newS) * pxPerSec
                                    onCommitEditLive()
                                }
                                .onEnded { _ in
                                    dragInitialDouble = nil; showDragTimeTip = false; showGuideLine = false; onCommitEditEnd()
                                }
                        )
                    if isSel {
                        Color.white
                            .overlay(Text("⟷").font(.system(size: 8)))
                            .frame(width: 12, height: 24)
                            .highPriorityGesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { v in
                                        if dragInitialDouble == nil {
                                            dragInitialDouble = sub.endSec
                                        }
                                        showDragTimeTip = true
                                        showGuideLine = true
                                        let delta = Double(v.translation.width) / Double(pxPerSec)
                                        sub.endSec = max(sub.startSec + 0.4, min(dur, dragInitialDouble! + delta))
                                        dragTipSec = sub.endSec; guideLineX = CGFloat(dragTipSec) * pxPerSec
                                        onCommitEditLive()
                                    }
                                    .onEnded { _ in
                                        dragInitialDouble = nil; showDragTimeTip = false; showGuideLine = false; onCommitEditEnd()
                                    }
                            )
                    }
                }
                .frame(width: w, height: 24)
                .background(Color.teal)
                .cornerRadius(5)
                .shadow(color: isSel ? .teal.opacity(0.6) : .clear, radius: 4)
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(isSel ? Color.white : Color.clear, lineWidth: 1.5)
                )
                .offset(x: CGFloat(sub.startSec) * pxPerSec)
            }
        }
    }
    
    // MARK: BatchB 馬賽克時間軸軌道
    private func mosaicTrackRow(dur: Double) -> some View {
        ZStack(alignment: .leading) {
            Color.white.opacity(0.04)
                .frame(height: 24)
                .cornerRadius(4)
            ForEach($mosaics) { $mos in
                let w = CGFloat(mos.endSec - mos.startSec) * pxPerSec
                let isSel = selectedMosaicID == mos.id
                HStack(spacing: 0) {
                    if isSel {
                        Color.white
                            .overlay(Text("⟷").font(.system(size: 8)))
                            .frame(width: 12, height: 24)
                            .highPriorityGesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { v in
                                        if dragInitialDouble == nil { dragInitialDouble = mos.startSec }
                                        showDragTimeTip = true; showGuideLine = true
                                        let delta = Double(v.translation.width) / Double(pxPerSec)
                                        mos.startSec = max(0, min(mos.endSec - 0.4, dragInitialDouble! + delta))
                                        dragTipSec = mos.startSec; guideLineX = CGFloat(dragTipSec) * pxPerSec
                                        onCommitEditLive()
                                    }
                                    .onEnded { _ in dragInitialDouble = nil; showDragTimeTip = false; showGuideLine = false; onCommitEditEnd() }
                            )
                    }
                    Text("◼ 馬賽克")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .padding(.horizontal,4)
                        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectedMosaicID = mos.id
                            selectedSubID = nil
                            selectedAudioID = nil
                        }
                        .gesture(
                            DragGesture(minimumDistance:0)
                                .onChanged { v in
                                    if dragInitialDouble == nil { dragInitialDouble = mos.startSec }
                                    showDragTimeTip = true; showGuideLine = true
                                    let span = mos.endSec - mos.startSec
                                    let delta = Double(v.translation.width)/Double(pxPerSec)
                                    let newS = max(0, min(dur - span, dragInitialDouble! + delta))
                                    mos.startSec = newS
                                    mos.endSec = newS + span
                                    dragTipSec = newS; guideLineX = CGFloat(newS)*pxPerSec
                                    onCommitEditLive()
                                }
                                .onEnded { _ in dragInitialDouble = nil; showDragTimeTip = false; showGuideLine = false; onCommitEditEnd() }
                        )
                    if isSel {
                        Color.white
                            .overlay(Text("⟷").font(.system(size: 8)))
                            .frame(width:12,height:24)
                            .highPriorityGesture(
                                DragGesture(minimumDistance:0)
                                    .onChanged { v in
                                        if dragInitialDouble == nil { dragInitialDouble = mos.endSec }
                                        showDragTimeTip = true; showGuideLine = true
                                        let delta = Double(v.translation.width)/Double(pxPerSec)
                                        mos.endSec = max(mos.startSec+0.4, min(dur, dragInitialDouble!+delta))
                                        dragTipSec = mos.endSec; guideLineX = CGFloat(dragTipSec)*pxPerSec
                                        onCommitEditLive()
                                    }
                                    .onEnded { _ in dragInitialDouble = nil; showDragTimeTip = false; showGuideLine = false; onCommitEditEnd() }
                            )
                    }
                }
                .frame(width:w,height:24)
                .background(Color.cyan)
                .cornerRadius(5)
                .shadow(color: isSel ? .cyan.opacity(0.6) : .clear, radius:4)
                .overlay(RoundedRectangle(cornerRadius:5).stroke(isSel ? Color.white : Color.clear, lineWidth:1.5))
                .offset(x:CGFloat(mos.startSec)*pxPerSec)
            }
        }
    }
    
    private func audioTrackRow(dur: Double) -> some View {
        ZStack(alignment: .leading) {
            Color.white.opacity(0.04)
                .frame(height: 24)
                .cornerRadius(4)
            ForEach($audioTracks) { $aud in
                let w = CGFloat(min(dur - aud.startSec, aud.durationSec)) * pxPerSec
                let isSel = selectedAudioID == aud.id
                HStack(spacing: 0) {
                    if isSel {
                        Color.white
                            .overlay(Text("⟷").font(.system(size: 8)))
                            .frame(width: 12, height: 24)
                            .highPriorityGesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { v in
                                        if dragInitialDouble == nil {
                                            dragInitialDouble = aud.startSec
                                        }
                                        showDragTimeTip = true
                                        showGuideLine = true
                                        let delta = Double(v.translation.width) / Double(pxPerSec)
                                        let newStart = max(0, min(aud.startSec + aud.durationSec - 0.5, dragInitialDouble! + delta))
                                        aud.durationSec -= newStart - aud.startSec
                                        aud.startSec = newStart
                                        dragTipSec = aud.startSec; guideLineX = CGFloat(dragTipSec) * pxPerSec
                                        onCommitEditLive()
                                    }
                                    .onEnded { _ in
                                        dragInitialDouble = nil; showDragTimeTip = false; showGuideLine = false; onCommitEditEnd()
                                    }
                            )
                    }
                    Text("🎵 \(aud.name)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectedAudioID = aud.id
                            selectedSubID = nil
                            selectedMosaicID = nil
                        }
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { v in
                                    if dragInitialDouble == nil {
                                        dragInitialDouble = aud.startSec
                                    }
                                    showDragTimeTip = true
                                    showGuideLine = true
                                    let delta = Double(v.translation.width) / Double(pxPerSec)
                                    aud.startSec = max(0, min(dur - 0.5, dragInitialDouble! + delta))
                                    dragTipSec = aud.startSec; guideLineX = CGFloat(aud.startSec) * pxPerSec
                                    onCommitEditLive()
                                }
                                .onEnded { _ in
                                    dragInitialDouble = nil; showDragTimeTip = false; showGuideLine = false; onCommitEditEnd()
                                }
                        )
                    if isSel {
                        Color.white
                            .overlay(Text("⟷").font(.system(size: 8)))
                            .frame(width: 12, height: 24)
                            .highPriorityGesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { v in
                                        if dragInitialDouble == nil {
                                            dragInitialDouble = aud.durationSec
                                        }
                                        showDragTimeTip = true
                                        showGuideLine = true
                                        let delta = Double(v.translation.width) / Double(pxPerSec)
                                        aud.durationSec = max(0.5, min(dur - aud.startSec, dragInitialDouble! + delta))
                                        dragTipSec = aud.startSec + aud.durationSec; guideLineX = CGFloat(dragTipSec) * pxPerSec
                                        onCommitEditLive()
                                    }
                                    .onEnded { _ in
                                        dragInitialDouble = nil; showDragTimeTip = false; showGuideLine = false; onCommitEditEnd()
                                    }
                            )
                    }
                }
                .frame(width: w, height: 24)
                .background(Color.orange)
                .cornerRadius(5)
                .shadow(color: isSel ? .orange.opacity(0.6) : .clear, radius: 4)
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(isSel ? Color.white : Color.clear, lineWidth: 1.5)
                )
                .offset(x: CGFloat(aud.startSec) * pxPerSec)
            }
        }
    }
}