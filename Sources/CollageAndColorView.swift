import SwiftUI
import Photos
import PhotosUI

struct CollageAndColorSheet: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    let selectedItems: [MediaItem]
    let isEN: Bool

    private var brandAccent: Color { AppThemeTokens.brandAccent(for: scheme) }
    private var signalSuccess: Color { AppThemeTokens.signalSuccess(for: scheme) }
    private var signalDestructive: Color { AppThemeTokens.signalDestructive(for: scheme) }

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
    @State private var statusSuccess: Bool? = nil
    @State private var isWorking = false
    @State private var activeTab = 0
    @State private var showFullScreenPreview = false
    @State private var pickerItems: [PhotosPickerItem] = []
    
    // 防抖渲染任務引用
    @State private var previewTask: Task<Void, Never>? = nil

    private let bgPresets: [(name: String, ui: UIColor, color: Color)] = [
        ("純白", .white, .white),
        ("極黑", .black, .black),
        ("奶油米", UIColor(red: 0.97, green: 0.95, blue: 0.90, alpha: 1), Color(red: 0.97, green: 0.95, blue: 0.90)),
        ("莫蘭迪粉", UIColor(red: 0.95, green: 0.86, blue: 0.88, alpha: 1), Color(red: 0.95, green: 0.86, blue: 0.88)),
        ("霧霾藍", UIColor(red: 0.84, green: 0.90, blue: 0.96, alpha: 1), Color(red: 0.84, green: 0.90, blue: 0.96))
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                // 1. 頂部畫布預覽區
                ZStack(alignment: .bottomTrailing) {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.black.opacity(0.25))
                    
                    if let img = previewImage {
                        ScrollView([.horizontal, .vertical], showsIndicators: false) {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: layoutMode == .horizontalStitch ? .infinity : 340, maxHeight: 230)
                                .cornerRadius(10)
                                .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
                                .padding(10)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .onTapGesture { showFullScreenPreview = true }

                        Button { showFullScreenPreview = true } label: {
                            Label("全屏預覽", systemImage: "arrow.up.left.and.arrow.down.right")
                                .font(.caption2.bold())
                                .padding(.horizontal, 12)
                                .frame(minHeight: 32)
                                .foregroundColor(.white)
                                .liquidGlassCapsule(interactive: true)
                        }
                        .padding(8)
                        .accessibilityLabel("全屏預覽拼圖")
                    } else if loadedRawImages.isEmpty {
                        Text("按下方「＋ 加相」或先在主頁選取相片")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ProgressView("正在生成預覽…")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(height: 240)
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Color.primary.opacity(0.1), lineWidth: 1)
                )
                .padding(.horizontal, 12)

                // 2. 相片順序與管理列
                photoOrderStrip

                // 3. 排版模式與功能分頁切換
                Picker("排版模式", selection: $layoutMode) {
                    ForEach(CollageLayoutMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 12)
                .onChange(of: layoutMode) { _, _ in refreshLivePreview(debounced: false) }

                Picker("編輯面板", selection: $activeTab) {
                    Text("排版邊框").tag(0)
                    Text("IG 濾鏡修色").tag(1)
                    Text("匯出與分享").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 12)

                // 4. 內容控制面板（依 HIG 規範使用標準分組背景，避免玻璃疊加）
                ScrollView {
                    VStack(spacing: 12) {
                        if activeTab == 0 { layoutControlsCard }
                        else if activeTab == 1 { colorControlsCard }
                        else { exportControlsCard }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 16)
                }
            }
            .background {
                if reduceMotion {
                    Color(.systemGroupedBackground).ignoresSafeArea()
                } else {
                    LiquidAmbientBackground()
                }
            }
            .navigationTitle("專業拼圖工作台 (\(loadedRawImages.count) 張)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") {
                        previewTask?.cancel()
                        dismiss()
                    }
                    .bold()
                    .foregroundColor(brandAccent)
                }
            }
            .fullScreenCover(isPresented: $showFullScreenPreview) {
                ZStack(alignment: .topTrailing) {
                    Color.black.ignoresSafeArea()
                    if let img = previewImage {
                        ScrollView([.horizontal, .vertical]) {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: .infinity)
                        }
                    }
                    Button {
                        showFullScreenPreview = false
                    } label: {
                        Text("關閉")
                            .font(.subheadline.bold())
                            .padding(.horizontal, 16)
                            .frame(minHeight: 44)
                            .foregroundColor(.white)
                            .liquidGlassCapsule(interactive: true)
                    }
                    .padding()
                    .accessibilityLabel("關閉全屏預覽")
                }
            }
            .task {
                loadedRawImages = await CollageAndColorEngine.loadImages(from: selectedItems, maxPixel: 1800)
                refreshLivePreview(debounced: false)
            }
            .onDisappear {
                previewTask?.cancel()
            }
            .onChange(of: pickerItems) { _, newItems in
                guard !newItems.isEmpty else { return }
                Task {
                    for item in newItems {
                        if let data = try? await item.loadTransferable(type: Data.self), let ui = UIImage(data: data) {
                            await MainActor.run { loadedRawImages.append(ui) }
                        }
                    }
                    await MainActor.run {
                        pickerItems = []
                        refreshLivePreview(debounced: false)
                    }
                }
            }
        }
    }

    // MARK: - 相片順序條（已擴大按鈕點擊熱區符合 HIG 最小 28pt 規範）
    private var photoOrderStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                PhotosPicker(selection: $pickerItems, maxSelectionCount: 15, matching: .images) {
                    VStack(spacing: 3) {
                        Image(systemName: "plus.circle.fill").font(.title3)
                        Text("加相").font(.caption2.bold())
                    }
                    .frame(width: 56, height: 68)
                    .foregroundColor(brandAccent)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(brandAccent.opacity(0.35), lineWidth: 1)
                    )
                }
                .accessibilityLabel("新增相片")

                ForEach(Array(loadedRawImages.enumerated()), id: \.offset) { idx, img in
                    ZStack(alignment: .topTrailing) {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 64, height: 68)
                            .clipped()
                            .overlay(alignment: .bottom) {
                                HStack(spacing: 0) {
                                    if idx > 0 {
                                        Button {
                                            loadedRawImages.swapAt(idx, idx - 1)
                                            refreshLivePreview(debounced: false)
                                        } label: {
                                            Image(systemName: "chevron.left")
                                                .font(.caption.bold())
                                                .frame(maxWidth: .infinity, minHeight: 28)
                                                .contentShape(Rectangle())
                                        }
                                        .accessibilityLabel("向左移動第 \(idx + 1) 張相片")
                                    }
                                    if idx < loadedRawImages.count - 1 {
                                        Button {
                                            loadedRawImages.swapAt(idx, idx + 1)
                                            refreshLivePreview(debounced: false)
                                        } label: {
                                            Image(systemName: "chevron.right")
                                                .font(.caption.bold())
                                                .frame(maxWidth: .infinity, minHeight: 28)
                                                .contentShape(Rectangle())
                                        }
                                        .accessibilityLabel("向右移動第 \(idx + 1) 張相片")
                                    }
                                }
                                .background(Color.black.opacity(0.7))
                                .foregroundColor(.white)
                            }
                            .cornerRadius(10)

                        Button {
                            loadedRawImages.remove(at: idx)
                            refreshLivePreview(debounced: false)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.subheadline)
                                .foregroundColor(signalDestructive)
                                .background(Color.white.clipShape(Circle()))
                                .frame(width: 28, height: 28)
                                .contentShape(Rectangle())
                        }
                        .offset(x: 6, y: -6)
                        .accessibilityLabel("移除第 \(idx + 1) 張相片")
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
        }
    }

    // MARK: - 排版控制面板
    private var layoutControlsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            if layoutMode == .grid {
                Stepper("每行並排張數：\(columns) 張", value: $columns, in: 1...5)
                    .font(.subheadline.bold())
                    .onChange(of: columns) { _, _ in refreshLivePreview(debounced: false) }

                HStack {
                    Text("單格比例：").font(.subheadline)
                    Picker("單格比例", selection: $aspectRatio) {
                        ForEach(CollageAspectRatio.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .onChange(of: aspectRatio) { _, _ in refreshLivePreview(debounced: false) }

                    Spacer()

                    Toggle("完整留白", isOn: $fitFullImage)
                        .font(.caption.bold())
                        .toggleStyle(.button)
                        .tint(brandAccent)
                        .frame(minHeight: 36)
                        .onChange(of: fitFullImage) { _, _ in refreshLivePreview(debounced: false) }
                }
            }

            if layoutMode != .nineGridCut {
                VStack(alignment: .leading, spacing: 4) {
                    Text("內間距（相片之間）：\(Int(innerSpacing)) px").font(.caption.bold())
                    Slider(value: $innerSpacing, in: 0...60, step: 4)
                        .onChange(of: innerSpacing) { _, _ in refreshLivePreview(debounced: true) }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("外邊框（畫布四周）：\(Int(outerMargin)) px").font(.caption.bold())
                    Slider(value: $outerMargin, in: 0...80, step: 4)
                        .onChange(of: outerMargin) { _, _ in refreshLivePreview(debounced: true) }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("相片圓角弧度：\(Int(cornerRadius)) px").font(.caption.bold())
                    Slider(value: $cornerRadius, in: 0...60, step: 4)
                        .onChange(of: cornerRadius) { _, _ in refreshLivePreview(debounced: true) }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("拍立得底部文字簽名（留空則不顯示）：").font(.caption.bold())
                    TextField("例如：2026.12 Wan Chai, Hong Kong", text: $polaroidCaption)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: polaroidCaption) { _, _ in refreshLivePreview(debounced: true) }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(layoutMode == .nineGridCut ? "九宮格預覽線顏色：" : "畫布背景底色：").font(.caption.bold())
                HStack(spacing: 14) {
                    ForEach(0..<bgPresets.count, id: \.self) { i in
                        Button {
                            bgPresetIdx = i
                            refreshLivePreview(debounced: false)
                        } label: {
                            VStack(spacing: 4) {
                                Circle()
                                    .fill(bgPresets[i].color)
                                    .frame(width: 32, height: 32)
                                    .overlay(
                                        Circle().stroke(bgPresetIdx == i ? brandAccent : Color.gray.opacity(0.4), lineWidth: bgPresetIdx == i ? 3 : 1)
                                    )
                                Text(bgPresets[i].name).font(.caption2)
                            }
                            .frame(minWidth: 44, minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("背景底色 \(bgPresets[i].name)")
                        .accessibilityAddTraits(bgPresetIdx == i ? .isSelected : [])
                    }
                }
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: - 濾鏡與調色面板
    private var colorControlsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("IG 經典及復古濾鏡：").font(.caption.bold()).foregroundColor(brandAccent)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(IGFilterStyle.allCases, id: \.self) { style in
                            Button {
                                igFilter = style
                                refreshLivePreview(debounced: false)
                            } label: {
                                Text(style.rawValue)
                                    .font(.caption.bold())
                                    .padding(.horizontal, 14)
                                    .frame(minHeight: 34)
                                    .background(igFilter == style ? brandAccent : Color.secondary.opacity(0.16))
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
                                refreshLivePreview(debounced: false)
                            } label: {
                                Text(preset.rawValue)
                                    .font(.caption.bold())
                                    .padding(.horizontal, 14)
                                    .frame(minHeight: 34)
                                    .background(filterPreset == preset ? brandAccent : Color.secondary.opacity(0.16))
                                    .foregroundColor(filterPreset == preset ? .white : .primary)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("光暗度：\(String(format: "%.2f", brightness))").font(.caption.bold())
                Slider(value: $brightness, in: -0.4...0.4, step: 0.05)
                    .onChange(of: brightness) { _, _ in refreshLivePreview(debounced: true) }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("對比度：\(String(format: "%.2f", contrast))").font(.caption.bold())
                Slider(value: $contrast, in: 0.6...1.5, step: 0.05)
                    .onChange(of: contrast) { _, _ in refreshLivePreview(debounced: true) }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("飽和度：\(String(format: "%.2f", saturation))").font(.caption.bold())
                Slider(value: $saturation, in: 0.0...1.8, step: 0.1)
                    .onChange(of: saturation) { _, _ in refreshLivePreview(debounced: true) }
            }

            Button {
                igFilter = .none; filterPreset = .none; brightness = 0.0; contrast = 1.0; saturation = 1.0
                refreshLivePreview(debounced: false)
            } label: {
                Text("重置全部濾鏡與修色").font(.caption.bold()).frame(minHeight: 36).foregroundColor(brandAccent)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var exportControlsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("輸入輸出檔名", text: $outputName).textFieldStyle(.roundedBorder)

            Button { runExport(asPDF: false) } label: {
                Label(layoutMode == .nineGridCut ? "切出 9 張九宮格圖片並存至相簿" : "匯出高清拼圖並存至相簿", systemImage: "square.and.arrow.down.fill")
                    .font(.subheadline.bold()).frame(maxWidth: .infinity).frame(minHeight: 48)
                    .background(loadedRawImages.isEmpty ? Color.gray.opacity(0.4) : brandAccent)
                    .foregroundColor(.white).cornerRadius(14)
            }
            .buttonStyle(LiquidSpringButtonStyle()).disabled(isWorking || loadedRawImages.isEmpty)

            Button { runExport(asPDF: true) } label: {
                Label("合併全部相片為多頁 PDF", systemImage: "doc.richtext.fill")
                    .font(.subheadline.bold()).frame(maxWidth: .infinity).frame(minHeight: 48)
                    .background(loadedRawImages.isEmpty ? Color.gray.opacity(0.3) : brandAccent.opacity(0.16))
                    .foregroundColor(loadedRawImages.isEmpty ? .secondary : brandAccent).cornerRadius(14)
            }
            .buttonStyle(LiquidSpringButtonStyle()).disabled(isWorking || loadedRawImages.isEmpty)

            if !statusText.isEmpty {
                if let ok = statusSuccess {
                    Label(statusText, systemImage: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.footnote.bold()).foregroundColor(ok ? signalSuccess : signalDestructive).padding(.top, 4)
                } else {
                    Text(statusText).font(.footnote).foregroundColor(.secondary).padding(.top, 4)
                }
            }

            if let url = exportURL {
                ShareLink(item: url) {
                    Label("分享或儲存生成的 PDF 檔案", systemImage: "square.and.arrow.up")
                        .font(.subheadline.bold()).frame(maxWidth: .infinity).frame(minHeight: 48)
                        .background(signalSuccess.opacity(0.16)).foregroundColor(signalSuccess).cornerRadius(14)
                }
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func refreshLivePreview(debounced: Bool = false) {
        previewTask?.cancel()
        guard !loadedRawImages.isEmpty else { previewImage = nil; return }
        let imgs = loadedRawImages, cIG = igFilter, cPre = filterPreset, cBri = brightness, cCon = contrast, cSat = saturation
        let cMode = layoutMode, cCol = columns, cIn = CGFloat(innerSpacing), cOut = CGFloat(outerMargin), cCor = CGFloat(cornerRadius)
        let cAsp = aspectRatio, cFit = fitFullImage, cBg = bgPresets[bgPresetIdx].ui, cCap = polaroidCaption

        previewTask = Task.detached(priority: .userInitiated) {
            if debounced {
                try? await Task.sleep(nanoseconds: 120_000_000)
                guard !Task.isCancelled else { return }
            }
            let adj = imgs.map { CollageAndColorEngine.applyColorAndPreset(to: $0, igFilter: cIG, preset: cPre, brightness: cBri, contrast: cCon, saturation: cSat) }
            guard !Task.isCancelled, var ren = CollageAndColorEngine.renderCollage(images: adj, mode: cMode, columns: cCol, innerSpacing: cIn, outerMargin: cOut, cornerRadius: cCor, aspect: cAsp, fitFullImage: cFit, bgColor: cBg, isPreview: true), !Task.isCancelled else { return }
            if cMode != .nineGridCut { ren = CollageAndColorEngine.appendPolaroidCaption(cCap, to: ren, bgColor: cBg, isPreview: true) }
            guard !Task.isCancelled else { return }
            await MainActor.run { self.previewImage = ren }
        }
    }

    private func runExport(asPDF: Bool) {
        guard !loadedRawImages.isEmpty else { return }
        isWorking = true; statusSuccess = nil; statusText = "正在生成高清成品…"
        Task {
            let adj = loadedRawImages.map { CollageAndColorEngine.applyColorAndPreset(to: $0, igFilter: igFilter, preset: filterPreset, brightness: brightness, contrast: contrast, saturation: saturation) }
            if asPDF {
                let url = CollageAndColorEngine.exportImagesToPDF(images: adj, filename: outputName)
                await MainActor.run { exportURL = url; statusSuccess = (url != nil); statusText = url != nil ? "PDF 已儲存至「檔案」App" : "PDF 生成失敗"; if url != nil { UINotificationFeedbackGenerator().notificationOccurred(.success) }; isWorking = false }
            } else if layoutMode == .nineGridCut, let first = adj.first {
                let tiles = CollageAndColorEngine.sliceIntoNineTiles(image: first)
                do {
                    try await PHPhotoLibrary.shared().performChanges { for t in tiles { PHAssetChangeRequest.creationRequestForAsset(from: t) } }
                    await MainActor.run { UINotificationFeedbackGenerator().notificationOccurred(.success); statusSuccess = true; statusText = "已切出 9 張高清圖並依序儲存至相簿！"; isWorking = false }
                } catch {
                    await MainActor.run { statusSuccess = false; statusText = "相簿儲存失敗：\(error.localizedDescription)"; isWorking = false }
                }
            } else if var finalImg = CollageAndColorEngine.renderCollage(images: adj, mode: layoutMode, columns: columns, innerSpacing: CGFloat(innerSpacing), outerMargin: CGFloat(outerMargin), cornerRadius: CGFloat(cornerRadius), aspect: aspectRatio, fitFullImage: fitFullImage, bgColor: bgPresets[bgPresetIdx].ui, isPreview: false) {
                if layoutMode != .nineGridCut { finalImg = CollageAndColorEngine.appendPolaroidCaption(polaroidCaption, to: finalImg, bgColor: bgPresets[bgPresetIdx].ui, isPreview: false) }
                do {
                    try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.creationRequestForAsset(from: finalImg) }
                    await MainActor.run { UINotificationFeedbackGenerator().notificationOccurred(.success); previewImage = finalImg; statusSuccess = true; statusText = "高清拼圖已儲存至相簿！"; isWorking = false }
                } catch {
                    await MainActor.run { statusSuccess = false; statusText = "相簿儲存失敗：\(error.localizedDescription)"; isWorking = false }
                }
            } else {
                await MainActor.run { statusSuccess = false; statusText = "拼圖生成失敗，請嘗試減少張數"; isWorking = false }
            }
        }
    }
}
