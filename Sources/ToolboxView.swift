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
    @State private var showMoreUtilities = false

    enum SheetTool: Identifiable {
        case collage, audio, ocr, qr, cangjie, notes
        var id: Int { hashValue }
    }

    enum FullScreenTool: Identifiable {
        case videoClip, reels
        var id: Int { hashValue }
    }

    private var brandAccent: Color { AppThemeTokens.brandAccent(for: scheme) }
    private var auroraSecondary: Color { AppThemeTokens.auroraSecondary(for: scheme) }
    private var photos: [MediaItem] { vm.selectedItemsList.filter { !$0.isVideo } }
    private var videos: [MediaItem] { vm.selectedItemsList.filter { $0.isVideo } }
    private let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    mediaPickerBanner
                    reelsSpotlightBanner
                    mediaToolsGrid
                    utilityRowsSection
                }
                .padding()
                .padding(.bottom, 20)
            }
            .liquidAmbientBackground()
            .navigationTitle(isEN ? "Toolbox" : "瑞士軍刀工具箱")
            .fullScreenCover(item: $activeFullScreenTool) { tool in
                switch tool {
                case .reels:
                    ReelsEditorSheet(initialVideos: videos, isEN: isEN) { newLocalId in
                        activeFullScreenTool = nil
                        onJumpToCompress?(newLocalId)
                    }
                case .videoClip:
                    VideoClipSheet(selectedVideos: videos, isEN: isEN) { newLocalId in
                        activeFullScreenTool = nil
                        onJumpToCompress?(newLocalId)
                    }
                }
            }
            .sheet(item: $activeSheetTool) { tool in
                Group {
                    switch tool {
                    case .collage: CollageAndColorSheet(selectedItems: vm.selectedItemsList, isEN: isEN)
                    case .cangjie: CangjieSheet(isEN: isEN)
                    case .notes: CodeNotesSheet(isEN: isEN)
                    case .audio: AudioExtractSheet(video: videos.first, isEN: isEN)
                    case .ocr: OCRScannerSheet(photo: photos.first, isEN: isEN)
                    case .qr: QRGeneratorSheet(isEN: isEN)
                    }
                }
                .presentationDragIndicator(.visible)
            }
        }
    }

    private var mediaPickerBanner: some View {
        Button(action: onOpenBrowser) {
            HStack(spacing: 12) {
                Image(systemName: vm.selectedIDs.isEmpty ? "photo.badge.plus" : "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(brandAccent)
                    .frame(width: 40, height: 40)
                    .background(brandAccent.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(vm.selectedIDs.isEmpty ? (isEN ? "Pick Media First" : "尚未挑選相片或影片") : (isEN ? "\(vm.selectedIDs.count) Selected" : "已挑選 \(vm.selectedIDs.count) 個項目"))
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(isEN ? "\(photos.count) Photos · \(videos.count) Videos" : "\(photos.count) 張相 · \(videos.count) 段片（點擊重選）")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }
            .padding(14)
            .liquidGlassCard(cornerRadius: 18, interactive: true)
        }
        .buttonStyle(LiquidSpringButtonStyle())
    }

    private var reelsSpotlightBanner: some View {
        Button { activeFullScreenTool = .reels } label: {
            HStack(spacing: 12) {
                Image(systemName: "film.stack")
                    .font(.title3.bold())
                    .foregroundStyle(auroraSecondary)
                    .frame(width: 38, height: 38)
                    .background(auroraSecondary.opacity(0.16), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(isEN ? "IG Reels / Story Studio" : "極速 Reels / Story 模式")
                        .font(.subheadline.bold())
                        .foregroundStyle(.primary)
                    Text(isEN ? "9:16 vertical edit · 12 IG filters" : "9:16 直度剪輯 · 內建 12 款 IG 電影濾鏡")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }
            .padding(14)
            .liquidGlassCard(cornerRadius: 18, interactive: true)
        }
        .buttonStyle(LiquidSpringButtonStyle())
    }

    private var mediaToolsGrid: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(isEN ? "Media Processing" : "影像處理")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)

            LazyVGrid(columns: cols, spacing: 12) {
                ToolCard(
                    title: isEN ? "Collage & PDF" : "拼圖 & PDF",
                    subtitle: isEN ? "Grid & export" : "多圖排版匯出",
                    icon: "rectangle.grid.2x2.fill",
                    disabled: false
                ) { activeSheetTool = .collage }

                ToolCard(
                    title: isEN ? "Video Studio" : "極速剪片",
                    subtitle: videos.isEmpty ? (isEN ? "Select video" : "需先選影片") : "\(videos.count) 段就緒",
                    icon: "scissors",
                    disabled: videos.isEmpty
                ) { activeFullScreenTool = .videoClip }

                ToolCard(
                    title: isEN ? "Extract M4A" : "提取純音訊",
                    subtitle: videos.isEmpty ? (isEN ? "Select video" : "需先選影片") : "無損 M4A",
                    icon: "waveform",
                    disabled: videos.isEmpty
                ) { activeSheetTool = .audio }

                ToolCard(
                    title: isEN ? "Offline OCR" : "離線掃字",
                    subtitle: photos.isEmpty ? (isEN ? "Select photo" : "需先選相片") : "辨識相中文字",
                    icon: "text.viewfinder",
                    disabled: photos.isEmpty
                ) { activeSheetTool = .ocr }
            }
        }
    }

    private var utilityRowsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                    showMoreUtilities.toggle()
                }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "ellipsis.circle.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(brandAccent)
                        .frame(width: 30, height: 30)
                        .background(brandAccent.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(isEN ? "More Offline Utilities" : "更多本地隨身小工具")
                            .font(.subheadline.bold())
                            .foregroundStyle(.primary)
                        Text(isEN ? "Cangjie · Code Notes · QR Code" : "倉頡五代字典 · 代碼筆記 · QR 生成器")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: showMoreUtilities ? "chevron.up" : "chevron.down")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                }
                .padding(12)
                .liquidGlassCard(cornerRadius: 16, interactive: true)
            }
            .buttonStyle(LiquidSpringButtonStyle())

            if showMoreUtilities {
                VStack(spacing: 10) {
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
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}

struct ToolCard: View {
    @Environment(\.colorScheme) private var scheme
    let title: String
    let subtitle: String
    let icon: String
    let disabled: Bool
    let action: () -> Void

    private var brandAccent: Color { AppThemeTokens.brandAccent(for: scheme) }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon)
                    .font(.title3.bold())
                    .foregroundStyle(disabled ? Color.secondary : brandAccent)
                    .frame(width: 38, height: 38)
                    .background(disabled ? Color.secondary.opacity(0.14) : brandAccent.opacity(0.15))
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.bold())
                        .foregroundStyle(disabled ? Color.primary.opacity(0.55) : Color.primary)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(disabled ? brandAccent.opacity(0.85) : Color.secondary)
                        .lineLimit(1)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.primary.opacity(0.06), lineWidth: 1))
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
                    .font(.subheadline.bold())
                    .foregroundStyle(brandAccent)
                    .frame(width: 34, height: 34)
                    .background(brandAccent.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                Text(title)
                    .font(.subheadline.bold())
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.primary.opacity(0.06), lineWidth: 1))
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
                .foregroundStyle(AppThemeTokens.brandAccent(for: scheme))
                if !status.isEmpty {
                    Label(status, systemImage: isSuccess ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(isSuccess ? AppThemeTokens.signalSuccess(for: scheme) : AppThemeTokens.signalDestructive(for: scheme))
                }
                if let u = url { ShareLink(item: u) }
            }
            .navigationTitle(isEN ? "Extract Audio" : "提取純音訊")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isEN ? "Close" : "關閉") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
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
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.primary.opacity(0.08), lineWidth: 1))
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
                ToolbarItem(placement: .cancellationAction) {
                    Button(isEN ? "Close" : "關閉") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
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
                    .foregroundStyle(AppThemeTokens.brandAccent(for: scheme))
                }
            }
            .navigationTitle("QR Code")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isEN ? "Close" : "關閉") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEN ? "Done" : "完成") { dismiss() }
                }
            }
        }
    }
}