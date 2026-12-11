import SwiftUI
import Photos

struct ToolboxTabView: View {
    @ObservedObject var vm: AppViewModel
    let isEN: Bool
    let onOpenBrowser: () -> Void
    var onJumpToCompress: ((String) -> Void)? = nil
    @State private var activeSheet: ActiveTool?

    enum ActiveTool: Identifiable {
        case collage, videoClip, reels, audio, ocr, qr, cangjie, notes
        var id: Int { hashValue }
    }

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
                                .font(.title2).foregroundColor(.accentColor)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(vm.selectedIDs.isEmpty ? (isEN ? "Pick Media First" : "尚未挑選相片或影片") : (isEN ? "\(vm.selectedIDs.count) Selected" : "已挑選 \(vm.selectedIDs.count) 個項目")).font(.headline)
                                Text(isEN ? "\(photos.count) Photos · \(videos.count) Videos" : "\(photos.count) 張相 · \(videos.count) 段片（點擊重選）").font(.caption).foregroundColor(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundColor(.secondary)
                        }
                        .padding()
                        .liquidGlassCard(cornerRadius: 18, interactive: true)
                    }.buttonStyle(LiquidSpringButtonStyle())

                    LazyVGrid(columns: cols, spacing: 12) {
                        ToolCard(title: isEN ? "Collage & PDF" : "拼圖 & PDF", icon: "rectangle.grid.2x2.fill", colors: [.blue, .cyan], disabled: false) { activeSheet = .collage }
                        ToolCard(title: isEN ? "Video Studio" : "極速剪片", icon: "scissors", colors: [.purple, .pink], disabled: videos.isEmpty) { activeSheet = .videoClip }
                        ToolCard(title: isEN ? "Extract M4A" : "提取純音訊", icon: "waveform", colors: [.orange, .red], disabled: videos.isEmpty) { activeSheet = .audio }
                        ToolCard(title: isEN ? "Offline OCR" : "離線掃字", icon: "text.viewfinder", colors: [.mint, .teal], disabled: photos.isEmpty) { activeSheet = .ocr }
                    }

                    VStack(spacing: 10) {
                        ToolRow(title: isEN ? "IG Reels Studio (9:16)" : "🎬 極速 Reels / Story 模式（12款IG濾鏡）", icon: "film.stack", color: .pink) { activeSheet = .reels }
                        ToolRow(title: isEN ? "Cangjie / Sucheng" : "倉頡 / 速成拆碼字典", icon: "keyboard.fill", color: .indigo) { activeSheet = .cangjie }
                        ToolRow(title: isEN ? "Code Notes" : "純文字與代碼筆記本", icon: "chevron.left.forwardslash.chevron.right", color: .green) { activeSheet = .notes }
                        ToolRow(title: isEN ? "QR Generator" : "高清 QR Code 生成器", icon: "qrcode", color: .blue) { activeSheet = .qr }
                    }
                }.padding()
            }
            .liquidAmbientBackground()
            .navigationTitle(isEN ? "Toolbox" : "瑞士軍刀工具箱")
            .sheet(item: $activeSheet) { tool in
                switch tool {
                case .reels:
                    ReelsEditorSheet(initialVideos: videos, isEN: isEN) { newLocalId in
                        activeSheet = nil
                        onJumpToCompress?(newLocalId)
                    }
                case .collage: CollageAndColorSheet(selectedItems: vm.selectedItemsList, isEN: isEN)
                case .videoClip:
                    VideoClipSheet(selectedVideos: videos, isEN: isEN) { newLocalId in
                        activeSheet = nil
                        onJumpToCompress?(newLocalId)
                    }
                case .cangjie: CangjieSheet(isEN: isEN)
                case .notes: CodeNotesSheet(isEN: isEN)
                case .audio: AudioExtractSheet(video: videos.first, isEN: isEN)
                case .ocr: OCRScannerSheet(photo: photos.first, isEN: isEN)
                case .qr: QRGeneratorSheet(isEN: isEN)
                }
            }
        }
    }
}

struct ToolCard: View {
    let title: String, icon: String, colors: [Color], disabled: Bool, action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon).font(.title2.bold()).foregroundColor(.white)
                    .frame(width: 42, height: 42)
                    .background(LinearGradient(colors: disabled ? [.gray] : colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .cornerRadius(12)
                Text(title).font(.subheadline.bold()).foregroundColor(disabled ? .secondary : .primary)
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .liquidGlassCard(cornerRadius: 18, interactive: !disabled)
            .opacity(disabled ? 0.55 : 1)
        }
        .buttonStyle(LiquidSpringButtonStyle())
        .disabled(disabled)
    }
}

struct ToolRow: View {
    let title: String, icon: String, color: Color, action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundColor(color).frame(width: 34, height: 34).background(color.opacity(0.15)).cornerRadius(10)
                Text(title).font(.subheadline.bold()).foregroundColor(.primary)
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
            }
            .padding(12)
            .liquidGlassCard(cornerRadius: 16, interactive: true)
        }
        .buttonStyle(LiquidSpringButtonStyle())
    }
}

struct AudioExtractSheet: View {
    let video: MediaItem?, isEN: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var name = "Extracted_Audio"
    @State private var status = ""
    @State private var url: URL?
    var body: some View {
        NavigationStack {
            Form {
                TextField(isEN ? "Filename" : "輸入音訊檔名", text: $name)
                Button(isEN ? "Extract .m4a" : "開始提取無損 .m4a") {
                    guard let v = video else { return }
                    status = isEN ? "Extracting..." : "正在提取..."
                    Task {
                        let res = await MediaToolsEngine.extractAudioM4A(from: v.asset, outputName: name)
                        await MainActor.run { url = res; status = res != nil ? "✅ 已存至檔案 App" : "❌ 失敗" }
                    }
                }
                if !status.isEmpty { Text(status).font(.caption).foregroundColor(.green) }
                if let u = url { ShareLink(item: u) }
            }.navigationTitle(isEN ? "Extract Audio" : "提取純音訊")
            .toolbar { Button(isEN ? "Done" : "完成") { dismiss() } }
        }
    }
}
struct OCRScannerSheet: View {
    let photo: MediaItem?, isEN: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    var body: some View {
        NavigationStack {
            VStack {
                TextEditor(text: $text)
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.primary.opacity(0.08), lineWidth: 1))
                    .padding()
                Button(isEN ? "Copy Text" : "一鍵複製文字") {
                    UIPasteboard.general.string = text
                }
                .buttonStyle(.borderedProminent)
                .padding(.bottom)
            }
            .navigationTitle(isEN ? "Offline OCR" : "離線掃字")
            .toolbar { Button(isEN ? "Done" : "完成") { dismiss() } }
            .onAppear {
                guard let p = photo else { return }
                Task {
                    if let img = await CollageAndColorEngine.loadImages(from: [p]).first {
                        let res = await MediaToolsEngine.recognizeText(from: img)
                        await MainActor.run { text = res.isEmpty ? "（未偵測到文字）" : res }
                    }
                }
            }
        }
    }
}

struct QRGeneratorSheet: View {
    let isEN: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var input = "MyPhotoCompressor"
    var body: some View {
        NavigationStack {
            Form {
                TextField(isEN ? "URL or Text" : "輸入網址或文字", text: $input)
                if let img = MediaToolsEngine.generateQRCode(from: input) {
                    HStack { Spacer(); Image(uiImage: img).interpolation(.none).resizable().frame(width: 180, height: 180); Spacer() }
                    Button(isEN ? "Save to Photos" : "儲存至相片 App") {
                        PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.creationRequestForAsset(from: img) }
                    }
                }
            }
            .navigationTitle("QR Code")
            .toolbar { Button(isEN ? "Done" : "完成") { dismiss() } }
        }
    }
}
