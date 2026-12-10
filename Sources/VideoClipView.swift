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
    @State private var timeObserver: Any?
    @State private var isSeeking = false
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
                // 1. 上方大畫面「零延遲所見即所得」預覽畫布
                livePreviewCanvas
                    .frame(maxWidth: .infinity).frame(height: 285).cornerRadius(14).padding(.horizontal, 12)

                // 2. 播放控制與分割欄
                HStack {
                    Button { splitAtPlayhead() } label: {
                        Label("分割", systemImage: "scissors").font(.caption.bold()).padding(.horizontal, 10).padding(.vertical, 5).background(Color.white.opacity(0.15)).cornerRadius(8)
                    }.tint(.yellow)
                    Spacer()
                    Button { togglePlay() } label: { Image(systemName: isPlaying ? "pause.fill" : "play.fill").font(.title2).foregroundColor(.white) }
                    Spacer()
                    Text("\(fmt(currentTime)) / \(fmt(totalDuration))").font(.caption.monospacedDigit()).foregroundColor(.gray)
                }.padding(.horizontal, 18)

                // 3. 可拖動紅線＋多段膠卷軌道
                CapCutTimelineView(segments: segments, subtitles: subtitles, totalDuration: totalDuration, currentTime: $currentTime, selectedSegIdx: $selectedIdx, onTapTransition: cycleTransition) { sec in
                    scrubTo(sec)
                }.padding(.horizontal, 12)

                // 4. 工具面板與底部圖示欄
                bottomToolPanel.padding(.horizontal, 12)
                capCutBottomIconBar
            }
            .background(Color.black.ignoresSafeArea()).preferredColorScheme(.dark)
            .navigationTitle("剪片工作台").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("關閉") { cleanupPlayer(); dismiss() }.foregroundColor(.white) }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isExporting ? "匯出中..." : "匯出") { exportFinalVideo() }
                        .font(.subheadline.bold()).padding(.horizontal, 12).padding(.vertical, 5)
                        .background(Color.pink).foregroundColor(.white).cornerRadius(8).disabled(isExporting || segments.isEmpty)
                }
            }
            .fileImporter(isPresented: $showAudioPicker, allowedContentTypes: [.audio]) { r in if case .success(let u) = r { bgmURL = u; Task { await rebuildPlayerItem(seekTo: currentTime) } } }
            .task { await initSegments() }
            .onDisappear { cleanupPlayer() }
        }
    }
    private var previewAspectRatio: CGFloat? {
        switch cfg.ratio {
        case .original: return nil
        case .r9_16: return 9.0 / 16.0
        case .r16_9: return 16.0 / 9.0
        case .r1_1: return 1.0
        }
    }

    private var livePreviewCanvas: some View {
        ZStack {
            Color(white: 0.08)
            ZStack {
                if cfg.ratio != .original && cfg.blurBg {
                    RawAVPlayerLayerView(player: player, gravity: .resizeAspectFill)
                        .scaleEffect(1.25).blur(radius: 18).opacity(0.65)
                }
                RawAVPlayerLayerView(player: player, gravity: .resizeAspect)
                    .scaleEffect(x: cfg.mirror ? -1 : 1, y: 1)
                    .saturation(cfg.filter == .vivid ? 1.38 : (cfg.filter == .mono ? 0 : 1))
                    .contrast(cfg.filter == .vintage ? 1.15 : 1)

                if let activeSub = subtitles.first(where: { currentTime >= $0.startSec && currentTime <= $0.endSec }) {
                    VStack {
                        Spacer()
                        Text(activeSub.text).font(.system(size: 16, weight: .heavy)).foregroundColor(.white)
                            .padding(.horizontal, 10).padding(.vertical, 4).background(.black.opacity(0.6)).cornerRadius(6)
                            .padding(.bottom, 16)
                    }
                }

                if let split = splitFilterRatio {
                    GeometryReader { g in
                        Rectangle().fill(Color.white).frame(width: 2.5).offset(x: g.size.width * split)
                            .gesture(DragGesture().onChanged { v in splitFilterRatio = max(0.05, min(0.95, v.location.x / g.size.width)) })
                    }
                }
            }
            .aspectRatio(previewAspectRatio, contentMode: .fit)
            .clipped()
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(cfg.ratio == .original ? 0 : 0.35), lineWidth: 1))
        }
    }

    private var capCutBottomIconBar: some View {
        let items: [(String, String, Int)] = [("剪輯變速", "scissors", 0), ("畫布比例", "aspectratio", 1), ("濾鏡鏡像", "camera.filters", 2), ("字幕貼紙", "textformat", 3), ("配樂原聲", "music.note", 4)]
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
            if !statusMsg.isEmpty { Text(statusMsg).font(.caption).foregroundColor(.yellow) }
            if activeTool == 0 {
                HStack {
                    Button("刪除選中段", role: .destructive) {
                        if segments.count > 1 {
                            segments.remove(at: min(selectedIdx, segments.count - 1)); selectedIdx = 0
                            statusMsg = "🗑️ 已刪除片段（剩 \(segments.count) 段）"
                            Task { await rebuildPlayerItem(seekTo: 0) }
                        } else { statusMsg = "⚠️ 至少保留一段影片" }
                    }.font(.caption.bold())
                    Spacer()
                    if segments.indices.contains(selectedIdx) {
                        Picker("速度", selection: Binding(get: { segments[selectedIdx].speed }, set: { segments[selectedIdx].speed = $0; Task { await rebuildPlayerItem(seekTo: currentTime) } })) {
                            Text("0.5x").tag(0.5); Text("1x").tag(1.0); Text("1.5x").tag(1.5); Text("2x").tag(2.0)
                        }.pickerStyle(.segmented).frame(width: 200)
                    }
                }
            } else if activeTool == 1 {
                Picker("比例", selection: $cfg.ratio) { ForEach(VideoAspectRatio.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                HStack {
                    Picker("動畫", selection: $cfg.anim) { ForEach(VideoAnimStyle.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                    Toggle("模糊底", isOn: $cfg.blurBg).labelsHidden(); Text("模糊底").font(.caption)
                }
            } else if activeTool == 2 {
                Picker("濾鏡", selection: $cfg.filter) { ForEach(VideoFilterStyle.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                HStack {
                    Toggle("左右鏡像", isOn: $cfg.mirror)
                    Toggle("分屏對比線", isOn: Binding(get: { splitFilterRatio != nil }, set: { splitFilterRatio = $0 ? 0.5 : nil }))
                }.font(.caption)
            } else if activeTool == 3 {
                HStack {
                    TextField("在紅線位置加字幕...", text: $subInput).textFieldStyle(.roundedBorder)
                    Button("加入") {
                        guard !subInput.isEmpty else { return }
                        subtitles.append(SubtitleOverlayItem(text: subInput, startSec: currentTime, endSec: min(totalDuration, currentTime + 2.5)))
                        statusMsg = "✅ 已加入字幕（\(fmt(currentTime))）"; subInput = ""
                    }.buttonStyle(.borderedProminent).tint(.pink)
                }
            } else {
                HStack {
                    Toggle("原聲靜音", isOn: $muteAudio).onChange(of: muteAudio) { _ in Task { await rebuildPlayerItem(seekTo: currentTime) } }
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
        await MainActor.run { segments = list; startTimeObserver() }
        await rebuildPlayerItem(seekTo: 0)
    }

    private func rebuildPlayerItem(seekTo sec: Double) async {
        guard let comp = await CapCutProjectEngine.buildLiveComposition(segments: segments, mute: muteAudio, bgmURL: bgmURL) else { return }
        let item = AVPlayerItem(asset: comp)
        await MainActor.run {
            player.replaceCurrentItem(with: item)
            player.seek(to: CMTime(seconds: sec, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        }
    }

    private func scrubTo(_ sec: Double) {
        if isPlaying { player.pause(); isPlaying = false }
        guard !isSeeking else { return }
        isSeeking = true
        player.seek(to: CMTime(seconds: sec, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { _ in isSeeking = false }
    }

    private func startTimeObserver() {
        cleanupPlayer()
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.05, preferredTimescale: 600), queue: .main) { t in
            if isPlaying {
                currentTime = CMTimeGetSeconds(t)
                if currentTime >= totalDuration - 0.05 { isPlaying = false; player.pause(); currentTime = 0; player.seek(to: .zero) }
            }
        }
    }

    private func cleanupPlayer() { player.pause(); if let obs = timeObserver { player.removeTimeObserver(obs); timeObserver = nil } }

    private func splitAtPlayhead() {
        var acc = 0.0
        for i in segments.indices {
            let end = acc + segments[i].duration
            if currentTime > acc + 0.15 && currentTime < end - 0.15 {
                let splitPoint = segments[i].trimStart + (currentTime - acc) * segments[i].speed
                var p1 = segments[i]; p1.trimEnd = splitPoint
                var p2 = segments[i]; p2.trimStart = splitPoint
                segments.replaceSubrange(i...i, with: [p1, p2]); selectedIdx = i + 1
                statusMsg = "✂️ 已於 \(fmt(currentTime)) 分割（共 \(segments.count) 段）"
                Task { await rebuildPlayerItem(seekTo: currentTime) }; return
            }
            acc = end
        }
        statusMsg = "⚠️ 請先將紅線移到片段中間再按分割"
    }

    private func cycleTransition(at idx: Int) {
        segments[idx].transitionNext = (segments[idx].transitionNext == "無" ? "黑場" : "無")
        statusMsg = "🔄 轉場已切換為：\(segments[idx].transitionNext)"
        Task { await rebuildPlayerItem(seekTo: currentTime) }
    }

    private func togglePlay() { if isPlaying { player.pause(); isPlaying = false } else { player.play(); isPlaying = true } }

    private func exportFinalVideo() {
        isExporting = true; statusMsg = "正在渲染高清成品..."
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
    var gravity: AVLayerVideoGravity = .resizeAspect
    func makeUIView(context: Context) -> PlayerUIView { let v = PlayerUIView(); v.playerLayer.player = player; v.playerLayer.videoGravity = gravity; return v }
    func updateUIView(_ uiView: PlayerUIView, context: Context) { uiView.playerLayer.player = player; uiView.playerLayer.videoGravity = gravity }
    final class PlayerUIView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
        required init?(coder: NSCoder) { fatalError() }
        override init(frame: CGRect) { super.init(frame: frame) }
    }
}
