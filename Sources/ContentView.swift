import SwiftUI
import Photos

struct ContentView: View {
    @StateObject private var vm = AppViewModel()
    @AppStorage("appLanguage") private var appLang: AppLang = .zh

    @State private var searchText = ""
    @State private var mediaTypeFilter: MediaTypeFilter = .all
    @State private var sourceFilter: MediaItem.SourceCategory = .all
    @State private var selectedAlbum: AlbumOption? = nil
    @State private var formatFilter: String = "全部格式"
    @State private var minSizeFilter: MinSizeFilter = .all
    @State private var sortField: SortField = .fileSize
    @State private var sortOrder: SortOrder = .descending
    @State private var showPickerSheet = false
    @State private var showGuideSheet = false
    @State private var showCompareSheet = false

    @State private var photoFormat: PhotoOutputFormat = .original
    @State private var photoQuality: Double = 0.75
    @State private var photoScale: Double = 1.0
    @State private var convertLiveToStatic: Bool = true
    @State private var videoResolution: VideoResolutionOption = .p1080
    @State private var videoCodec: VideoCodecOption = .hevc
    @State private var targetMbps: Double = 0
    @State private var origActionMode: OriginalActionMode = .moveToFiles

    private var t: L10n { L10n(lang: appLang) }
    private var availableFormats: [String] { ["全部格式"] + Set(vm.allItems.map { $0.formatExtension.uppercased() }).filter { !$0.isEmpty }.sorted() }

    private var filteredAndSortedItems: [MediaItem] {
        vm.allItems.filter { item in
            if item.fileSize < minSizeFilter.minBytes { return false }
            if let alb = selectedAlbum, !alb.assetIDs.contains(item.id) { return false }
            if mediaTypeFilter == .photo && item.isVideo { return false }
            if mediaTypeFilter == .video && !item.isVideo { return false }
            if sourceFilter != .all && item.sourceCategory != sourceFilter { return false }
            if formatFilter != "全部格式" && item.formatExtension.uppercased() != formatFilter { return false }
            if !searchText.isEmpty && !item.filename.localizedCaseInsensitiveContains(searchText) { return false }
            return true
        }.sorted { a, b in
            sortField == .fileSize
                ? (sortOrder == .descending ? a.fileSize > b.fileSize : a.fileSize < b.fileSize)
                : (sortOrder == .descending ? a.creationDate > b.creationDate : a.creationDate < b.creationDate)
        }
    }

    var body: some View {
        TabView {
            compressTabView
                .tabItem { Label(appLang == .en ? "Compress" : "壓縮清理", systemImage: "arrow.down.right.and.arrow.up.left") }

            ArchiveCenterSheet(selectedItems: vm.selectedItemsList, isEN: appLang == .en)
                .tabItem { Label(appLang == .en ? "Unzip/ZIP" : "解壓打包", systemImage: "doc.zipper") }

            ToolboxTabView(vm: vm, isEN: appLang == .en, onOpenBrowser: { openBrowser() })
                .tabItem { Label(appLang == .en ? "Toolbox" : "媒體工具箱", systemImage: "wand.and.stars") }
        }
        .sheet(isPresented: $showPickerSheet) {
            MediaBrowserSheet(
                selectedIDs: $vm.selectedIDs, isLoading: $vm.isLoadingLibrary, searchText: $searchText,
                mediaTypeFilter: $mediaTypeFilter, sourceFilter: $sourceFilter, selectedAlbum: $selectedAlbum,
                formatFilter: $formatFilter, minSizeFilter: $minSizeFilter, sortField: $sortField, sortOrder: $sortOrder,
                albums: vm.albums, availableFormats: availableFormats,
                filteredItems: filteredAndSortedItems, onReload: { vm.loadPhotoLibrary(force: true) }
            )
        }
        .sheet(isPresented: $showGuideSheet) { GuideAndUpdateSheet() }
        .sheet(isPresented: $showCompareSheet) {
            if let sample = vm.selectedItemsList.first(where: { !$0.isVideo }) {
                ComparePreviewSheet(item: sample, format: photoFormat, quality: photoQuality, scale: photoScale)
            }
        }
        .onAppear {
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
                if (status == .authorized || status == .limited) && vm.allItems.isEmpty { Task { @MainActor in vm.loadPhotoLibrary() } }
            }
        }
    }

    private func openBrowser() {
        if vm.allItems.isEmpty && !vm.isLoadingLibrary { vm.loadPhotoLibrary() }
        showPickerSheet = true
    }

    private var compressTabView: some View {
        NavigationView {
            Form {
                Section(header: Text(t.sec1Title)) {
                    Button { openBrowser() } label: {
                        HStack {
                            Label(vm.selectedIDs.isEmpty ? t.openBrowser : t.selectedCount(vm.selectedIDs.count), systemImage: "slider.horizontal.3").font(.headline)
                            if vm.isCalculatingSizes { Spacer(); ProgressView() }
                        }
                    }.disabled(vm.isProcessing)

                    if !vm.selectedIDs.isEmpty {
                        HStack {
                            Text("\(t.selectedSizeLabel) \(ByteCountFormatter.string(fromByteCount: vm.selectedTotalSize, countStyle: .file))").bold().foregroundColor(.orange)
                            Spacer()
                            Text(vm.selectedFormatBadge).font(.caption).padding(4).background(Color.blue.opacity(0.15)).foregroundColor(.blue).cornerRadius(6)
                        }
                        if vm.selectedItemsList.contains(where: { !$0.isVideo }) {
                            Button { showCompareSheet = true } label: {
                                Label(appLang == .en ? "Preview Before/After Quality & Size" : "壓縮前後畫質與大細分屏對比", systemImage: "rectangle.split.2x1")
                            }
                        }
                        Button(t.clearSelection, role: .destructive) { vm.selectedIDs.removeAll() }
                    }
                }

                Section(header: Text(t.sec2Title)) {
                    Picker("\(t.outputFormat) (\(vm.selectedFormatBadge))", selection: $photoFormat) { ForEach(PhotoOutputFormat.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    VStack(alignment: .leading) { Text(t.photoQuality(Int(photoQuality * 100))); Slider(value: $photoQuality, in: 0.3...0.95, step: 0.05) }
                    VStack(alignment: .leading) { Text(t.photoScale(Int(photoScale * 100))); Slider(value: $photoScale, in: 0.5...1.0, step: 0.1) }
                    Toggle(appLang == .en ? "Convert Live Photo to Static (\(vm.selectedLivePhotoCount) selected)" : "將原況相片轉為靜態相片（已選 \(vm.selectedLivePhotoCount) 張）", isOn: $convertLiveToStatic)
                }

                Section(header: Text(t.sec3Title)) {
                    Picker(t.maxRes, selection: $videoResolution) { ForEach(VideoResolutionOption.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    Picker(t.videoCodec, selection: $videoCodec) { ForEach(VideoCodecOption.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    VStack(alignment: .leading) {
                        Text(targetMbps == 0 ? (appLang == .en ? "Target Bitrate: Auto" : "目標碼率：自動最佳化") : (appLang == .en ? "Target Bitrate: \(Int(targetMbps)) Mbps" : "目標碼率上限：\(Int(targetMbps)) Mbps"))
                        Slider(value: $targetMbps, in: 0...30, step: 2)
                    }
                }

                Section(header: Text(t.sec4Title)) {
                    Picker(appLang == .en ? "Original Files Action" : "壓縮後原檔處理方式", selection: $origActionMode) { ForEach(OriginalActionMode.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    Button {
                        vm.startBatchCompression(photoFormat: photoFormat, photoQuality: photoQuality, photoScale: photoScale, convertLiveToStatic: convertLiveToStatic, videoRes: videoResolution, videoCodec: videoCodec, targetMbps: targetMbps, origMode: origActionMode)
                    } label: {
                        HStack {
                            Spacer()
                            if vm.isProcessing { ProgressView().padding(.trailing, 8) }
                            Text(vm.isProcessing ? t.processingBtn : t.startBtn(vm.selectedIDs.count)).font(.headline)
                            Spacer()
                        }
                    }.disabled(vm.selectedIDs.isEmpty || vm.isProcessing)
                    Text(vm.progressText).font(.footnote).foregroundColor(.secondary)
                    if vm.savedBytes > 0 { Text(t.savedTotal(ByteCountFormatter.string(fromByteCount: vm.savedBytes, countStyle: .file))).bold().foregroundColor(.green) }
                }
            }
            .navigationTitle(t.appTitle)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { Button { appLang = (appLang == .zh ? .en : .zh) } label: { Label(appLang == .zh ? "EN" : "繁中", systemImage: "globe").font(.caption).bold() } }
                ToolbarItem(placement: .navigationBarTrailing) { Button { showGuideSheet = true } label: { Label(t.guideBtn, systemImage: "questionmark.circle") } }
            }
        }
    }
}
