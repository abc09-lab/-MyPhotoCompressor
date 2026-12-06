import SwiftUI
import Photos
import Combine

@MainActor
class AppViewModel: ObservableObject {
    @Published var allItems: [MediaItem] = []
    @Published var albums: [AlbumOption] = []
    @Published var selectedIDs: Set<String> = []
    @Published var isLoadingLibrary = false
    @Published var isCalculatingSizes = false

    @Published var isProcessing = false
    @Published var progressText = "點擊上方按鈕開啟高級篩選相簿"
    @Published var savedBytes: Int64 = 0
    @Published var processedCount = 0

    var selectedItemsList: [MediaItem] { allItems.filter { selectedIDs.contains($0.id) } }
    var selectedTotalSize: Int64 { selectedItemsList.reduce(0) { $0 + $1.fileSize } }

    var selectedFormatBadge: String {
        let exts = Set(selectedItemsList.map { $0.formatExtension.uppercased() }).filter { !$0.isEmpty }.sorted()
        if exts.isEmpty { return "未選取" }
        return exts.count == 1 ? "原格式: \(exts[0])" : "多種: \(exts.joined(separator: "/"))"
    }

    func loadPhotoLibrary(force: Bool = false) {
        if isLoadingLibrary || (!force && !allItems.isEmpty) { return }
        isLoadingLibrary = true; isCalculatingSizes = true
        DispatchQueue.global(qos: .userInitiated).async {
            let loadedAlbums = PhotoScanner.fetchAlbums()
            let fastList = PhotoScanner.buildFastItems(albums: loadedAlbums)
            DispatchQueue.main.async { self.albums = loadedAlbums; self.allItems = fastList; self.isLoadingLibrary = false }
            var updatedList = fastList
            for i in 0..<updatedList.count {
                autoreleasepool {
                    if let r = PHAssetResource.assetResources(for: updatedList[i].asset).first, let sz = r.value(forKey: "fileSize") as? Int64 {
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

    func startBatchCompression(photoFormat: PhotoOutputFormat, photoQuality: Double, photoScale: Double, videoRes: VideoResolutionOption, videoCodec: VideoCodecOption, deleteOriginal: Bool) {
        isProcessing = true; processedCount = 0; savedBytes = 0
        let targets = selectedItemsList
        Task {
            var toDelete: [PHAsset] = []
            for (i, item) in targets.enumerated() {
                progressText = "處理中 (\(i + 1)/\(targets.count))：\(item.filename)"
                let saved = item.isVideo
                    ? await CompressionEngine.processVideo(asset: item.asset, originalSize: item.fileSize, resolution: videoRes, codec: videoCodec)
                    : await CompressionEngine.processPhoto(asset: item.asset, originalExt: item.formatExtension, format: photoFormat, quality: photoQuality, scale: photoScale)
                if let s = saved {
                    savedBytes += s; processedCount += 1
                    if deleteOriginal { toDelete.append(item.asset) }
                }
            }
            if deleteOriginal && !toDelete.isEmpty {
                try? await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.deleteAssets(toDelete as NSFastEnumeration) }
            }
            progressText = "完成！成功壓縮 \(processedCount) 個項目。"
            selectedIDs.removeAll(); isProcessing = false
            loadPhotoLibrary(force: true)
        }
    }
}
