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

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text(isEN ? "1. Grid Layout & Color Adjust" : "1. 並排欄數與修色設定（已選 \(selectedItems.filter { !$0.isVideo }.count) 張相）")) {
                    Stepper(isEN ? "Columns per row: \(columns)" : "每行並排相片數：\(columns) 張", value: $columns, in: 1...5)
                    VStack(alignment: .leading) {
                        Text(isEN ? "Border Spacing: \(Int(spacing)) px" : "圖片間距白邊：\(Int(spacing)) px")
                        Slider(value: $spacing, in: 0...60, step: 4)
                    }
                    VStack(alignment: .leading) {
                        Text(isEN ? "Brightness: \(String(format: "%.2f", brightness))" : "光暗度：\(String(format: "%.2f", brightness))")
                        Slider(value: $brightness, in: -0.4...0.4, step: 0.05)
                    }
                    VStack(alignment: .leading) {
                        Text(isEN ? "Contrast: \(String(format: "%.2f", contrast))" : "對比度：\(String(format: "%.2f", contrast))")
                        Slider(value: $contrast, in: 0.6...1.5, step: 0.05)
                    }
                    VStack(alignment: .leading) {
                        Text(isEN ? "Saturation: \(String(format: "%.2f", saturation))" : "飽和度：\(String(format: "%.2f", saturation))")
                        Slider(value: $saturation, in: 0.0...1.8, step: 0.1)
                    }
                }

                Section(header: Text(isEN ? "2. Generate & Export" : "2. 生成預覽與匯出")) {
                    TextField(isEN ? "Output Filename" : "輸入輸出檔名", text: $outputName)
                    Button(isEN ? "Generate Grid Collage Image" : "生成並排拼圖並儲存至相簿") { runCollage(asPDF: false) }
                        .disabled(isWorking || selectedItems.filter { !$0.isVideo }.isEmpty)
                    Button(isEN ? "Merge Selected into PDF" : "合併為多頁 PDF（存至檔案 App）") { runCollage(asPDF: true) }
                        .disabled(isWorking || selectedItems.filter { !$0.isVideo }.isEmpty)

                    if !statusText.isEmpty { Text(statusText).font(.footnote).foregroundColor(.green) }
                    if let url = exportURL { ShareLink(item: url) { Label(isEN ? "Share PDF" : "分享 / AirDrop PDF", systemImage: "square.and.arrow.up") } }
                    if let img = previewImage {
                        Image(uiImage: img).resizable().scaledToFit().frame(maxHeight: 260).cornerRadius(8)
                    }
                }
            }
            .navigationTitle(isEN ? "Collage & PDF" : "並排拼圖與 PDF")
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button(isEN ? "Done" : "完成") { dismiss() } } }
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
