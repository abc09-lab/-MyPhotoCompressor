import SwiftUI
import Photos

struct CollageAndColorSheet: View {
    @Environment(\.dismiss) var dismiss
    let selectedItems: [MediaItem]
    let isEN: Bool

    @State private var columns: Int = 2
    @State private var spacing: Double = 16
    @State private var brightness: Double = 0.0
    @State private var contrast: Double = 1.0
    @State private var saturation: Double = 1.0
    @State private var outputName: String = "Collage_Output"
    @State private var previewImage: UIImage?
    @State private var exportURL: URL?
    @State private var statusText: String = ""
    @State private var isWorking = false

    private var photoCount: Int { selectedItems.filter { !$0.isVideo }.count }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // 1. 排版與修色液態玻璃卡
                    VStack(alignment: .leading, spacing: 14) {
                        Text(isEN ? "1. Grid Layout & Color Adjust (\(photoCount) Photos)" : "1. 並排欄數與修色設定（已選 \(photoCount) 張相）")
                            .font(.headline)

                        Stepper(isEN ? "Columns per row: \(columns)" : "每行並排相片數：\(columns) 張", value: $columns, in: 1...5)
                            .font(.subheadline)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(isEN ? "Border Spacing: \(Int(spacing)) px" : "圖片間距白邊：\(Int(spacing)) px").font(.subheadline)
                            Slider(value: $spacing, in: 0...60, step: 4)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(isEN ? "Brightness: \(String(format: "%.2f", brightness))" : "光暗度：\(String(format: "%.2f", brightness))").font(.subheadline)
                            Slider(value: $brightness, in: -0.4...0.4, step: 0.05)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(isEN ? "Contrast: \(String(format: "%.2f", contrast))" : "對比度：\(String(format: "%.2f", contrast))").font(.subheadline)
                            Slider(value: $contrast, in: 0.6...1.5, step: 0.05)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(isEN ? "Saturation: \(String(format: "%.2f", saturation))" : "飽和度：\(String(format: "%.2f", saturation))").font(.subheadline)
                            Slider(value: $saturation, in: 0.0...1.8, step: 0.1)
                        }
                    }
                    .padding(16)
                    .liquidGlassCard(cornerRadius: 20, interactive: false)

                    // 2. 生成與匯出液態玻璃卡
                    VStack(alignment: .leading, spacing: 12) {
                        Text(isEN ? "2. Generate & Export" : "2. 生成預覽與匯出")
                            .font(.headline)

                        TextField(isEN ? "Output Filename" : "輸入輸出檔名", text: $outputName)
                            .textFieldStyle(.roundedBorder)

                        Button { runCollage(asPDF: false) } label: {
                            Label(isEN ? "Generate Grid Collage Image" : "生成並排拼圖並儲存至相簿", systemImage: "square.grid.2x2.fill")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity).padding(.vertical, 13)
                                .background(photoCount == 0 ? Color.gray.opacity(0.4) : Color.accentColor)
                                .foregroundColor(.white).cornerRadius(14)
                        }
                        .buttonStyle(LiquidSpringButtonStyle())
                        .disabled(isWorking || photoCount == 0)

                        Button { runCollage(asPDF: true) } label: {
                            Label(isEN ? "Merge Selected into PDF" : "合併為多頁 PDF（存至檔案 App）", systemImage: "doc.richtext.fill")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity).padding(.vertical, 13)
                                .background(photoCount == 0 ? Color.gray.opacity(0.3) : Color.blue.opacity(0.18))
                                .foregroundColor(photoCount == 0 ? .secondary : .blue).cornerRadius(14)
                        }
                        .buttonStyle(LiquidSpringButtonStyle())
                        .disabled(isWorking || photoCount == 0)

                        if !statusText.isEmpty {
                            Text(statusText).font(.footnote.bold()).foregroundColor(.green)
                        }
                        if let url = exportURL {
                            ShareLink(item: url) {
                                Label(isEN ? "Share / AirDrop PDF" : "分享 / AirDrop PDF", systemImage: "square.and.arrow.up")
                                    .font(.subheadline.bold())
                                    .frame(maxWidth: .infinity).padding(.vertical, 11)
                                    .liquidGlassCapsule(interactive: true)
                            }
                            .buttonStyle(LiquidSpringButtonStyle())
                        }
                        if let img = previewImage {
                            Image(uiImage: img).resizable().scaledToFit().frame(maxHeight: 260).cornerRadius(12)
                        }
                    }
                    .padding(16)
                    .liquidGlassCard(cornerRadius: 20, interactive: true)
                }
                .padding()
            }
            .liquidAmbientBackground()
            .navigationTitle(isEN ? "Collage & PDF" : "並排拼圖與 PDF")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(isEN ? "Done" : "完成") { dismiss() } } }
        }
    }

    private func runCollage(asPDF: Bool) {
        isWorking = true; statusText = isEN ? "Processing..." : "正在處理中..."
        Task {
            let rawImgs = await CollageAndColorEngine.loadImages(from: selectedItems)
            let adjusted = rawImgs.map { CollageAndColorEngine.applyColorAdjust(to: $0, brightness: brightness, contrast: contrast, saturation: saturation) }
            if asPDF {
                let url = CollageAndColorEngine.exportImagesToPDF(images: adjusted, filename: outputName)
                await MainActor.run { exportURL = url; statusText = url != nil ? "✅ PDF 已儲存至「檔案」App" : "❌ 失敗"; isWorking = false }
            } else if let grid = CollageAndColorEngine.renderGridCollage(images: adjusted, columns: columns, spacing: CGFloat(spacing), bgColor: .white) {
                try? await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.creationRequestForAsset(from: grid) }
                await MainActor.run { previewImage = grid; statusText = "✅ 拼圖已儲存至相片 App"; isWorking = false }
            }
        }
    }
}