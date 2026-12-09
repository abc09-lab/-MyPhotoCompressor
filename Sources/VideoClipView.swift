import SwiftUI
import Photos

struct VideoClipSheet: View {
    @Environment(\.dismiss) var dismiss
    let selectedVideos: [MediaItem]
    let isEN: Bool

    @State private var startSec: Double = 0
    @State private var endSec: Double = 10
    @State private var maxDuration: Double = 60
    @State private var speed: Double = 1.0
    @State private var isWorking = false
    @State private var statusText = ""

    var body: some View {
        NavigationView {
            Form {
                if let firstVid = selectedVideos.first {
                    Section(header: Text(isEN ? "1. Trim & Speed (\(firstVid.filename))" : "1. 裁剪與變速（\(firstVid.filename)）")) {
                        VStack(alignment: .leading) {
                            Text(isEN ? "Start Time: \(String(format: "%.1f", startSec))s" : "開始時間：\(String(format: "%.1f", startSec)) 秒")
                            Slider(value: $startSec, in: 0...max(1, endSec - 0.5), step: 0.5)
                        }
                        VStack(alignment: .leading) {
                            Text(isEN ? "End Time: \(String(format: "%.1f", endSec))s" : "結束時間：\(String(format: "%.1f", endSec)) 秒")
                            Slider(value: $endSec, in: min(maxDuration, startSec + 0.5)...max(1, maxDuration), step: 0.5)
                        }
                        Picker(isEN ? "Playback Speed" : "播放速度", selection: $speed) {
                            Text("0.5x").tag(0.5); Text("1.0x (原速)").tag(1.0); Text("1.5x").tag(1.5); Text("2.0x").tag(2.0)
                        }.pickerStyle(.segmented)

                        Button(isEN ? "Export Trimmed Video to Photos" : "輸出裁剪後影片至相片 App") {
                            runTrim(asset: firstVid.asset)
                        }.disabled(isWorking).font(.headline)
                    }
                }

                if selectedVideos.count >= 2 {
                    Section(header: Text(isEN ? "2. Merge \(selectedVideos.count) Videos" : "2. 多段影片無縫合併（已選 \(selectedVideos.count) 段）")) {
                        Button(isEN ? "Merge Selected Videos into One" : "一鍵合併已選影片並儲存至相簿") {
                            runMerge()
                        }.disabled(isWorking).foregroundColor(.blue).bold()
                    }
                }

                if !statusText.isEmpty {
                    Section { Text(statusText).foregroundColor(.green).font(.footnote) }
                }
            }
            .navigationTitle(isEN ? "Quick Video Editor" : "極速剪片工坊")
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button(isEN ? "Done" : "完成") { dismiss() } } }
            .onAppear {
                if let d = selectedVideos.first?.asset.duration, d > 0 {
                    maxDuration = d; endSec = d
                }
            }
        }
    }

    private func runTrim(asset: PHAsset) {
        isWorking = true; statusText = isEN ? "Processing..." : "正在剪輯輸出..."
        Task {
            let ok = await VideoEditorEngine.trimAndSpeedVideo(asset: asset, startSec: startSec, endSec: endSec, speed: speed)
            await MainActor.run { statusText = ok ? "✅ 剪輯完成並已儲存至相簿！" : "❌ 剪輯失敗"; isWorking = false }
        }
    }

    private func runMerge() {
        isWorking = true; statusText = isEN ? "Merging..." : "正在合併影片..."
        Task {
            let ok = await VideoEditorEngine.mergeVideos(items: selectedVideos)
            await MainActor.run { statusText = ok ? "✅ 合併完成並已儲存至相簿！" : "❌ 合併失敗"; isWorking = false }
        }
    }
}
