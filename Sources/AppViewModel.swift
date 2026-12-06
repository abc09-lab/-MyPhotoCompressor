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
    var selectedLivePhotoCount: Int { selectedItemsList.filter { $0.isLivePhoto }.count }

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
                        updatedList[i] = MediaItem(id: old.id, asset: old.asset, filename: old.filename, fileSize: sz, creationDate: old.creationDate, isVideo: old.isVideo, isLivePhoto: old.isLivePhoto, formatExtension: old.formatExtension, sourceCategory: old.sourceCategory)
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

    func startBatchCompression(photoFormat: PhotoOutputFormat, photoQuality: Double, photoScale: Double, convertLiveToStatic: Bool, videoRes: VideoResolutionOption, videoCodec: VideoCodecOption, targetMbps: Double, origMode: OriginalActionMode) {
        isProcessing = true; processedCount = 0; savedBytes = 0
        let targets = selectedItemsList
        Task {
            var toRemoveFromPhotos: [PHAsset] = []
            for (i, item) in targets.enumerated() {
                if item.isLivePhoto && !convertLiveToStatic { continue }
                progressText = "處理中 (\(i + 1)/\(targets.count))：\(item.filename)"

                let saved = item.isVideo
                    ? await CompressionEngine.processVideo(asset: item.asset, originalSize: item.fileSize, resolution: videoRes, codec: videoCodec, targetMbps: targetMbps)
                    : await CompressionEngine.processPhoto(asset: item.asset, originalExt: item.formatExtension, format: photoFormat, quality: photoQuality, scale: photoScale)

                if let s = saved {
                    if origMode == .moveToFiles {
                        let exported = await FilesExportHelper.exportOriginalToFilesApp(asset: item.asset)
                        if exported { toRemoveFromPhotos.append(item.asset) }
                    } else if origMode == .deleteDirect {
                        toRemoveFromPhotos.append(item.asset)
                    }
                    savedBytes += s; processedCount += 1
                }
            }
            if !toRemoveFromPhotos.isEmpty {
                try? await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.deleteAssets(toRemoveFromPhotos as NSFastEnumeration) }
            }
            let suffix = origMode == .moveToFiles ? "（原檔已搬至「檔案」App ➔ Originals_Backup）" : ""
            progressText = "完成！成功處理 \(processedCount) 個項目\(suffix)"
            selectedIDs.removeAll(); isProcessing = false
            loadPhotoLibrary(force: true)
        }
    }
}
