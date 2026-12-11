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

enum CollageFilterPreset: String, CaseIterable {
    case none = "原色"
    case fresh = "日系清新"
    case vintage = "港產懷舊"
    case film = "富士膠片"
    case mono = "高級黑白"
}

enum CollageAndColorEngine {
    private final class ResumeGuard: @unchecked Sendable {
        private let lock = NSLock()
        private var hasResumed = false

        func tryConsume() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            guard !hasResumed else { return false }
            hasResumed = true
            return true
        }
    }

    static func loadImages(from items: [MediaItem], maxPixel: CGFloat = 1600) async -> [UIImage] {
        var imgs: [UIImage] = []
        for item in items where !item.isVideo {
            if let img = await fetchUIImage(for: item.asset, maxPixel: maxPixel) { imgs.append(img) }
        }
        return imgs
    }

    private static func fetchUIImage(for asset: PHAsset, maxPixel: CGFloat) async -> UIImage? {
        let resumeGuard = ResumeGuard()
        return await withCheckedContinuation { cont in
            let opts = PHImageRequestOptions()
            opts.version = .current
            opts.isNetworkAccessAllowed = true
            opts.deliveryMode = .highQualityFormat
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: maxPixel, height: maxPixel), contentMode: .aspectFit, options: opts) { img, _ in
                guard resumeGuard.tryConsume() else { return }
                cont.resume(returning: img)
            }
        }
    }
    static func applyColorAndPreset(to image: UIImage, igFilter: IGFilterStyle = .none, preset: CollageFilterPreset = .none, brightness: Double, contrast: Double, saturation: Double) -> UIImage {
        let baseImg = igFilter == .none ? image : IGFilterEngine.apply(igFilter, to: image)
        guard var ciImg = CIImage(image: baseImg) else { return baseImg }

        switch preset {
        case .none: break
        case .fresh:
            ciImg = ciImg.applyingFilter("CIColorControls", parameters: [kCIInputBrightnessKey: 0.04, kCIInputContrastKey: 0.94, kCIInputSaturationKey: 1.08])
        case .vintage:
            ciImg = ciImg.applyingFilter("CIPhotoEffectInstant")
        case .film:
            ciImg = ciImg.applyingFilter("CIPhotoEffectTransfer")
        case .mono:
            ciImg = ciImg.applyingFilter("CIPhotoEffectNoir")
        }

        if abs(brightness) > 0.001 || abs(contrast - 1.0) > 0.001 || abs(saturation - 1.0) > 0.001 {
            ciImg = ciImg.applyingFilter("CIColorControls", parameters: [
                kCIInputBrightnessKey: brightness,
                kCIInputContrastKey: contrast,
                kCIInputSaturationKey: saturation
            ])
        }
        let ctx = CIContext()
        if let cg = ctx.createCGImage(ciImg, from: ciImg.extent) { return UIImage(cgImage: cg) }
        return baseImg
    }

    static func renderCollage(
        images: [UIImage],
        mode: CollageLayoutMode,
        columns: Int,
        innerSpacing: CGFloat,
        outerMargin: CGFloat,
        cornerRadius: CGFloat,
        aspect: CollageAspectRatio,
        fitFullImage: Bool,
        bgColor: UIColor,
        isPreview: Bool = false
    ) -> UIImage? {
        guard !images.isEmpty else { return nil }
        let scaleDown: CGFloat = isPreview ? 0.42 : 1.0
        let baseUnit: CGFloat = 1000 * scaleDown
        let sp = innerSpacing * scaleDown
        let margin = outerMargin * scaleDown
        let rad = cornerRadius * scaleDown

        switch mode {
        case .grid:
            let cols = max(1, columns)
            let rows = Int(ceil(Double(images.count) / Double(cols)))
            let cellW = baseUnit
            let cellH = baseUnit / aspect.whRatio
            let totalW = margin * 2 + CGFloat(cols) * cellW + CGFloat(max(0, cols - 1)) * sp
            let totalH = margin * 2 + CGFloat(rows) * cellH + CGFloat(max(0, rows - 1)) * sp

            return UIGraphicsImageRenderer(size: CGSize(width: totalW, height: totalH)).image { ctx in
                bgColor.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: totalW, height: totalH))
                for (idx, img) in images.enumerated() {
                    let r = idx / cols, c = idx % cols
                    let rect = CGRect(x: margin + CGFloat(c) * (cellW + sp), y: margin + CGFloat(r) * (cellH + sp), width: cellW, height: cellH)
                    drawImage(img, in: rect, cornerRadius: rad, fitFull: fitFullImage, ctx: ctx.cgContext)
                }
            }

        case .verticalStitch:
            let targetW = baseUnit * 1.4
            let innerW = max(40, targetW - margin * 2)
            let heights = images.map { innerW * ($0.size.height / max(1, $0.size.width)) }
            let totalH = margin * 2 + heights.reduce(0, +) + CGFloat(max(0, images.count - 1)) * sp

            return UIGraphicsImageRenderer(size: CGSize(width: targetW, height: totalH)).image { ctx in
                bgColor.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: targetW, height: totalH))
                var curY = margin
                for (idx, img) in images.enumerated() {
                    let h = heights[idx]
                    drawImage(img, in: CGRect(x: margin, y: curY, width: innerW, height: h), cornerRadius: rad, fitFull: false, ctx: ctx.cgContext)
                    curY += h + sp
                }
            }
        case .horizontalStitch:
            let canvasH = baseUnit * 1.2
            let contentH = max(40, canvasH - margin * 2)
            let itemWidths = images.map { contentH * ($0.size.width / max(1, $0.size.height)) }
            let canvasW = margin * 2 + itemWidths.reduce(0, +) + CGFloat(max(0, images.count - 1)) * sp

            return UIGraphicsImageRenderer(size: CGSize(width: canvasW, height: canvasH)).image { ctx in
                bgColor.setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: canvasW, height: canvasH))
                var offsetX = margin
                for (index, photo) in images.enumerated() {
                    let w = itemWidths[index]
                    drawImage(photo, in: CGRect(x: offsetX, y: margin, width: w, height: contentH), cornerRadius: rad, fitFull: false, ctx: ctx.cgContext)
                    offsetX += w + sp
                }
            }

        case .nineGridCut:
            guard let leadImage = images.first else { return nil }
            let gridSide = baseUnit * 1.8
            return UIGraphicsImageRenderer(size: CGSize(width: gridSide, height: gridSide)).image { ctx in
                drawImage(leadImage, in: CGRect(x: 0, y: 0, width: gridSide, height: gridSide), cornerRadius: 0, fitFull: false, ctx: ctx.cgContext)
                if isPreview {
                    bgColor.setStroke()
                    ctx.cgContext.setLineWidth(max(3, gridSide * 0.012))
                    for step in 1...2 {
                        let linePos = gridSide * CGFloat(step) / 3.0
                        ctx.cgContext.move(to: CGPoint(x: linePos, y: 0))
                        ctx.cgContext.addLine(to: CGPoint(x: linePos, y: gridSide))
                        ctx.cgContext.move(to: CGPoint(x: 0, y: linePos))
                        ctx.cgContext.addLine(to: CGPoint(x: gridSide, y: linePos))
                    }
                    ctx.cgContext.strokePath()
                }
            }
        }
    }
    static func appendPolaroidCaption(_ caption: String, to image: UIImage, bgColor: UIColor, isPreview: Bool) -> UIImage {
        let trimmed = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return image }
        let footerH: CGFloat = isPreview ? 52 : 130
        let newSize = CGSize(width: image.size.width, height: image.size.height + footerH)
        let isDarkBg = bgColor == .black
        let textColor: UIColor = isDarkBg ? .white : UIColor(white: 0.15, alpha: 1)

        return UIGraphicsImageRenderer(size: newSize).image { ctx in
            bgColor.setFill()
            ctx.fill(CGRect(origin: .zero, size: newSize))
            image.draw(at: .zero)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.italicSystemFont(ofSize: footerH * 0.38),
                .foregroundColor: textColor
            ]
            let sz = (trimmed as NSString).size(withAttributes: attrs)
            let x = max(16, (newSize.width - sz.width) / 2)
            let y = image.size.height + (footerH - sz.height) / 2 - (footerH * 0.06)
            (trimmed as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: attrs)
        }
    }

    static func sliceIntoNineTiles(image: UIImage) -> [UIImage] {
        let side: CGFloat = 1200
        let squareFull = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { ctx in
            drawImage(image, in: CGRect(x: 0, y: 0, width: side, height: side), cornerRadius: 0, fitFull: false, ctx: ctx.cgContext)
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

    private static func drawImage(_ img: UIImage, in rect: CGRect, cornerRadius: CGFloat, fitFull: Bool, ctx: CGContext) {
        ctx.saveGState()
        UIBezierPath(roundedRect: rect, cornerRadius: cornerRadius).addClip()
        let scale = fitFull
            ? min(rect.width / max(1, img.size.width), rect.height / max(1, img.size.height))
            : max(rect.width / max(1, img.size.width), rect.height / max(1, img.size.height))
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
