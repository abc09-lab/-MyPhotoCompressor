import SwiftUI
import AVFoundation
import Photos
import PhotosUI
struct ToastOverlay: ViewModifier {
    @Binding var show: Bool
    let message: String
    func body(content: Content) -> some View {
        ZStack {
            content
            if show {
                Text(message).font(.subheadline.bold())
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .foregroundColor(.white)
                    .background(Color.black.opacity(0.82), in: Capsule())
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                            withAnimation(.spring()) { show = false }
                        }
                    }
            }
        }
    }
}
extension View {
    func toast(isPresented: Binding<Bool>, message: String) -> some View {
        self.modifier(ToastOverlay(show: isPresented, message: message))
    }
}
struct OnboardingTipSheet: View {
    @Binding var show: Bool
    var body: some View {
        VStack(spacing: 12) {
            Text("剪片工作台快速入門").font(.headline)
            Divider()
            Text("點擊影片片段 → 黃色手柄可裁剪片段")
            Text("片段中間「+」按鈕：選擇轉場效果")
            Text("字幕：時間軸編輯，預覽畫布框拖動改位置")
            Text("音軌：左右白色手柄裁剪音樂長度")
            Text("打格仔：新增馬賽克，預覽畫布直接拖動虛線框")
            Spacer().frame(height: 8)
            Button("明白，開始編輯") {
                UserDefaults.standard.set(true, forKey: "hasShownTimelineOnboarding")
                show = false
            }
            .buttonStyle(.borderedProminent)
            .tint(AppThemeTokens.brandAccent(for: .dark))
        }
        .padding(20)
        .frame(maxWidth: .infinity)
    }
}
struct VideoClipSheet: View {
    let selectedVideos: [MediaItem]
    let isEN: Bool
    var onSendToCompressor: ((String) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var glassTabNS
    private let brandAccent = AppThemeTokens.brandAccent(for: .dark)
    private let signalDestructive = AppThemeTokens.signalDestructive(for: .dark)
    @State private var segments: [VideoClipSegment] = []
    @State private var subtitles: [SubtitleOverlayItem] = []
    @State private var mosaics: [MosaicOverlayItem] = []
    @State private var selectedMosaicID: UUID? = nil
    @State private var audioTracks: [AudioTrackItem] = []
    @State private var undoStack: [EditorSnapshot] = []
    @State private var redoStack: [EditorSnapshot] = []
    @State private var selectedSegIdx = 0
    @State private var selectedSubID: UUID? = nil
    @State private var selectedAudioID: UUID? = nil
    @State private var zoomScale: CGFloat = 1.0
    @State private var currentTime: Double = 0
    @State private var isPlaying = false
    @State private var player = AVPlayer()
    @State private var timeObserver: Any?
    @State private var rebuildTask: Task<Void, Never>? = nil
    @State private var isSeeking = false
    @State private var ratio: VideoAspectRatio = .original
    @State private var blurBg = true
    @State private var splitFilterRatio: CGFloat? = nil
    @State private var muteOriginal = false
    @State private var originalVol: Float = 1.0
    @State private var showAudioPicker = false
    @State private var addVideoPickerItems: [PhotosPickerItem] = []
    @State private var extractAudioPickerItem: PhotosPickerItem? = nil
    @State private var activeTool = 0
    @State private var subInput = ""
    @State private var isGeneratingAI = false
    @State private var aiLocaleID = "zh-HK"
    @FocusState private var isInputFocused
    @State private var isExporting = false
    @State private var statusMsg = ""
    @State private var totalDuration: Double = 0.2
    @State private var liveThrottleTask: Task<Void, Never>?
    private let taskQueue = EditorTaskQueue()
    @State private var copiedSegment: VideoClipSegment?
    @State private var draftSaveTask: Task<Void, Never>? = nil
    @State private var pendingDraft: ClipAutoDraft? = nil
    @State private var showRestoreDraftDialog = false
    @State private var showExitConfirm = false
    @State private var exportedAssetLocalId: String? = nil
    @State private var showCompressPrompt = false
    @State private var showToast = false
    @State private var toastText = ""
    @State private var showOnboarding = false
    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                RadialGradient(
                    colors: [brandAccent.opacity(0.14), .clear],
                    center: .bottom,
                    startRadius: 20,
                    endRadius: 420
                )
                .ignoresSafeArea()
                VStack(spacing: 8) {
                    liveUnifiedPreview
                        .frame(maxWidth: .infinity)
                        .frame(height: 265)
                        .cornerRadius(12)
                        .padding(.horizontal, 12)
                    controlActionBar
                        .padding(.horizontal, 12)
                    CapCutTimelineView(
                        segments: $segments,
                        subtitles: $subtitles,
                        mosaics: $mosaics,
                        audioTracks: $audioTracks,
                        totalDuration: totalDuration,
                        currentTime: $currentTime,
                        selectedSegIdx: $selectedSegIdx,
                        selectedSubID: $selectedSubID,
                        selectedMosaicID: $selectedMosaicID,
                        selectedAudioID: $selectedAudioID,
                        zoomScale: $zoomScale,
                        onSelectTransition: setTransition,
                        onScrub: scrubTo,
                        onCommitEditLive: { liveThrottleRebuild() },
                        onCommitEditEnd: {
                            recordHistory()
                            debounceTriggerAutoSave()
                            scheduleRebuildFull()
                        }
                    )
                    .padding(.horizontal, 12)
                    bottomToolPanel
                        .padding(.horizontal, 12)
                    capCutBottomIconBar
                        .padding(.horizontal, 12)
                        .padding(.bottom, 4)
                }
            }
            .preferredColorScheme(.dark)
            .navigationTitle("剪片工作台")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("關閉") {
                        if !undoStack.isEmpty {
                            showExitConfirm = true
                        } else {
                            cleanupAll()
                            dismiss()
                        }
                    }
                    .foregroundColor(.white)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isExporting ? "匯出中…" : "匯出") {
                        exportFinalVideo()
                    }
                    .font(.subheadline.bold())
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(brandAccent)
                    .foregroundColor(.white)
                    .cornerRadius(8)
                    .disabled(isExporting || segments.isEmpty)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("收起鍵盤") { isInputFocused = false }
                        .font(.subheadline.bold())
                }
            }
            .confirmationDialog(
                "尚未匯出影片，確定要離開剪片工作台嗎？",
                isPresented: $showExitConfirm,
                titleVisibility: .visible
            ) {
                Button("儲存草稿並離開") {
                    saveDraftNow()
                    cleanupAll()
                    dismiss()
                }
                Button("直接離開", role: .destructive) {
                    cleanupAll()
                    dismiss()
                }
                Button("繼續編輯", role: .cancel) {}
            }
            .fileImporter(
                isPresented: $showAudioPicker,
                allowedContentTypes: [.audio]
            ) {
                handleAudioImport($0)
            }
            .onChange(of: addVideoPickerItems) { _, items in
                guard !items.isEmpty else { return }
                Task {
                    for item in items {
                        if let id = item.itemIdentifier,
                           let ph = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject,
                           let av = await VideoEditorEngine.loadAVAsset(for: ph) {
                            let dur = max(0.3, CMTimeGetSeconds((try? await av.load(.duration)) ?? .zero))
                            let thumbs = await VideoEditorEngine.generateThumbnails(for: av, count: 6)
                            let seg = VideoClipSegment(phAssetLocalId: id, asset: av, creationDate: ph.creationDate, maxAssetDuration: dur, trimStart: 0, trimEnd: dur, thumbnails: thumbs)
                            await MainActor.run {
                                recordHistory()
                                segments.append(seg)
                            }
                        }
                    }
                    await MainActor.run {
                        addVideoPickerItems = []
                        showToastMessage("已追加新影片片段")
                        debounceTriggerAutoSave()
                        scheduleRebuildFull()
                    }
                }
            }
            .onChange(of: extractAudioPickerItem) { _, item in
                guard let item = item else { return }
                Task {
                    if let id = item.itemIdentifier,
                       let ph = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject,
                       let av = await VideoEditorEngine.loadAVAsset(for: ph) {
                        let d = max(1.0, CMTimeGetSeconds((try? await av.load(.duration)) ?? .zero))
                        let saved = ClipDraftIO.makeDraftAudioSandboxURL(originalName: "VideoBGM_\(Int(Date().timeIntervalSince1970)).m4a")
                        if let exp = AVAssetExportSession(asset: av, presetName: AVAssetExportPresetAppleM4A) {
                            exp.outputURL = saved.url
                            exp.outputFileType = .m4a
                            await exp.export()
                            if exp.status == .completed {
                                await MainActor.run {
                                    recordHistory()
                                    let track = AudioTrackItem(name: "提取背景音樂", url: saved.url, sandboxFileName: saved.fileName, startSec: currentTime, durationSec: min(d, max(1.0, totalDuration - currentTime)))
                                    audioTracks.append(track)
                                    selectedAudioID = track.id
                                    showToastMessage("已從影片提取背景音樂")
                                    debounceTriggerAutoSave()
                                    scheduleRebuildFull()
                                }
                            }
                        }
                    }
                    await MainActor.run { extractAudioPickerItem = nil }
                }
            }
            .task {
                if let draft = try? ClipDraftIO.loadAutoDraft(), !draft.clipSegments.isEmpty {
                    await MainActor.run {
                        pendingDraft = draft
                        showRestoreDraftDialog = true
                    }
                } else {
                    await initSegments()
                }
                if !UserDefaults.standard.bool(forKey: "hasShownTimelineOnboarding") {
                    await MainActor.run { showOnboarding = true }
                }
            }
            .onDisappear { cleanupAll() }
            .sheet(isPresented: $showOnboarding) {
                OnboardingTipSheet(show: $showOnboarding)
                    .presentationDetents([.medium])
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .background {
                    saveDraftNow()
                }
            }
            .confirmationDialog(
                "偵測到上次未完成的剪輯草稿",
                isPresented: $showRestoreDraftDialog,
                titleVisibility: .visible
            ) {
                Button("恢復上次草稿") {
                    if let d = pendingDraft {
                        Task { await restoreFromDraft(d) }
                    }
                }
                Button("丟棄並新建", role: .destructive) {
                    try? ClipDraftIO.clearAutoDraft()
                    Task { await initSegments() }
                }
            }
            .confirmationDialog(
                "匯出成功！是否送入無損壓縮器瘦身？",
                isPresented: $showCompressPrompt,
                titleVisibility: .visible
            ) {
                Button("送入壓縮器瘦身") {
                    if let lid = exportedAssetLocalId {
                        cleanupAll()
                        dismiss()
                        onSendToCompressor?(lid)
                    }
                }
                Button("留在此處", role: .cancel) {}
            }
        }
        .toast(isPresented: $showToast, message: toastText)
    }
    private func showToastMessage(_ msg: String) {
        toastText = msg
        withAnimation(reduceMotion ? nil : .spring()) { showToast = true }
    }
    private var liveUnifiedPreview: some View {
        ZStack {
            Color(white: 0.08)
            RawAVPlayerLayerView(player: player, gravity: .resizeAspect)
            if let split = splitFilterRatio {
                GeometryReader { g in
                    Rectangle().fill(Color.white)
                        .frame(width: 2.5)
                        .offset(x: g.size.width * split)
                        .gesture(
                            DragGesture()
                                .onChanged { v in
                                    splitFilterRatio = max(0.05, min(0.95, v.location.x / g.size.width))
                                    liveThrottleRebuild()
                                }
                                .onEnded { _ in
                                    recordHistory()
                                    debounceTriggerAutoSave()
                                    scheduleRebuildFull()
                                }
                        )
                }
            }
            GeometryReader { g in
                ForEach(subtitles.indices, id: \.self) { idx in
                    let sub = subtitles[idx]
                    if currentTime >= sub.startSec && currentTime <= sub.endSec {
                        let isSel = (selectedSubID == sub.id) && (activeTool == 3)
                        Text(sub.text)
                            .font(.system(size: sub.fontSize * 0.55, weight: .heavy))
                            .foregroundColor(Color(sub.color.uiColor))
                            .shadow(color: .black, radius: 2, x: 1, y: 1)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(isSel ? brandAccent : Color.clear, lineWidth: 2))
                            .position(x: g.size.width * sub.posX, y: g.size.height * sub.posY)
                            .gesture(
                                DragGesture()
                                    .onChanged { v in
                                        selectedSubID = sub.id
                                        subtitles[idx].posX = max(0.1, min(0.9, v.location.x / g.size.width))
                                        subtitles[idx].posY = max(0.1, min(0.9, v.location.y / g.size.height))
                                    }
                                    .onEnded { _ in
                                        recordHistory()
                                        debounceTriggerAutoSave()
                                        scheduleRebuildFull()
                                    }
                            )
                    }
                }
                ForEach(mosaics.indices, id: \.self) { idx in
                    let mos = mosaics[idx]
                    if currentTime >= mos.startSec && currentTime <= mos.endSec {
                        let isSel = (selectedMosaicID == mos.id)
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(style: StrokeStyle(lineWidth: isSel ? 2.5 : 1.2, dash: [6, 4]))
                            .foregroundColor(isSel ? brandAccent : .white.opacity(0.6))
                            .background(brandAccent.opacity(isSel ? 0.14 : 0.03))
                            .frame(width: g.size.width * mos.widthRatio, height: g.size.height * mos.heightRatio)
                            .position(x: g.size.width * mos.posX, y: g.size.height * mos.posY)
                            .onTapGesture { selectedMosaicID = mos.id; activeTool = 5 }
                            .gesture(
                                DragGesture()
                                    .onChanged { v in
                                        selectedMosaicID = mos.id
                                        mosaics[idx].posX = max(0.05, min(0.95, v.location.x / g.size.width))
                                        mosaics[idx].posY = max(0.05, min(0.95, v.location.y / g.size.height))
                                        liveThrottleRebuild()
                                    }
                                    .onEnded { _ in recordHistory(); scheduleRebuildFull() }
                            )
                    }
                }
            }
        }
    }
    private var controlActionBar: some View {
        VStack(spacing: 6) {
            HStack(spacing: 12) {
                Button { splitAtPlayhead() } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "scissors")
                        Text("分割")
                    }
                    .font(.caption.bold())
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(brandAccent.opacity(0.22))
                    .foregroundColor(brandAccent)
                    .clipShape(Capsule())
                }
                .buttonStyle(LiquidSpringButtonStyle())
                Spacer()
                Button { togglePlay() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        Text(isPlaying ? "暫停" : "播放")
                    }
                    .font(.caption.bold())
                    .padding(.horizontal, 16).padding(.vertical, 6)
                    .background(Color.white.opacity(0.18))
                    .foregroundColor(.white)
                    .clipShape(Capsule())
                }
                .buttonStyle(LiquidSpringButtonStyle())
                Spacer()
                Text("\(currentTime.fmtTimeString()) / \(totalDuration.fmtTimeString())")
                    .font(.caption.bold().monospacedDigit())
                    .foregroundColor(.white.opacity(0.85))
            }
            HStack(spacing: 12) {
                Button { performUndo() } label: {
                    Label("撤銷", systemImage: "arrow.uturn.backward")
                }
                .disabled(undoStack.isEmpty)
                Button { performRedo() } label: {
                    Label("重做", systemImage: "arrow.uturn.forward")
                }
                .disabled(redoStack.isEmpty)
                Divider().frame(height: 12)
                Button { copyCurrentSegment() } label: { Text("複製") }
                    .disabled(!segments.indices.contains(selectedSegIdx))
                Button { pasteSegment() } label: { Text("貼上") }
                    .disabled(copiedSegment == nil)
                Spacer()
                Button { zoomScale = max(0.5, zoomScale - 0.3) } label: { Image(systemName: "minus.magnifyingglass") }
                    .accessibilityLabel("縮小時間軸")
                Button { zoomScale = min(3.0, zoomScale + 0.3) } label: { Image(systemName: "plus.magnifyingglass") }
                    .accessibilityLabel("放大時間軸")
                Button { zoomScale = 1.0 } label: { Text("重置") }
            }
            .font(.caption)
            .foregroundColor(.white.opacity(0.85))
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .liquidGlassCard(cornerRadius: 14, interactive: true)
    }
    private var capCutBottomIconBar: some View {
        let items: [(String, String, Int)] = [
            ("片段剪輯", "scissors", 0),
            ("畫布比例", "aspectratio", 1),
            ("單段濾鏡", "camera.filters", 2),
            ("自由字幕", "textformat", 3),
            ("多段音效", "music.note", 4),
            ("打格仔", "checkerboard.rectangle", 5)
        ]
        return HStack(spacing: 4) {
            ForEach(items, id: \.2) { title, icon, idx in
                let isSelected = activeTool == idx
                Button {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.72)) {
                        activeTool = idx
                        isInputFocused = false
                    }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: icon)
                            .font(.callout.weight(isSelected ? .bold : .regular))
                        Text(title)
                            .font(.caption2.weight(isSelected ? .bold : .medium))
                            .minimumScaleFactor(0.75)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .foregroundColor(isSelected ? .white : .white.opacity(0.65))
                    .background {
                        if isSelected {
                            Capsule().fill(brandAccent)
                                .overlay(Capsule().stroke(Color.white.opacity(0.35), lineWidth: 1))
                                .matchedGeometryEffect(id: "ActiveGlassPill", in: glassTabNS)
                        }
                    }
                }
                .buttonStyle(LiquidSpringButtonStyle())
            }
        }
        .padding(5)
        .liquidGlassCapsule(interactive: true)
    }
    @ViewBuilder private var bottomToolPanel: some View {
        VStack(spacing: 8) {
            if !statusMsg.isEmpty {
                Text(statusMsg).font(.caption2).foregroundColor(brandAccent)
            }
            if activeTool == 0 {
                HStack(spacing: 10) {
                    Button("刪除", role: .destructive) { deleteSelectedSegment() }
                        .font(.caption.bold())
                        .foregroundColor(signalDestructive)
                    Button("前移") { moveSegment(offset: -1) }.disabled(selectedSegIdx <= 0).font(.caption)
                    Button("後移") { moveSegment(offset: 1) }.disabled(selectedSegIdx >= segments.count - 1).font(.caption)
                    PhotosPicker(selection: $addVideoPickerItems, maxSelectionCount: 5, matching: .videos) {
                        Label("加片", systemImage: "plus.circle.fill")
                            .font(.caption.bold())
                            .foregroundColor(brandAccent)
                    }
                    Spacer()
                    if segments.indices.contains(selectedSegIdx) {
                        Picker("", selection: Binding(get: { segments[selectedSegIdx].speed }, set: {
                            recordHistory()
                            segments[selectedSegIdx].speed = $0
                            debounceTriggerAutoSave()
                            scheduleRebuildFull()
                        })) {
                            Text("0.5x").tag(0.5)
                            Text("1x").tag(1.0)
                            Text("1.5x").tag(1.5)
                            Text("2x").tag(2.0)
                        }
                        .pickerStyle(.segmented).frame(width: 165)
                    }
                }
            } else if activeTool == 1 {
                Picker("", selection: $ratio) {
                    ForEach(VideoAspectRatio.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .onChange(of: ratio) { _, _ in debounceTriggerAutoSave(); scheduleRebuildFull() }
                HStack {
                    Toggle("模糊背景填滿黑邊", isOn: $blurBg).font(.caption)
                        .onChange(of: blurBg) { _, _ in debounceTriggerAutoSave(); scheduleRebuildFull() }
                }
            } else if activeTool == 2 {
                if segments.indices.contains(selectedSegIdx) {
                    Picker("", selection: Binding(get: { segments[selectedSegIdx].filter }, set: {
                        recordHistory()
                        segments[selectedSegIdx].filter = $0
                        debounceTriggerAutoSave()
                        scheduleRebuildFull()
                    })) {
                        ForEach(VideoFilterStyle.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    HStack {
                        Text("濾鏡強度:\(String(format: "%.0f", segments[selectedSegIdx].filterIntensity * 100))%").font(.caption)
                        Slider(value: Binding(get: { segments[selectedSegIdx].filterIntensity }, set: {
                            recordHistory()
                            segments[selectedSegIdx].filterIntensity = $0
                            debounceTriggerAutoSave()
                            scheduleRebuildFull()
                        }), in: 0...1)
                    }
                    HStack {
                        Toggle("本段鏡像", isOn: Binding(get: { segments[selectedSegIdx].mirror }, set: {
                            recordHistory()
                            segments[selectedSegIdx].mirror = $0
                            debounceTriggerAutoSave()
                            scheduleRebuildFull()
                        }))
                        Toggle("分屏對比", isOn: Binding(get: { splitFilterRatio != nil }, set: {
                            splitFilterRatio = $0 ? 0.5 : nil
                            debounceTriggerAutoSave()
                            scheduleRebuildFull()
                        }))
                    }.font(.caption)
                }
            } else if activeTool == 3 {
                HStack {
                    TextField("輸入字幕…", text: $subInput)
                        .textFieldStyle(.roundedBorder)
                        .focused($isInputFocused)
                        .submitLabel(.done)
                    Button("加入") { addSubtitle() }
                        .buttonStyle(.borderedProminent).tint(brandAccent)
                }
                HStack(spacing: 8) {
                    Picker("", selection: $aiLocaleID) {
                        Text("廣東話").tag("zh-HK")
                        Text("English").tag("en-US")
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 130)
                    Button {
                        runAutoSubtitles()
                    } label: {
                        HStack(spacing: 4) {
                            if isGeneratingAI { ProgressView().scaleEffect(0.75) }
                            Image(systemName: "sparkles")
                            Text(isGeneratingAI ? "AI 聽寫中…" : "AI 自動上字幕")
                        }
                        .font(.caption.bold())
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(brandAccent.opacity(0.22))
                        .foregroundColor(brandAccent)
                        .clipShape(Capsule())
                    }
                    .disabled(isGeneratingAI || segments.isEmpty)
                }
                if let sid = selectedSubID, let i = subtitles.firstIndex(where: { $0.id == sid }) {
                    HStack(spacing: 6) {
                        Picker("", selection: $subtitles[i].color) {
                            ForEach(SubtitleColorOption.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }.frame(width: 80)
                        .onChange(of: subtitles[i].color) { _, _ in debounceTriggerAutoSave(); scheduleRebuildFull() }
                        Button("小") { subtitles[i].fontSize = 28; debounceTriggerAutoSave(); scheduleRebuildFull() }.font(.caption2).buttonStyle(.bordered)
                        Button("中") { subtitles[i].fontSize = 38; debounceTriggerAutoSave(); scheduleRebuildFull() }.font(.caption2).buttonStyle(.bordered)
                        Button("大") { subtitles[i].fontSize = 52; debounceTriggerAutoSave(); scheduleRebuildFull() }.font(.caption2).buttonStyle(.bordered)
                        Button("上") { subtitles[i].posY = 0.18; debounceTriggerAutoSave(); scheduleRebuildFull() }.font(.caption2).buttonStyle(.bordered)
                        Button("下") { subtitles[i].posY = 0.85; debounceTriggerAutoSave(); scheduleRebuildFull() }.font(.caption2).buttonStyle(.bordered)
                        Button(role: .destructive) {
                            recordHistory()
                            subtitles.remove(at: i)
                            selectedSubID = nil
                            debounceTriggerAutoSave()
                            scheduleRebuildFull()
                        } label: { Image(systemName: "trash").foregroundColor(signalDestructive) }
                    }
                }
            } else if activeTool == 4 {
                HStack {
                    Button("+ 匯入音效") { showAudioPicker = true }.buttonStyle(.borderedProminent).tint(brandAccent).font(.caption)
                    PhotosPicker(selection: $extractAudioPickerItem, matching: .videos) {
                        Label("影片抽音", systemImage: "film.stack")
                            .font(.caption.bold())
                            .padding(.horizontal, 8).padding(.vertical, 5)
                            .background(brandAccent.opacity(0.22))
                            .foregroundColor(brandAccent)
                            .cornerRadius(8)
                    }
                    Toggle("原聲靜音", isOn: $muteOriginal).font(.caption)
                        .onChange(of: muteOriginal) { _, _ in debounceTriggerAutoSave(); scheduleRebuildFull() }
                    if let aid = selectedAudioID, let idx = audioTracks.firstIndex(where: { $0.id == aid }) {
                        VStack(spacing: 4) {
                            HStack {
                                Text("音量").font(.caption)
                                Slider(value: $audioTracks[idx].volume, in: 0...1).frame(width: 80)
                                    .onChange(of: audioTracks[idx].volume) { _, _ in debounceTriggerAutoSave(); scheduleRebuildFull() }
                            }
                            HStack {
                                Text("淡入:\(String(format: "%.1f", audioTracks[idx].fadeInSec))s").font(.caption)
                                Slider(value: Binding(get: { audioTracks[idx].fadeInSec }, set: {
                                    recordHistory()
                                    audioTracks[idx].fadeInSec = $0
                                    debounceTriggerAutoSave()
                                    scheduleRebuildFull()
                                }), in: 0...3)
                            }
                            HStack {
                                Text("淡出:\(String(format: "%.1f", audioTracks[idx].fadeOutSec))s").font(.caption)
                                Slider(value: Binding(get: { audioTracks[idx].fadeOutSec }, set: {
                                    recordHistory()
                                    audioTracks[idx].fadeOutSec = $0
                                    debounceTriggerAutoSave()
                                    scheduleRebuildFull()
                                }), in: 0...3)
                            }
                            Button(role: .destructive) {
                                recordHistory()
                                audioTracks.remove(at: idx)
                                selectedAudioID = nil
                                debounceTriggerAutoSave()
                                scheduleRebuildFull()
                            } label: { Image(systemName: "trash").foregroundColor(signalDestructive) }
                        }
                    }
                }
            } else {
                VStack(spacing: 6) {
                    HStack {
                        Button("+ 新增馬賽克框") {
                            let m = MosaicOverlayItem(startSec: currentTime, endSec: min(totalDuration, currentTime + 3.0))
                            mosaics.append(m)
                            selectedMosaicID = m.id
                            showToastMessage("已加入馬賽克（拖動預覽框定位）")
                            scheduleRebuildFull()
                        }
                        .buttonStyle(.borderedProminent).tint(brandAccent).font(.caption.bold())
                        Spacer()
                        if let mid = selectedMosaicID, let idx = mosaics.firstIndex(where: { $0.id == mid }) {
                            Button(role: .destructive) {
                                recordHistory()
                                mosaics.remove(at: idx)
                                selectedMosaicID = nil
                                scheduleRebuildFull()
                            } label: { Image(systemName: "trash").foregroundColor(signalDestructive) }
                        }
                    }
                    if let mid = selectedMosaicID, let idx = mosaics.firstIndex(where: { $0.id == mid }) {
                        HStack(spacing: 8) {
                            Text("闊").font(.caption2)
                            Slider(value: $mosaics[idx].widthRatio, in: 0.08...0.85).onChange(of: mosaics[idx].widthRatio) { _, _ in liveThrottleRebuild() }
                            Text("高").font(.caption2)
                            Slider(value: $mosaics[idx].heightRatio, in: 0.06...0.85).onChange(of: mosaics[idx].heightRatio) { _, _ in liveThrottleRebuild() }
                            Text("粗幼").font(.caption2)
                            Slider(value: $mosaics[idx].pixelScale, in: 10...55).onChange(of: mosaics[idx].pixelScale) { _, _ in liveThrottleRebuild() }
                        }
                    }
                }
            }
        }
        .padding(11)
        .liquidGlassCard(cornerRadius: 16, interactive: true)
    }
    private func recordHistory() {
        undoStack.append(EditorSnapshot(segments: segments, subtitles: subtitles, audioTracks: audioTracks, mosaics: mosaics))
        if undoStack.count > 10 { undoStack.removeFirst() }
        redoStack.removeAll()
    }
    private func performUndo() {
        guard let prev = undoStack.popLast() else { return }
        redoStack.append(EditorSnapshot(segments: segments, subtitles: subtitles, audioTracks: audioTracks, mosaics: mosaics))
        segments = prev.segments
        subtitles = prev.subtitles
        audioTracks = prev.audioTracks
        mosaics = prev.mosaics
        selectedSegIdx = min(selectedSegIdx, max(0, segments.count - 1))
        showToastMessage("已撤銷")
        debounceTriggerAutoSave()
        scheduleRebuildFull()
    }
    private func performRedo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(EditorSnapshot(segments: segments, subtitles: subtitles, audioTracks: audioTracks, mosaics: mosaics))
        segments = next.segments
        subtitles = next.subtitles
        audioTracks = next.audioTracks
        mosaics = next.mosaics
        selectedSegIdx = min(selectedSegIdx, max(0, segments.count - 1))
        showToastMessage("已重做")
        debounceTriggerAutoSave()
        scheduleRebuildFull()
    }
    private func debounceTriggerAutoSave() {
        draftSaveTask?.cancel()
        draftSaveTask = Task {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run { saveDraftNow() }
        }
    }
    private func saveDraftNow() {
        guard !segments.isEmpty else { return }
        let draftVideoSegments = segments.map { seg in
            DraftVideoSegment(
                phAssetLocalId: seg.phAssetLocalId,
                maxAssetDuration: seg.maxAssetDuration,
                trimStart: seg.trimStart,
                trimEnd: seg.trimEnd,
                speed: seg.speed,
                filter: seg.filter,
                filterIntensity: seg.filterIntensity,
                mirror: seg.mirror,
                transitionNext: seg.transitionNext
            )
        }
        let draftAudioItems = audioTracks.map { aud in
            DraftAudioItem(
                sandboxFileName: aud.sandboxFileName,
                startSec: aud.startSec,
                durationSec: aud.durationSec,
                volume: aud.volume,
                fadeInSec: aud.fadeInSec,
                fadeOutSec: aud.fadeOutSec,
                name: aud.name
            )
        }
        // ✅微調1：補 mosaicItems: mosaics
        let draft = ClipAutoDraft(
            draftCreated: Date(),
            draftModified: Date(),
            clipSegments: draftVideoSegments,
            subtitleItems: subtitles,
            audioItems: draftAudioItems,
            mosaicItems: mosaics,
            totalDuration: totalDuration,
            currentPlayTime: currentTime,
            ratio: ratio,
            blurBg: blurBg,
            splitFilterRatio: splitFilterRatio.map { Double($0) },
            muteOriginal: muteOriginal,
            originalVol: originalVol
        )
        do {
            try ClipDraftIO.saveAutoDraft(draft)
        } catch {
            showToastMessage("草稿儲存失敗：\(error.localizedDescription)")
        }
    }
    private func restoreFromDraft(_ draft: ClipAutoDraft) async {
        var restoredSegments: [VideoClipSegment] = []
        var missingAsset = false
        for dSeg in draft.clipSegments {
            let fetchRes = PHAsset.fetchAssets(withLocalIdentifiers: [dSeg.phAssetLocalId], options: nil)
            guard let phAsset = fetchRes.firstObject else { missingAsset = true; continue }
            guard let avAsset = await VideoEditorEngine.loadAVAsset(for: phAsset) else { missingAsset = true; continue }
            let thumbs = await VideoEditorEngine.generateThumbnails(for: avAsset, count: 6)
            let seg = VideoClipSegment(
                phAssetLocalId: dSeg.phAssetLocalId,
                asset: avAsset,
                creationDate: phAsset.creationDate,
                maxAssetDuration: dSeg.maxAssetDuration,
                trimStart: dSeg.trimStart,
                trimEnd: dSeg.trimEnd,
                speed: dSeg.speed,
                filter: dSeg.filter,
                filterIntensity: dSeg.filterIntensity,
                mirror: dSeg.mirror,
                transitionNext: dSeg.transitionNext,
                thumbnails: thumbs
            )
            restoredSegments.append(seg)
        }
        var restoredAudios: [AudioTrackItem] = []
        for dAud in draft.audioItems {
            let url = ClipDraftIO.getAudioFileURL(sandboxFileName: dAud.sandboxFileName)
            guard FileManager.default.fileExists(atPath: url.path) else { missingAsset = true; continue }
            restoredAudios.append(AudioTrackItem(
                name: dAud.name,
                url: url,
                sandboxFileName: dAud.sandboxFileName,
                startSec: dAud.startSec,
                durationSec: dAud.durationSec,
                volume: dAud.volume,
                fadeInSec: dAud.fadeInSec,
                fadeOutSec: dAud.fadeOutSec
            ))
        }
        await MainActor.run {
            segments = restoredSegments
            subtitles = draft.subtitleItems
            // ✅微調2：恢復草稿讀取馬賽克
            mosaics = draft.mosaicItems
            audioTracks = restoredAudios
            ratio = draft.ratio
            blurBg = draft.blurBg
            splitFilterRatio = draft.splitFilterRatio.map { CGFloat($0) }
            muteOriginal = draft.muteOriginal
            originalVol = draft.originalVol
            currentTime = draft.currentPlayTime
            if !segments.isEmpty { selectedSegIdx = 0 }
            showToastMessage(missingAsset ? "部分原始素材已在相簿被刪除" : "已恢復上次剪輯草稿")
            startTimeObserver()
            scheduleRebuildFull()
        }
    }
    private func liveThrottleRebuild() {
        liveThrottleTask?.cancel()
        liveThrottleTask = Task {
            try? await Task.sleep(nanoseconds: 80_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run { scheduleRebuildFull(skipRecord: true) }
        }
    }
    private func scheduleRebuildFull(skipRecord: Bool = false) {
        let wasPlaying = isPlaying
        let targetSec = currentTime
        Task {
            await taskQueue.enqueue {
                do {
                    let built = try await CapCutProjectEngine.buildComposition(
                        segments: segments,
                        muteOriginal: muteOriginal,
                        originalVol: originalVol,
                        audioTracks: audioTracks
                    )
                    let vComp = try await CapCutProjectEngine.buildUnifiedVideoComposition(
                        for: built.0,
                        windows: built.2,
                        ratio: ratio,
                        blurBg: blurBg,
                        subtitles: subtitles,
                        mosaics: mosaics,
                        splitCompareX: splitFilterRatio,
                        isPreview: true
                    )
                    guard !Task.isCancelled else { return }
                    // ✅微調3：使用合成後AVAsset真實時長，不再手動累加
                    let realDur = max(0.2, CMTimeGetSeconds(built.0.duration))
                    let item = AVPlayerItem(asset: built.0)
                    item.videoComposition = vComp
                    item.audioMix = built.1
                    await MainActor.run {
                        totalDuration = realDur
                        let seekSec = min(targetSec, realDur)
                        currentTime = seekSec
                        player.replaceCurrentItem(with: item)
                        player.seek(to: CMTime(seconds: seekSec, preferredTimescale: 600), toleranceBefore: CMTime(seconds: 0.5, preferredTimescale: 600), toleranceAfter: CMTime(seconds: 0.5, preferredTimescale: 600))
                        if wasPlaying { player.play() }
                    }
                } catch let err as NSError {
                    await MainActor.run {
                        statusMsg = err.localizedDescription
                        showToastMessage(err.localizedDescription)
                    }
                }
            }
        }
    }
    private func initSegments() async {
        var list: [VideoClipSegment] = []
        for item in selectedVideos {
            guard let av = await VideoEditorEngine.loadAVAsset(for: item.asset) else { continue }
            let dur = max(0.3, CMTimeGetSeconds((try? await av.load(.duration)) ?? .zero))
            let thumbs = await VideoEditorEngine.generateThumbnails(for: av, count: 6)
            var seg = VideoClipSegment(
                phAssetLocalId: item.asset.localIdentifier,
                asset: av,
                creationDate: item.creationDate,
                maxAssetDuration: dur,
                trimStart: 0,
                trimEnd: dur,
                thumbnails: thumbs
            )
            seg.filterIntensity = 1.0
            list.append(seg)
        }
        await MainActor.run {
            segments = list
            if !segments.isEmpty { selectedSegIdx = 0 }
            startTimeObserver()
            scheduleRebuildFull()
        }
    }
    private func splitAtPlayhead() {
        var acc = 0.0
        for i in segments.indices {
            let end = acc + segments[i].duration
            if currentTime > acc + 0.15 && currentTime < end - 0.15 {
                recordHistory()
                let ratioCut = (currentTime - acc) / segments[i].duration
                let splitPoint = segments[i].trimStart + (currentTime - acc) * segments[i].speed
                let tCut = max(1, min(segments[i].thumbnails.count - 1, Int(Double(segments[i].thumbnails.count) * ratioCut)))
                var p1 = segments[i]; p1.trimEnd = splitPoint; p1.thumbnails = Array(segments[i].thumbnails.prefix(tCut))
                var p2 = segments[i]; p2.id = UUID(); p2.trimStart = splitPoint; p2.thumbnails = Array(segments[i].thumbnails.suffix(from: min(tCut, segments[i].thumbnails.count)))
                segments.replaceSubrange(i...i, with: [p1, p2]); selectedSegIdx = i + 1
                // ✅微調4：分割後時長計算，扣減dissolve轉場0.5s重疊
                var calcDur = 0.0
                for (k, s) in segments.enumerated() {
                    let prevT = k > 0 ? segments[k - 1].transitionNext : .none
                    let overlap = (prevT == .dissolve && s.duration > 0.7) ? 0.5 : 0.0
                    calcDur += s.duration - overlap + (s.transitionNext == .black ? 0.35 : 0.0)
                }
                totalDuration = max(0.2, calcDur)
                showToastMessage("已分割片段")
                debounceTriggerAutoSave()
                scheduleRebuildFull()
                return
            }
            acc = end
        }
        showToastMessage("請將播放頭移到片段內再分割")
    }
    private func deleteSelectedSegment() {
        guard segments.count > 1, segments.indices.contains(selectedSegIdx) else {
            showToastMessage("至少保留一段影片")
            return
        }
        recordHistory()
        segments.remove(at: selectedSegIdx)
        selectedSegIdx = max(0, selectedSegIdx - 1)
        showToastMessage("已刪除片段")
        debounceTriggerAutoSave()
        scheduleRebuildFull()
    }
    private func moveSegment(offset: Int) {
        let dest = selectedSegIdx + offset
        guard segments.indices.contains(selectedSegIdx), segments.indices.contains(dest) else { return }
        recordHistory()
        segments.swapAt(selectedSegIdx, dest)
        selectedSegIdx = dest
        showToastMessage("已移動片段")
        debounceTriggerAutoSave()
        scheduleRebuildFull()
    }
    private func setTransition(at idx: Int, type: ClipTransitionType) {
        recordHistory()
        segments[idx].transitionNext = type
        showToastMessage("已設定轉場：\(type.rawValue)")
        debounceTriggerAutoSave()
        scheduleRebuildFull()
    }
    private func addSubtitle() {
        guard !subInput.isEmpty else {
            showToastMessage("請輸入字幕文字")
            return
        }
        recordHistory()
        let newSub = SubtitleOverlayItem(
            text: subInput,
            startSec: currentTime,
            endSec: min(totalDuration, currentTime + 2.5)
        )
        subtitles.append(newSub)
        selectedSubID = newSub.id
        subInput = ""
        isInputFocused = false
        showToastMessage("已新增字幕")
        debounceTriggerAutoSave()
        scheduleRebuildFull()
    }
    private func runAutoSubtitles() {
        guard !segments.isEmpty, !isGeneratingAI else { return }
        isGeneratingAI = true
        showToastMessage("正在啟動本機 AI 聽寫對白…")
        Task {
            do {
                let built = try await CapCutProjectEngine.buildComposition(
                    segments: segments,
                    muteOriginal: false,
                    originalVol: 1.0,
                    audioTracks: audioTracks
                )
                let generated = try await AISubtitleEngine.generateSubtitles(from: built.0, localeID: aiLocaleID)
                await MainActor.run {
                    isGeneratingAI = false
                    if generated.isEmpty {
                        showToastMessage("未偵測到清晰人聲對白")
                    } else {
                        recordHistory()
                        subtitles.append(contentsOf: generated)
                        selectedSubID = generated.first?.id
                        showToastMessage("已自動生成 \(generated.count) 條時間軸字幕")
                        debounceTriggerAutoSave()
                        scheduleRebuildFull()
                    }
                }
            } catch {
                await MainActor.run {
                    isGeneratingAI = false
                    showToastMessage(error.localizedDescription)
                }
            }
        }
    }
    private func handleAudioImport(_ res: Result<URL, Error>) {
        guard case .success(let u) = res else { return }
        let granted = u.startAccessingSecurityScopedResource()
        defer { if granted { u.stopAccessingSecurityScopedResource() } }
        let saved = ClipDraftIO.makeDraftAudioSandboxURL(originalName: u.lastPathComponent)
        guard (try? FileManager.default.copyItem(at: u, to: saved.url)) != nil else {
            showToastMessage("音樂複製失敗")
            return
        }
        Task {
            let av = AVURLAsset(url: saved.url)
            let d = max(1.0, CMTimeGetSeconds((try? await av.load(.duration)) ?? .zero))
            await MainActor.run {
                recordHistory()
                let track = AudioTrackItem(
                    name: u.lastPathComponent,
                    url: saved.url,
                    sandboxFileName: saved.fileName,
                    startSec: currentTime,
                    durationSec: d
                )
                audioTracks.append(track)
                selectedAudioID = track.id
                showToastMessage("音樂匯入成功")
                debounceTriggerAutoSave()
                scheduleRebuildFull()
            }
        }
    }
    private func scrubTo(_ sec: Double) {
        if isPlaying {
            player.pause()
            isPlaying = false
        }
        guard !isSeeking else { return }
        isSeeking = true
        player.seek(to: CMTime(seconds: sec, preferredTimescale: 600), toleranceBefore: CMTime(seconds: 0.5, preferredTimescale: 600), toleranceAfter: CMTime(seconds: 0.5, preferredTimescale: 600)) { _ in
            isSeeking = false
        }
    }
    private func startTimeObserver() {
        if let obs = timeObserver { player.removeTimeObserver(obs) }
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.05, preferredTimescale: 600), queue: .main) { t in
            if isPlaying {
                currentTime = CMTimeGetSeconds(t)
                if currentTime >= totalDuration - 0.05 {
                    isPlaying = false
                    player.pause()
                    currentTime = 0
                    player.seek(to: .zero)
                }
            }
        }
    }
    private func cleanupAll() {
        rebuildTask?.cancel()
        liveThrottleTask?.cancel()
        draftSaveTask?.cancel()
        player.pause()
        if let obs = timeObserver {
            player.removeTimeObserver(obs)
            timeObserver = nil
        }
    }
    private func togglePlay() {
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            player.play()
            isPlaying = true
        }
    }
    private func copyCurrentSegment() {
        guard segments.indices.contains(selectedSegIdx) else { return }
        copiedSegment = segments[selectedSegIdx]
        showToastMessage("已複製片段")
        debounceTriggerAutoSave()
    }
    private func pasteSegment() {
        guard var seg = copiedSegment else { return }
        recordHistory()
        seg = VideoClipSegment(
            phAssetLocalId: seg.phAssetLocalId,
            asset: seg.asset,
            creationDate: seg.creationDate,
            maxAssetDuration: seg.maxAssetDuration,
            trimStart: seg.trimStart,
            trimEnd: seg.trimEnd,
            speed: seg.speed,
            filter: seg.filter,
            filterIntensity: seg.filterIntensity,
            mirror: seg.mirror,
            transitionNext: seg.transitionNext,
            thumbnails: seg.thumbnails
        )
        let insertIdx = min(segments.count, selectedSegIdx + 1)
        segments.insert(seg, at: insertIdx)
        selectedSegIdx = insertIdx
        showToastMessage("已貼上片段")
        debounceTriggerAutoSave()
        scheduleRebuildFull()
    }
    private func exportFinalVideo() {
        guard !isExporting, !segments.isEmpty else { return }
        isExporting = true
        statusMsg = "正在合成高畫質影片…"
        player.pause()
        isPlaying = false
        Task {
            do {
                let built = try await CapCutProjectEngine.buildComposition(
                    segments: segments,
                    muteOriginal: muteOriginal,
                    originalVol: originalVol,
                    audioTracks: audioTracks
                )
                let vComp = try await CapCutProjectEngine.buildUnifiedVideoComposition(
                    for: built.0,
                    windows: built.2,
                    ratio: ratio,
                    blurBg: blurBg,
                    subtitles: subtitles,
                    mosaics: mosaics,
                    splitCompareX: splitFilterRatio,
                    isPreview: false
                )
                let outURL = FileManager.default.temporaryDirectory
                    .appendingPathComponent("Export_\(Int(Date().timeIntervalSince1970)).mp4")
                try? FileManager.default.removeItem(at: outURL)
                guard let exporter = AVAssetExportSession(asset: built.0, presetName: AVAssetExportPresetHighestQuality) else {
                    throw NSError(domain: "VideoExport", code: -1, userInfo: [NSLocalizedDescriptionKey: "無法建立影片匯出器"])
                }
                exporter.outputURL = outURL
                exporter.outputFileType = .mp4
                exporter.videoComposition = vComp
                exporter.audioMix = built.1
                exporter.shouldOptimizeForNetworkUse = true
                await exporter.export()
                if exporter.status == .completed {
                    var localId: String?
                    try await PHPhotoLibrary.shared().performChanges {
                        let req = PHAssetCreationRequest.forAsset()
                        req.addResource(with: .video, fileURL: outURL, options: nil)
                        if let origDate = segments.first?.creationDate {
                            req.creationDate = origDate
                        }
                        localId = req.placeholderForCreatedAsset?.localIdentifier
                    }
                    try? FileManager.default.removeItem(at: outURL)
                    try? ClipDraftIO.clearAutoDraft()
                    await MainActor.run {
                        isExporting = false
                        statusMsg = ""
                        exportedAssetLocalId = localId
                        showCompressPrompt = true
                        showToastMessage("影片已成功儲存至相簿")
                    }
                } else {
                    throw exporter.error ?? NSError(domain: "VideoExport", code: -2, userInfo: [NSLocalizedDescriptionKey: "匯出失敗"])
                }
            } catch {
                await MainActor.run {
                    isExporting = false
                    statusMsg = error.localizedDescription
                    showToastMessage(error.localizedDescription)
                }
            }
        }
    }
}
struct RawAVPlayerLayerView: UIViewRepresentable {
    let player: AVPlayer
    var gravity: AVLayerVideoGravity = .resizeAspect
    final class PlayerContainerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
    func makeUIView(context: Context) -> PlayerContainerView {
        let v = PlayerContainerView()
        v.backgroundColor = .clear
        v.playerLayer.player = player
        v.playerLayer.videoGravity = gravity
        return v
    }
    func updateUIView(_ uiView: PlayerContainerView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
        uiView.playerLayer.videoGravity = gravity
    }
}