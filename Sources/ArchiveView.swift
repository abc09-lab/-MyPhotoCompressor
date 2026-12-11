import SwiftUI
import UniformTypeIdentifiers

struct ArchiveCenterView: View {
    let selectedItems: [MediaItem]
    let isEN: Bool
    var showDoneButton: Bool = false
    @Environment(\.dismiss) private var dismiss

    @State private var showFileImporter = false
    @State private var statusText = "支援解壓 .zip / .7z / .tar / .gz / .bz2 / .xz"
    @State private var zipFileName = "Photos_Backup"
    @State private var isWorking = false
    @State private var shareURL: URL?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // 1. 解壓縮卡片
                    VStack(alignment: .leading, spacing: 12) {
                        Text(isEN ? "1. Extract Archive to Files App" : "1. 匯入並解壓縮檔案（自動存至檔案 App）")
                            .font(.headline)
                        Button {
                            showFileImporter = true
                        } label: {
                            HStack {
                                Image(systemName: "doc.zipper").font(.title3)
                                Text(isEN ? "Select Archive (.zip / .7z / .tar / .gz)" : "從「檔案」App 揀選壓縮包解壓")
                                    .font(.subheadline.bold())
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption)
                            }
                            .padding()
                            .frame(maxWidth: .infinity)
                            .background(Color.accentColor.opacity(0.14))
                            .foregroundColor(.accentColor)
                            .cornerRadius(14)
                        }
                        .buttonStyle(LiquidSpringButtonStyle())
                        .disabled(isWorking)

                        Text(statusText)
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                    .padding(16)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.primary.opacity(0.08), lineWidth: 1))
                    // 2. 無損打包 ZIP 卡片
                    VStack(alignment: .leading, spacing: 12) {
                        Text(isEN ? "2. Pack Selected Photos/Videos to ZIP" : "2. 將已選相片/影片無損打包成 ZIP")
                            .font(.headline)
                        TextField(isEN ? "ZIP Filename" : "輸入 ZIP 檔案名稱", text: $zipFileName)
                            .textFieldStyle(.roundedBorder)
                        Button {
                            packSelected()
                        } label: {
                            HStack {
                                Image(systemName: "archivebox.fill")
                                Text(isEN ? "Pack \(selectedItems.count) Items to ZIP" : "打包已選 \(selectedItems.count) 個項目成 ZIP")
                                    .font(.subheadline.bold())
                                if isWorking { Spacer(); ProgressView().tint(.white) }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(selectedItems.isEmpty ? Color.gray.opacity(0.4) : Color.accentColor)
                            .foregroundColor(.white)
                            .cornerRadius(14)
                        }
                        .buttonStyle(LiquidSpringButtonStyle())
                        .disabled(selectedItems.isEmpty || isWorking)

                        if let url = shareURL {
                            ShareLink(item: url) {
                                HStack {
                                    Image(systemName: "square.and.arrow.up")
                                    Text(isEN ? "Share / AirDrop ZIP" : "立即分享 / AirDrop 該 ZIP 檔")
                                        .font(.subheadline.bold())
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Color.green.opacity(0.15))
                                .foregroundColor(.green)
                                .cornerRadius(14)
                            }
                            .buttonStyle(LiquidSpringButtonStyle())
                        }
                    }
                    .padding(16)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.primary.opacity(0.08), lineWidth: 1))
                }
                .padding()
            }
            .liquidAmbientBackground()
            .navigationTitle(isEN ? "Archive" : "解壓與打包")
            .toolbar {
                if showDoneButton {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(isEN ? "Done" : "完成") { dismiss() }
                    }
                }
            }
            .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.archive, .zip, .gzip, .bz2, .data], allowsMultipleSelection: false) { result in
                if case .success(let urls) = result, let url = urls.first {
                    extractFile(url)
                }
            }
        }
    }

    private func extractFile(_ url: URL) {
        isWorking = true
        statusText = isEN ? "Extracting..." : "正在解壓縮中..."
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let res = try ArchiveEngine.extractArchive(from: url)
                DispatchQueue.main.async {
                    statusText = isEN ? "✅ Extracted \(res.fileCount) files to Files App -> \(res.folderName)" : "✅ 成功解壓 \(res.fileCount) 個檔案至「檔案」App ➔ \(res.folderName)"
                    isWorking = false
                }
            } catch {
                DispatchQueue.main.async {
                    statusText = "❌ \(error.localizedDescription)"
                    isWorking = false
                }
            }
        }
    }

    private func packSelected() {
        isWorking = true
        statusText = isEN ? "Packing..." : "正在打包原始檔案..."
        let cleanName = zipFileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Archive" : zipFileName
        Task {
            let url = await ArchiveEngine.packAssetsToZip(items: selectedItems, zipName: cleanName)
            await MainActor.run {
                shareURL = url
                statusText = url != nil ? (isEN ? "✅ Saved \(cleanName).zip to Files App" : "✅ 已打包並儲存 \(cleanName).zip 至「檔案」App") : "❌ 打包失敗"
                isWorking = false
            }
        }
    }
}
