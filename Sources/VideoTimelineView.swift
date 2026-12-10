import SwiftUI

struct CapCutTimelineView: View {
    let segments: [VideoClipSegment]
    let subtitles: [SubtitleOverlayItem]
    let totalDuration: Double
    @Binding var currentTime: Double
    @Binding var selectedSegIdx: Int
    let onTapTransition: (Int) -> Void
    let onScrub: (Double) -> Void

    var body: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let dur = max(0.2, totalDuration)
            let playheadX = CGFloat(min(1, max(0, currentTime / dur))) * w

            ZStack(alignment: .leading) {
                VStack(alignment: .leading, spacing: 6) {
                    // 1. 多段影片膠卷軌道（按比例分配寬度，全段一覽無遺）
                    HStack(spacing: 3) {
                        ForEach(Array(segments.enumerated()), id: \.element.id) { idx, seg in
                            let segW = max(24, w * CGFloat(seg.duration / dur) - (segments.count > 1 ? 14 : 0))
                            HStack(spacing: 0) {
                                if seg.thumbnails.isEmpty { Color.gray.opacity(0.35) }
                                else {
                                    ForEach(0..<seg.thumbnails.count, id: \.self) { i in
                                        Image(uiImage: seg.thumbnails[i]).resizable().scaledToFill()
                                            .frame(width: segW / CGFloat(seg.thumbnails.count), height: 48).clipped()
                                    }
                                }
                            }
                            .frame(width: segW, height: 48).cornerRadius(6)
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(selectedSegIdx == idx ? Color.yellow : Color.clear, lineWidth: 2.5))
                            .onTapGesture { selectedSegIdx = idx }

                            if idx < segments.count - 1 {
                                Button { onTapTransition(idx) } label: {
                                    Text(seg.transitionNext == "無" ? "+" : "黑")
                                        .font(.system(size: 10, weight: .bold)).foregroundColor(.black)
                                        .frame(width: 20, height: 22).background(Color.white).cornerRadius(5)
                                }
                            }
                        }
                    }

                    // 2. 綠色字幕時間條（標示字幕出現時間區間）
                    if !subtitles.isEmpty {
                        ZStack(alignment: .leading) {
                            ForEach(subtitles) { sub in
                                let subW = max(24, w * CGFloat((sub.endSec - sub.startSec) / dur))
                                Text("T \(sub.text)").font(.system(size: 10, weight: .bold)).foregroundColor(.white).lineLimit(1)
                                    .padding(.horizontal, 4).frame(width: subW, height: 20, alignment: .leading)
                                    .background(Color.teal).cornerRadius(4)
                                    .offset(x: w * CGFloat(sub.startSec / dur))
                            }
                        }
                    }
                }

                // 3. 可左右拖動的紅色時間指針（拖到哪看到哪，播放時自動跟隨）
                Rectangle().fill(Color.red).frame(width: 3, height: 84).shadow(color: .black, radius: 2)
                    .offset(x: max(0, min(w - 3, playheadX)))
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { val in
                        let ratio = max(0, min(1, val.location.x / w))
                        let targetSec = Double(ratio) * dur
                        currentTime = targetSec
                        onScrub(targetSec)
                    }
            )
        }
        .frame(height: 88)
    }
}