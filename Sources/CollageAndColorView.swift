import SwiftUI
import Photos

struct CollageAndColorSheet: View {
    @Environment(\.dismiss) var dismiss
    let selectedItems: [MediaItem]
    let isEN: Bool

    @State private var layoutMode: CollageLayoutMode = .grid
    @State private var aspectRatio: CollageAspectRatio = .square
    @State private var columns: Int = 2
    @State private var spacing: Double = 16
    @State private var cornerRadius: Double = 12
    @State private var bgPresetIdx: Int = 0
    @State private var brightness: Double = 0.0
    @State private var contrast: Double = 1.0
    @State private var saturation: Double = 1.0
    @State private var outputName: String = "Collage_Output"

    @State private var loadedRawImages: [UIImage] = []
    @State private var previewImage: UIImage?
    @State private var exportURL: URL?
    @State private var statusText: String = ""
    @State private var isWorking = false
    @State private var activeTab = 0

    private let bgPresets: [(name: String, ui: UIColor, color: Color)] = [
        ("純白", .white, .white),
        ("極黑", .black, .black),
        ("奶油米", UIColor(red: 0.97, green: 0.95, blue: 0.90, alpha: 1), Color(red: 0.97, green: 0.95, blue: 0.90)),
        ("莫蘭迪粉", UIColor(red: 0.95, green: 0.86, blue: 0.88, alpha: 1), Color(red: 0.95, green: 0.86, blue: 0.88)),
        ("霧霾藍", UIColor(red: 0.84, green: 0.90, blue: 0.96, alpha: 1), Color(red: 0.84, green: 0.90, blue: 0.96))
    ]

    private var photoCount: Int { selectedItems.filter { !$0.isVideo }.count }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.black.opacity(0.25))
                    if let img = previewImage {
                        ScrollView([.horizontal, .vertical], showsIndicators: false) {
                            Image(uiImage: img).resizable().scaledToFit()
                                .frame(maxWidth: layoutMode == .horizontalStitch ? .infinity : 340, maxHeight: 280)
                                .cornerRadius(10).shadow(color: .black.opacity(0.25), radius: 8, y: 4).padding(12)
                        }
                    } else if photoCount == 0 {
                        Text("請先喺主頁相簿選取相片").font(.subheadline).foregroundColor(.secondary)
                    } else {
                        ProgressView("正在生成即時預覽…")
                    }
                }
                .frame(height: 290).liquidGlassCard(cornerRadius: 20, interactive: false).padding(.horizontal, 12)

                Picker("", selection: $layoutMode) {
                    ForEach(CollageLayoutMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).padding(.horizontal, 12).onChange(of: layoutMode) { _, _ in refreshLivePreview() }

                Picker("", selection: $activeTab) {
                    Text("排版與邊框").tag(0); Text("光影修色").tag(1); Text("儲存與 PDF").tag(2)
                }.pickerStyle(.segmented).padding(.horizontal, 12)

                ScrollView {
                    VStack(spacing: 12) {
                        if activeTab == 0 { layoutControlsCard }
                        else if activeTab == 1 { colorControlsCard }
                        else { exportControlsCard }
                    }.padding(.horizontal, 12).padding(.bottom, 12)
                }
            }
            .liquidAmbientBackground()
            .navigationTitle("專業拼圖與長圖工作台").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } } }
            .task {
                loadedRawImages = await CollageAndColorEngine.loadImages(from: selectedItems, maxPixel: 1400)
                refreshLivePreview()
            }
        }
    }

    private var layoutControlsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if layoutMode == .grid {
                Stepper("每行並排張數：\(columns) 張", value: $columns, in: 1...5).font(.subheadline.bold())
                    .onChange(of: columns) { _, _ in refreshLivePreview() }
                HStack {
                    Text("單格比例：").font(.subheadline)
                    Picker("", selection: $aspectRatio) {
                        ForEach(CollageAspectRatio.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.menu).onChange(of: aspectRatio) { _, _ in refreshLivePreview() }
                }
            }
            if layoutMode != .nineGridCut {
                VStack(alignment: .leading, spacing: 2) {
                    Text("相片間距白邊：\(Int(spacing)) px").font(.caption.bold())
                    Slider(value: $spacing, in: 0...60, step: 4).onChange(of: spacing) { _, _ in refreshLivePreview() }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("相片圓角弧度：\(Int(cornerRadius)) px").font(.caption.bold())
                    Slider(value: $cornerRadius, in: 0...60, step: 4).onChange(of: cornerRadius) { _, _ in refreshLivePreview() }
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(layoutMode == .nineGridCut ? "九宮格預覽線顏色：" : "畫布背景底色：").font(.caption.bold())
                HStack(spacing: 12) {
                    ForEach(0..<bgPresets.count, id: \.self) { i in
                        Button { bgPresetIdx = i; refreshLivePreview() } label: {
                            VStack(spacing: 4) {
                                Circle().fill(bgPresets[i].color).frame(width: 30, height: 30)
                                    .overlay(Circle().stroke(bgPresetIdx == i ? Color.accentColor : Color.gray.opacity(0.4), lineWidth: bgPresetIdx == i ? 3 : 1))
                                Text(bgPresets[i].name).font(.system(size: 10))
                            }
                        }.buttonStyle(.plain)
                    }
                }
            }
        }.padding(14).liquidGlassCard(cornerRadius: 18, interactive: false)
    }
    private var colorControlsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("光暗度：\(String(format: "%.2f", brightness))").font(.caption.bold())
                Slider(value: $brightness, in: -0.4...0.4, step: 0.05).onChange(of: brightness) { _, _ in refreshLivePreview() }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("對比度：\(String(format: "%.2f", contrast))").font(.caption.bold())
                Slider(value: $contrast, in: 0.6...1.5, step: 0.05).onChange(of: contrast) { _, _ in refreshLivePreview() }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("飽和度：\(String(format: "%.2f", saturation))").font(.caption.bold())
                Slider(value: $saturation, in: 0.0...1.8, step: 0.1).onChange(of: saturation) { _, _ in refreshLivePreview() }
            }
            Button("重置全部修色參數") {
                brightness = 0.0; contrast = 1.0; saturation = 1.0
                refreshLivePreview()
            }
            .font(.caption.bold())
        }
        .padding(14)
        .liquidGlassCard(cornerRadius: 18, interactive: false)
    }

    private var exportControlsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("輸入輸出檔名", text: $outputName)
                .textFieldStyle(.roundedBorder)

            Button { runExport(asPDF: false) } label: {
                Label(layoutMode == .nineGridCut ? "切出 9 張九宮格圖片並存至相簿" : "匯出高清拼圖並存至相簿", systemImage: "square.and.arrow.down.fill")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(photoCount == 0 ? Color.gray.opacity(0.4) : Color.accentColor)
                    .foregroundColor(.white).cornerRadius(14)
            }
            .buttonStyle(LiquidSpringButtonStyle())
            .disabled(isWorking || photoCount == 0)

            Button { runExport(asPDF: true) } label: {
                Label("合併全部已選相片為多頁 PDF", systemImage: "doc.richtext.fill")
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
                    Label("分享 / AirDrop PDF", systemImage: "square.and.arrow.up")
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                        .liquidGlassCapsule(interactive: true)
                }
            }
        }
        .padding(14)
        .liquidGlassCard(cornerRadius: 18, interactive: true)
    }

    private func refreshLivePreview() {
        guard !loadedRawImages.isEmpty else { return }
        let adjusted = loadedRawImages.map {
            CollageAndColorEngine.applyColorAdjust(to: $0, brightness: brightness, contrast: contrast, saturation: saturation)
        }
        previewImage = CollageAndColorEngine.renderCollage(
            images: adjusted,
            mode: layoutMode,
            columns: columns,
            spacing: CGFloat(spacing),
            cornerRadius: CGFloat(cornerRadius),
            aspect: aspectRatio,
            bgColor: bgPresets[bgPresetIdx].ui,
            isPreview: true
        )
    }

    private func runExport(asPDF: Bool) {
        isWorking = true
        statusText = "正在生成高清成品…"
        Task {
            let fullImgs = await CollageAndColorEngine.loadImages(from: selectedItems, maxPixel: 2400)
            let adjusted = fullImgs.map {
                CollageAndColorEngine.applyColorAdjust(to: $0, brightness: brightness, contrast: contrast, saturation: saturation)
            }
            if asPDF {
                let url = CollageAndColorEngine.exportImagesToPDF(images: adjusted, filename: outputName)
                await MainActor.run { exportURL = url; statusText = url != nil ? "✅ PDF 已儲存至「檔案」App" : "❌ 失敗"; isWorking = false }
            } else if layoutMode == .nineGridCut, let first = adjusted.first {
                let tiles = CollageAndColorEngine.sliceIntoNineTiles(image: first)
                try? await PHPhotoLibrary.shared().performChanges {
                    for tile in tiles { PHAssetChangeRequest.creationRequestForAsset(from: tile) }
                }
                await MainActor.run { statusText = "✅ 已切出 9 張高清圖並依序儲存至相簿！"; isWorking = false }
            } else if let finalImg = CollageAndColorEngine.renderCollage(
                images: adjusted,
                mode: layoutMode,
                columns: columns,
                spacing: CGFloat(spacing),
                cornerRadius: CGFloat(cornerRadius),
                aspect: aspectRatio,
                bgColor: bgPresets[bgPresetIdx].ui,
                isPreview: false
            ) {
                try? await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.creationRequestForAsset(from: finalImg) }
                await MainActor.run { previewImage = finalImg; statusText = "✅ 高清拼圖已儲存至相簿！"; isWorking = false }
            }
        }
    }
}
