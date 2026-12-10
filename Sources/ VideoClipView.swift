import SwiftUI
import AVKit

struct VideoClipSheet: View {
    let selectedVideos: [MediaItem]
    let isEN: Bool
    @Environment(\.dismiss) private var dismiss

    @State private var player: AVPlayer?
    @State private var avAsset: AVAsset?
    @State private var thumbnails: [UIImage] = []
    @State private var duration: Double = 10
    @State private var startSec: Double = 0
    @State private var endSec: Double = 10
    @State private var cutMiddle = false
    @State private var speed: Double = 1.0
    @State private var muteAudio = false
    @State private var bgmURL: URL?
    @State private var showAudioPicker = false
    @State private var cfg = VideoEditConfig()
    @State private var activeTab = 0
    @State private var fadeTransition = true
    @State private var isExporting = false
    @State private var statusMsg = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                // 1. 上方實時播放器預覽區
                ZStack {
                    Color.black
                    if let p = player {
                        VideoPlayer(player: p)
                            .scaleEffect(x: cfg.mirror ? -1 : 1, y: 1)
                            .saturation(cfg.filter == .vivid ? 1.35 : (cfg.filter == .mono ? 0 : 1))
                            .contrast(cfg.filter == .vintage ? 1.15 : 1)
                    } else { ProgressView().tint(.white) }
                    if !cfg.watermark.isEmpty {
                        VStack { Spacer(); Text(cfg.watermark).font(.caption.bold()).foregroundColor(.white).padding(6).background(.black.opacity(0.5)).cornerRadius(6).padding(.bottom, 28) }
                    }
                }
                .frame(height: 230).cornerRadius(16).padding(.horizontal)

                // 2. 中間可視化膠卷時間軸
                VideoTimelineView(thumbnails: thumbnails, totalDuration: duration, startSec: $startSec, endSec: $endSec, cutMiddle: cutMiddle) { sec in
                    player?.seek(to: CMTime(seconds: sec, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
                }.padding(.horizontal)

                // 3. 底部《剪影》風格工具切換列
                Picker("", selection: $activeTab) {
                    Text("剪輯變速").tag(0); Text("比例特效").tag(1); Text("文字配樂").tag(2); Text("多段轉場").tag(3)
                }.pickerStyle(.segmented).padding(.horizontal)

                toolPanelView.padding(.horizontal)
                Spacer()
                exportBottomBar
            }
            .background(Color.black.ignoresSafeArea())
            .preferredColorScheme(.dark)
            .navigationTitle(isEN ? "Pro Video Studio" : "專業剪片工坊")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(isEN ? "Close" : "關閉") { player?.pause(); dismiss() } } }
            .fileImporter(isPresented: $showAudioPicker, allowedContentTypes: [.audio]) { res in if case .success(let u) = res { bgmURL = u } }
            .task { await loadInitialVideo() }
        }
    }

    @ViewBuilder
    private var toolPanelView: some View {
        VStack(spacing: 12) {
            if activeTab == 0 {
                Picker("模式", selection: $cutMiddle) { Text("保留選取段").tag(false); Text("剪走中間段").tag(true) }.pickerStyle(.segmented)
                HStack {
                    Text("速度：\(String(format: "%.1fx", speed))").font(.subheadline)
                    Picker("", selection: $speed) {
                        Text("0.5x").tag(0.5); Text("1.0x").tag(1.0); Text("1.5x").tag(1.5); Text("2.0x").tag(2.0); Text("4.0x").tag(4.0)
                    }.pickerStyle(.segmented)
                }
            } else if activeTab == 1 {
                Picker("比例", selection: $cfg.ratio) { ForEach(VideoAspectRatio.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                Picker("動畫", selection: $cfg.anim) { ForEach(VideoAnimStyle.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                HStack {
                    Picker("濾鏡", selection: $cfg.filter) { ForEach(VideoFilterStyle.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    Spacer()
                    Toggle("模糊背景", isOn: $cfg.blurBg).labelsHidden(); Text("模糊背景").font(.caption)
                    Toggle("鏡像", isOn: $cfg.mirror).labelsHidden(); Text("鏡像").font(.caption)
                }
            } else if activeTab == 2 {
                TextField("輸入影片水印 / 標題文字...", text: $cfg.watermark).textFieldStyle(.roundedBorder)
                HStack {
                    Toggle("原片靜音", isOn: $muteAudio)
                    Spacer()
                    Button(bgmURL == nil ? "匯入配樂" : "已選配樂 ✓") { showAudioPicker = true }.buttonStyle(.bordered)
                }
            } else {
                Text("已選 \(selectedVideos.count) 段影片準備合併").font(.subheadline)
                Toggle("片段之間加入 0.4s 黑場過渡", isOn: $fadeTransition)
                Button("一鍵合併所有已選影片") { runMerge() }.buttonStyle(.borderedProminent).disabled(selectedVideos.count < 2 || isExporting)
            }
        }
        .padding(14).background(Color.white.opacity(0.08)).cornerRadius(14)
    }

    private var exportBottomBar: some View {
        VStack(spacing: 6) {
            if !statusMsg.isEmpty { Text(statusMsg).font(.caption).foregroundColor(.green) }
            Button { runExport() } label: {
                HStack { if isExporting { ProgressView().tint(.black) }; Text(isExporting ? "正在渲染匯出..." : "匯出高清成品至相簿").font(.headline) }
                    .frame(maxWidth: .infinity).padding(.vertical, 14).background(Color.yellow).foregroundColor(.black).cornerRadius(14)
            }.disabled(isExporting || avAsset == nil)
        }.padding(.horizontal).padding(.bottom, 10)
    }

    private func loadInitialVideo() async {
        guard let first = selectedVideos.first, let av = await VideoEditorEngine.loadAVAsset(for: first.asset) else { return }
        let dur = CMTimeGetSeconds((try? await av.load(.duration)) ?? .zero)
        let thumbs = await VideoEditorEngine.generateThumbnails(for: av, count: 10)
        await MainActor.run {
            avAsset = av; duration = max(0.5, dur); endSec = duration; thumbnails = thumbs
            player = AVPlayer(playerItem: AVPlayerItem(asset: av))
        }
    }

    private func runExport() {
        guard let src = avAsset else { return }
        isExporting = true; statusMsg = "正在渲染特效與音畫..."
        Task {
            guard let comp = await VideoEditorEngine.buildTrimmedComp(src: src, start: startSec, end: endSec, cutMiddle: cutMiddle, speed: speed, mute: muteAudio, bgmURL: bgmURL) else {
                await MainActor.run { isExporting = false; statusMsg = "❌ 剪輯失敗" }; return
            }
            let vComp = await VideoEffectsEngine.makeVideoComposition(for: comp, cfg: cfg)
            let ok = await VideoEffectsEngine.exportFinal(comp: comp, videoComp: vComp, date: selectedVideos.first?.creationDate)
            await MainActor.run { isExporting = false; statusMsg = ok ? "✅ 已鎖死原日期儲存至相簿！" : "❌ 匯出失敗" }
        }
    }

    private func runMerge() {
        isExporting = true; statusMsg = "正在合併多段影片..."
        Task {
            let ok = await VideoEffectsEngine.mergeWithTransition(items: selectedVideos, fadeBlack: fadeTransition)
            await MainActor.run { isExporting = false; statusMsg = ok ? "✅ 多段影片已合併並儲存！" : "❌ 合併失敗" }
        }
    }
}

