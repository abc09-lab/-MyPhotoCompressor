import SwiftUI

struct VideoTimelineView: View {
    let thumbnails: [UIImage]
    let totalDuration: Double
    @Binding var startSec: Double
    @Binding var endSec: Double
    let cutMiddle: Bool
    let onScrub: (Double) -> Void

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(formatTime(startSec)).font(.caption2.monospacedDigit()).foregroundColor(.yellow)
                Spacer()
                Text(cutMiddle ? "剪走中間 \(formatTime(endSec - startSec))" : "保留長度 \(formatTime(endSec - startSec))")
                    .font(.caption2.bold()).foregroundColor(.white.opacity(0.8))
                Spacer()
                Text(formatTime(endSec)).font(.caption2.monospacedDigit()).foregroundColor(.yellow)
            }

            GeometryReader { geo in
                let w = max(1, geo.size.width)
                let dur = max(0.2, totalDuration)
                let startX = CGFloat(startSec / dur) * w
                let endX = CGFloat(endSec / dur) * w

                ZStack(alignment: .leading) {
                    // 1. 膠卷縮圖底條
                    HStack(spacing: 0) {
                        if thumbnails.isEmpty {
                            Color.gray.opacity(0.3)
                        } else {
                            ForEach(0..<thumbnails.count, id: \.self) { i in
                                Image(uiImage: thumbnails[i]).resizable().scaledToFill().frame(width: w / CGFloat(thumbnails.count), height: 54).clipped()
                            }
                        }
                    }.frame(height: 54).cornerRadius(8)

                    // 2. 選區高亮框（保留=黃框；剪走中間=紅框）
                    let boxColor: Color = cutMiddle ? .red : .yellow
                    Rectangle().fill(cutMiddle ? Color.red.opacity(0.35) : Color.clear)
                        .frame(width: max(12, endX - startX), height: 54)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(boxColor, lineWidth: 3))
                        .offset(x: startX)

                    // 3. 左側拖拉手把
                    trimHandle(color: boxColor).offset(x: max(0, startX - 10))
                        .gesture(DragGesture().onChanged { val in
                            let newS = Double(max(0, min(val.location.x, endX - 16)) / w) * dur
                            startSec = newS; onScrub(newS)
                        })

                    // 4. 右側拖拉手把
                    trimHandle(color: boxColor).offset(x: min(w - 20, endX - 10))
                        .gesture(DragGesture().onChanged { val in
                            let newE = Double(max(startX + 16, min(val.location.x, w)) / w) * dur
                            endSec = newE; onScrub(newE)
                        })
                }
            }.frame(height: 56)
        }
        .padding(12).background(Color.white.opacity(0.08)).cornerRadius(14)
    }

    private func trimHandle(color: Color) -> some View {
        RoundedRectangle(cornerRadius: 4).fill(color).frame(width: 20, height: 58)
            .overlay(Image(systemName: "line.3.horizontal").font(.system(size: 10, weight: .bold)).foregroundColor(.black).rotationEffect(.degrees(90)))
    }

    private func formatTime(_ sec: Double) -> String {
        String(format: "%02d:%04.1f", Int(sec) / 60, sec.truncatingRemainder(dividingBy: 60))
    }
}
