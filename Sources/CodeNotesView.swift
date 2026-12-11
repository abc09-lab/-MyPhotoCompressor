import SwiftUI
import UniformTypeIdentifiers

struct CodeNotesSheet: View {
    @Environment(\.dismiss) var dismiss
    let isEN: Bool

    @State private var filename = "Note.txt"
    @State private var content = "// 隨身純文字與代碼筆記本\n"
    @State private var findText = ""
    @State private var replaceText = ""
    @State private var showImporter = false
    @State private var statusText = ""

    private var lineCount: Int { max(1, content.components(separatedBy: "\n").count) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                // 頂部懸浮玻璃工具列
                VStack(spacing: 8) {
                    HStack {
                        TextField("檔名 (.txt / .swift / .md)", text: $filename)
                            .textFieldStyle(.roundedBorder)
                            .font(.caption)
                        Button(isEN ? "Open" : "打開檔案") { showImporter = true }
                            .font(.caption.bold())
                            .buttonStyle(.bordered)
                        Button(isEN ? "Save" : "儲存") { saveToFiles() }
                            .font(.caption.bold())
                            .buttonStyle(.borderedProminent)
                    }

                    HStack {
                        TextField(isEN ? "Find" : "尋找文字", text: $findText)
                            .textFieldStyle(.roundedBorder)
                            .font(.caption)
                        TextField(isEN ? "Replace" : "取代為", text: $replaceText)
                            .textFieldStyle(.roundedBorder)
                            .font(.caption)
                        Button(isEN ? "Replace All" : "全部取代") {
                            if !findText.isEmpty {
                                content = content.replacingOccurrences(of: findText, with: replaceText)
                            }
                        }
                        .font(.caption.bold())
                    }
                }
                .padding(10)
                .liquidGlassCard(cornerRadius: 16, interactive: true)
                .padding(.horizontal, 10)
                .padding(.top, 4)
                // 代碼編輯主區（標準系統材質內容層）
                HStack(alignment: .top, spacing: 0) {
                    ScrollView {
                        VStack(alignment: .trailing, spacing: 0) {
                            ForEach(1...lineCount, id: \.self) { num in
                                Text("\(num)")
                                    .font(.system(size: 13, design: .monospaced))
                                    .foregroundColor(.secondary)
                                    .frame(height: 20)
                            }
                        }
                        .padding(.vertical, 8)
                        .padding(.horizontal, 6)
                    }
                    .frame(width: 38)
                    .background(Color.primary.opacity(0.04))

                    TextEditor(text: $content)
                        .font(.system(size: 14, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                }
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )
                .padding(.horizontal, 10)

                // 底部純文字狀態列
                HStack {
                    Text(isEN ? "Lines: \(lineCount) • Chars: \(content.count)" : "行數：\(lineCount) • 字數：\(content.count)")
                        .font(.caption2.bold())
                        .foregroundColor(.secondary)
                    Spacer()
                    if !statusText.isEmpty {
                        Text(statusText)
                            .font(.caption2.bold())
                            .foregroundColor(.green)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
            }
            .liquidAmbientBackground()
            .navigationTitle(isEN ? "Text & Code Editor" : "純文字與代碼筆記")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isEN ? "Done" : "完成") { dismiss() }
                }
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.plainText, .sourceCode, .json, .data]) { res in
                if case .success(let url) = res { loadFromFile(url) }
            }
        }
    }

    private func saveToFiles() {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let clean = filename.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Note.txt" : filename
        let out = docs.appendingPathComponent(clean)
        try? content.write(to: out, atomically: true, encoding: .utf8)
        statusText = "✅ 已存至檔案 App：\(clean)"
    }

    private func loadFromFile(_ url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        if let txt = try? String(contentsOf: url, encoding: .utf8) {
            content = txt
            filename = url.lastPathComponent
            statusText = "✅ 已載入"
        }
    }
}
