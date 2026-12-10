import SwiftUI

struct CapCutTimelineView: View {
    let segments: [VideoClipSegment]
    let subtitles: [SubtitleOverlayItem]
    let totalDuration: Double
    @Binding var currentTime: Double
    @Binding var selectedSegIdx: Int
    let onTapTransition: (Int) -> Void
    let onScrub: (Double) -> Void

    private let pxPerSec: CGFloat = 46

    var body: some View {
        GeometryReader { geo in
            let halfW = geo.size.width / 2
            ZStack {
                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 6) {
                        // 1. 多段影片膠卷軌道（中間可點擊切換片段、片與片之間有轉場掣）
                        HStack(spacing: 4) {
                            ForEach(Array(segments.enumerated()), id: \.element.id) { idx, seg in
                                let segW = max(36, CGFloat(seg.duration) * pxPerSec)
                                HStack(spacing: 0) {
                                    if seg.thumbnails.isEmpty {
                                        Color.gray.opacity(0.35)
                                    } else {
                                        ForEach(0..<seg.thumbnails.count, id: \.self) { i in
                                            Image(uiImage: seg.thumbnails[i]).resizable().scaledToFill()
                                                .frame(width: segW / CGFloat(seg.thumbnails.count), height: 48).clipped()
                                        }
                                    }
                                }
                                .frame(width: segW, height: 48).cornerRadius(8)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(selectedSegIdx == idx ? Color.white : Color.clear, lineWidth: 2.5))
                                .onTapGesture { selectedSegIdx = idx }

                                if idx < segments.count - 1 {
                                    Button { onTapTransition(idx) } label: {
                                        Text(seg.transitionNext == "無" ? "+" : seg.transitionNext)
                                            .font(.system(size: 10, weight: .bold)).foregroundColor(.black)
                                            .frame(width: 24, height: 24).background(Color.white).cornerRadius(6)
                                    }
                                }
                            }
                        }

                        // 2. 綠色字幕時間條（仿第 8 張參考圖）
                        if !subtitles.isEmpty {
                            ZStack(alignment: .leading) {
                                ForEach(subtitles) { sub in
                                    let w = max(30, CGFloat(sub.endSec - sub.startSec) * pxPerSec)
                                    Text("T  \(sub.text)").font(.system(size: 10, weight: .bold)).foregroundColor(.white).lineLimit(1)
                                        .padding(.horizontal, 6).frame(width: w, height: 22, alignment: .leading)
                                        .background(Color.teal).cornerRadius(5)
                                        .offset(x: CGFloat(sub.startSec) * pxPerSec)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, halfW)
                    .background(GeometryReader { inner in
                        Color.clear.preference(key: TimelineOffsetKey.self, value: inner.frame(in: .named("tlSpace")).minX)
                    })
                }
                .coordinateSpace(name: "tlSpace")
                .onPreferenceChange(TimelineOffsetKey.self) { minX in
                    let t = max(0, min(totalDuration, Double(-minX) / Double(pxPerSec)))
                    if abs(t - currentTime) > 0.04 { currentTime = t; onScrub(t) }
                }

                // 3. 中央固定《剪影》白色時間指針
                Rectangle().fill(Color.white).frame(width: 2.5, height: 84).shadow(color: .black, radius: 2)
            }
        }
        .frame(height: 92)
    }
}

private struct TimelineOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}
