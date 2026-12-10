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

    private var pxPerSec: CGFloat { 42 * zoomScale }
    private let snapThresholdSec: Double = 0.12

    var body: some View {
        let dur = max(0.2, totalDuration)
        let contentW = max(320, CGFloat(dur) * pxPerSec + 40)
        let playheadX = CGFloat(min(1, max(0, currentTime / dur))) * (contentW - 40)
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
                    }.frame(height: 12)

                    HStack(spacing: 0) {
                        ForEach(Array($segments.enumerated()), id: \.element.id) { idx, $seg in
                            let segW = CGFloat(seg.duration) * pxPerSec
                            let isSel = selectedSegIdx == idx
                            ZStack(alignment: .trailing) {
                                HStack(spacing: 0) {
                                    if isSel {
                                        Color.yellow
                                            .overlay(Text("⟷").font(.caption2).foregroundColor(.black))
                                            .overlay(alignment: .top) {
                                                Text("拖動裁剪")
                                                    .font(.system(size:8))
                                                    .foregroundColor(.yellow)
                                                    .offset(y:-14)
                                            }
                                            .frame(width: 12, height: 42)
                                            .highPriorityGesture(
                                                DragGesture(minimumDistance: 0)
                                                    .onChanged { v in
                                                        if dragInitialDouble == nil { dragInitialDouble = seg.trimStart }
                                                        showDragTimeTip = true
                                                        let delta = Double(v.translation.width) / Double(pxPerSec) * seg.speed
                                                        seg.trimStart = max(0, min(seg.trimEnd - 0.3, dragInitialDouble! + delta))
                                                        dragTipSec = seg.trimStart
                                                        onCommitEditLive()
                                                    }
                                                    .onEnded { _ in
                                                        dragInitialDouble = nil
                                                        showDragTimeTip = false
                                                        onCommitEditEnd()
                                                    }
                                            )
                                    }
                                    HStack(spacing: 0) {
                                        if seg.thumbnails.isEmpty { Color.gray.opacity(0.35) }
                                        else {
                                            ForEach(0..<seg.thumbnails.count, id: \.self) { i in
                                                Image(uiImage: seg.thumbnails[i])
                                                    .resizable()
                                                    .scaledToFill()
                                                    .frame(width: segW / CGFloat(seg.thumbnails.count), height: 42)
                                                    .clipped()
                                            }
                                        }
                                    }
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        selectedSegIdx = idx
                                        selectedSubID = nil
                                        selectedAudioID = nil
                                    }
                                    if isSel {
                                        Color.yellow
                                            .overlay(Text("⟷").font(.caption2).foregroundColor(.black))
                                            .overlay(alignment: .top) {
                                                Text("拖動裁剪")
                                                    .font(.system(size:8))
                                                    .foregroundColor(.yellow)
                                                    .offset(y:-14)
                                            }
                                            .frame(width: 12, height: 42)
                                            .highPriorityGesture(
                                                DragGesture(minimumDistance:0)
                                                    .onChanged { v in
                                                        if dragInitialDouble == nil { dragInitialDouble = seg.trimEnd }
                                                        showDragTimeTip = true
                                                        let delta = Double(v.translation.width)/Double(pxPerSec)*seg.speed
                                                        seg.trimEnd = max(seg.trimStart+0.3, min(seg.maxAssetDuration, dragInitialDouble! + delta))
                                                        dragTipSec = seg.trimEnd
                                                        onCommitEditLive()
                                                    }
                                                    .onEnded {_ in
                                                        dragInitialDouble = nil
                                                        showDragTimeTip = false
                                                        onCommitEditEnd()
                                                    }
                                            )
                                    }
                                }
                                .frame(width: segW, height: 42)
                                .cornerRadius(6)
                                .shadow(color: isSel ? .yellow.opacity(0.5) : .clear, radius: 6)
                                .overlay(RoundedRectangle(cornerRadius:6).stroke(isSel ? Color.yellow : Color.clear, lineWidth:2))

                                if idx < segments.count - 1 {
                                    Menu {
                                        ForEach(ClipTransitionType.allCases, id:\.self) { t in
                                            Button { onSelectTransition(idx, t) } label: {
                                                HStack {
                                                    Text(t.rawValue)
                                                    if seg.transitionNext == t { Image(systemName:"checkmark") }
                                                }
                                            }
                                        }
                                    } label: {
                                        Text(seg.transitionNext == .none ? "+" : seg.transitionNext.rawValue)
                                            .font(.system(size:10, weight:.bold))
                                            .foregroundColor(.black)
                                            .frame(width:28, height:28)
                                            .background(seg.transitionNext == .none ? Color.white : Color.cyan)
                                            .cornerRadius(6)
                                    }
                                    .offset(x:14)
                                }
                            }
                        }
                    }
                    subtitleTrackRow(dur: dur)
                    audioTrackRow(dur: dur)
                }
                .padding(.top,14).padding(.trailing,40)

                VStack(spacing:0) {
                    Circle().fill(Color.red).frame(width:14,height:14)
                    Rectangle().fill(Color.red).frame(width:2.5,height:106)
                }
                .offset(x:max(0, playheadX - 7))
                .highPriorityGesture(
                    DragGesture(minimumDistance:0)
                        .onChanged { val in
                            showDragTimeTip = true
                            dragTipSec = Double(max(0, min(contentW - 40, val.location.x)) / max(1, contentW - 40)) * dur
                            var rawSec = dragTipSec
                            let snapPoints: [Double] = segments.flatMap { [$0.duration] }
                            for pt in snapPoints {
                                if abs(rawSec - pt) < snapThresholdSec {
                                    rawSec = pt
                                    UIImpactFeedbackGenerator.tapticSnap()
                                    dragTipSec = rawSec
                                    break
                                }
                            }
                            // ✅ 修復：拖拽播放頭同步更新 currentTime，紅線跟手移動
                            currentTime = rawSec
                            onScrub(rawSec)
                        }
                        .onEnded { _ in showDragTimeTip = false }
                )

                if showDragTimeTip {
                    Text(dragTipSec.fmtTimeString())
                        .font(.caption.monospacedDigit())
                        .padding(4)
                        .background(Color.black.opacity(0.7))
                        .foregroundColor(.white)
                        .cornerRadius(4)
                        .offset(x: playheadX, y: -28)
                }
            }
            .frame(width: contentW, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { loc in
                let sec = Double(max(0, min(contentW - 40, loc.x)) / max(1, contentW - 40)) * dur
                // ✅ 修復：點擊時間軸同步更新 currentTime
                currentTime = sec
                onScrub(sec)
            }
        }
        .frame(height:128)
        .gesture(
            MagnificationGesture()
                .onChanged { val in
                    zoomScale = max(0.5, min(3.0, baseZoom * val))
                }
                .onEnded { _ in
                    baseZoom = zoomScale
                }
        )
    }

    private func subtitleTrackRow(dur: Double) -> some View {
        ZStack(alignment:.leading) {
            Color.white.opacity(0.04).frame(height:24).cornerRadius(4)
            ForEach($subtitles) { $sub in
                let w = CGFloat(sub.endSec - sub.startSec) * pxPerSec
                let isSel = selectedSubID == sub.id
                HStack(spacing:0) {
                    if isSel {
                        Color.white.overlay(Text("⟷").font(.system(size:8)))
                            .frame(width:12,height:24)
                            .highPriorityGesture(DragGesture(minimumDistance:0)
                                .onChanged {v in
                                    if dragInitialDouble == nil { dragInitialDouble = sub.startSec }
                                    showDragTimeTip=true; dragTipSec=dragInitialDouble! + Double(v.translation.width)/Double(pxPerSec)
                                    sub.startSec = max(0, min(sub.endSec - 0.4, dragTipSec))
                                    onCommitEditLive()
                                }
                                .onEnded {_ in dragInitialDouble=nil; showDragTimeTip=false; onCommitEditEnd() })
                    }
                    Text("T \(sub.text)")
                        .font(.system(size:10, weight:.bold))
                        .foregroundColor(.white).lineLimit(1)
                        .padding(.horizontal,4)
                        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
                        .contentShape(Rectangle())
                        .onTapGesture { selectedSubID=sub.id; selectedAudioID=nil }
                        .gesture(DragGesture(minimumDistance:0)
                            .onChanged {v in
                                if dragInitialDouble == nil { dragInitialDouble = sub.startSec }
                                showDragTimeTip=true
                                let span = sub.endSec-sub.startSec
                                let delta = Double(v.translation.width)/Double(pxPerSec)
                                let newS = max(0, min(dur-span, dragInitialDouble! + delta))
                                sub.startSec=newS; sub.endSec=newS+span
                                dragTipSec=newS
                                onCommitEditLive()
                            }
                            .onEnded {_ in dragInitialDouble=nil; showDragTimeTip=false; onCommitEditEnd() })
                    if isSel {
                        Color.white.overlay(Text("⟷").font(.system(size:8)))
                            .frame(width:12,height:24)
                            .highPriorityGesture(DragGesture(minimumDistance:0)
                                .onChanged {v in
                                    if dragInitialDouble == nil { dragInitialDouble = sub.endSec }
                                    showDragTimeTip=true
                                    dragTipSec = dragInitialDouble! + Double(v.translation.width)/Double(pxPerSec)
                                    sub.endSec = max(sub.startSec+0.4, min(dur, dragTipSec))
                                    onCommitEditLive()
                                }
                                .onEnded {_ in dragInitialDouble=nil; showDragTimeTip=false; onCommitEditEnd() })
                    }
                }
                .frame(width:w,height:24).background(Color.teal).cornerRadius(5)
                .shadow(color: isSel ? .teal.opacity(0.6) : .clear, radius:4)
                .overlay(RoundedRectangle(cornerRadius:5).stroke(isSel ? Color.white : Color.clear, lineWidth:1.5))
                .offset(x:CGFloat(sub.startSec)*pxPerSec)
            }
        }
    }

    private func audioTrackRow(dur: Double) -> some View {
        ZStack(alignment:.leading) {
            Color.white.opacity(0.04).frame(height:24).cornerRadius(4)
            ForEach($audioTracks) { $aud in
                let w = CGFloat(min(dur - aud.startSec, aud.durationSec)) * pxPerSec
                let isSel = selectedAudioID == aud.id
                HStack(spacing:0) {
                    if isSel {
                        Color.white.overlay(Text("⟷").font(.system(size:8)))
                            .frame(width:12,height:24)
                            .highPriorityGesture(DragGesture(minimumDistance:0)
                                .onChanged {v in
                                    if dragInitialDouble == nil { dragInitialDouble = aud.startSec }
                                    showDragTimeTip=true
                                    let delta=Double(v.translation.width)/Double(pxPerSec)
                                    let newStart = max(0, min(aud.startSec+aud.durationSec-0.5, dragInitialDouble! + delta))
                                    aud.durationSec -= (newStart-aud.startSec)
                                    aud.startSec=newStart
                                    dragTipSec=newStart
                                    onCommitEditLive()
                                }
                                .onEnded {_ in dragInitialDouble=nil; showDragTimeTip=false; onCommitEditEnd() })
                    }
                    Text("🎵 \(aud.name)")
                        .font(.system(size:10,weight:.bold))
                        .foregroundColor(.white).lineLimit(1)
                        .padding(.horizontal,4)
                        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
                        .contentShape(Rectangle())
                        .onTapGesture { selectedAudioID=aud.id; selectedSubID=nil }
                        .gesture(DragGesture(minimumDistance:0)
                            .onChanged {v in
                                if dragInitialDouble == nil { dragInitialDouble = aud.startSec }
                                showDragTimeTip=true
                                let delta = Double(v.translation.width)/Double(pxPerSec)
                                aud.startSec = max(0, min(dur-0.5, dragInitialDouble! + delta))
                                dragTipSec=aud.startSec
                                onCommitEditLive()
                            }
                            .onEnded {_ in dragInitialDouble=nil; showDragTimeTip=false; onCommitEditEnd() })
                    if isSel {
                        Color.white.overlay(Text("⟷").font(.system(size:8)))
                            .frame(width:12,height:24)
                            .highPriorityGesture(DragGesture(minimumDistance:0)
                                .onChanged {v in
                                    if dragInitialDouble == nil { dragInitialDouble = aud.durationSec }
                                    showDragTimeTip=true
                                    let delta = Double(v.translation.width)/Double(pxPerSec)
                                    aud.durationSec = max(0.5, min(dur-aud.startSec, dragInitialDouble! + delta))
                                    dragTipSec=aud.startSec+aud.durationSec
                                    onCommitEditLive()
                                }
                                .onEnded {_ in dragInitialDouble=nil; showDragTimeTip=false; onCommitEditEnd() })
                    }
                }
                .frame(width:w,height:24).background(Color.orange).cornerRadius(5)
                .shadow(color: isSel ? .orange.opacity(0.6) : .clear, radius:4)
                .overlay(RoundedRectangle(cornerRadius:5).stroke(isSel ? Color.white : Color.clear, lineWidth:1.5))
                .offset(x:CGFloat(aud.startSec)*pxPerSec)
            }
        }
    }
}