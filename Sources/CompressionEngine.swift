import Foundation
import Photos
import AVFoundation
import ImageIO
import UniformTypeIdentifiers

enum CompressionEngine {
    static func processPhoto(
        asset: PHAsset,
        originalExt: String,
        format: PhotoOutputFormat,
        quality: Double,
        scale: Double,
        onStatus: ((String) -> Void)? = nil
    ) async -> Int64? {
        guard !Task.isCancelled,
              let (imageData, originalSize) = await fetchFullImageData(for: asset, onStatus: onStatus),
              !Task.isCancelled,
              let compressedData = compressImageData(imageData, originalExt: originalExt, format: format, quality: quality, scale: scale),
              !Task.isCancelled else { return nil }
        let success = await saveMedia(data: compressedData, fileURL: nil, isVideo: false, creationDate: asset.creationDate, location: asset.location)
        return success ? max(0, Int64(originalSize) - Int64(compressedData.count)) : nil
    }

    static func previewPhotoCompress(asset: PHAsset, originalExt: String, format: PhotoOutputFormat, quality: Double, scale: Double) async -> (Data, Data)? {
        guard let (origData, _) = await fetchFullImageData(for: asset, onStatus: nil),
              let compData = compressImageData(origData, originalExt: originalExt, format: format, quality: quality, scale: scale) else { return nil }
        return (origData, compData)
    }

    static func processVideo(
        asset: PHAsset,
        originalSize: Int64,
        resolution: VideoResolutionOption,
        codec: VideoCodecOption,
        targetMbps: Double,
        onStatus: ((String) -> Void)? = nil
    ) async -> Int64? {
        guard let (compressedURL, newSize) = await compressVideoFile(asset: asset, resolution: resolution, codec: codec, targetMbps: targetMbps, onStatus: onStatus) else { return nil }
        let success = await saveMedia(data: nil, fileURL: compressedURL, isVideo: true, creationDate: asset.creationDate, location: asset.location)
        try? FileManager.default.removeItem(at: compressedURL)
        return success ? max(0, originalSize - newSize) : nil
    }

    private static func fetchFullImageData(for asset: PHAsset, onStatus: ((String) -> Void)?) async -> (Data, Int)? {
        await withCheckedContinuation { cont in
            var resumed = false
            let lock = NSLock()
            func finish(_ val: (Data, Int)?) {
                lock.lock(); defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                cont.resume(returning: val)
            }

            let opts = PHImageRequestOptions()
            opts.version = .current
            opts.isNetworkAccessAllowed = true
            opts.deliveryMode = .highQualityFormat
            opts.progressHandler = { progress, error, _, _ in
                if error != nil {
                    finish(nil)
                } else if progress < 1.0 {
                    DispatchQueue.main.async { onStatus?("正在從 iCloud 下載原圖 (\(Int(progress * 100))%)…") }
                }
            }

            let reqID = PHImageManager.default().requestImageDataAndOrientation(for: asset, options: opts) { data, _, _, _ in
                finish(data != nil ? (data!, data!.count) : nil)
            }

            // 30 秒 iCloud 下載超時保護
            DispatchQueue.global().asyncAfter(deadline: .now() + 30) {
                lock.lock(); let done = resumed; lock.unlock()
                if !done {
                    PHImageManager.default().cancelImageRequest(reqID)
                    finish(nil)
                }
            }
        }
    }

    private static func compressImageData(_ data: Data, originalExt: String, format: PhotoOutputFormat, quality: Double, scale: Double) -> Data? {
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

        let targetUTType: UTType = format == .jpeg ? .jpeg : (format == .heif ? .heic : (["HEIC", "HEIF"].contains(originalExt.uppercased()) ? .heic : (originalExt.uppercased() == "PNG" ? .png : .jpeg)))
        let outData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(outData, targetUTType.identifier as CFString, 1, nil) else { return nil }
        var props = meta; props[kCGImageDestinationLossyCompressionQuality] = quality
        CGImageDestinationAddImage(dest, finalImg, props as CFDictionary)
        return CGImageDestinationFinalize(dest) ? (outData as Data) : nil
    }

        private static func compressVideoFile(asset: PHAsset, resolution: VideoResolutionOption, codec: VideoCodecOption, targetMbps: Double, onStatus: ((String) -> Void)?) async -> (URL, Int64)? {
        guard !Task.isCancelled else { return nil }

        let avAsset: AVAsset? = await withCheckedContinuation { cont in
            var resumed = false
            let lock = NSLock()
            func finish(_ val: AVAsset?) {
                lock.lock(); defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                cont.resume(returning: val)
            }

            let opts = PHVideoRequestOptions()
            opts.version = .current
            opts.isNetworkAccessAllowed = true
            opts.deliveryMode = .highQualityFormat
            opts.progressHandler = { progress, error, _, _ in
                if error != nil {
                    finish(nil)
                } else if progress != 1.0 {
                    DispatchQueue.main.async { onStatus?("正在從 iCloud 下載原片 (\(Int(progress * 100))%)…") }
                }
            }

            let reqID = PHImageManager.default().requestAVAsset(forVideo: asset, options: opts) { av, _, _ in finish(av) }

            DispatchQueue.global().asyncAfter(deadline: .now() + 30) {
                lock.lock(); let done = resumed; lock.unlock()
                if !done {
                    PHImageManager.default().cancelImageRequest(reqID)
                    finish(nil)
                }
            }
        }
        guard !Task.isCancelled, let src = avAsset, let track = try? await src.loadTracks(withMediaType: .video).first else { return nil }

        let natSize = (try? await track.load(.naturalSize)) ?? CGSize(width: 1920, height: 1080)
        let transform = (try? await track.load(.preferredTransform)) ?? .identity
        let tSize = natSize.applying(transform)
        let origW = abs(tSize.width), origH = abs(tSize.height)
        let longSide = max(origW, origH)
        let scaleFactor = longSide > resolution.maxLongSide ? (resolution.maxLongSide / longSide) : 1.0
        let targetW = max(2, Int((origW * scaleFactor) / 2) * 2), targetH = max(2, Int((origH * scaleFactor) / 2) * 2)

        let preset = codec == .hevc ? AVAssetExportPresetHEVCHighestQuality : AVAssetExportPresetHighestQuality
        guard let session = AVAssetExportSession(asset: src, presetName: preset) else { return nil }
        let videoComp = AVMutableVideoComposition(propertiesOf: src)
        videoComp.renderSize = CGSize(width: targetW, height: targetH)
        session.videoComposition = videoComp

        if targetMbps > 0, let duration = try? await src.load(.duration) {
            let secs = CMTimeGetSeconds(duration)
            if secs > 0 { session.fileLengthLimit = Int64((targetMbps * 1_000_000 / 8.0) * secs) }
        }

        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        session.outputURL = url; session.outputFileType = .mp4; session.shouldOptimizeForNetworkUse = true

        await withTaskCancellationHandler {
            await session.export()
        } onCancel: {
            session.cancelExport()
        }

        if !Task.isCancelled, session.status == .completed,
           let sz = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int64 {
            return (url, sz)
        } else {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
    }

    private static func saveMedia(data: Data?, fileURL: URL?, isVideo: Bool, creationDate: Date?, location: CLLocation?) async -> Bool {
        (try? await PHPhotoLibrary.shared().performChanges {
            let req = PHAssetCreationRequest.forAsset()
            if isVideo, let url = fileURL { req.addResource(with: .video, fileURL: url, options: nil) }
            else if let d = data { req.addResource(with: .photo, data: d, options: nil) }
            if let d = creationDate { req.creationDate = d }
            if let l = location { req.location = l }
        }) != nil
    }
}
