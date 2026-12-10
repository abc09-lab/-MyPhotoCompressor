import SwiftUI
import AVFoundation

// MARK: 全域Toast工具
struct ToastOverlay: ViewModifier {
    @Binding var show: Bool
    let message: String
    func body(content: Content) -> some View {
        ZStack {
            content
            if show {
                Text(message)
                    .font(.subheadline)
                    .padding(.horizontal,16).padding(.vertical,8)
                    .background(Color.black.opacity(0.75))
                    .foregroundColor(.white)
                    .cornerRadius(8)
                    .transition(.opacity)
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now()+2.0) {
                            withAnimation { show = false }
                        }
                    }
            }
        }
    }
}
extension View {
    func toast(isPresented:Binding<Bool>, message:String) -> some View {
        self.modifier(ToastOverlay(show:isPresented, message:message))
    }
}

// MARK: 新手引導彈窗
struct OnboardingTipSheet: View {
    @Binding var show: Bool
    var body: some View {
        VStack(spacing:12) {
            Text("剪片工作台快速入門").font(.headline)
            Divider()
            Text("✂️ 點擊影片片段 → 黃色手柄可裁剪片段")
            Text("🔄 片段中間「+」按鈕：選擇轉場效果")
            Text("🅃 字幕：時間軸編輯，預覽畫布黃圈拖動改位置")
            Text("🎵 音軌：左右白色手柄裁剪音樂長度")
            Spacer().frame(height:8)
            Button("明白，開始編輯") {
                UserDefaults.standard.set(true, forKey:"hasShownTimelineOnboarding")
                show = false
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(20)
        .frame(maxWidth:.infinity)
    }
}

struct VideoClipSheet: View {
    let selectedVideos: [MediaItem]
    let isEN: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var segments: [VideoClipSegment] = []
    @State private var subtitles: [SubtitleOverlayItem] = []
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
    @State private var activeTool = 0
    @State private var subInput = ""
    @State private var isExporting = false
    @State private var statusMsg = ""
    @FocusState private var isInputFocused: Bool

    @State private var totalDuration: Double = 0.2
    @State private var liveThrottleTask: Task<Void, Never>?

    // Toast
    @State private var showToast = false
    @State private var toastText = ""

    // P2新手引導
    @State private var showOnboarding = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                liveUnifiedPreview
                    .frame(maxWidth: .infinity).frame(height: 265).cornerRadius(12).padding(.horizontal, 12)
                controlActionBar.padding(.horizontal, 14)
                CapCutTimelineView(
                    segments: $segments,
                    subtitles: $subtitles,
                    audioTracks: $audioTracks,
                    totalDuration: totalDuration,
                    currentTime: $currentTime,
                    selectedSegIdx: $selectedSegIdx,
                    selectedSubID: $selectedSubID,
                    selectedAudioID: $selectedAudioID,
                    zoomScale: $zoomScale,
                    onSelectTransition: setTransition,
                    onScrub: scrubTo,
                    onCommitEditLive: { liveThrottleRebuild() },
                    onCommitEditEnd: { recordHistory(); scheduleRebuildFull() }
                )
                    .padding(.horizontal,12)
                bottomToolPanel.padding(.horizontal,12)
                capCutBottomIconBar
            }
            .background(Color.black.ignoresSafeArea()).preferredColorScheme(.dark)
            .navigationTitle("剪片工作台").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("關閉") { cleanupAll(); dismiss() }.foregroundColor(.white) }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isExporting ? "匯出中..." : "匯出") { exportFinalVideo() }
                        .font(.subheadline.bold()).padding(.horizontal,12).padding(.vertical,5)
                        .background(Color.pink).foregroundColor(.white).cornerRadius(8).disabled(isExporting || segments.isEmpty)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("收起鍵盤") { isInputFocused = false }.font(.subheadline.bold())
                }
            }
            .fileImporter(isPresented: $showAudioPicker, allowedContentTypes: [.audio]) { handleAudioImport($0) }
            .task {
                await initSegments()
                let hasShow = UserDefaults.standard.bool(forKey:"hasShownTimelineOnboarding")
                if !hasShow {
                    await MainActor.run { showOnboarding = true }
                }
            }
            .onDisappear { cleanupAll() }
            .sheet(isPresented:$showOnboarding) { OnboardingTipSheet(show:$showOnboarding).presentationDetents([.medium]) }
        }
        .toast(isPresented:$showToast, message:toastText)
    }

    private func showToastMessage(_ msg:String) {
        toastText = msg
        withAnimation { showToast = true }
    }

    private var liveUnifiedPreview: some View {
        ZStack {
            Color(white:0.08)
            RawAVPlayerLayerView(player: player, gravity: .resizeAspect)
            if let split = splitFilterRatio {
                GeometryReader { g in
                    Rectangle().fill(Color.white).frame(width:2.5)
                        .offset(x: g.size.width * split)
                        .gesture(DragGesture().onChanged { v in
                            splitFilterRatio = max(0.05, min(0.95, v.location.x/g.size.width))
                            liveThrottleRebuild()
                        }.onEnded { _ in recordHistory(); scheduleRebuildFull() })
                }
            }
            if let selID = selectedSubID, let idx = subtitles.firstIndex(where:{$0.id == selID}) {
                GeometryReader { g in
                    Circle().stroke(Color.yellow, lineWidth:2).frame(width:44,height:44)
                        .position(x: g.size.width*subtitles[idx].posX, y: g.size.height*subtitles[idx].posY)
                        .gesture(DragGesture()
                            .onChanged {v in
                                subtitles[idx].posX = max(0.1, min(0.9, v.location.x/g.size.width))
                                subtitles[idx].posY = max(0.1, min(0.9, v.location.y/g.size.height))
                                liveThrottleRebuild()
                            }
                            .onEnded {_ in recordHistory(); scheduleRebuildFull() })
                }
            }
        }
    }

    private var controlActionBar: some View {
        HStack(spacing:12) {
            Button { splitAtPlayhead() } label: { Image(systemName:"scissors").padding(6).background(Color.white.opacity(0.15)).cornerRadius(6) }.tint(.yellow)
            Button { performUndo() } label: {
                HStack(spacing:2) {
                    Image(systemName:"arrow.uturn.backward")
                    Text("撤銷")
                }
            }.disabled(undoStack.isEmpty)
            Button { performRedo() } label: {
                HStack(spacing:2) {
                    Image(systemName:"arrow.uturn.forward")
                    Text("重做")
                }
            }.disabled(redoStack.isEmpty)
            Spacer()
            Button { togglePlay() } label: {
                HStack(spacing:4) {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    Text(isPlaying ? "暫停" : "播放")
                }
            }
            Spacer()
            Button { zoomScale = max(0.5, zoomScale - 0.3) } label: { Image(systemName:"minus.magnifyingglass") }
            Button { zoomScale = min(3.0, zoomScale + 0.3) } label: { Image(systemName:"plus.magnifyingglass") }
            // ✅ 修復：移除 baseZoom，只重置 zoomScale
            Button { zoomScale = 1.0 } label: { Text("重置") }
            Text("\(currentTime.fmtTimeString())/\(totalDuration.fmtTimeString())").font(.caption2.monospacedDigit()).foregroundColor(.gray)
        }
        .font(.subheadline).foregroundColor(.white)
    }

    private var capCutBottomIconBar: some View {
        let items: [(String,String,Int)] = [("片段剪輯","scissors",0),("畫布比例","aspectratio",1),("單段濾鏡","camera.filters",2),("自由字幕","textformat",3),("多段音效","music.note",4)]
        return HStack {
            ForEach(items, id:\.2) { title,icon,idx in
                Button { activeTool=idx; isInputFocused=false } label: {
                    VStack(spacing:3) {
                        Image(systemName:icon).font(.system(size:17))
                        Text(title).font(.system(size:10))
                    }
                    .scaleEffect(activeTool == idx ? 1.08 : 1.0)
                }
                .foregroundColor(activeTool==idx ? .pink : .white.opacity(0.75))
            }
        }.padding(.vertical,7).background(Color(white:0.08))
    }

    @ViewBuilder
    private var bottomToolPanel: some View {
        VStack(spacing:8) {
            if !statusMsg.isEmpty { Text(statusMsg).font(.caption2).foregroundColor(.yellow) }
            if activeTool == 0 {
                HStack(spacing:10) {
                    Button("刪除", role:.destructive) { deleteSelectedSegment() }.font(.caption.bold())
                    Button("◀ 前移") { moveSegment(offset:-1) }.disabled(selectedSegIdx<=0).font(.caption)
                    Button("後移 ▶") { moveSegment(offset:1) }.disabled(selectedSegIdx>=segments.count-1).font(.caption)
                    Spacer()
                    if segments.indices.contains(selectedSegIdx) {
                        Picker("", selection: Binding(get:{segments[selectedSegIdx].speed}, set:{ recordHistory(); segments[selectedSegIdx].speed=$0; scheduleRebuildFull() })) {
                            Text("0.5x").tag(0.5); Text("1x").tag(1.0); Text("1.5x").tag(1.5); Text("2x").tag(2.0)
                        }.pickerStyle(.segmented).frame(width:165)
                    }
                }
            } else if activeTool == 1 {
                Picker("", selection:$ratio) { ForEach(VideoAspectRatio.allCases, id:\.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).onChange(of:ratio){_ in scheduleRebuildFull() }
                HStack { Toggle("模糊背景填滿黑邊", isOn:$blurBg).font(.caption).onChange(of:blurBg){_ in scheduleRebuildFull() } }
            } else if activeTool == 2 {
                if segments.indices.contains(selectedSegIdx) {
                    Picker("", selection: Binding(get:{segments[selectedSegIdx].filter}, set:{ recordHistory(); segments[selectedSegIdx].filter=$0; scheduleRebuildFull() })) {
                        ForEach(VideoFilterStyle.allCases, id:\.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                    HStack {
                        Toggle("本段鏡像", isOn: Binding(get:{segments[selectedSegIdx].mirror}, set:{ recordHistory(); segments[selectedSegIdx].mirror=$0; scheduleRebuildFull() }))
                        Toggle("分屏對比", isOn: Binding(get:{splitFilterRatio!=nil}, set:{ splitFilterRatio=$0 ? 0.5 : nil; scheduleRebuildFull() }))
                    }.font(.caption)
                }
            } else if activeTool == 3 {
                HStack {
                    TextField("輸入字幕...", text:$subInput).textFieldStyle(.roundedBorder).focused($isInputFocused).submitLabel(.done)
                    Button("加入") { addSubtitle() }.buttonStyle(.borderedProminent).tint(.pink)
                }
                if let sid = selectedSubID, let i = subtitles.firstIndex(where:{$0.id==sid}) {
                    HStack(spacing:6) {
                        Picker("", selection:$subtitles[i].color) { ForEach(SubtitleColorOption.allCases, id:\.self) { Text($0.rawValue).tag($0) } }.frame(width:80).onChange(of:subtitles[i].color){_ in scheduleRebuildFull() }
                        Button("小") { subtitles[i].fontSize=28; scheduleRebuildFull() }.font(.caption2).buttonStyle(.bordered)
                        Button("中") { subtitles[i].fontSize=38; scheduleRebuildFull() }.font(.caption2).buttonStyle(.bordered)
                        Button("大") { subtitles[i].fontSize=52; scheduleRebuildFull() }.font(.caption2).buttonStyle(.bordered)
                        Button("上") { subtitles[i].posY=0.18; scheduleRebuildFull() }.font(.caption2).buttonStyle(.bordered)
                        Button("下") { subtitles[i].posY=0.85; scheduleRebuildFull() }.font(.caption2).buttonStyle(.bordered)
                        Button(role:.destructive) { recordHistory(); subtitles.remove(at:i); selectedSubID=nil; scheduleRebuildFull() } label:{ Image(systemName:"trash") }
                    }
                }
            } else {
                HStack {
                    Button("+ 匯入音效") { showAudioPicker=true }.buttonStyle(.borderedProminent).tint(.orange).font(.caption)
                    Toggle("原聲靜音", isOn:$muteOriginal).font(.caption).onChange(of:muteOriginal){_ in scheduleRebuildFull() }
                    if let aid = selectedAudioID, let idx = audioTracks.firstIndex(where:{$0.id==aid}) {
                        Slider(value:$audioTracks[idx].volume, in:0...1).frame(width:80).onChange(of:audioTracks[idx].volume){_ in scheduleRebuildFull() }
                        Button(role:.destructive) { recordHistory(); audioTracks.remove(at:idx); selectedAudioID=nil; scheduleRebuildFull() } label:{ Image(systemName:"trash") }
                    }
                }
            }
        }.padding(10).background(Color.white.opacity(0.07)).cornerRadius(12)
    }

    private func recordHistory() {
        undoStack.append(EditorSnapshot(segments:segments, subtitles:subtitles, audioTracks:audioTracks))
        if undoStack.count>10 { undoStack.removeFirst() }
        redoStack.removeAll()
    }

    private func performUndo() {
        guard let prev=undoStack.popLast() else { return }
        redoStack.append(EditorSnapshot(segments:segments, subtitles:subtitles, audioTracks:audioTracks))
        segments=prev.segments; subtitles=prev.subtitles; audioTracks=prev.audioTracks
        selectedSegIdx=min(selectedSegIdx, max(0, segments.count-1))
        showToastMessage("已撤銷")
        scheduleRebuildFull()
    }
    private func performRedo() {
        guard let next=redoStack.popLast() else { return }
        undoStack.append(EditorSnapshot(segments:segments, subtitles:subtitles, audioTracks:audioTracks))
        segments=next.segments; subtitles=next.subtitles; audioTracks=next.audioTracks
        selectedSegIdx=min(selectedSegIdx, max(0, segments.count-1))
        showToastMessage("已重做")
        scheduleRebuildFull()
    }

    private func liveThrottleRebuild() {
        liveThrottleTask?.cancel()
        liveThrottleTask = Task {
            try? await Task.sleep(nanoseconds:80_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run { scheduleRebuildFull(skipRecord:true) }
        }
    }

    private func scheduleRebuildFull(skipRecord:Bool=false) {
        rebuildTask?.cancel()
        let wasPlaying=isPlaying
        let targetSec=currentTime
        rebuildTask = Task {
            do {
                let built = try await CapCutProjectEngine.buildComposition(segments:segments, muteOriginal:muteOriginal, originalVol:originalVol, audioTracks:audioTracks)
                let vComp = try await CapCutProjectEngine.buildUnifiedVideoComposition(for:built.0, windows:built.2, ratio:ratio, blurBg:blurBg, subtitles:subtitles, splitCompareX:splitFilterRatio)
                guard !Task.isCancelled else { return }
                let realDur = max(0.2, CMTimeGetSeconds(built.0.duration))
                let item = AVPlayerItem(asset:built.0)
                item.videoComposition = vComp
                item.audioMix = built.1
                await MainActor.run {
                    totalDuration = realDur
                    let seekSec = min(targetSec, realDur)
                    currentTime = seekSec
                    player.replaceCurrentItem(with:item)
                    player.seek(to:CMTime(seconds:seekSec, preferredTimescale:600), toleranceBefore:CMTime(seconds:0.5, preferredTimescale:600), toleranceAfter:CMTime(seconds:0.5, preferredTimescale:600))
                    if wasPlaying { player.play() }
                }
            } catch let err as NSError {
                await MainActor.run {
                    statusMsg = "⚠️ \(err.localizedDescription)"
                    showToastMessage(err.localizedDescription)
                }
            }
        }
    }

    private func initSegments() async {
        var list:[VideoClipSegment]=[]
        for item in selectedVideos {
            guard let av = await VideoEditorEngine.loadAVAsset(for:item.asset) else { continue }
            let dur = max(0.3, CMTimeGetSeconds((try? await av.load(.duration)) ?? .zero))
            let thumbs = await VideoEditorEngine.generateThumbnails(for:av, count:6)
            list.append(VideoClipSegment(asset:av, creationDate:item.creationDate, maxAssetDuration:dur, trimStart:0, trimEnd:dur, thumbnails:thumbs))
        }
        await MainActor.run {
            segments=list
            if !segments.isEmpty { selectedSegIdx = 0 }
            startTimeObserver()
            scheduleRebuildFull()
        }
    }

    private func splitAtPlayhead() {
        var acc=0.0
        for i in segments.indices {
            let end=acc+segments[i].duration
            if currentTime>acc+0.15 && currentTime<end-0.15 {
                recordHistory()
                let ratioCut=(currentTime-acc)/segments[i].duration
                let splitPoint=segments[i].trimStart + (currentTime-acc)*segments[i].speed
                let tCut=max(1, min(segments[i].thumbnails.count-1, Int(Double(segments[i].thumbnails.count)*ratioCut)))
                var p1=segments[i]; p1.trimEnd=splitPoint; p1.thumbnails=Array(segments[i].thumbnails.prefix(tCut))
                var p2=segments[i]; p2.trimStart=splitPoint; p2.thumbnails=Array(segments[i].thumbnails.suffix(from:min(tCut, segments[i].thumbnails.count)))
                segments.replaceSubrange(i...i, with:[p1,p2]); selectedSegIdx=i+1
                showToastMessage("✂️ 已分割片段")
                scheduleRebuildFull()
                return
            }
            acc=end
        }
        showToastMessage("⚠️ 請將紅播放頭移到片段內再分割")
    }

    private func deleteSelectedSegment() {
        guard segments.count>1, segments.indices.contains(selectedSegIdx) else {
            showToastMessage("⚠️ 至少保留一段影片")
            return
        }
        recordHistory()
        segments.remove(at:selectedSegIdx)
        selectedSegIdx=max(0, selectedSegIdx-1)
        showToastMessage("已刪除片段")
        scheduleRebuildFull()
    }

    private func moveSegment(offset:Int) {
        let dest=selectedSegIdx+offset
        guard segments.indices.contains(selectedSegIdx), segments.indices.contains(dest) else { return }
        recordHistory()
        segments.swapAt(selectedSegIdx, dest)
        selectedSegIdx=dest
        showToastMessage("已移動片段")
        scheduleRebuildFull()
    }

    private func setTransition(at idx:Int, type:ClipTransitionType) {
        recordHistory()
        segments[idx].transitionNext=type
        showToastMessage("已設定轉場：\(type.rawValue)")
        scheduleRebuildFull()
    }

    private func addSubtitle() {
        guard !subInput.isEmpty else {
            showToastMessage("⚠️ 請輸入字幕文字")
            return
        }
        recordHistory()
        let newSub=SubtitleOverlayItem(text:subInput, startSec:currentTime, endSec:min(totalDuration, currentTime+2.5))
        subtitles.append(newSub); selectedSubID=newSub.id; subInput=""; isInputFocused=false
        showToastMessage("已新增字幕")
        scheduleRebuildFull()
    }

    private func handleAudioImport(_ res:Result<URL,Error>) {
        guard case .success(let u)=res else { return }
        let granted=u.startAccessingSecurityScopedResource()
        defer { if granted { u.stopAccessingSecurityScopedResource() } }
        let safeURL=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+"_"+u.lastPathComponent)
        guard (try? FileManager.default.copyItem(at:u, to:safeURL))!=nil else {
            showToastMessage("音樂檔案複製失敗")
            return
        }
        Task {
            let av=AVURLAsset(url:safeURL)
            let d=max(1.0, CMTimeGetSeconds((try? await av.load(.duration)) ?? .zero))
            await MainActor.run {
                recordHistory()
                let track=AudioTrackItem(name:u.lastPathComponent, url:safeURL, startSec:currentTime, durationSec:d)
                audioTracks.append(track); selectedAudioID=track.id
                showToastMessage("音樂匯入成功")
                scheduleRebuildFull()
            }
        }
    }

    private func scrubTo(_ sec:Double) {
        if isPlaying { player.pause(); isPlaying=false }
        guard !isSeeking else { return }
        isSeeking=true
        player.seek(to:CMTime(seconds:sec, preferredTimescale:600), toleranceBefore:CMTime(seconds:0.5, preferredTimescale:600), toleranceAfter:CMTime(seconds:0.5, preferredTimescale:600)) { _ in
            isSeeking=false
        }
    }

    private func startTimeObserver() {
        if let obs=timeObserver { player.removeTimeObserver(obs) }
        timeObserver = player.addPeriodicTimeObserver(forInterval:CMTime(seconds:0.05, preferredTimescale:600), queue:.main) { t in
            if isPlaying {
                currentTime=CMTimeGetSeconds(t)
                if currentTime >= totalDuration-0.05 {
                    isPlaying=false; player.pause()
                    currentTime=0; player.seek(to:.zero)
                }
            }
        }
    }

    private func cleanupAll() {
        rebuildTask?.cancel()
        liveThrottleTask?.cancel()
        player.pause()
        if let obs=timeObserver { player.removeTimeObserver(obs); timeObserver=nil }
        for aud in audioTracks { try? FileManager.default.removeItem(at:aud.url) }
    }

    private func togglePlay() {
        if isPlaying { player.pause(); isPlaying=false }
        else { player.play(); isPlaying=true }
    }

    private func exportFinalVideo() {
        isExporting=true; statusMsg="正在渲染匯出..."
        Task {
            do {
                let built = try await CapCutProjectEngine.buildComposition(segments:segments, muteOriginal:muteOriginal, originalVol:originalVol, audioTracks:audioTracks)
                let vComp = try await CapCutProjectEngine.buildUnifiedVideoComposition(for:built.0, windows:built.2, ratio:ratio, blurBg:blurBg, subtitles:subtitles, splitCompareX:splitFilterRatio)
                let ok = await VideoEffectsEngine.exportFinal(comp:built.0, videoComp:vComp, date:segments.first?.creationDate)
                await MainActor.run {
                    isExporting=false
                    if ok {
                        statusMsg = "✅ 已鎖死原日期儲存至相簿！"
                        showToastMessage("匯出成功，已儲存到相簿")
                    } else {
                        statusMsg = "❌ 匯出失敗"
                        showToastMessage("匯出失敗")
                    }
                }
            } catch let err as NSError {
                await MainActor.run {
                    isExporting=false
                    statusMsg = "❌ 匯出錯誤：\(err.localizedDescription)"
                    showToastMessage("匯出錯誤：\(err.localizedDescription)")
                }
            }
        }
    }
}

struct RawAVPlayerLayerView: UIViewRepresentable {
    let player: AVPlayer
    var gravity: AVLayerVideoGravity = .resizeAspect
    func makeUIView(context:Context) -> PlayerUIView {
        let v=PlayerUIView()
        v.playerLayer.player=player
        v.playerLayer.videoGravity=gravity
        return v
    }
    func updateUIView(_ uiView:PlayerUIView, context:Context) {
        uiView.playerLayer.player=player
        uiView.playerLayer.videoGravity=gravity
    }
    final class PlayerUIView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { (layer as? AVPlayerLayer) ?? AVPlayerLayer() }
    }
}