import SwiftUI
import Photos
import PhotosUI

struct CollageAndColorSheet: View {
    @Environment(\.dismiss) var dismiss
    let selectedItems: [MediaItem]
    let isEN: Bool

    @State private var layoutMode: CollageLayoutMode = .grid
    @State private var aspectRatio: CollageAspectRatio = .square
    @State private var igFilter: IGFilterStyle = .none
    @State private var filterPreset: CollageFilterPreset = .none
    @State private var polaroidCaption: String = ""
    @State private var fitFullImage: Bool = false
    @State private var columns: Int = 2
    @State private var innerSpacing: Double = 12
    @State private var outerMargin: Double = 20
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
    @State private var showFullScreenPreview = false
    @State private var pickerItems: [PhotosPickerItem] = []

    private let bgPresets: [(name: String, ui: UIColor, color: Color)] = [
        ("純白", .white, .white),
        ("極黑", .black, .black),
        ("奶油米", UIColor(red: 0.97, green: 0.95, blue: 0.90, alpha: 1), Color(red: 0.97, green: 0.95, blue: 0.90)),
        ("莫蘭迪粉", UIColor(red: 0.95, green: 0.86, blue: 0.88, alpha: 1), Color(red: 0.95, green: 0.86, blue: 0.88)),
        ("霧霾藍", UIColor(red: 0.84, green: 0.90, blue: 0.96, alpha: 1), Color(red: 0.84, green: 0.90, blue: 0.96))
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                ZStack(alignment: .bottomTrailing) {
                    RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.black.opacity(0.25))
                    if let img = previewImage {
                        ScrollView([.horizontal, .vertical], showsIndicators: false) {
                            Image(uiImage: img).resizable().scaledToFit()
                                .frame(maxWidth: layoutMode == .horizontalStitch ? .infinity : 340, maxHeight: 230)
                                .cornerRadius(10).shadow(color: .black.opacity(0.25), radius: 8, y: 4).padding(10)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .onTapGesture { showFullScreenPreview = true }

                        Button { showFullScreenPreview = true } label: {
                            Label("全屏預覽", systemImage: "arrow.up.left.and.arrow.down.right")
                                .font(.caption2.bold()).padding(.horizontal, 10).padding(.vertical, 5)
                                .foregroundColor(.white).background(Color.black.opacity(0.6), in: Capsule())
                        }.padding(8)
                    } else if loadedRawImages.isEmpty {
                        Text("按下方「＋ 加相」或先喺主頁揀相").font(.subheadline).foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ProgressView("正在生成預覽…").frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(height: 240).liquidGlassCard(cornerRadius: 20, interactive: false).padding(.horizontal, 12)

                photoOrderStrip

                Picker("", selection: $layoutMode) {
                    ForEach(CollageLayoutMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).padding(.horizontal, 12).onChange(of: layoutMode) { _, _ in refreshLivePreview() }

                Picker("", selection: $activeTab) {
                    Text("排版邊框").tag(0); Text("IG濾鏡修色").tag(1); Text("匯出 PDF").tag(2)
                }.pickerStyle(.segmented).padding(.horizontal, 12)

                ScrollView {
                    VStack(spacing: 10) {
                        if activeTab == 0 { layoutControlsCard }
                        else if activeTab == 1 { colorControlsCard }
                        else { exportControlsCard }
                    }.padding(.horizontal, 12).padding(.bottom, 12)
                }
            }
            .liquidAmbientBackground()
            .navigationTitle("專業拼圖工作台 (\(loadedRawImages.count)張)").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } } }
            .fullScreenCover(isPresented: $showFullScreenPreview) {
                ZStack(alignment: .topTrailing) {
                    Color.black.ignoresSafeArea()
                    if let img = previewImage {
                        ScrollView([.horizontal, .vertical]) {
                            Image(uiImage: img).resizable().scaledToFit().frame(maxWidth: .infinity)
                        }
                    }
                    Button("關閉") { showFullScreenPreview = false }
                        .font(.subheadline.bold()).padding(.horizontal, 14).padding(.vertical, 8)
                        .foregroundColor(.white).liquidGlassCapsule(interactive: true).padding()
                }
            }
            .task {
                loadedRawImages = await CollageAndColorEngine.loadImages(from: selectedItems, maxPixel: 1800)
                refreshLivePreview()
            }
            .onChange(of: pickerItems) { _, newItems in
                guard !newItems.isEmpty else { return }
                Task {
                    for item in newItems {
                        if let data = try? await item.loadTransferable(type: Data.self), let ui = UIImage(data: data) {
                            await MainActor.run { loadedRawImages.append(ui) }
                        }
                    }
                    await MainActor.run { pickerItems = []; refreshLivePreview() }
                }
            }
        }
    }
    private var photoOrderStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                PhotosPicker(selection: $pickerItems, maxSelectionCount: 15, matching: .images) {
                    VStack(spacing: 2) {
                        Image(systemName: "plus.circle.fill").font(.title3)
                        Text("加相").font(.system(size: 10, weight: .bold))
                    }
                    .frame(width: 52, height: 62)
                    .foregroundColor(.accentColor)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.primary.opacity(0.08), lineWidth: 1))
                }

                ForEach(Array(loadedRawImages.enumerated()), id: \.offset) { idx, img in
                    ZStack(alignment: .topTrailing) {
                        Image(uiImage: img).resizable().scaledToFill()
                            .frame(width: 56, height: 62).clipped().cornerRadius(10)
                            .overlay(alignment: .bottom) {
                                HStack(spacing: 8) {
                                    if idx > 0 {
                                        Button { loadedRawImages.swapAt(idx, idx - 1); refreshLivePreview() } label: {
                                            Image(systemName: "chevron.left").font(.system(size: 9, weight: .bold))
                                        }
                                    }
                                    if idx < loadedRawImages.count - 1 {
                                        Button { loadedRawImages.swapAt(idx, idx + 1); refreshLivePreview() } label: {
                                            Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                                        }
                                    }
                                }
                                .padding(.vertical, 2).frame(maxWidth: .infinity)
                                .background(Color.black.opacity(0.65)).foregroundColor(.white)
                            }
                            .cornerRadius(10)

                        Button {
                            loadedRawImages.remove(at: idx)
                            refreshLivePreview()
                        } label: {
                            Image(systemName: "xmark.circle.fill").font(.caption).foregroundColor(.red).background(Color.white.clipShape(Circle()))
                        }.offset(x: 4, y: -4)
                    }
                }
            }.padding(.horizontal, 12).padding(.vertical, 2)
        }
    }
    private var layoutControlsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if layoutMode == .grid {
                Stepper("每行並排張數：\(columns) 張", value: $columns, in: 1...5)
                    .font(.subheadline.bold())
                    .onChange(of: columns) { _, _ in refreshLivePreview() }

                HStack {
                    Text("單格比例：").font(.subheadline)
                    Picker("", selection: $aspectRatio) {
                        ForEach(CollageAspectRatio.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .onChange(of: aspectRatio) { _, _ in refreshLivePreview() }

                    Spacer()

                    Toggle("完整留白", isOn: $fitFullImage)
                        .font(.caption.bold())
                        .toggleStyle(.button)
                        .tint(.orange)
                        .onChange(of: fitFullImage) { _, _ in refreshLivePreview() }
                }
            }

            if layoutMode != .nineGridCut {
                VStack(alignment: .leading, spacing: 2) {
                    Text("內間距（相片之間）：\(Int(innerSpacing)) px").font(.caption.bold())
                    Slider(value: $innerSpacing, in: 0...60, step: 4).onChange(of: innerSpacing) { _, _ in refreshLivePreview() }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("外邊框（畫布四周）：\(Int(outerMargin)) px").font(.caption.bold())
                    Slider(value: $outerMargin, in: 0...80, step: 4).onChange(of: outerMargin) { _, _ in refreshLivePreview() }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("相片圓角弧度：\(Int(cornerRadius)) px").font(.caption.bold())
                    Slider(value: $cornerRadius, in: 0...60, step: 4).onChange(of: cornerRadius) { _, _ in refreshLivePreview() }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("拍立得底部文字簽名（留空則不顯示）：").font(.caption.bold())
                    TextField("例如：2026.12 Wan Chai, Hong Kong", text: $polaroidCaption)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: polaroidCaption) { _, _ in refreshLivePreview() }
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
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.primary.opacity(0.08), lineWidth: 1))
    }

    private var colorControlsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("✨ IG 經典及落架復古濾鏡：").font(.caption.bold()).foregroundColor(.pink)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(IGFilterStyle.allCases, id: \.self) { style in
                            Button {
                                igFilter = style
                                refreshLivePreview()
                            } label: {
                                Text(style.rawValue)
                                    .font(.caption.bold())
                                    .padding(.horizontal, 12).padding(.vertical, 6)
                                    .background(igFilter == style ? Color.pink : Color.secondary.opacity(0.18))
                                    .foregroundColor(igFilter == style ? .white : .primary)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("一鍵調色預設：").font(.caption.bold())
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(CollageFilterPreset.allCases, id: \.self) { preset in
                            Button {
                                filterPreset = preset
                                refreshLivePreview()
                            } label: {
                                Text(preset.rawValue)
                                    .font(.caption.bold())
                                    .padding(.horizontal, 12).padding(.vertical, 6)
                                    .background(filterPreset == preset ? Color.accentColor : Color.secondary.opacity(0.18))
                                    .foregroundColor(filterPreset == preset ? .white : .primary)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                }
            }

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
            Button("重置全部濾鏡與修色") {
                igFilter = .none; filterPreset = .none; brightness = 0.0; contrast = 1.0; saturation = 1.0
                refreshLivePreview()
            }
            .font(.caption.bold())
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.primary.opacity(0.08), lineWidth: 1))
    }
    private var exportControlsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("輸入輸出檔名", text: $outputName)
                .textFieldStyle(.roundedBorder)

            Button { runExport(asPDF: false) } label: {
                Label(layoutMode == .nineGridCut ? "切出 9 張九宮格圖片並存至相簿" : "匯出高清拼圖並存至相簿", systemImage: "square.and.arrow.down.fill")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(loadedRawImages.isEmpty ? Color.gray.opacity(0.4) : Color.accentColor)
                    .foregroundColor(.white).cornerRadius(14)
            }
            .buttonStyle(LiquidSpringButtonStyle())
            .disabled(isWorking || loadedRawImages.isEmpty)

            Button { runExport(asPDF: true) } label: {
                Label("合併全部相片為多頁 PDF", systemImage: "doc.richtext.fill")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(loadedRawImages.isEmpty ? Color.gray.opacity(0.3) : Color.blue.opacity(0.18))
                    .foregroundColor(loadedRawImages.isEmpty ? .secondary : .blue).cornerRadius(14)
            }
            .buttonStyle(LiquidSpringButtonStyle())
            .disabled(isWorking || loadedRawImages.isEmpty)

            if !statusText.isEmpty {
                Text(statusText).font(.footnote.bold()).foregroundColor(.green)
            }
            if let url = exportURL {
                ShareLink(item: url) {
                    Label("分享 / AirDrop PDF", systemImage: "square.and.arrow.up")
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                        .background(Color.accentColor.opacity(0.15))
                        .foregroundColor(.accentColor)
                        .clipShape(Capsule())
                }
            }
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.primary.opacity(0.08), lineWidth: 1))
    }

    private func refreshLivePreview() {
        guard !loadedRawImages.isEmpty else {
            previewImage = nil
            return
        }
        let adjusted = loadedRawImages.map {
            CollageAndColorEngine.applyColorAndPreset(to: $0, igFilter: igFilter, preset: filterPreset, brightness: brightness, contrast: contrast, saturation: saturation)
        }
        if var img = CollageAndColorEngine.renderCollage(
            images: adjusted,
            mode: layoutMode,
            columns: columns,
            innerSpacing: CGFloat(innerSpacing),
            outerMargin: CGFloat(outerMargin),
            cornerRadius: CGFloat(cornerRadius),
            aspect: aspectRatio,
            fitFullImage: fitFullImage,
            bgColor: bgPresets[bgPresetIdx].ui,
            isPreview: true
        ) {
            if layoutMode != .nineGridCut {
                img = CollageAndColorEngine.appendPolaroidCaption(polaroidCaption, to: img, bgColor: bgPresets[bgPresetIdx].ui, isPreview: true)
            }
            previewImage = img
        }
    }

    private func runExport(asPDF: Bool) {
        guard !loadedRawImages.isEmpty else { return }
        isWorking = true
        statusText = "正在生成高清成品…"
        Task {
            let adjusted = loadedRawImages.map {
                CollageAndColorEngine.applyColorAndPreset(to: $0, igFilter: igFilter, preset: filterPreset, brightness: brightness, contrast: contrast, saturation: saturation)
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
            } else if var finalImg = CollageAndColorEngine.renderCollage(
                images: adjusted,
                mode: layoutMode,
                columns: columns,
                innerSpacing: CGFloat(innerSpacing),
                outerMargin: CGFloat(outerMargin),
                cornerRadius: CGFloat(cornerRadius),
                aspect: aspectRatio,
                fitFullImage: fitFullImage,
                bgColor: bgPresets[bgPresetIdx].ui,
                isPreview: false
            ) {
                if layoutMode != .nineGridCut {
                    finalImg = CollageAndColorEngine.appendPolaroidCaption(polaroidCaption, to: finalImg, bgColor: bgPresets[bgPresetIdx].ui, isPreview: false)
                }
                try? await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.creationRequestForAsset(from: finalImg) }
                await MainActor.run { previewImage = finalImg; statusText = "✅ 高清拼圖已儲存至相簿！"; isWorking = false }
            }
        }
    }
}
