import SwiftUI
import AVFoundation
import Photos
import PhotosUI

struct ReelsStickerItem: Identifiable {
    let id = UUID()
    var emoji: String
    var posX: CGFloat = 0.5
    var posY: CGFloat = 0.35
    var scale: CGFloat = 1.0
}

struct ReelsEditorSheet: View {
    let initialVideos: [MediaItem]
    let isEN: Bool
    var onSendToCompressor: ((String) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss

    @State private var segments: [VideoClipSegment] = []
    @State private var subtitles: [SubtitleOverlayItem] = []
    @State private var audioTracks: [AudioTrackItem] = []
    @State private var stickers: [ReelsStickerItem] = []

    @State private var selectedSegIdx: Int = 0
    @State private var selectedSubID: UUID? = nil
    @State private var selectedStickerID: UUID? = nil

    @State private var igFilter: IGFilterStyle = .none
    @State private var blurBg: Bool = true
    @State private var muteOriginal: Bool = false

    @State private var player = AVPlayer()
    @State private var isPlaying = false
    @State private var currentTime: Double = 0
    @State private var totalDuration: Double = 0.2
    @State private var timeObserver: Any?

    @State private var activeDock: Int = -1 // -1: 收起面板, 0: 音訊, 1: 文字, 2: AI語音, 3: IG濾鏡, 4: 特效, 5: 貼圖
    @State private var textInput: String = ""
    @State private var textColor: SubtitleColorOption = .white
    @State private var aiLocale: String = "zh-HK"
    @State private var isGeneratingAI = false

    @State private var addVideoItems: [PhotosPickerItem] = []
    @State private var bgmVideoItem: PhotosPickerItem? = nil
    @State private var showAudioImporter = false

    @State private var isExporting = false
    @State private var toastMsg: String? = nil
    @State private var exportedID: String? = nil
    @State private var showCompressAlert = false

    private let stickerPalette = ["🔥", "😂", "❤️", "✨", "👏", "😍", "🎉", "💯", "🎬", "🇭🇰", "🍜", "☕️"]

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 10) {
                // 1. 頂部 IG Edits 極簡導航列
                HStack {
                    Button {
                        cleanup()
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(width: 36, height: 36)
                            .background(Color.white.opacity(0.14))
                            .clipShape(Circle())
                    }
                    .accessibilityLabel("關閉")

                    Spacer()

                    HStack(spacing: 6) {
                        Image(systemName: "film.stack")
                            .foregroundColor(.pink)
                        Text("Reels 極速模式")
                            .font(.subheadline.bold())
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .background(Color.white.opacity(0.12))
                    .clipShape(Capsule())

                    Spacer()

                    Button {
                        exportReels()
                    } label: {
                        HStack(spacing: 4) {
                            Text(isExporting ? "匯出中" : "匯出")
                            Image(systemName: "arrow.right")
                        }
                        .font(.subheadline.bold())
                        .foregroundColor(.white)
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .background(segments.isEmpty || isExporting ? Color.gray : Color.blue)
                        .clipShape(Capsule())
                    }
                    .disabled(segments.isEmpty || isExporting)
                }
                .padding(.horizontal, 14)

                // 2. 全屏 9:16 豎屏預覽主舞台
                GeometryReader { geo in
                    ZStack {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(Color(white: 0.08))

                        RawAVPlayerLayerView(player: player, gravity: .resizeAspect)
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

                        // 可拖動文字層
                        ForEach(subtitles.indices, id: \.self) { idx in
                            let sub = subtitles[idx]
                            if currentTime >= sub.startSec && currentTime <= sub.endSec {
                                Text(sub.text)
                                    .font(.system(size: sub.fontSize * 0.58, weight: .heavy))
                                    .foregroundColor(Color(sub.color.uiColor))
                                    .shadow(color: .black, radius: 3, x: 1, y: 1)
                                    .padding(.horizontal, 8).padding(.vertical, 4)
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(selectedSubID == sub.id ? Color.yellow : Color.clear, lineWidth: 1.5))
                                    .position(x: geo.size.width * sub.posX, y: geo.size.height * sub.posY)
                                    .onTapGesture { selectedSubID = sub.id; activeDock = 1 }
                                    .gesture(DragGesture().onChanged { v in
                                        selectedSubID = sub.id
                                        subtitles[idx].posX = max(0.1, min(0.9, v.location.x / geo.size.width))
                                        subtitles[idx].posY = max(0.1, min(0.9, v.location.y / geo.size.height))
                                    })
                            }
                        }

                        // 可拖動 Emoji 貼圖層
                        ForEach(stickers.indices, id: \.self) { idx in
                            let st = stickers[idx]
                            Text(st.emoji)
                                .font(.system(size: 52 * st.scale))
                                .padding(4)
                                .overlay(Circle().stroke(selectedStickerID == st.id ? Color.cyan : Color.clear, lineWidth: 1.5))
                                .position(x: geo.size.width * st.posX, y: geo.size.height * st.posY)
                                .onTapGesture { selectedStickerID = st.id; activeDock = 5 }
                                .gesture(DragGesture().onChanged { v in
                                    selectedStickerID = st.id
                                    stickers[idx].posX = max(0.08, min(0.92, v.location.x / geo.size.width))
                                    stickers[idx].posY = max(0.08, min(0.92, v.location.y / geo.size.height))
                                })
                        }
                    }
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.2)) { activeDock = -1 }
                    }
                }
                .aspectRatio(9.0 / 16.0, contentMode: .fit)
                .frame(maxHeight: 370)

                // 3. 播放控制與時間碼列（仿 IG Edits 中央列）
                HStack {
                    Button { togglePlay() } label: {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(width: 38, height: 38)
                            .background(Color.white.opacity(0.14))
                            .clipShape(Circle())
                    }
                    .accessibilityLabel(isPlaying ? "暫停" : "播放")

                    Spacer()

                    Text("\(currentTime.fmtTimeString()) / \(totalDuration.fmtTimeString())")
                        .font(.caption.bold().monospacedDigit())
                        .foregroundColor(.white.opacity(0.85))

                    Spacer()

                    if segments.indices.contains(selectedSegIdx), segments.count > 1 {
                        Button(role: .destructive) {
                            segments.remove(at: selectedSegIdx)
                            selectedSegIdx = max(0, selectedSegIdx - 1)
                            rebuildPreview()
                        } label: {
                            Image(systemName: "trash")
                                .font(.subheadline)
                                .foregroundColor(.red)
                                .frame(width: 38, height: 38)
                                .background(Color.white.opacity(0.12))
                                .clipShape(Circle())
                        }
                    } else {
                        Color.clear.frame(width: 38, height: 38)
                    }
                }
                .padding(.horizontal, 18)

                // 4. 仿 IG Edits 膠囊時間軸 ＋ 右側大「＋」加片按鈕
                reelsTimelineStrip
                // 5. 展開的工具抽屜
                if activeDock != -1 {
                    reelsToolDrawer
                        .padding(.horizontal, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                // 6. 底部 6 大快捷功能膠囊列（完全還原 IG Edits 底部列）
                reelsBottomDockBar
                    .padding(.horizontal, 10)
                    .padding(.bottom, 6)
            }

            if let msg = toastMsg {
                VStack {
                    Text(msg)
                        .font(.caption.bold())
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .foregroundColor(.white)
                        .background(Color.black.opacity(0.82), in: Capsule())
                        .padding(.top, 56)
                    Spacer()
                }
            }
        }
        .preferredColorScheme(.dark)
        .fileImporter(isPresented: $showAudioImporter, allowedContentTypes: [.audio]) { handleAudioImport($0) }
        .onChange(of: addVideoItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                for item in items {
                    if let id = item.itemIdentifier,
                       let ph = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject,
                       let av = await VideoEditorEngine.loadAVAsset(for: ph) {
                        let dur = max(0.3, CMTimeGetSeconds((try? await av.load(.duration)) ?? .zero))
                        let thumbs = await VideoEditorEngine.generateThumbnails(for: av, count: 5)
                        let seg = VideoClipSegment(phAssetLocalId: id, asset: av, creationDate: ph.creationDate, maxAssetDuration: dur, trimStart: 0, trimEnd: dur, thumbnails: thumbs)
                        await MainActor.run { segments.append(seg) }
                    }
                }
                await MainActor.run {
                    addVideoItems = []
                    showBanner("✅ 已加入新片段")
                    rebuildPreview()
                }
            }
        }
        .onChange(of: bgmVideoItem) { _, item in
            guard let item = item else { return }
            Task {
                if let id = item.itemIdentifier,
                   let ph = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject,
                   let av = await VideoEditorEngine.loadAVAsset(for: ph) {
                    let d = max(1.0, CMTimeGetSeconds((try? await av.load(.duration)) ?? .zero))
                    let saved = ClipDraftIO.makeDraftAudioSandboxURL(originalName: "ReelsBGM_\(Int(Date().timeIntervalSince1970)).m4a")
                    if let exp = AVAssetExportSession(asset: av, presetName: AVAssetExportPresetAppleM4A) {
                        exp.outputURL = saved.url; exp.outputFileType = .m4a
                        await exp.export()
                        if exp.status == .completed {
                            await MainActor.run {
                                audioTracks = [AudioTrackItem(name: "提取影片配樂", url: saved.url, sandboxFileName: saved.fileName, startSec: 0, durationSec: d)]
                                showBanner("🎵 已從影片提取配樂")
                                rebuildPreview()
                            }
                        }
                    }
                }
                await MainActor.run { bgmVideoItem = nil }
            }
        }
        .confirmationDialog("Reels 匯出成功！是否送入壓縮器瘦身？", isPresented: $showCompressAlert, titleVisibility: .visible) {
            Button("送入壓縮器瘦身") {
                if let lid = exportedID { cleanup(); dismiss(); onSendToCompressor?(lid) }
            }
            Button("留在此處", role: .cancel) {}
        }
        .task { await loadInitialVideos() }
        .onDisappear { cleanup() }
    }

    // MARK: - 仿 IG Edits 時間軸 ＋ 右側大「＋」加片按鈕
    private var reelsTimelineStrip: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(Array($segments.enumerated()), id: \.element.id) { idx, $seg in
                        let segW = max(36, CGFloat(seg.duration) * 34)
                        let isSel = selectedSegIdx == idx
                        HStack(spacing: 0) {
                            if seg.thumbnails.isEmpty {
                                Color.gray.opacity(0.3)
                            } else {
                                ForEach(0..<seg.thumbnails.count, id: \.self) { i in
                                    Image(uiImage: seg.thumbnails[i])
                                        .resizable().scaledToFill()
                                        .frame(width: segW / CGFloat(seg.thumbnails.count), height: 46).clipped()
                                }
                            }
                        }
                        .frame(width: segW, height: 46)
                        .cornerRadius(10)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(isSel ? Color.white : Color.clear, lineWidth: 2.5))
                        .onTapGesture { selectedSegIdx = idx }
                    }
                }
                .padding(.horizontal, 12)
            }
            .frame(height: 52)
            .background(Color.white.opacity(0.06))
            .cornerRadius(12)

            // 右側白色大「＋」加片掣（還原你第 2、3 張截圖）
            PhotosPicker(selection: $addVideoItems, maxSelectionCount: 8, matching: .videos) {
                Image(systemName: "plus")
                    .font(.title3.bold())
                    .foregroundColor(.black)
                    .frame(width: 44, height: 46)
                    .background(Color.white)
                    .cornerRadius(12)
            }
        }
        .padding(.horizontal, 14)
    }

    // MARK: - 底部 6 大快捷膠囊列
    private var reelsBottomDockBar: some View {
        let tabs: [(String, String, Int)] = [
            ("音訊", "music.note", 0),
            ("文字", "textformat", 1),
            ("AI語音", "mic.fill", 2),
            ("IG濾鏡", "camera.filters", 3),
            ("特效", "sparkles", 4),
            ("貼圖", "face.smiling", 5)
        ]
        return HStack(spacing: 6) {
            ForEach(tabs, id: \.2) { title, icon, idx in
                let isSel = activeDock == idx
                Button {
                    withAnimation(.spring(response: 0.28)) {
                        activeDock = (activeDock == idx) ? -1 : idx
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: icon).font(.system(size: 16, weight: .semibold))
                        Text(title).font(.system(size: 10, weight: .bold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .foregroundColor(isSel ? .black : .white)
                    .background(isSel ? Color.white : Color.white.opacity(0.12))
                    .cornerRadius(12)
                }
            }
        }
    }

    // MARK: - 工具抽屜內容
    @ViewBuilder
    private var reelsToolDrawer: some View {
        VStack(spacing: 8) {
            if activeDock == 0 {
                HStack(spacing: 10) {
                    Button("+ 音樂檔") { showAudioImporter = true }.buttonStyle(.borderedProminent).tint(.orange).font(.caption.bold())
                    PhotosPicker(selection: $bgmVideoItem, matching: .videos) {
                        Label("影片抽音", systemImage: "film").font(.caption.bold()).padding(7).background(Color.purple.opacity(0.3)).foregroundColor(.purple).cornerRadius(8)
                    }
                    Toggle("原聲靜音", isOn: $muteOriginal).font(.caption).onChange(of: muteOriginal) { _, _ in rebuildPreview() }
                }
            } else if activeDock == 1 {
                HStack {
                    TextField("輸入花字內容…", text: $textInput).textFieldStyle(.roundedBorder)
                    Picker("", selection: $textColor) {
                        ForEach(SubtitleColorOption.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.frame(width: 75)
                    Button("加入") {
                        guard !textInput.isEmpty else { return }
                        let sub = SubtitleOverlayItem(text: textInput, startSec: 0, endSec: max(2.0, totalDuration), fontSize: 42, color: textColor, posX: 0.5, posY: 0.72)
                        subtitles.append(sub); selectedSubID = sub.id; textInput = ""
                    }.buttonStyle(.borderedProminent).tint(.pink)
                }
            } else if activeDock == 2 {
                HStack {
                    Picker("", selection: $aiLocale) {
                        Text("廣東話").tag("zh-HK"); Text("English").tag("en-US")
                    }.pickerStyle(.segmented).frame(width: 130)
                    Button {
                        runReelsAISubtitles()
                    } label: {
                        HStack(spacing: 4) {
                            if isGeneratingAI { ProgressView().scaleEffect(0.75) }
                            Image(systemName: "sparkles")
                            Text(isGeneratingAI ? "聽寫中…" : "一鍵 AI 上字幕")
                        }.font(.caption.bold()).padding(.horizontal, 12).padding(.vertical, 6).background(Color.blue).foregroundColor(.white).clipShape(Capsule())
                    }.disabled(isGeneratingAI)
                }
            } else if activeDock == 3 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(IGFilterStyle.allCases, id: \.self) { style in
                            Button {
                                igFilter = style
                                rebuildPreview()
                            } label: {
                                Text(style.rawValue).font(.caption.bold())
                                    .padding(.horizontal, 12).padding(.vertical, 7)
                                    .background(igFilter == style ? Color.pink : Color.white.opacity(0.15))
                                    .foregroundColor(.white).clipShape(Capsule())
                            }
                        }
                    }
                }
            } else if activeDock == 4 {
                HStack(spacing: 12) {
                    Toggle("模糊背景填滿 9:16", isOn: $blurBg).font(.caption).onChange(of: blurBg) { _, _ in rebuildPreview() }
                    if segments.indices.contains(selectedSegIdx) {
                        Button("鏡像翻轉") { segments[selectedSegIdx].mirror.toggle(); rebuildPreview() }.font(.caption.bold()).buttonStyle(.bordered)
                    }
                }
            } else if activeDock == 5 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(stickerPalette, id: \.self) { em in
                            Button {
                                let st = ReelsStickerItem(emoji: em)
                                stickers.append(st); selectedStickerID = st.id
                            } label: { Text(em).font(.title2) }
                        }
                        if let sid = selectedStickerID, let idx = stickers.firstIndex(where: { $0.id == sid }) {
                            Button(role: .destructive) { stickers.remove(at: idx); selectedStickerID = nil } label: { Image(systemName: "trash") }
                        }
                    }
                }
            }
        }
        .padding(10)
        .liquidGlassCard(cornerRadius: 16, interactive: true)
    }

    // MARK: - 播放、AI 字幕與 9:16 渲染匯出邏輯
    private func showBanner(_ msg: String) {
        withAnimation { toastMsg = msg }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { withAnimation { toastMsg = nil } }
    }

    private func loadInitialVideos() async {
        var list: [VideoClipSegment] = []
        for item in initialVideos {
            guard let av = await VideoEditorEngine.loadAVAsset(for: item.asset) else { continue }
            let dur = max(0.3, CMTimeGetSeconds((try? await av.load(.duration)) ?? .zero))
            let thumbs = await VideoEditorEngine.generateThumbnails(for: av, count: 5)
            list.append(VideoClipSegment(phAssetLocalId: item.asset.localIdentifier, asset: av, creationDate: item.creationDate, maxAssetDuration: dur, trimStart: 0, trimEnd: dur, thumbnails: thumbs))
        }
        await MainActor.run {
            segments = list
            startTimer()
            rebuildPreview()
        }
    }

    private func rebuildPreview() {
        guard !segments.isEmpty else { return }
        Task {
            guard let built = try? await CapCutProjectEngine.buildComposition(segments: segments, muteOriginal: muteOriginal, originalVol: 1.0, audioTracks: audioTracks),
                  let vComp = try? await buildReelsVideoComposition(comp: built.0, windows: built.2, isPreview: true) else { return }
            let dur = max(0.2, segments.reduce(0.0) { $0 + $1.duration })
            let item = AVPlayerItem(asset: built.0)
            item.videoComposition = vComp
            item.audioMix = built.1
            await MainActor.run {
                totalDuration = dur
                player.replaceCurrentItem(with: item)
                player.play()
                isPlaying = true
            }
        }
    }

    private func buildReelsVideoComposition(comp: AVMutableComposition, windows: [CapCutProjectEngine.SegmentWindow], isPreview: Bool) async throws -> AVVideoComposition {
        let baseVC = try await CapCutProjectEngine.buildUnifiedVideoComposition(for: comp, windows: windows, ratio: .r9_16, blurBg: blurBg, subtitles: subtitles, mosaics: [], splitCompareX: nil, isPreview: isPreview)
        let canvas = baseVC.renderSize
        let filterChoice = igFilter
        let stickerList = stickers
        let subList = subtitles
        let ciCtx = CIContext(options: [.useSoftwareRenderer: false])

        let customVC = try await AVVideoComposition.videoComposition(with: comp) { req in
            let t = CMTimeGetSeconds(req.compositionTime)
            var img = req.sourceImage.clampedToExtent()
            if filterChoice != .none { img = IGFilterEngine.applyCI(filterChoice, to: img) }
            let fit = min(canvas.width / max(1, req.sourceImage.extent.width), canvas.height / max(1, req.sourceImage.extent.height))
            let fgW = req.sourceImage.extent.width * fit, fgH = req.sourceImage.extent.height * fit
            var out = img.cropped(to: req.sourceImage.extent).transformed(by: CGAffineTransform(scaleX: fit, y: fit).translatedBy(x: (canvas.width - fgW) / (2 * fit), y: (canvas.height - fgH) / (2 * fit)))
            if blurBg {
                let bgS = max(canvas.width / max(1, req.sourceImage.extent.width), canvas.height / max(1, req.sourceImage.extent.height)) * 1.1
                let bg = img.applyingGaussianBlur(sigma: 26).transformed(by: CGAffineTransform(scaleX: bgS, y: bgS)).cropped(to: CGRect(origin: .zero, size: canvas))
                out = out.composited(over: bg)
            }
            if !isPreview {
                let overlayImg = UIGraphicsImageRenderer(size: canvas).image { _ in
                    let scale = canvas.width / 390.0
                    for sub in subList where t >= sub.startSec && t <= sub.endSec {
                        let attrs: [NSAttributedString.Key: Any] = [
                            .font: UIFont.systemFont(ofSize: sub.fontSize * scale * 0.58, weight: .heavy),
                            .foregroundColor: sub.color.uiColor,
                            .strokeColor: UIColor.black,
                            .strokeWidth: -3.5
                        ]
                        let sz = (sub.text as NSString).size(withAttributes: attrs)
                        (sub.text as NSString).draw(at: CGPoint(x: canvas.width * sub.posX - sz.width / 2, y: canvas.height * sub.posY - sz.height / 2), withAttributes: attrs)
                    }
                    for st in stickerList {
                        let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 52 * st.scale * scale)]
                        let sz = (st.emoji as NSString).size(withAttributes: attrs)
                        (st.emoji as NSString).draw(at: CGPoint(x: canvas.width * st.posX - sz.width / 2, y: canvas.height * st.posY - sz.height / 2), withAttributes: attrs)
                    }
                }
                if let ciOver = CIImage(image: overlayImg) { out = ciOver.composited(over: out) }
            }
            req.finish(with: out.cropped(to: CGRect(origin: .zero, size: canvas)), context: ciCtx)
        }
        guard let mut = customVC.mutableCopy() as? AVMutableVideoComposition else { return baseVC }
        mut.renderSize = canvas
        return mut
    }

    private func runReelsAISubtitles() {
        guard !segments.isEmpty, !isGeneratingAI else { return }
        isGeneratingAI = true
        Task {
            if let built = try? await CapCutProjectEngine.buildComposition(segments: segments, muteOriginal: false, originalVol: 1.0, audioTracks: audioTracks),
               let subs = try? await AISubtitleEngine.generateSubtitles(from: built.0, localeID: aiLocale) {
                await MainActor.run {
                    subtitles.append(contentsOf: subs)
                    isGeneratingAI = false
                    showBanner("✅ 已生成 \(subs.count) 條字幕")
                }
            } else {
                await MainActor.run { isGeneratingAI = false; showBanner("⚠️ 未偵測到清晰人聲") }
            }
        }
    }

    private func handleAudioImport(_ res: Result<URL, Error>) {
        guard case .success(let u) = res else { return }
        let ok = u.startAccessingSecurityScopedResource()
        defer { if ok { u.stopAccessingSecurityScopedResource() } }
        let saved = ClipDraftIO.makeDraftAudioSandboxURL(originalName: u.lastPathComponent)
        if (try? FileManager.default.copyItem(at: u, to: saved.url)) != nil {
            Task {
                let d = max(1.0, CMTimeGetSeconds((try? await AVURLAsset(url: saved.url).load(.duration)) ?? .zero))
                await MainActor.run {
                    audioTracks = [AudioTrackItem(name: u.lastPathComponent, url: saved.url, sandboxFileName: saved.fileName, startSec: 0, durationSec: d)]
                    showBanner("🎵 已加入背景音樂")
                    rebuildPreview()
                }
            }
        }
    }

    private func togglePlay() {
        if isPlaying { player.pause(); isPlaying = false } else { player.play(); isPlaying = true }
    }

    private func startTimer() {
        if let obs = timeObserver { player.removeTimeObserver(obs) }
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.05, preferredTimescale: 600), queue: .main) { t in
            if isPlaying {
                currentTime = CMTimeGetSeconds(t)
                if currentTime >= totalDuration - 0.05 { currentTime = 0; player.seek(to: .zero) }
            }
        }
    }

    private func cleanup() {
        player.pause()
        if let obs = timeObserver { player.removeTimeObserver(obs); timeObserver = nil }
    }

    private func exportReels() {
        isExporting = true
        showBanner("🎬 正在渲染 9:16 Reels…")
        Task {
            if let built = try? await CapCutProjectEngine.buildComposition(segments: segments, muteOriginal: muteOriginal, originalVol: 1.0, audioTracks: audioTracks),
               let vComp = try? await buildReelsVideoComposition(comp: built.0, windows: built.2, isPreview: false),
               let lid = await VideoEffectsEngine.exportFinal(comp: built.0, videoComp: vComp, date: segments.first?.creationDate) {
                await MainActor.run {
                    isExporting = false
                    exportedID = lid
                    showCompressAlert = true
                }
            } else {
                await MainActor.run { isExporting = false; showBanner("❌ 匯出失敗") }
            }
        }
    }
}