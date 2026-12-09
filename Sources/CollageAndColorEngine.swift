import UIKit
import Photos
import PDFKit
import CoreImage

enum CollageAndColorEngine {
    static func loadImages(from items: [MediaItem]) async -> [UIImage] {
        var imgs: [UIImage] = []
        for item in items where !item.isVideo {
            if let img = await fetchUIImage(for: item.asset) { imgs.append(img) }
        }
        return imgs
    }

    private static func fetchUIImage(for asset: PHAsset) async -> UIImage? {
        await withCheckedContinuation { cont in
            let opts = PHImageRequestOptions(); opts.version = .current; opts.isNetworkAccessAllowed = true; opts.deliveryMode = .highQualityFormat
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 2048, height: 2048), contentMode: .aspectFit, options: opts) { img, _ in
                cont.resume(returning: img)
            }
        }
    }

    static func applyColorAdjust(to image: UIImage, brightness: Double, contrast: Double, saturation: Double) -> UIImage {
        guard let ciImg = CIImage(image: image), let filter = CIFilter(name: "CIColorControls") else { return image }
        filter.setValue(ciImg, forKey: kCIInputImageKey)
        filter.setValue(brightness, forKey: kCIInputBrightnessKey)
        filter.setValue(contrast, forKey: kCIInputContrastKey)
        filter.setValue(saturation, forKey: kCIInputSaturationKey)
        let ctx = CIContext()
        if let out = filter.outputImage, let cg = ctx.createCGImage(out, from: out.extent) {
            return UIImage(cgImage: cg)
        }
        return image
    }

    static func renderGridCollage(images: [UIImage], columns: Int, spacing: CGFloat, bgColor: UIColor) -> UIImage? {
        guard !images.isEmpty else { return nil }
        let cols = max(1, columns)
        let rows = Int(ceil(Double(images.count) / Double(cols)))
        let cellW: CGFloat = 1000
        let cellH: CGFloat = 1000
        let totalW = CGFloat(cols) * cellW + CGFloat(cols + 1) * spacing
        let totalH = CGFloat(rows) * cellH + CGFloat(rows + 1) * spacing

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: totalW, height: totalH))
        return renderer.image { ctx in
            bgColor.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: totalW, height: totalH))
            for (idx, img) in images.enumerated() {
                let r = idx / cols, c = idx % cols
                let x = spacing + CGFloat(c) * (cellW + spacing)
                let y = spacing + CGFloat(r) * (cellH + spacing)
                let targetRect = CGRect(x: x, y: y, width: cellW, height: cellH)
                UIBezierPath(rect: targetRect).addClip()
                let scale = max(cellW / img.size.width, cellH / img.size.height)
                let drawW = img.size.width * scale, drawH = img.size.height * scale
                img.draw(in: CGRect(x: x + (cellW - drawW) / 2, y: y + (cellH - drawH) / 2, width: drawW, height: drawH))
                ctx.cgContext.resetClip()
            }
        }
    }

    static func exportImagesToPDF(images: [UIImage], filename: String) -> URL? {
        guard !images.isEmpty, let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        let pdfDoc = PDFDocument()
        for (i, img) in images.enumerated() {
            if let page = PDFPage(image: img) { pdfDoc.insert(page, at: i) }
        }
        let outURL = docs.appendingPathComponent("\(filename).pdf")
        return pdfDoc.write(to: outURL) ? outURL : nil
    }
}
