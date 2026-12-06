import SwiftUI
import Photos
import PhotosUI
import ImageIO
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var selectedItems: [PhotosPickerItem] = []
    @State private var quality: Double = 0.75
    @State private var scaleRatio: Double = 1.0
    @State private var deleteOriginal: Bool = true
    @State private var isProcessing: Bool = false
    @State private var progressText: String = "請選擇要壓縮的相片（無數量限制）"
    @State private var savedBytes: Int64 = 0
    @State private var processedCount: Int = 0

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("1. 選擇相片")) {
                    PhotosPicker(
                        selection: $selectedItems,
                        matching: .images,
                        photoLibrary: .shared()
                    ) {
                        HStack {
                            Image(systemName: "photo.on.rectangle.angled")
                            Text(selectedItems.isEmpty ? "從相簿批量選取相片" : "已選取 \(selectedItems.count) 張相片")
                        }
                        .font(.headline)
                    }
                    .disabled(isProcessing)
                }

                Section(header: Text("2. 壓縮設定（100% 保留原日期、GPS 及 EXIF）")) {
                    VStack(alignment: .leading) {
                        Text("影像品質：\(Int(quality * 100))%（推薦 75%）")
                        Slider(value: $quality, in: 0.3...0.95, step: 0.05)
                    }
                    VStack(alignment: .leading) {
                        Text("尺寸比例：\(Int(scaleRatio * 100))%（推薦 100% 原尺寸）")
                        Slider(value: $scaleRatio, in: 0.5...1.0, step: 0.1)
                    }
                    Toggle("壓縮成功後自動刪除原圖", isOn: $deleteOriginal)
                        .tint(.red)
                }

                Section(header: Text("3. 執行與進度")) {
                    Button(action: startBatchCompression) {
                        HStack {
                            Spacer()
                            if isProcessing {
                                ProgressView()
                                    .padding(.trailing, 8)
                            }
                            Text(isProcessing ? "正在壓縮中..." : "開始批量壓縮")
                                .font(.headline)
                            Spacer()
                        }
                    }
                    .disabled(selectedItems.isEmpty || isProcessing)

                    Text(progressText)
                        .font(.footnote)
                        .foregroundColor(.secondary)

                    if savedBytes > 0 {
                        Text("累計節省空間：\(ByteCountFormatter.string(fromByteCount: savedBytes, countStyle: .file))")
                            .font(.subheadline)
                            .foregroundColor(.green)
                    }
                }
            }
            .navigationTitle("純本地相片壓縮")
        }
        .onAppear {
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { _ in }
        }
    }

    private func startBatchCompression() {
        isProcessing = true
        processedCount = 0
        savedBytes = 0
        let total = selectedItems.count

        Task {
            var assetsToDelete: [PHAsset] = []

            for (index, item) in selectedItems.enumerated() {
                await MainActor.run {
                    progressText = "正在處理第 \(index + 1) / \(total) 張..."
                }

                guard let identifier = item.itemIdentifier else { continue }
                let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil)
                guard let originalAsset = fetchResult.firstObject else { continue }

                // 讀取原檔完整 Data 與元數據
                guard let (imageData, originalSize) = await fetchFullImageData(for: originalAsset) else { continue }

                // 使用 ImageIO 壓縮並保留所有 EXIF
                guard let compressedData = compressImageData(imageData, quality: quality, scale: scaleRatio) else { continue }

                // 寫入相簿並強制鎖死原始 creationDate 與 location（連無 EXIF 網圖都不會變日期）
                let success = await saveCompressedImage(
                    data: compressedData,
                    creationDate: originalAsset.creationDate,
                    location: originalAsset.location
                )

                if success {
                    let diff = Int64(originalSize) - Int64(compressedData.count)
                    await MainActor.run {
                        if diff > 0 { savedBytes += diff }
                        processedCount += 1
                    }
                    if deleteOriginal {
                        assetsToDelete.append(originalAsset)
                    }
                }
            }

            // 批量安全刪除原圖（僅刪除已成功壓縮儲存的項目）
            if deleteOriginal && !assetsToDelete.isEmpty {
                await MainActor.run {
                    progressText = "正在移走 \(assetsToDelete.count) 張原圖至最近刪除..."
                }
                try? await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.deleteAssets(assetsToDelete as NSFastEnumeration)
                }
            }

            await MainActor.run {
                progressText = "完成！成功壓縮 \(processedCount) 張相片。"
                selectedItems = []
                isProcessing = false
            }
        }
    }

    private func fetchFullImageData(for asset: PHAsset) async -> (Data, Int)? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.version = .current
            options.isNetworkAccessAllowed = true
            options.deliveryMode = .highQualityFormat

            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, _ in
                if let data = data {
                    continuation.resume(returning: (data, data.count))
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    private func compressImageData(_ data: Data, quality: Double, scale: Double) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let metadata = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return nil
        }

        let maxDimension: Int
        if scale < 1.0,
           let width = metadata[kCGImagePropertyPixelWidth] as? CGFloat,
           let height = metadata[kCGImagePropertyPixelHeight] as? CGFloat {
            maxDimension = Int(max(width, height) * scale)
        } else {
            maxDimension = 0
        }

        let cgImage: CGImage?
        if maxDimension > 0 {
            let thumbOptions: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: maxDimension,
                kCGImageSourceCreateThumbnailWithTransform: true
            ]
            cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary)
        } else {
            cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
        }

        guard let finalImage = cgImage else { return nil }

        let outputData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(outputData, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }

        var exportProperties = metadata
        exportProperties[kCGImageDestinationLossyCompressionQuality] = quality

        CGImageDestinationAddImage(destination, finalImage, exportProperties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }

        return outputData as Data
    }

    private func saveCompressedImage(data: Data, creationDate: Date?, location: CLLocation?) async -> Bool {
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, data: data, options: nil)
                // 強制寫入原始建立日期與 GPS 位置
                if let date = creationDate {
                    request.creationDate = date
                }
                if let loc = location {
                    request.location = loc
                }
            }
            return true
        } catch {
            return false
        }
    }
}
