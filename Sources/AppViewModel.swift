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
    @Published var batchProgress: Double = 0.0
    @Published var progressText = "點擊上方按鈕開啟高級篩選相簿"
    @Published var savedBytes: Int64 = 0
    @Published var processedCount = 0
    @Published var batchErrorMsg: String?

    private var loadTask: Task<Void, Never>?
    private var batchTask: Task<Void, Never>?

    var selectedItemsList: [MediaItem] { allItems.filter { selectedIDs.contains($0.id) } }
    var selectedTotalSize: Int64 { selectedItemsList.reduce(0) { $0 + $1.fileSize } }
    var selectedLivePhotoCount: Int { selectedItemsList.filter { $0.isLivePhoto }.count }
    var selectedFormatBadge: String {
        let exts = Set(selectedItemsList.map { $0.formatExtension.uppercased() }).filter { !$0.isEmpty }.sorted()
        if exts.isEmpty { return "未選取" }
        return exts.count == 1 ? "原格式: \(exts[0])" : "多種: \(exts.joined(separator: "/"))"
    }
    
    func estimateCompressedSize(
        photoFormat: PhotoOutputFormat,
        photoQuality: Double,
        photoScale: Double,
        convertLiveToStatic: Bool,
        videoRes: VideoResolutionOption,
        videoCodec: VideoCodecOption,
        targetMbps: Double
    ) -> (estimatedBytes: Int64, savedBytes: Int64) {
        let items = selectedItemsList
        guard !items.isEmpty else { return (0, 0) }
        var totalEstimated: Double = 0

        for item in items {
            let orig = Double(item.fileSize)
            if item.isVideo {
                let resFactor: Double = {
                    switch videoRes {
                    case .original: return 0.72
                    case .p4320: return 0.65
                    case .p2160: return 0.58
                    case .p1440: return 0.52
                    case .p1080: return 0.45
                    case .p720: return 0.26
                    case .p480: return 0.18
                    case .p360: return 0.12
                    case .p240: return 0.08
                    case .p144: return 0.05
                    }
                }()
                let codecFactor: Double = (videoCodec == .hevc) ? 0.82 : 1.0
                let bitrateFactor: Double = targetMbps > 0 ? min(1.0, max(0.25, targetMbps / 18.0)) : 1.0
                totalEstimated += orig * min(0.92, resFactor * codecFactor * bitrateFactor)
            } else {
                if item.isLivePhoto && !convertLiveToStatic {
                    totalEstimated += orig
                    continue
                }
                let liveFactor: Double = (item.isLivePhoto && convertLiveToStatic) ? 0.55 : 1.0
                let areaFactor = photoScale * photoScale
                let qualityFactor = 0.16 + (photoQuality * 0.58)
                let formatFactor: Double = (photoFormat == .heif) ? 0.78 : 1.0
                totalEstimated += orig * min(0.95, liveFactor * areaFactor * qualityFactor * formatFactor)
            }
        }
        let est = Int64(totalEstimated)
        let saved = max(0, selectedTotalSize - est)
        return (est, saved)
    }

    func loadPhotoLibrary(force: Bool = false) {
        guard !isLoadingLibrary, (force || allItems.isEmpty) else { return }
        batchErrorMsg = nil
        loadTask?.cancel()
        loadTask = Task {
            await self.doLoadPhotoLibrary()
        }
    }

    private func doLoadPhotoLibrary() async {
        isLoadingLibrary = true
        isCalculatingSizes = true
        defer {
            isLoadingLibrary = false
            isCalculatingSizes = false
        }

        let initialData = await Task.detached(priority: .userInitiated) { () -> ([AlbumOption], [MediaItem]) in
            let loadedAlbums = PhotoScanner.fetchAlbums()
            let fastList = PhotoScanner.buildFastItems(albums: loadedAlbums)
            return (loadedAlbums, fastList)
        }.value

        guard !Task.isCancelled else { return }
        self.albums = initialData.0
        self.allItems = initialData.1
        self.isLoadingLibrary = false

        var workingList = initialData.1
        let total = workingList.count
        let batchStep = 500

        for startIdx in stride(from: 0, to: total, by: batchStep) {
            if Task.isCancelled { return }
            let endIdx = min(startIdx + batchStep, total)
            let slice = Array(workingList[startIdx..<endIdx])

            let updatedSlice = await Task.detached(priority: .utility) { () -> [MediaItem] in
                var resSlice = slice
                for i in resSlice.indices {
                    autoreleasepool {
                        if let r = PHAssetResource.assetResources(for: resSlice[i].asset).first,
                           let sz = r.value(forKey: "fileSize") as? Int64 {
                            let old = resSlice[i]
                            resSlice[i] = MediaItem(
                                id: old.id,
                                asset: old.asset,
                                filename: old.filename,
                                fileSize: sz,
                                creationDate: old.creationDate,
                                isVideo: old.isVideo,
                                isLivePhoto: old.isLivePhoto,
                                formatExtension: old.formatExtension,
                                sourceCategory: old.sourceCategory
                            )
                        }
                    }
                }
                return resSlice
            }.value

            workingList.replaceSubrange(startIdx..<endIdx, with: updatedSlice)
            self.allItems = workingList
        }
    }

    func cancelBatchProcessing() {
        batchTask?.cancel()
        batchTask = nil
        isProcessing = false
        batchProgress = 0.0
        progressText = "已手動取消處理"
        if processedCount > 0 {
            loadPhotoLibrary(force: true)
        }
    }


    func startBatchCompression(
        photoFormat: PhotoOutputFormat,
        photoQuality: Double,
        photoScale: Double,
        convertLiveToStatic: Bool,
        videoRes: VideoResolutionOption,
        videoCodec: VideoCodecOption,
        targetMbps: Double,
        origMode: OriginalActionMode
    ) {
        guard !isProcessing else { return }
        batchErrorMsg = nil
        isProcessing = true
        batchProgress = 0.0
        processedCount = 0
        savedBytes = 0
        progressText = "準備開始批次處理…"

        let targets = selectedItemsList

        batchTask = Task { [weak self] in
            guard let self = self else { return }
            defer {
                if !Task.isCancelled {
                    self.isProcessing = false
                }
                self.batchTask = nil
            }
            do {
                var toRemoveFromPhotos: [PHAsset] = []
                let totalCount = max(1, targets.count)
                for (i, item) in targets.enumerated() {
                    try Task.checkCancellation()
                    batchProgress = Double(i) / Double(totalCount)

                    if item.isLivePhoto && !convertLiveToStatic {
                        continue
                    }
                    progressText = "處理中 (\(i + 1)/\(targets.count))：\(item.filename)"

                    let saved: Int64?
                    if item.isVideo {
                        saved = await CompressionEngine.processVideo(
                            asset: item.asset,
                            originalSize: item.fileSize,
                            resolution: videoRes,
                            codec: videoCodec,
                            targetMbps: targetMbps
                        )
                    } else {
                        saved = await CompressionEngine.processPhoto(
                            asset: item.asset,
                            originalExt: item.formatExtension,
                            format: photoFormat,
                            quality: photoQuality,
                            scale: photoScale
                        )
                    }

                    if let s = saved {
                        if origMode == .moveToFiles {
                            let exported = await FilesExportHelper.exportOriginalToFilesApp(asset: item.asset)
                            if exported {
                                toRemoveFromPhotos.append(item.asset)
                            }
                        } else if origMode == .deleteDirect {
                            toRemoveFromPhotos.append(item.asset)
                        }
                        savedBytes += s
                        processedCount += 1
                    }
                }

                try Task.checkCancellation()
                batchProgress = 1.0

                if !toRemoveFromPhotos.isEmpty {
                    try await PHPhotoLibrary.shared().performChanges {
                        PHAssetChangeRequest.deleteAssets(toRemoveFromPhotos as NSFastEnumeration)
                    }
                }

                UINotificationFeedbackGenerator().notificationOccurred(.success)
                let suffix = origMode == .moveToFiles ? "（原檔已搬至「檔案」App ➔ Originals_Backup）" : ""
                progressText = "完成！成功處理 \(processedCount) 個項目\(suffix)"
                selectedIDs.removeAll()
                loadPhotoLibrary(force: true)

            } catch is CancellationError {
                progressText = "批次處理已取消"
            } catch {
                batchErrorMsg = "處理發生錯誤：\(error.localizedDescription)"
                progressText = "處理異常終止"
            }
        }
    }
}
