import UIKit
import Photos
import AVFoundation
import Vision
import CoreImage.CIFilterBuiltins

enum MediaToolsEngine {
    static func extractAudioM4A(from asset: PHAsset, outputName: String) async -> URL? {
        let avAsset: AVAsset? = await withCheckedContinuation { cont in
            let opts = PHVideoRequestOptions(); opts.isNetworkAccessAllowed = true
            PHImageManager.default().requestAVAsset(forVideo: asset, options: opts) { av, _, _ in cont.resume(returning: av) }
        }
        guard let src = avAsset,
              let session = AVAssetExportSession(asset: src, presetName: AVAssetExportPresetAppleM4A),
              let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }

        let outURL = docs.appendingPathComponent("\(outputName).m4a")
        try? FileManager.default.removeItem(at: outURL)
        session.outputURL = outURL
        session.outputFileType = .m4a
        await session.export()
        return session.status == .completed ? outURL : nil
    }

    static func recognizeText(from image: UIImage) async -> String {
        guard let cgImage = image.cgImage else { return "" }
        return await withCheckedContinuation { cont in
            let req = VNRecognizeTextRequest { request, _ in
                let obs = request.results as? [VNRecognizedTextObservation] ?? []
                let text = obs.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
                cont.resume(returning: text)
            }
            req.recognitionLanguages = ["zh-Hant", "zh-Hans", "en-US"]
            req.recognitionLevel = .accurate
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            try? handler.perform([req])
        }
    }

    static func generateQRCode(from string: String) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
        if let cgImg = context.createCGImage(scaled, from: scaled.extent) {
            return UIImage(cgImage: cgImg)
        }
        return nil
    }
}
