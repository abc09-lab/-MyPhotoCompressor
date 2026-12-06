import Foundation
import Photos
import AVFoundation
import ImageIO
import UniformTypeIdentifiers

enum CompressionEngine {
    static func processPhoto(asset: PHAsset, quality: Double, scale: Double) async -> Int64? {
        guard let (imageData, originalSize) = await fetchFullImageData(for: asset),
              let compressedData = compressImageData(imageData, quality: quality, scale: scale) else { return nil }

        let success = await saveCompressedImage(data: compressedData, creationDate: asset.creationDate, location: asset.location)
        return success ? max(0, Int64(originalSize) - Int64(compressedData.count)) : nil
    }

    static func processVideo(asset: PHAsset, originalSize: Int64, preset: VideoPresetOption) async -> Int64? {
        guard let (compressedURL, newSize) = await compressVideoFile(asset: asset, preset: preset) else { return nil }
        let success = await saveCompressedVideo(fileURL: compressedURL, creationDate: asset.creationDate, location: asset.location)
        try? FileManager.default.removeItem(at: compressedURL)
        return success ? max(0, originalSize - newSize) : nil
    }

    private static func fetchFullImageData(for asset: PHAsset) async -> (Data, Int)? {
        await withCheckedContinuation { cont in
            let opts = PHImageRequestOptions(); opts.version = .current; opts.isNetworkAccessAllowed = true; opts.deliveryMode = .highQualityFormat
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: opts) { data, _, _, _ in
                cont.resume(returning: data != nil ? (data!, data!.count) : nil)
            }
        }
    }

    private static func compressImageData(_ data: Data, quality: Double, scale: Double) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let meta = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else { return nil }

        let cgImage: CGImage?
        if scale < 1.0, let w = meta[kCGImagePropertyPixelWidth] as? CGFloat, let h = meta[kCGImagePropertyPixelHeight] as? CGFloat {
            let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: Int(max(w, h) * scale), kCGImageSourceCreateThumbnailWithTransform: true]
            cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, opts as CFDictionary)
        } else {
            cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
        }
        guard let finalImg = cgImage else { return nil }

        let outData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(outData, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        var props = meta; props[kCGImageDestinationLossyCompressionQuality] = quality
        CGImageDestinationAddImage(dest, finalImg, props as CFDictionary)
        return CGImageDestinationFinalize(dest) ? (outData as Data) : nil
    }

    private static func saveCompressedImage(data: Data, creationDate: Date?, location: CLLocation?) async -> Bool {
        (try? await PHPhotoLibrary.shared().performChanges {
            let req = PHAssetCreationRequest.forAsset(); req.addResource(with: .photo, data: data, options: nil)
            if let d = creationDate { req.creationDate = d }
            if let l = location { req.location = l }
        }) != nil
    }

    private static func compressVideoFile(asset: PHAsset, preset: VideoPresetOption) async -> (URL, Int64)? {
        let avAsset: AVAsset? = await withCheckedContinuation { cont in
            let opts = PHVideoRequestOptions(); opts.version = .current; opts.isNetworkAccessAllowed = true; opts.deliveryMode = .highQualityFormat
            PHImageManager.default().requestAVAsset(forVideo: asset, options: opts) { av, _, _ in cont.resume(returning: av) }
        }
        guard let src = avAsset else { return nil }
        let name = preset == .p1080 ? AVAssetExportPreset1920x1080 : (preset == .p720 ? AVAssetExportPreset1280x720 : AVAssetExportPresetMediumQuality)
        guard let session = AVAssetExportSession(asset: src, presetName: name) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        session.outputURL = url; session.outputFileType = .mp4; session.shouldOptimizeForNetworkUse = true
        await session.export()
        if session.status == .completed, let sz = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int64 { return (url, sz) }
        return nil
    }

    private static func saveCompressedVideo(fileURL: URL, creationDate: Date?, location: CLLocation?) async -> Bool {
        (try? await PHPhotoLibrary.shared().performChanges {
            let req = PHAssetCreationRequest.forAsset(); req.addResource(with: .video, fileURL: fileURL, options: nil)
            if let d = creationDate { req.creationDate = d }
            if let l = location { req.location = l }
        }) != nil
    }
}
