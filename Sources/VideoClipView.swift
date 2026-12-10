import SwiftUI
import AVFoundation

struct VideoClipSheet: View {
    let selectedVideos: [MediaItem]
    let isEN: Bool
    @Environment(\.dismiss) private var dismiss

    @State private var segments: [VideoClipSegment] = []
    @State private var subtitles: [SubtitleOverlayItem] = []
    @State private var selectedIdx = 0
    @State private var currentTime: Double = 0
    @State private var isPlaying = false
    @State private var player = AVPlayer()
    @State private var cfg = VideoEditConfig()
    @State private var splitFilterRatio: CGFloat? = nil
    @State private var muteAudio = false
    @State private var bgmURL: URL?
    @State private var showAudioPicker = false
    @State private var activeTool = 0
    @State private var subInput = ""
    @State private var isExporting = false
    @State private var statusMsg = ""

    private var totalDuration: Double { max(0.2, segments.reduce(0) { $0 + $1.duration + ($1.transitionNext == "黑場" ? 0.35 : 0) }) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                // 1. 上方大畫面「所見即所得」實時預覽畫布
                ZStack {
                    Color(white: 0.08)
                    RawAVPlayerLayerView(player: player)
                    if let split = splitFilterRatio {
                        GeometryReader { g in
                            Rectangle().fill(Color.white).frame(width: 2).offset(x: g.size.width * split)
                                .gesture(DragGesture().onChanged { v in splitFilterRatio = max(0.05, min(0.95, v.location.x / g.size.width)); Task { await refreshPreview() } })
                        }
                    }
                }
                .frame(maxWidth: .infinity).frame(height: 290).cornerRadius(14).padding(.horizontal, 12)

                // 2. 《剪影》中間播放控制與精準時間碼列
                HStack {
                    Button { splitAtPlayhead() } label: { Label("分割", systemImage: "scissors").font(.caption.bold()) }.tint(.white)
                    Spacer()
                    Button { togglePlay() } label: { Image(systemName: isPlaying ? "pause.fill" : "play.fill").font(.title2).foregroundColor(.white) }
                    Spacer()
                    Text("\(fmt(currentTime)) / \(fmt(totalDuration))").font(.caption.monospacedDigit()).foregroundColor(.gray)
                }.padding(.horizontal, 20)

                // 3. 中層可左右滑動多段膠卷軌道
                CapCutTimelineView(segments: segments, subtitles: subtitles, totalDuration: totalDuration, currentTime: $currentTime, selectedSegIdx: $selectedIdx, onTapTransition: cycleTransition) { sec in
                    isPlaying = false; player.pause()
                    player.seek(to: CMTime(seconds: sec, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
                }

                // 4. 下層工具面板＋《剪影》底部圖示欄
                bottomToolPanel.padding(.horizontal, 12)
                capCutBottomIconBar
            }
            .background(Color.black.ignoresSafeArea()).preferredColorScheme(.dark)
            .navigationTitle("剪片工作台").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("關閉") { player.pause(); dismiss() }.foregroundColor(.white) }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isExporting ? "匯出中..." : "匯出") { exportFinalVideo() }
                        .font(.subheadline.bold()).padding(.horizontal, 12).padding(.vertical, 5)
                        .background(Color.pink).foregroundColor(.white).cornerRadius(8).disabled(isExporting || segments.isEmpty)
                }
            }
            .fileImporter(isPresented: $showAudioPicker, allowedContentTypes: [.audio]) { r in if case .success(let u) = r { bgmURL = u; Task { await refreshPreview() } } }
            .task { await initSegments() }
        }
    }

    private var capCutBottomIconBar: some View {
        let items: [(String, String, Int)] = [("剪輯變速", "scissors", 0), ("畫布動畫", "aspectratio", 1), ("濾鏡對比", "camera.filters", 2), ("字幕貼紙", "textformat", 3), ("配樂原聲", "music.note", 4)]
        return HStack {
            ForEach(items, id: \.2) { title, icon, idx in
                Button { activeTool = idx } label: {
                    VStack(spacing: 4) {
                        Image(systemName: icon).font(.system(size: 18))
                        Text(title).font(.system(size: 10))
                    }.frame(maxWidth: .infinity).foregroundColor(activeTool == idx ? .pink : .white.opacity(0.75))
                }
            }
        }.padding(.vertical, 8).background(Color(white: 0.08))
    }

    @ViewBuilder
    private var bottomToolPanel: some View {
        VStack(spacing: 10) {
            if !statusMsg.isEmpty { Text(statusMsg).font(.caption).foregroundColor(.green) }
            if activeTool == 0 {
                HStack {
                    Button("刪除當前段", role: .destructive) { if segments.count > 1 { segments.remove(at: min(selectedIdx, segments.count - 1)); selectedIdx = 0; Task { await refreshPreview() } } }.font(.caption.bold())
                    Spacer()
                    if segments.indices.contains(selectedIdx) {
                        Picker("速度", selection: Binding(get: { segments[selectedIdx].speed }, set: { segments[selectedIdx].speed = $0; Task { await refreshPreview() } })) {
                            Text("0.5x").tag(0.5); Text("1x").tag(1.0); Text("1.5x").tag(1.5); Text("2x").tag(2.0)
                        }.pickerStyle(.segmented).frame(width: 200)
                    }
                }
            } else if activeTool == 1 {
                Picker("比例", selection: $cfg.ratio) { ForEach(VideoAspectRatio.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).onChange(of: cfg.ratio) { _ in Task { await refreshPreview() } }
                HStack {
                    Picker("動畫", selection: $cfg.anim) { ForEach(VideoAnimStyle.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).onChange(of: cfg.anim) { _ in Task { await refreshPreview() } }
                    Toggle("模糊底", isOn: $cfg.blurBg).labelsHidden().onChange(of: cfg.blurBg) { _ in Task { await refreshPreview() } }; Text("模糊底").font(.caption)
                }
            } else if activeTool == 2 {
                Picker("濾鏡", selection: $cfg.filter) { ForEach(VideoFilterStyle.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).onChange(of: cfg.filter) { _ in Task { await refreshPreview() } }
                HStack {
                    Toggle("左右鏡像", isOn: $cfg.mirror).onChange(of: cfg.mirror) { _ in Task { await refreshPreview() } }
                    Toggle("分屏對比線", isOn: Binding(get: { splitFilterRatio != nil }, set: { splitFilterRatio = $0 ? 0.5 : nil; Task { await refreshPreview() } }))
                }.font(.caption)
            } else if activeTool == 3 {
                HStack {
                    TextField("在當前指針位置加入字幕...", text: $subInput).textFieldStyle(.roundedBorder)
                    Button("加入") {
                        guard !subInput.isEmpty else { return }
                        subtitles.append(SubtitleOverlayItem(text: subInput, startSec: currentTime, endSec: min(totalDuration, currentTime + 2.5)))
                        subInput = ""; Task { await refreshPreview() }
                    }.buttonStyle(.borderedProminent).tint(.pink)
                }
            } else {
                HStack {
                    Toggle("原聲靜音", isOn: $muteAudio).onChange(of: muteAudio) { _ in Task { await refreshPreview() } }
                    Button(bgmURL == nil ? "匯入音樂" : "已加配樂 ✓") { showAudioPicker = true }.buttonStyle(.bordered)
                }.font(.caption)
            }
        }.padding(10).background(Color.white.opacity(0.07)).cornerRadius(12)
    }

    private func initSegments() async {
        var list: [VideoClipSegment] = []
        for item in selectedVideos {
            guard let av = await VideoEditorEngine.loadAVAsset(for: item.asset) else { continue }
            let dur = max(0.3, CMTimeGetSeconds((try? await av.load(.duration)) ?? .zero))
            let thumbs = await VideoEditorEngine.generateThumbnails(for: av, count: 6)
            list.append(VideoClipSegment(asset: av, creationDate: item.creationDate, trimStart: 0, trimEnd: dur, thumbnails: thumbs))
        }
        await MainActor.run { segments = list }
        await refreshPreview()
    }

    private func refreshPreview() async {
        guard let comp = await CapCutProjectEngine.buildLiveComposition(segments: segments, mute: muteAudio, bgmURL: bgmURL) else { return }
        let vComp = await CapCutProjectEngine.buildLiveVideoComposition(for: comp, cfg: cfg, subtitles: subtitles, splitCompareX: splitFilterRatio)
        let item = AVPlayerItem(asset: comp); item.videoComposition = vComp
        await MainActor.run { player.replaceCurrentItem(with: item); player.seek(to: CMTime(seconds: currentTime, preferredTimescale: 600)) }
    }

    private func splitAtPlayhead() {
        var acc = 0.0
        for i in segments.indices {
            let end = acc + segments[i].duration
            if currentTime > acc + 0.25 && currentTime < end - 0.25 {
                let splitPoint = segments[i].trimStart + (currentTime - acc) * segments[i].speed
                var firstPart = segments[i]; firstPart.trimEnd = splitPoint
                var secondPart = segments[i]; secondPart.trimStart = splitPoint
                segments.replaceSubrange(i...i, with: [firstPart, secondPart])
                Task { await refreshPreview() }; break
            }
            acc = end
        }
    }

    private func cycleTransition(at idx: Int) {
        let modes = ["無", "黑場"]
        let cur = modes.firstIndex(of: segments[idx].transitionNext) ?? 0
        segments[idx].transitionNext = modes[(cur + 1) % modes.count]
        Task { await refreshPreview() }
    }

    private func togglePlay() {
        if isPlaying { player.pause(); isPlaying = false } else { player.play(); isPlaying = true }
    }

    private func exportFinalVideo() {
        isExporting = true; statusMsg = "正在渲染匯出..."
        Task {
            guard let comp = await CapCutProjectEngine.buildLiveComposition(segments: segments, mute: muteAudio, bgmURL: bgmURL) else {
                await MainActor.run { isExporting = false; statusMsg = "❌ 匯出失敗" }; return
            }
            let vComp = await CapCutProjectEngine.buildLiveVideoComposition(for: comp, cfg: cfg, subtitles: subtitles, splitCompareX: nil)
            let ok = await VideoEffectsEngine.exportFinal(comp: comp, videoComp: vComp, date: segments.first?.creationDate)
            await MainActor.run { isExporting = false; statusMsg = ok ? "✅ 已鎖死原日期儲存至相簿！" : "❌ 匯出失敗" }
        }
    }

    private func fmt(_ s: Double) -> String { String(format: "%02d:%04.1f", Int(s) / 60, s.truncatingRemainder(dividingBy: 60)) }
}

struct RawAVPlayerLayerView: UIViewRepresentable {
    let player: AVPlayer
    func makeUIView(context: Context) -> PlayerUIView { let v = PlayerUIView(); v.playerLayer.player = player; return v }
    func updateUIView(_ uiView: PlayerUIView, context: Context) { uiView.playerLayer.player = player }
    final class PlayerUIView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
        override init(frame: CGRect) { super.init(frame: frame); playerLayer.videoGravity = .resizeAspect }
        required init?(coder: NSCoder) { fatalError() }
    }
}
