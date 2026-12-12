import SwiftUI
import Photos

struct ToolboxTabView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var vm: AppViewModel
    let isEN: Bool
    var onJumpToCompress: ((String) -> Void)? = nil

    private var brandAccent: Color { AppThemeTokens.brandAccent(for: scheme) }

    @State private var showPicker = false
    @State private var pickerTitle = ""
    @State private var pickerMediaType: PickerMediaFilter = .all
    @State private var pickerMaxCount = 10
    @State private var pendingTool: ToolType? = nil
    @State private var pendingItems: [MediaItem] = []

    @State private var activeTool: ToolType? = nil
    @State private var showCangjie = false
    @State private var showCodeNotes = false

    enum ToolType: String, Identifiable {
        case clip, reels, collage, audio, ocr, qr
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // 頂部導引橫幅：改用系統分組底板 + 細膩描邊，凸顯主色標籤
                    HStack(spacing: 12) {
                        Image(systemName: "wand.and.stars")
                            .font(.title2)
                            .foregroundColor(brandAccent)
                            .frame(width: 44, height: 44)
                            .background(brandAccent.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        
                        VStack(alignment: .leading, spacing: 3) {
                            Text(isEN ? "Select a tool directly, then pick media" : "直接點擊功能，即刻挑選媒體處理")
                                .font(.subheadline.bold())
                            Text(isEN ? "Supports video jump to compressor after export" : "剪片及 Reels 匯出後支援一鍵跳轉壓縮")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                    }
                    .padding(14)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color.primary.opacity(0.06), lineWidth: 1)
                    )

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ToolCard(
                            title: isEN ? "Video Studio" : "仿剪映剪片",
                            subtitle: isEN ? "Multi-track, text, audio" : "多軌時間軸、字幕、音效",
                            icon: "film.stack",
                            color: brandAccent
                        ) { launchPicker(tool: .clip, title: "揀選影片進入剪片工作台", type: .videos, max: 15) }

                        ToolCard(
                            title: isEN ? "Reels 9:16" : "Reels 快速模式",
                            subtitle: isEN ? "Vertical auto-fit & sticker" : "直度自動適配、貼圖配樂",
                            icon: "rectangle.portrait.on.rectangle.portrait.angled",
                            color: .pink
                        ) { launchPicker(tool: .reels, title: "揀選影片製作 9:16 Reels", type: .videos, max: 10) }

                        ToolCard(
                            title: isEN ? "Collage & Filters" : "拼圖 / IG 濾鏡",
                            subtitle: isEN ? "Grid, 9-cut, PDF & color" : "九宮格切圖、復古濾鏡、PDF",
                            icon: "square.grid.2x2.fill",
                            color: .purple
                        ) { launchPicker(tool: .collage, title: "揀選相片進入拼圖修色", type: .images, max: 15) }

                        ToolCard(
                            title: isEN ? "Cangjie 5" : "倉頡五代學習",
                            subtitle: isEN ? "Stroke SVG, lookup & quiz" : "筆劃動畫、拆碼查詢、測驗",
                            icon: "character.book.closed.fill.zh",
                            color: .orange
                        ) { showCangjie = true }
                    }

                    VStack(spacing: 10) {
                        ToolRow(title: isEN ? "Extract Audio (M4A)" : "提取影片音軌 (M4A)", subtitle: isEN ? "Save lossless audio to Files" : "無損抽離背景音樂存至檔案", icon: "waveform", color: .teal) {
                            launchPicker(tool: .audio, title: "揀選影片提取音軌", type: .videos, max: 1)
                        }
                        ToolRow(title: isEN ? "Offline OCR Text" : "離線 OCR 掃描文字", subtitle: isEN ? "Recognize Chinese & English" : "本機識別繁簡英圖片文字", icon: "text.viewfinder", color: .indigo) {
                            launchPicker(tool: .ocr, title: "揀選圖片識別文字", type: .images, max: 1)
                        }
                        ToolRow(title: isEN ? "QR Code Studio" : "QR Code 生成器", subtitle: isEN ? "Custom color & save to Photos" : "自訂顏色與尺寸並存至相簿", icon: "qrcode", color: .mint) {
                            activeTool = .qr
                        }
                        ToolRow(title: isEN ? "Code & Text Notes" : "代碼與文字筆記本", subtitle: isEN ? "Find/replace & export .swift/.txt" : "支援尋找取代與檔案匯出", icon: "chevron.left.forwardslash.chevron.right", color: .cyan) {
                            showCodeNotes = true
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background {
                if reduceMotion {
                    Color(.systemGroupedBackground).ignoresSafeArea()
                } else {
                    LiquidAmbientBackground()
                }
            }
            .navigationTitle(isEN ? "Toolbox" : "百寶箱")
            .sheet(isPresented: $showPicker, onDismiss: {
                if !pendingItems.isEmpty, let t = pendingTool {
                    activeTool = t
                }
            }) {
                MediaBrowserSheet(
                    title: pickerTitle,
                    mediaFilter: pickerMediaType,
                    maxSelection: pickerMaxCount,
                    isEN: isEN
                ) { items in
                    pendingItems = items
                }
            }
            .fullScreenCover(item: $activeTool) { tool in
                switch tool {
                case .clip:
                    VideoClipSheet(selectedItems: pendingItems, isEN: isEN) { newLocalId in
                        activeTool = nil
                        onJumpToCompress?(newLocalId)
                    }
                case .reels:
                    ReelsEditorSheet(selectedItems: pendingItems, isEN: isEN) { newLocalId in
                        activeTool = nil
                        onJumpToCompress?(newLocalId)
                    }
                case .collage:
                    CollageAndColorSheet(selectedItems: pendingItems, isEN: isEN)
                case .audio:
                    AudioExtractSheet(selectedItems: pendingItems, isEN: isEN)
                case .ocr:
                    OCRScannerSheet(selectedItems: pendingItems, isEN: isEN)
                case .qr:
                    QRGeneratorSheet(isEN: isEN)
                }
            }
            .fullScreenCover(isPresented: $showCangjie) { CangjieSheet(isEN: isEN) }
            .fullScreenCover(isPresented: $showCodeNotes) { CodeNotesSheet(isEN: isEN) }
        }
    }

    private func launchPicker(tool: ToolType, title: String, type: PickerMediaFilter, max: Int) {
        pendingItems = []
        pendingTool = tool
        pickerTitle = title
        pickerMediaType = type
        pickerMaxCount = max
        showPicker = true
    }
}

private struct ToolCard: View {
    let title: String
    let subtitle: String
    let icon: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon)
                    .font(.title2.bold())
                    .foregroundColor(color)
                    .frame(width: 44, height: 44)
                    .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.subheadline.bold()).foregroundColor(.primary)
                    Text(subtitle).font(.caption2).foregroundColor(.secondary).lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.primary.opacity(0.06), lineWidth: 1)
            )
        }
        .buttonStyle(LiquidSpringButtonStyle())
    }
}

private struct ToolRow: View {
    let title: String
    let subtitle: String
    let icon: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.headline)
                    .foregroundColor(color)
                    .frame(width: 40, height: 40)
                    .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.bold()).foregroundColor(.primary)
                    Text(subtitle).font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundColor(.secondary)
            }
            .padding(12)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.primary.opacity(0.06), lineWidth: 1)
            )
        }
        .buttonStyle(LiquidSpringButtonStyle())
    }
}
