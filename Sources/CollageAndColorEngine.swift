import UIKit
import Photos
import PDFKit
import CoreImage

enum CollageLayoutMode: String, CaseIterable {
    case grid = "網格並排"
    case verticalStitch = "縱向長圖"
    case horizontalStitch = "橫向長圖"
    case nineGridCut = "九宮格切圖"
}

enum CollageAspectRatio: String, CaseIterable {
    case square = "1:1 正方"
    case portrait = "3:4 豎屏"
    case landscape = "4:3 橫屏"
    case story = "9:16 全屏"

    var whRatio: CGFloat {
        switch self {
        case .square: return 1.0
        case .portrait: return 0.75
        case .landscape: return 1.333
        case .story: return 0.5625
        }
    }
}

enum CollageAndColorEngine {
    static func loadImages(from items: [MediaItem], maxPixel: CGFloat = 1600) async -> [UIImage] {
        var imgs: [UIImage] = []
        for item in items where !item.isVideo {
            if let img = await fetchUIImage(for: item.asset, maxPixel: maxPixel) { imgs.append(img) }
        }
        return imgs
    }

    private static func fetchUIImage(for asset: PHAsset, maxPixel: CGFloat) async -> UIImage? {
        await withCheckedContinuation { cont in
            let opts = PHImageRequestOptions(); opts.version = .current; opts.isNetworkAccessAllowed = true; opts.deliveryMode = .highQualityFormat
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: maxPixel, height: maxPixel), contentMode: .aspectFit, options: opts) { img, _ in
                cont.resume(returning: img)
            }
        }
    }

    static func applyColorAdjust(to image: UIImage, brightness: Double, contrast: Double, saturation: Double) -> UIImage {
        guard abs(brightness) > 0.001 || abs(contrast - 1.0) > 0.001 || abs(saturation - 1.0) > 0.001 else { return image }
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

    static func renderCollage(images: [UIImage], mode: CollageLayoutMode, columns: Int, spacing: CGFloat, cornerRadius: CGFloat, aspect: CollageAspectRatio, bgColor: UIColor, isPreview: Bool = false) -> UIImage? {
        guard !images.isEmpty else { return nil }
        let baseUnit: CGFloat = isPreview ? 420 : 1000
        let sp = isPreview ? spacing * 0.42 : spacing
        let rad = isPreview ? cornerRadius * 0.42 : cornerRadius

        switch mode {
        case .grid:
            let cols = max(1, columns)
            let rows = Int(ceil(Double(images.count) / Double(cols)))
            let cellW = baseUnit
            let cellH = baseUnit / aspect.whRatio
            let totalW = CGFloat(cols) * cellW + CGFloat(cols + 1) * sp
            let totalH = CGFloat(rows) * cellH + CGFloat(rows + 1) * sp

            return UIGraphicsImageRenderer(size: CGSize(width: totalW, height: totalH)).image { ctx in
                bgColor.setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: totalW, height: totalH))
                for (idx, img) in images.enumerated() {
                    let r = idx / cols, c = idx % cols
                    let rect = CGRect(x: sp + CGFloat(c) * (cellW + sp), y: sp + CGFloat(r) * (cellH + sp), width: cellW, height: cellH)
                    drawImageAspectFill(img, in: rect, cornerRadius: rad, ctx: ctx.cgContext)
                }
            }

        case .verticalStitch:
            let targetW = baseUnit * 1.4
            let innerW = max(40, targetW - sp * 2)
            let heights = images.map { innerW * ($0.size.height / max(1, $0.size.width)) }
            let totalH = heights.reduce(0, +) + CGFloat(images.count + 1) * sp

            return UIGraphicsImageRenderer(size: CGSize(width: targetW, height: totalH)).image { ctx in
                bgColor.setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: targetW, height: totalH))
                var curY = sp
                for (idx, img) in images.enumerated() {
                    let h = heights[idx]
                    drawImageAspectFill(img, in: CGRect(x: sp, y: curY, width: innerW, height: h), cornerRadius: rad, ctx: ctx.cgContext)
                    curY += h + sp
                }
            }

        case .horizontalStitch:
            let targetH = baseUnit * 1.2
            let innerH = max(40, targetH - sp * 2)
            let widths = images.map { innerH * ($0.size.width / max(1, $0.size.height)) }
            let totalW = widths.reduce(0, +) + CGFloat(images.count + 1) * sp

            return UIGraphicsImageRenderer(size: CGSize(width: totalW, height: targetH)).image { ctx in
                bgColor.setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: totalW, height: targetH))
                var curX = sp
                for (idx, img) in images.enumerated() {
                    let w = widths[idx]
                    drawImageAspectFill(img, in: CGRect(x: curX, y: sp, width: w, height: innerH), cornerRadius: rad, ctx: ctx.cgContext)
                    curX += w + sp
                }
            }

        case .nineGridCut:
            guard let first = images.first else { return nil }
            let side = baseUnit * 1.8
            return UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { ctx in
                drawImageAspectFill(first, in: CGRect(x: 0, y: 0, width: side, height: side), cornerRadius: 0, ctx: ctx.cgContext)
                if isPreview {
                    bgColor.setStroke()
                    ctx.cgContext.setLineWidth(max(3, side * 0.012))
                    for i in 1...2 {
                        let pos = side * CGFloat(i) / 3.0
                        ctx.cgContext.move(to: CGPoint(x: pos, y: 0)); ctx.cgContext.addLine(to: CGPoint(x: pos, y: side))
                        ctx.cgContext.move(to: CGPoint(x: 0, y: pos)); ctx.cgContext.addLine(to: CGPoint(x: side, y: pos))
                    }
                    ctx.cgContext.strokePath()
                }
            }
        }
    }

    static func sliceIntoNineTiles(image: UIImage) -> [UIImage] {
        let side: CGFloat = 1200
        let squareFull = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { ctx in
            drawImageAspectFill(image, in: CGRect(x: 0, y: 0, width: side, height: side), cornerRadius: 0, ctx: ctx.cgContext)
        }
        guard let cg = squareFull.cgImage else { return [] }
        let tileW = cg.width / 3, tileH = cg.height / 3
        var tiles: [UIImage] = []
        for r in 0..<3 {
            for c in 0..<3 {
                if let cropped = cg.cropping(to: CGRect(x: c * tileW, y: r * tileH, width: tileW, height: tileH)) {
                    tiles.append(UIImage(cgImage: cropped))
                }
            }
        }
        return tiles
    }

    private static func drawImageAspectFill(_ img: UIImage, in rect: CGRect, cornerRadius: CGFloat, ctx: CGContext) {
        ctx.saveGState()
        UIBezierPath(roundedRect: rect, cornerRadius: cornerRadius).addClip()
        let scale = max(rect.width / max(1, img.size.width), rect.height / max(1, img.size.height))
        let drawW = img.size.width * scale, drawH = img.size.height * scale
        img.draw(in: CGRect(x: rect.minX + (rect.width - drawW) / 2, y: rect.minY + (rect.height - drawH) / 2, width: drawW, height: drawH))
        ctx.restoreGState()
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