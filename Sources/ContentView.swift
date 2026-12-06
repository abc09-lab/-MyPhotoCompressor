import SwiftUI
import Photos

struct ContentView: View {
    @StateObject private var vm = AppViewModel()

    @State private var searchText = ""
    @State private var mediaTypeFilter: MediaTypeFilter = .all
    @State private var sourceFilter: MediaItem.SourceCategory = .all
    @State private var selectedAlbum: AlbumOption? = nil
    @State private var formatFilter: String = "全部格式"
    @State private var sortField: SortField = .fileSize
    @State private var sortOrder: SortOrder = .descending
    @State private var showPickerSheet = false
    @State private var showGuideSheet = false

    @State private var photoFormat: PhotoOutputFormat = .original
    @State private var photoQuality: Double = 0.75
    @State private var photoScale: Double = 1.0
    @State private var videoResolution: VideoResolutionOption = .p1080
    @State private var videoCodec: VideoCodecOption = .hevc
    @State private var deleteOriginal: Bool = true

    private var availableFormats: [String] {
        ["全部格式"] + Set(vm.allItems.map { $0.formatExtension.uppercased() }).filter { !$0.isEmpty }.sorted()
    }

    private var filteredAndSortedItems: [MediaItem] {
        vm.allItems.filter { item in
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
        NavigationView {
            Form {
                Section(header: Text("1. 篩選及選取相片 / 影片")) {
                    Button {
                        if vm.allItems.isEmpty && !vm.isLoadingLibrary { vm.loadPhotoLibrary() }
                        showPickerSheet = true
                    } label: {
                        HStack {
                            Label(vm.selectedIDs.isEmpty ? "開啟高級篩選相簿（相簿/分類/大細）" : "已選取 \(vm.selectedIDs.count) 個項目", systemImage: "slider.horizontal.3").font(.headline)
                            if vm.isCalculatingSizes { Spacer(); ProgressView() }
                        }
                    }.disabled(vm.isProcessing)

                    if !vm.selectedIDs.isEmpty {
                        HStack {
                            Text("已選容量：\(ByteCountFormatter.string(fromByteCount: vm.selectedTotalSize, countStyle: .file))").bold().foregroundColor(.orange)
                            Spacer()
                            Text(vm.selectedFormatBadge).font(.caption).padding(4).background(Color.blue.opacity(0.15)).foregroundColor(.blue).cornerRadius(6)
                        }
                        Button("清空已選項目", role: .destructive) { vm.selectedIDs.removeAll() }
                    }
                }

                Section(header: Text("2. 相片壓縮設定（鎖死原日期與 GPS）")) {
                    Picker("輸出格式 (\(vm.selectedFormatBadge))", selection: $photoFormat) {
                        ForEach(PhotoOutputFormat.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    VStack(alignment: .leading) {
                        Text("相片品質：\(Int(photoQuality * 100))%（推薦 75%）")
                        Slider(value: $photoQuality, in: 0.3...0.95, step: 0.05)
                    }
                    VStack(alignment: .leading) {
                        Text("相片尺寸：\(Int(photoScale * 100))%（推薦 100%）")
                        Slider(value: $photoScale, in: 0.5...1.0, step: 0.1)
                    }
                }

                Section(header: Text("3. 影片壓縮設定（自動防放大保護）")) {
                    Picker("最高解像度", selection: $videoResolution) {
                        ForEach(VideoResolutionOption.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Picker("影片編碼", selection: $videoCodec) {
                        ForEach(VideoCodecOption.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                }

                Section(header: Text("4. 清理與執行")) {
                    Toggle("壓縮成功後自動刪除原檔", isOn: $deleteOriginal).tint(.red)
                    Button {
                        vm.startBatchCompression(photoFormat: photoFormat, photoQuality: photoQuality, photoScale: photoScale, videoRes: videoResolution, videoCodec: videoCodec, deleteOriginal: deleteOriginal)
                    } label: {
                        HStack {
                            Spacer()
                            if vm.isProcessing { ProgressView().padding(.trailing, 8) }
                            Text(vm.isProcessing ? "正在批量壓縮中..." : "開始批量壓縮 (\(vm.selectedIDs.count))").font(.headline)
                            Spacer()
                        }
                    }.disabled(vm.selectedIDs.isEmpty || vm.isProcessing)

                    Text(vm.progressText).font(.footnote).foregroundColor(.secondary)
                    if vm.savedBytes > 0 {
                        Text("本次節省空間：\(ByteCountFormatter.string(fromByteCount: vm.savedBytes, countStyle: .file))").bold().foregroundColor(.green)
                    }
                }
            }
            .navigationTitle("全能無損日期壓縮")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showGuideSheet = true } label: { Label("教學/更新", systemImage: "questionmark.circle") }
                }
            }
            .sheet(isPresented: $showPickerSheet) {
                MediaBrowserSheet(
                    selectedIDs: $vm.selectedIDs, isLoading: $vm.isLoadingLibrary, searchText: $searchText,
                    mediaTypeFilter: $mediaTypeFilter, sourceFilter: $sourceFilter, selectedAlbum: $selectedAlbum,
                    formatFilter: $formatFilter, sortField: $sortField, sortOrder: $sortOrder,
                    albums: vm.albums, availableFormats: availableFormats,
                    filteredItems: filteredAndSortedItems, onReload: { vm.loadPhotoLibrary(force: true) }
                )
            }
            .sheet(isPresented: $showGuideSheet) { GuideAndUpdateSheet() }
        }
        .onAppear {
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
                if (status == .authorized || status == .limited) && vm.allItems.isEmpty {
                    Task { @MainActor in vm.loadPhotoLibrary() }
                }
            }
        }
    }
}
