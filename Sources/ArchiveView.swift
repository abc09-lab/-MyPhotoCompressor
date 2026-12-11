import SwiftUI
import UniformTypeIdentifiers

struct ArchiveCenterView: View {
    @Environment(\.colorScheme) private var scheme
    let selectedItems: [MediaItem]
    let isEN: Bool
    var showDoneButton: Bool = false
    @Environment(\.dismiss) private var dismiss

    @State private var showFileImporter = false
    @State private var statusText = ""
    @State private var statusSuccess: Bool? = nil
    @State private var zipFileName = "Photos_Backup"
    @State private var isWorking = false
    @State private var shareURL: URL?

    private var brandAccent: Color { AppThemeTokens.brandAccent(for: scheme) }
    private var signalSuccess: Color { AppThemeTokens.signalSuccess(for: scheme) }
    private var signalDestructive: Color { AppThemeTokens.signalDestructive(for: scheme) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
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
                            .background(brandAccent.opacity(0.14))
                            .foregroundColor(brandAccent)
                            .cornerRadius(14)
                        }
                        .buttonStyle(LiquidSpringButtonStyle())
                        .disabled(isWorking)

                        statusFeedbackView
                    }
                    .padding(16)
                    .liquidGlassCard(cornerRadius: 20, interactive: false)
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
                            .background(selectedItems.isEmpty ? Color.gray.opacity(0.4) : brandAccent)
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
                                .background(signalSuccess.opacity(0.15))
                                .foregroundColor(signalSuccess)
                                .cornerRadius(14)
                            }
                            .buttonStyle(LiquidSpringButtonStyle())
                        }
                    }
                    .padding(16)
                    .liquidGlassCard(cornerRadius: 20, interactive: false)
                }
                .padding()
            }
            .liquidAmbientBackground()
            .navigationTitle(isEN ? "Archive" : "解壓與打包")
            .toolbar {
                if showDoneButton {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(isEN ? "Done" : "完成") { dismiss() }
                            .foregroundColor(brandAccent)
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

    @ViewBuilder
    private var statusFeedbackView: some View {
        let defaultHint = isEN
            ? "Supports .zip / .7z / .tar / .gz / .bz2 / .xz"
            : "支援解壓 .zip / .7z / .tar / .gz / .bz2 / .xz"
        if statusText.isEmpty {
            Text(defaultHint)
                .font(.footnote)
                .foregroundColor(.secondary)
        } else if let ok = statusSuccess {
            Label(statusText, systemImage: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.footnote.bold())
                .foregroundColor(ok ? signalSuccess : signalDestructive)
        } else {
            Text(statusText)
                .font(.footnote)
                .foregroundColor(.secondary)
        }
    }

    private func extractFile(_ url: URL) {
        isWorking = true
        statusSuccess = nil
        statusText = isEN ? "Extracting..." : "正在解壓縮中..."
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let res = try ArchiveEngine.extractArchive(from: url)
                DispatchQueue.main.async {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    statusSuccess = true
                    statusText = isEN
                        ? "Extracted \(res.fileCount) files to Files App -> \(res.folderName)"
                        : "成功解壓 \(res.fileCount) 個檔案至「檔案」App ➔ \(res.folderName)"
                    isWorking = false
                }
            } catch {
                DispatchQueue.main.async {
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                    statusSuccess = false
                    statusText = error.localizedDescription
                    isWorking = false
                }
            }
        }
    }

    private func packSelected() {
        isWorking = true
        statusSuccess = nil
        statusText = isEN ? "Packing..." : "正在打包原始檔案..."
        let cleanName = zipFileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Archive" : zipFileName
        Task {
            let url = await ArchiveEngine.packAssetsToZip(items: selectedItems, zipName: cleanName)
            await MainActor.run {
                shareURL = url
                if url != nil {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    statusSuccess = true
                    statusText = isEN
                        ? "Saved \(cleanName).zip to Files App"
                        : "已打包並儲存 \(cleanName).zip 至「檔案」App"
                } else {
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                    statusSuccess = false
                    statusText = isEN ? "Packing failed" : "打包失敗"
                }
                isWorking = false
            }
        }
    }
}
