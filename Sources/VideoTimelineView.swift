import SwiftUI

struct CapCutTimelineView: View {
    let segments: [VideoClipSegment]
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
    let onCommitEdit: () -> Void

    private var pxPerSec: CGFloat { 42 * zoomScale }

    var body: some View {
        let dur = max(0.2, totalDuration)
        let contentW = max(320, CGFloat(dur) * pxPerSec + 40)
        let playheadX = CGFloat(min(1, max(0, currentTime / dur))) * (contentW - 40)

        ScrollView(.horizontal, showsIndicators: true) {
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 5) {
                    // 0. 時間刻度標尺（每 2 秒顯示精準刻度）
                    HStack(spacing: 0) {
                        ForEach(0...Int(dur / 2), id: \.self) { step in
                            Text("\(step * 2)s").font(.system(size: 9, design: .monospaced)).foregroundColor(.gray)
                                .frame(width: pxPerSec * 2, alignment: .leading)
                        }
                    }.frame(height: 12)

                    // 1. 多段膠卷軌道 ＋ 彈窗選單揀轉場
                    HStack(spacing: 4) {
                        ForEach(Array(segments.enumerated()), id: \.element.id) { idx, seg in
                            let segW = max(34, CGFloat(seg.duration) * pxPerSec - 16)
                            HStack(spacing: 0) {
                                if seg.thumbnails.isEmpty { Color.gray.opacity(0.35) }
                                else { ForEach(0..<seg.thumbnails.count, id: \.self) { i in Image(uiImage: seg.thumbnails[i]).resizable().scaledToFill().frame(width: segW / CGFloat(seg.thumbnails.count), height: 42).clipped() } }
                            }
                            .frame(width: segW, height: 42).cornerRadius(6)
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(selectedSegIdx == idx ? Color.yellow : Color.clear, lineWidth: 2.5))
                            .onTapGesture { selectedSegIdx = idx; selectedSubID = nil; selectedAudioID = nil }

                            if idx < segments.count - 1 {
                                Menu {
                                    ForEach(ClipTransitionType.allCases, id: \.self) { t in Button(t.rawValue) { onSelectTransition(idx, t) } }
                                } label: {
                                    Text(seg.transitionNext == .none ? "+" : seg.transitionNext.rawValue)
                                        .font(.system(size: 10, weight: .bold)).foregroundColor(.black)
                                        .frame(width: 28, height: 28).background(seg.transitionNext == .none ? Color.white : Color.cyan).cornerRadius(6)
                                }
                            }
                        }
                    }

                    subtitleTrackRow(dur: dur)
                    audioTrackRow(dur: dur)
                }
                .padding(.top, 14).padding(.trailing, 40)

                VStack(spacing: 0) {
                    Circle().fill(Color.red).frame(width: 14, height: 14)
                    Rectangle().fill(Color.red).frame(width: 2.5, height: 106)
                }
                .offset(x: max(0, playheadX - 7))
                .highPriorityGesture(DragGesture(minimumDistance: 0).onChanged { val in
                    let sec = Double(max(0, min(contentW - 40, val.location.x)) / max(1, contentW - 40)) * dur
                    currentTime = sec; onScrub(sec)
                })
            }
            .frame(width: contentW, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { loc in
                let sec = Double(max(0, min(contentW - 40, loc.x)) / max(1, contentW - 40)) * dur
                currentTime = sec; onScrub(sec)
            }
        }
        .frame(height: 128)
    }

    private func subtitleTrackRow(dur: Double) -> some View {
        ZStack(alignment: .leading) {
            Color.white.opacity(0.04).frame(height: 24).cornerRadius(4)
            ForEach($subtitles) { $sub in
                let w = max(48, CGFloat(sub.endSec - sub.startSec) * pxPerSec)
                let isSel = selectedSubID == sub.id
                HStack(spacing: 0) {
                    if isSel {
                        Color.white.frame(width: 12, height: 24).highPriorityGesture(DragGesture().onChanged { v in
                            sub.startSec = max(0, min(sub.endSec - 0.4, sub.startSec + Double(v.translation.width) / Double(pxPerSec)))
                        }.onEnded { _ in onCommitEdit() })
                    }
                    Text("T \(sub.text)").font(.system(size: 10, weight: .bold)).foregroundColor(.white).lineLimit(1)
                        .padding(.horizontal, 4).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture { selectedSubID = sub.id; selectedAudioID = nil }
                        .gesture(DragGesture().onChanged { v in
                            let span = sub.endSec - sub.startSec
                            let newS = max(0, min(dur - span, sub.startSec + Double(v.translation.width) / Double(pxPerSec)))
                            sub.startSec = newS; sub.endSec = newS + span
                        }.onEnded { _ in onCommitEdit() })
                    if isSel {
                        Color.white.frame(width: 12, height: 24).highPriorityGesture(DragGesture().onChanged { v in
                            sub.endSec = max(sub.startSec + 0.4, min(dur, sub.endSec + Double(v.translation.width) / Double(pxPerSec)))
                        }.onEnded { _ in onCommitEdit() })
                    }
                }
                .frame(width: w, height: 24).background(Color.teal).cornerRadius(5)
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(isSel ? Color.white : Color.clear, lineWidth: 1.5))
                .offset(x: CGFloat(sub.startSec) * pxPerSec)
            }
        }
    }

    private func audioTrackRow(dur: Double) -> some View {
        ZStack(alignment: .leading) {
            Color.white.opacity(0.04).frame(height: 24).cornerRadius(4)
            ForEach($audioTracks) { $aud in
                let w = max(48, CGFloat(min(dur - aud.startSec, aud.durationSec)) * pxPerSec)
                let isSel = selectedAudioID == aud.id
                HStack(spacing: 0) {
                    if isSel {
                        Color.white.frame(width: 12, height: 24).highPriorityGesture(DragGesture().onChanged { v in
                            let delta = Double(v.translation.width) / Double(pxPerSec)
                            let newStart = max(0, min(aud.startSec + aud.durationSec - 0.5, aud.startSec + delta))
                            aud.durationSec -= (newStart - aud.startSec); aud.startSec = newStart
                        }.onEnded { _ in onCommitEdit() })
                    }
                    Text("🎵 \(aud.name)").font(.system(size: 10, weight: .bold)).foregroundColor(.white).lineLimit(1)
                        .padding(.horizontal, 4).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture { selectedAudioID = aud.id; selectedSubID = nil }
                        .gesture(DragGesture().onChanged { v in
                            aud.startSec = max(0, min(dur - 0.5, aud.startSec + Double(v.translation.width) / Double(pxPerSec)))
                        }.onEnded { _ in onCommitEdit() })
                    if isSel {
                        Color.white.frame(width: 12, height: 24).highPriorityGesture(DragGesture().onChanged { v in
                            aud.durationSec = max(0.5, min(dur - aud.startSec, aud.durationSec + Double(v.translation.width) / Double(pxPerSec)))
                        }.onEnded { _ in onCommitEdit() })
                    }
                }
                .frame(width: w, height: 24).background(Color.orange).cornerRadius(5)
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(isSel ? Color.white : Color.clear, lineWidth: 1.5))
                .offset(x: CGFloat(aud.startSec) * pxPerSec)
            }
        }
    }
}