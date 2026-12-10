    private static func compressVideoFile(asset: PHAsset, resolution: VideoResolutionOption, codec: VideoCodecOption, targetMbps: Double) async -> (URL, Int64)? {
        guard !Task.isCancelled else { return nil }

        let avAsset: AVAsset? = await withCheckedContinuation { cont in
            let opts = PHVideoRequestOptions(); opts.version = .current; opts.isNetworkAccessAllowed = true; opts.deliveryMode = .highQualityFormat
            PHImageManager.default().requestAVAsset(forVideo: asset, options: opts) { av, _, _ in cont.resume(returning: av) }
        }
        guard !Task.isCancelled, let src = avAsset, let track = try? await src.loadTracks(withMediaType: .video).first else { return nil }

        let natSize = (try? await track.load(.naturalSize)) ?? CGSize(width: 1920, height: 1080)
        let transform = (try? await track.load(.preferredTransform)) ?? .identity
        let tSize = natSize.applying(transform)
        let origW = abs(tSize.width), origH = abs(tSize.height)
        let scaleFactor = max(origW, origH) > resolution.maxLongSide ? (resolution.maxLongSide / max(origW, origH)) : 1.0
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

    static func processPhoto(asset: PHAsset, originalExt: String, format: PhotoOutputFormat, quality: Double, scale: Double) async -> Int64? {
        guard !Task.isCancelled,
              let (imageData, originalSize) = await fetchFullImageData(for: asset),
              !Task.isCancelled,
              let compressedData = compressImageData(imageData, originalExt: originalExt, format: format, quality: quality, scale: scale),
              !Task.isCancelled else { return nil }
        let success = await saveMedia(data: compressedData, fileURL: nil, isVideo: false, creationDate: asset.creationDate, location: asset.location)
        return success ? max(0, Int64(originalSize) - Int64(compressedData.count)) : nil
    }