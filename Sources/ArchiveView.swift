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
    private var auroraSecondary: Color { AppThemeTokens.auroraSecondary(for: scheme) }
    private var signalSuccess: Color { AppThemeTokens.signalSuccess(for: scheme) }
    private var signalDestructive: Color { AppThemeTokens.signalDestructive(for: scheme) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    extractSectionCard
                    packSectionCard
                }
                .padding()
                .padding(.bottom, 24)
            }
            .liquidAmbientBackground()
            .navigationTitle(isEN ? "Archive" : "解壓與打包")
            .toolbar {
                if showDoneButton {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(isEN ? "Done" : "完成") { dismiss() }
                            .bold()
                            .tint(brandAccent)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.archive, .zip, .gzip, .bz2, .data],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    extractFile(url)
                }
            }
        }
    }

    private var extractSectionCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "arrow.up.bin.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(brandAccent)
                    .frame(width: 32, height: 32)
                    .background(brandAccent.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                Text(isEN ? "Extract Archive to Files" : "匯入並解壓縮檔案")
                    .font(.headline)
            }

            Button { showFileImporter = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "doc.zipper").font(.title3)
                    Text(isEN ? "Select Archive from Files App" : "從「檔案」App 揀選壓縮包解壓")
                        .font(.subheadline.bold())
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption.bold())
                }
                .padding(14)
                .frame(maxWidth: .infinity)
                .background(brandAccent.opacity(0.15), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .foregroundStyle(brandAccent)
            }
            .buttonStyle(LiquidSpringButtonStyle())
            .disabled(isWorking)

            statusFeedbackView
        }
        .padding(16)
        .liquidGlassCard(cornerRadius: 20, interactive: false)
    }

    private var packSectionCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "archivebox.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(auroraSecondary)
                    .frame(width: 32, height: 32)
                    .background(auroraSecondary.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                Text(isEN ? "Pack Selected Media to ZIP" : "無損打包已選項目成 ZIP")
                    .font(.headline)
            }

            HStack(spacing: 8) {
                Image(systemName: "pencil.line")
                    .foregroundStyle(.secondary)
                TextField(isEN ? "ZIP Filename" : "輸入 ZIP 檔案名稱", text: $zipFileName)
                    .font(.subheadline)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Text(".zip")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            Button(action: packSelected) {
                HStack(spacing: 8) {
                    Image(systemName: "archivebox.fill")
                    Text(isEN ? "Pack \(selectedItems.count) Items to ZIP" : "打包已選 \(selectedItems.count) 個項目成 ZIP")
                        .font(.subheadline.bold())
                        .monospacedDigit()
                    if isWorking { Spacer(); ProgressView().tint(.white) }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(selectedItems.isEmpty ? Color.secondary.opacity(0.26) : brandAccent)
                .foregroundStyle(selectedItems.isEmpty ? Color.secondary : Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(LiquidSpringButtonStyle())
            .disabled(selectedItems.isEmpty || isWorking)

            if let url = shareURL {
                ShareLink(item: url) {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.arrow.up")
                        Text(isEN ? "Share / AirDrop ZIP" : "立即分享 / AirDrop 該 ZIP 檔")
                            .font(.subheadline.bold())
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(signalSuccess.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .foregroundStyle(signalSuccess)
                }
                .buttonStyle(LiquidSpringButtonStyle())
            }
        }
        .padding(16)
        .liquidGlassCard(cornerRadius: 20, interactive: false)
    }

    @ViewBuilder
    private var statusFeedbackView: some View {
        let defaultHint = isEN
            ? "Supports .zip / .7z / .tar / .gz / .bz2 / .xz · Auto-saved to Files App"
            : "支援解壓 .zip / .7z / .tar / .gz / .bz2 / .xz（自動存至檔案 App）"
        if statusText.isEmpty {
            Text(defaultHint)
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else if let ok = statusSuccess {
            Label(statusText, systemImage: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.footnote.bold())
                .foregroundStyle(ok ? signalSuccess : signalDestructive)
        } else {
            Text(statusText)
                .font(.footnote)
                .foregroundStyle(.secondary)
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
