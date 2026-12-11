import SwiftUI
import Photos

struct ToolboxTabView: View {
    @Environment(\.colorScheme) private var scheme
    @ObservedObject var vm: AppViewModel
    let isEN: Bool
    let onOpenBrowser: () -> Void
    var onJumpToCompress: ((String) -> Void)? = nil

    @State private var activeSheetTool: SheetTool?
    @State private var activeFullScreenTool: FullScreenTool?

    enum SheetTool: Identifiable {
        case collage, audio, ocr, qr, cangjie, notes
        var id: Int { hashValue }
    }

    enum FullScreenTool: Identifiable {
        case videoClip, reels
        var id: Int { hashValue }
    }

    private var brandAccent: Color { AppThemeTokens.brandAccent(for: scheme) }
    private var photos: [MediaItem] { vm.selectedItemsList.filter { !$0.isVideo } }
    private var videos: [MediaItem] { vm.selectedItemsList.filter { $0.isVideo } }
    private let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Button(action: onOpenBrowser) {
                        HStack(spacing: 12) {
                            Image(systemName: vm.selectedIDs.isEmpty ? "photo.badge.plus" : "checkmark.circle.fill")
                                .font(.title2)
                                .foregroundColor(brandAccent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(vm.selectedIDs.isEmpty ? (isEN ? "Pick Media First" : "尚未挑選相片或影片") : (isEN ? "\(vm.selectedIDs.count) Selected" : "已挑選 \(vm.selectedIDs.count) 個項目"))
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                Text(isEN ? "\(photos.count) Photos · \(videos.count) Videos" : "\(photos.count) 張相 · \(videos.count) 段片（點擊重選）")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundColor(.secondary)
                        }
                        .padding()
                        .liquidGlassCard(cornerRadius: 18, interactive: true)
                    }
                    .buttonStyle(LiquidSpringButtonStyle())

                    LazyVGrid(columns: cols, spacing: 12) {
                        ToolCard(title: isEN ? "Collage & PDF" : "拼圖 & PDF", icon: "rectangle.grid.2x2.fill", disabled: false) {
                            activeSheetTool = .collage
                        }
                        ToolCard(title: isEN ? "Video Studio" : "極速剪片", icon: "scissors", disabled: videos.isEmpty) {
                            activeFullScreenTool = .videoClip
                        }
                        ToolCard(title: isEN ? "Extract M4A" : "提取純音訊", icon: "waveform", disabled: videos.isEmpty) {
                            activeSheetTool = .audio
                        }
                        ToolCard(title: isEN ? "Offline OCR" : "離線掃字", icon: "text.viewfinder", disabled: photos.isEmpty) {
                            activeSheetTool = .ocr
                        }
                    }

                    VStack(spacing: 10) {
                        ToolRow(title: isEN ? "IG Reels Studio (9:16)" : "極速 Reels / Story 模式（12款IG濾鏡）", icon: "film.stack") {
                            activeFullScreenTool = .reels
                        }
                        ToolRow(title: isEN ? "Cangjie / Sucheng" : "倉頡 / 速成拆碼字典", icon: "keyboard.fill") {
                            activeSheetTool = .cangjie
                        }
                        ToolRow(title: isEN ? "Code Notes" : "純文字與代碼筆記本", icon: "chevron.left.forwardslash.chevron.right") {
                            activeSheetTool = .notes
                        }
                        ToolRow(title: isEN ? "QR Generator" : "高清 QR Code 生成器", icon: "qrcode") {
                            activeSheetTool = .qr
                        }
                    }
                }
                .padding()
            }
            .liquidAmbientBackground()
            .navigationTitle(isEN ? "Toolbox" : "瑞士軍刀工具箱")
            .fullScreenCover(item: $activeFullScreenTool) { tool in
                switch tool {
                case .reels:
                    ReelsEditorSheet(initialVideos: videos, isEN: isEN) { newLocalId in
                        activeFullScreenTool = nil
                        onJumpToCompress?(newAssetId: newLocalId)
                    }
                case .videoClip:
                    VideoClipSheet(selectedVideos: videos, isEN: isEN) { newLocalId in
                        activeFullScreenTool = nil
                        onJumpToCompress?(newAssetId: newLocalId)
                    }
                }
            }
            .sheet(item: $activeSheetTool) { tool in
                Group {
                    switch tool {
                    case .collage:
                        CollageAndColorSheet(selectedItems: vm.selectedItemsList, isEN: isEN)
                    case .cangjie:
                        CangjieSheet(isEN: isEN)
                    case .notes:
                        CodeNotesSheet(isEN: isEN)
                    case .audio:
                        AudioExtractSheet(video: videos.first, isEN: isEN)
                    case .ocr:
                        OCRScannerSheet(photo: photos.first, isEN: isEN)
                    case .qr:
                        QRGeneratorSheet(isEN: isEN)
                    }
                }
                .presentationDragIndicator(.visible)
            }
        }
    }
}

struct ToolCard: View {
    @Environment(\.colorScheme) private var scheme
    let title: String
    let icon: String
    let disabled: Bool
    let action: () -> Void

    private var brandAccent: Color { AppThemeTokens.brandAccent(for: scheme) }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon)
                    .font(.title2.bold())
                    .foregroundColor(disabled ? .secondary : brandAccent)
                    .padding(10)
                    .background(disabled ? Color.secondary.opacity(0.12) : brandAccent.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                Text(title)
                    .font(.subheadline.bold())
                    .foregroundColor(disabled ? .secondary : .primary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .liquidGlassCard(cornerRadius: 18, interactive: !disabled)
            .opacity(disabled ? 0.6 : 1)
        }
        .buttonStyle(LiquidSpringButtonStyle())
        .disabled(disabled)
    }
}

struct ToolRow: View {
    @Environment(\.colorScheme) private var scheme
    let title: String
    let icon: String
    let action: () -> Void

    private var brandAccent: Color { AppThemeTokens.brandAccent(for: scheme) }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .foregroundColor(brandAccent)
                    .padding(8)
                    .background(brandAccent.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text(title)
                    .font(.subheadline.bold())
                    .foregroundColor(.primary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(12)
            .liquidGlassCard(cornerRadius: 16, interactive: true)
        }
        .buttonStyle(LiquidSpringButtonStyle())
    }
}

struct AudioExtractSheet: View {
    @Environment(\.colorScheme) private var scheme
    let video: MediaItem?, isEN: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var name = "Extracted_Audio"
    @State private var status = ""
    @State private var isSuccess = false
    @State private var url: URL?

    var body: some View {
        NavigationStack {
            Form {
                TextField(isEN ? "Filename" : "輸入音訊檔名", text: $name)
                Button(isEN ? "Extract .m4a" : "開始提取無損 .m4a") {
                    guard let v = video else { return }
                    isSuccess = false
                    status = isEN ? "Extracting..." : "正在提取..."
                    Task {
                        let res = await MediaToolsEngine.extractAudioM4A(from: v.asset, outputName: name)
                        await MainActor.run {
                            url = res
                            isSuccess = (res != nil)
                            status = res != nil ? (isEN ? "Saved to Files App" : "已存至檔案 App") : (isEN ? "Extraction failed" : "提取失敗")
                        }
                    }
                }
                .foregroundColor(AppThemeTokens.brandAccent(for: scheme))
                if !status.isEmpty {
                    Label(status, systemImage: isSuccess ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundColor(isSuccess ? AppThemeTokens.signalSuccess(for: scheme) : AppThemeTokens.signalDestructive(for: scheme))
                }
                if let u = url { ShareLink(item: u) }
            }
            .navigationTitle(isEN ? "Extract Audio" : "提取純音訊")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isEN ? "Done" : "完成") { dismiss() }
                }
            }
        }
    }
}

struct OCRScannerSheet: View {
    @Environment(\.colorScheme) private var scheme
    let photo: MediaItem?, isEN: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var copied = false

    var body: some View {
        NavigationStack {
            VStack {
                TextEditor(text: $text)
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .liquidGlassCard(cornerRadius: 14, interactive: false)
                    .padding()
                Button {
                    UIPasteboard.general.string = text
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                } label: {
                    Label(copied ? (isEN ? "Copied" : "已複製") : (isEN ? "Copy Text" : "一鍵複製文字"), systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.headline)
                }
                .buttonStyle(.borderedProminent)
                .tint(AppThemeTokens.brandAccent(for: scheme))
                .padding(.bottom)
            }
            .navigationTitle(isEN ? "Offline OCR" : "離線掃字")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isEN ? "Done" : "完成") { dismiss() }
                }
            }
            .onAppear {
                guard let p = photo else { return }
                Task {
                    if let img = await CollageAndColorEngine.loadImages(from: [p]).first {
                        let res = await MediaToolsEngine.recognizeText(from: img)
                        await MainActor.run { text = res.isEmpty ? (isEN ? "(No text detected)" : "（未偵測到文字）") : res }
                    }
                }
            }
        }
    }
}

struct QRGeneratorSheet: View {
    @Environment(\.colorScheme) private var scheme
    let isEN: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var input = "MyPhotoCompressor"
    @State private var saved = false

    var body: some View {
        NavigationStack {
            Form {
                TextField(isEN ? "URL or Text" : "輸入網址或文字", text: $input)
                if let img = MediaToolsEngine.generateQRCode(from: input) {
                    HStack { Spacer(); Image(uiImage: img).interpolation(.none).resizable().frame(width: 180, height: 180); Spacer() }
                    Button {
                        PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.creationRequestForAsset(from: img) }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        saved = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { saved = false }
                    } label: {
                        Label(saved ? (isEN ? "Saved to Photos" : "已儲存至相片") : (isEN ? "Save to Photos" : "儲存至相片 App"), systemImage: saved ? "checkmark.circle.fill" : "square.and.arrow.down")
                    }
                    .foregroundColor(AppThemeTokens.brandAccent(for: scheme))
                }
            }
            .navigationTitle("QR Code")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isEN ? "Done" : "完成") { dismiss() }
                }
            }
        }
    }
}
