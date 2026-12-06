import SwiftUI
import Photos

struct ContentView: View {
    @State private var allItems: [MediaItem] = []
    @State private var selectedIDs: Set<String> = []
    @State private var isLoadingLibrary = false
    @State private var isCalculatingSizes = false

    @State private var searchText = ""
    @State private var mediaTypeFilter: MediaTypeFilter = .all
    @State private var sourceFilter: MediaItem.SourceCategory = .all
    @State private var formatFilter: String = "全部格式"
    @State private var sortField: SortField = .fileSize
    @State private var sortOrder: SortOrder = .descending
    @State private var showPickerSheet = false

    @State private var photoQuality: Double = 0.75
    @State private var photoScale: Double = 1.0
    @State private var videoPreset: VideoPresetOption = .p1080
    @State private var deleteOriginal: Bool = true

    @State private var isProcessing = false
    @State private var progressText = "點擊上方按鈕開啟高級篩選相簿"
    @State private var savedBytes: Int64 = 0
    @State private var processedCount = 0

    private var availableFormats: [String] {
        ["全部格式"] + Set(allItems.map { $0.formatExtension.uppercased() }).filter { !$0.isEmpty }.sorted()
    }

    private var filteredAndSortedItems: [MediaItem] {
        allItems.filter { item in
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

    private var selectedTotalSize: Int64 {
        allItems.filter { selectedIDs.contains($0.id) }.reduce(0) { $0 + $1.fileSize }
    }

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("1. 篩選及選取相片 / 影片")) {
                    Button {
                        if allItems.isEmpty && !isLoadingLibrary { loadPhotoLibrary() }
                        showPickerSheet = true
                    } label: {
                        HStack {
                            Label(selectedIDs.isEmpty ? "開啟高級篩選相簿（大細/來源/檔名）" : "已選取 \(selectedIDs.count) 個項目", systemImage: "slider.horizontal.3").font(.headline)
                            if isCalculatingSizes { Spacer(); ProgressView() }
                        }
                    }.disabled(isProcessing)

                    if !selectedIDs.isEmpty {
                        HStack {
                            Text("已選總容量：")
                            Spacer()
                            Text(ByteCountFormatter.string(fromByteCount: selectedTotalSize, countStyle: .file)).bold().foregroundColor(.orange)
                        }
                        Button("清空已選項目", role: .destructive) { selectedIDs.removeAll() }
                    }
                }

                Section(header: Text("2. 相片與影片壓縮設定（鎖死原日期與 GPS）")) {
                    VStack(alignment: .leading) {
                        Text("相片品質：\(Int(photoQuality * 100))%（推薦 75%）")
                        Slider(value: $photoQuality, in: 0.3...0.95, step: 0.05)
                    }
                    VStack(alignment: .leading) {
                        Text("相片尺寸：\(Int(photoScale * 100))%（推薦 100%）")
                        Slider(value: $photoScale, in: 0.5...1.0, step: 0.1)
                    }
                    Picker("影片輸出畫質", selection: $videoPreset) {
                        ForEach(VideoPresetOption.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                }

                Section(header: Text("3. 清理與執行")) {
                    Toggle("壓縮成功後自動刪除原檔", isOn: $deleteOriginal).tint(.red)
                    Button(action: startBatchCompression) {
                        HStack {
                            Spacer()
                            if isProcessing { ProgressView().padding(.trailing, 8) }
                            Text(isProcessing ? "正在批量壓縮中..." : "開始批量壓縮 (\(selectedIDs.count))").font(.headline)
                            Spacer()
                        }
                    }.disabled(selectedIDs.isEmpty || isProcessing)

                    Text(progressText).font(.footnote).foregroundColor(.secondary)
                    if savedBytes > 0 {
                        Text("本次節省空間：\(ByteCountFormatter.string(fromByteCount: savedBytes, countStyle: .file))").bold().foregroundColor(.green)
                    }
                }
            }
            .navigationTitle("全能無損日期壓縮")
            .sheet(isPresented: $showPickerSheet) {
                MediaBrowserSheet(
                    selectedIDs: $selectedIDs, isLoading: $isLoadingLibrary, searchText: $searchText,
                    mediaTypeFilter: $mediaTypeFilter, sourceFilter: $sourceFilter, formatFilter: $formatFilter,
                    sortField: $sortField, sortOrder: $sortOrder, availableFormats: availableFormats,
                    filteredItems: filteredAndSortedItems, onReload: { loadPhotoLibrary(force: true) }
                )
            }
        }
        .onAppear {
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
                if (status == .authorized || status == .limited) && allItems.isEmpty { loadPhotoLibrary() }
            }
        }
    }

    private func loadPhotoLibrary(force: Bool = false) {
        if isLoadingLibrary || (!force && !allItems.isEmpty) { return }
        isLoadingLibrary = true
        isCalculatingSizes = true

        DispatchQueue.global(qos: .userInitiated).async {
            let opts = PHFetchOptions()
            opts.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            let res = PHAsset.fetchAssets(with: opts)

            // 第一階段：0.2秒極速讀取基本索引並立即顯示畫面
            var fastList: [MediaItem] = []
            fastList.reserveCapacity(res.count)
            res.enumerateObjects { asset, _, _ in
                let name = (asset.value(forKey: "filename") as? String) ?? "Unknown"
                let ext = (name as NSString).pathExtension.uppercased()
                let cat: MediaItem.SourceCategory = asset.mediaSubtypes.contains(.photoScreenshot) ? .screenshot :
                    ((name.hasPrefix("IMG_") || name.hasPrefix("VID_")) && !["PNG", "WEBP", "GIF"].contains(ext) ? .camera : .webOrSaved)
                fastList.append(MediaItem(id: asset.localIdentifier, asset: asset, filename: name, fileSize: 0, creationDate: asset.creationDate ?? .distantPast, isVideo: asset.mediaType == .video, formatExtension: ext, sourceCategory: cat))
            }

            DispatchQueue.main.async {
                self.allItems = fastList
                self.isLoadingLibrary = false
            }

            // 第二階段：背景靜默計算精確檔案大小並漸進更新
            var updatedList = fastList
            for i in 0..<updatedList.count {
                autoreleasepool {
                    if let r = PHAssetResource.assetResources(for: updatedList[i].asset).first,
                       let sz = r.value(forKey: "fileSize") as? Int64 {
                        let old = updatedList[i]
                        updatedList[i] = MediaItem(id: old.id, asset: old.asset, filename: old.filename, fileSize: sz, creationDate: old.creationDate, isVideo: old.isVideo, formatExtension: old.formatExtension, sourceCategory: old.sourceCategory)
                    }
                }
                if (i + 1) % 400 == 0 || i == updatedList.count - 1 {
                    let snapshot = updatedList
                    DispatchQueue.main.async { self.allItems = snapshot }
                }
            }

            DispatchQueue.main.async { self.isCalculatingSizes = false }
        }
    }

    private func startBatchCompression() {
        isProcessing = true; processedCount = 0; savedBytes = 0
        let targets = allItems.filter { selectedIDs.contains($0.id) }
        Task {
            var toDelete: [PHAsset] = []
            for (i, item) in targets.enumerated() {
                await MainActor.run { progressText = "處理中 (\(i + 1)/\(targets.count))：\(item.filename)" }
                let saved = item.isVideo
                    ? await CompressionEngine.processVideo(asset: item.asset, originalSize: item.fileSize, preset: videoPreset)
                    : await CompressionEngine.processPhoto(asset: item.asset, quality: photoQuality, scale: photoScale)
                if let s = saved {
                    await MainActor.run { savedBytes += s; processedCount += 1 }
                    if deleteOriginal { toDelete.append(item.asset) }
                }
            }
            if deleteOriginal && !toDelete.isEmpty {
                try? await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.deleteAssets(toDelete as NSFastEnumeration) }
            }
            await MainActor.run {
                progressText = "完成！成功壓縮 \(processedCount) 個項目。"; selectedIDs.removeAll(); isProcessing = false; loadPhotoLibrary(force: true)
            }
        }
    }
}
