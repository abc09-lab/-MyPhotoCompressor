import UIKit
import CoreImage

enum IGFilterStyle: String, CaseIterable, Codable {
    case none = "原圖"
    case clarendon = "Clarendon 鮮明"
    case juno = "Juno 暖陽"
    case lark = "Lark 清新"
    case f1977 = "1977 落架經典"
    case nashville = "Nashville 奶昔"
    case toaster = "Toaster 焦糖暗角"
    case walden = "Walden 復古青"
    case earlybird = "Earlybird 晨曦"
    case lomofi = "Lomo-fi 濃郁"
    case hudson = "Hudson 冷調"
    case valencia = "Valencia 暖黃"
    case inkwell = "Inkwell 黑白"
}

enum IGFilterEngine {
    private static let ctx = CIContext(options: [.useSoftwareRenderer: false])

    static func apply(_ style: IGFilterStyle, to image: UIImage) -> UIImage {
        guard style != .none, let ci = CIImage(image: image) else { return image }
        let out = applyCI(style, to: ci)
        if let cg = ctx.createCGImage(out, from: ci.extent) {
            return UIImage(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
        }
        return image
    }

    static func applyCI(_ style: IGFilterStyle, to img: CIImage) -> CIImage {
        let extent = img.extent
        switch style {
        case .none:
            return img

        case .clarendon:
            return img
                .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.28, kCIInputContrastKey: 1.15, kCIInputBrightnessKey: 0.02])
                .applyingFilter("CITemperatureAndTint", parameters: ["inputNeutral": CIVector(x: 6500, y: 0), "inputTargetNeutral": CIVector(x: 7100, y: 0)])

        case .juno:
            return img
                .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.32, kCIInputContrastKey: 1.12])
                .applyingFilter("CITemperatureAndTint", parameters: ["inputNeutral": CIVector(x: 6500, y: 0), "inputTargetNeutral": CIVector(x: 5800, y: 8)])

        case .lark:
            return img
                .applyingFilter("CIColorControls", parameters: [kCIInputBrightnessKey: 0.06, kCIInputContrastKey: 0.94, kCIInputSaturationKey: 1.12])
                .applyingFilter("CITemperatureAndTint", parameters: ["inputNeutral": CIVector(x: 6500, y: 0), "inputTargetNeutral": CIVector(x: 6900, y: -10)])

        case .f1977:
            // 已落架經典 1977：粉紅暖調淡褪 ＋ 低對比膠片感
            let faded = img
                .applyingFilter("CIColorControls", parameters: [kCIInputContrastKey: 0.88, kCIInputBrightnessKey: 0.05, kCIInputSaturationKey: 1.15])
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: 1.05, y: 0.06, z: 0.02, w: 0),
                    "inputGVector": CIVector(x: 0.02, y: 0.96, z: 0.03, w: 0),
                    "inputBVector": CIVector(x: 0.06, y: 0.04, z: 0.98, w: 0),
                    "inputBiasVector": CIVector(x: 0.06, y: 0.02, z: 0.05, w: 0)
                ])
            return faded.cropped(to: extent)

        case .nashville:
            // 已落架經典 Nashville：奶油粉紫高光 ＋ 暖調低對比
            let warm = img
                .applyingFilter("CIColorControls", parameters: [kCIInputContrastKey: 0.86, kCIInputBrightnessKey: 0.06, kCIInputSaturationKey: 1.18])
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: 1.08, y: 0.04, z: 0, w: 0),
                    "inputGVector": CIVector(x: 0.02, y: 0.98, z: 0.02, w: 0),
                    "inputBVector": CIVector(x: 0.08, y: 0.06, z: 0.92, w: 0),
                    "inputBiasVector": CIVector(x: 0.07, y: 0.04, z: 0.09, w: 0)
                ])
            return warm.cropped(to: extent)

        case .toaster:
            // 已落架經典 Toaster：中心暖金高光 ＋ 四周重暗角
            let toned = img
                .applyingFilter("CIColorControls", parameters: [kCIInputContrastKey: 1.22, kCIInputSaturationKey: 1.15])
                .applyingFilter("CITemperatureAndTint", parameters: ["inputNeutral": CIVector(x: 6500, y: 0), "inputTargetNeutral": CIVector(x: 5200, y: 12)])
            return toned.applyingFilter("CIVignette", parameters: [kCIInputIntensityKey: 1.4, kCIInputRadiusKey: 1.6]).cropped(to: extent)

        case .walden:
            // 已落架經典 Walden：清透青藍暗部 ＋ 柔和曝光
            let cyanTint = img
                .applyingFilter("CIColorControls", parameters: [kCIInputBrightnessKey: 0.06, kCIInputContrastKey: 0.90, kCIInputSaturationKey: 1.16])
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputBVector": CIVector(x: 0.04, y: 0.06, z: 1.08, w: 0),
                    "inputBiasVector": CIVector(x: 0.02, y: 0.04, z: 0.06, w: 0)
                ])
            return cyanTint.applyingFilter("CIVignette", parameters: [kCIInputIntensityKey: 0.65, kCIInputRadiusKey: 1.8]).cropped(to: extent)

        case .earlybird:
            let sepia = img
                .applyingFilter("CISepiaTone", parameters: [kCIInputIntensityKey: 0.28])
                .applyingFilter("CIColorControls", parameters: [kCIInputContrastKey: 1.12, kCIInputSaturationKey: 1.08])
            return sepia.applyingFilter("CIVignette", parameters: [kCIInputIntensityKey: 0.9, kCIInputRadiusKey: 1.7]).cropped(to: extent)

        case .lomofi:
            let punch = img
                .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.45, kCIInputContrastKey: 1.30])
            return punch.applyingFilter("CIVignette", parameters: [kCIInputIntensityKey: 1.1, kCIInputRadiusKey: 1.5]).cropped(to: extent)

        case .hudson:
            return img
                .applyingFilter("CIColorControls", parameters: [kCIInputContrastKey: 1.10, kCIInputBrightnessKey: 0.03, kCIInputSaturationKey: 0.95])
                .applyingFilter("CITemperatureAndTint", parameters: ["inputNeutral": CIVector(x: 6500, y: 0), "inputTargetNeutral": CIVector(x: 7800, y: -6)])

        case .valencia:
            return img
                .applyingFilter("CIColorControls", parameters: [kCIInputBrightnessKey: 0.04, kCIInputContrastKey: 1.04, kCIInputSaturationKey: 1.14])
                .applyingFilter("CITemperatureAndTint", parameters: ["inputNeutral": CIVector(x: 6500, y: 0), "inputTargetNeutral": CIVector(x: 5600, y: 6)])

        case .inkwell:
            return img.applyingFilter("CIPhotoEffectNoir")
        }
    }
}
