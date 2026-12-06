import SwiftUI

struct GuideAndUpdateSheet: View {
    @Environment(\.dismiss) var dismiss
    @Environment(\.openURL) var openURL
    @State private var latestStatus = "點擊下方按鈕檢查最新雲端打包狀態"
    @State private var latestRunURL: URL? = URL(string: "https://github.com")
    @State private var isChecking = false

    var body: some View {
        NavigationView {
            List {
                Section(header: Text("🔄 檢查更新與下載最新 IPA")) {
                    Text(latestStatus).font(.subheadline)
                    Button {
                        checkGitHubActions()
                    } label: {
                        HStack {
                            Label("檢查 GitHub 最新打包狀態", systemImage: "arrow.triangle.2.circlepath")
                            if isChecking { Spacer(); ProgressView() }
                        }
                    }
                    if let url = latestRunURL {
                        Button {
                            openURL(url)
                        } label: {
                            Label("前往 GitHub 下載最新 .ipa 壓縮包", systemImage: "arrow.down.circle.fill")
                                .foregroundColor(.blue).bold()
                        }
                    }
                    Text("下載提示：點入最新綠色剔號任務 ➔ 拉到最底 Artifacts ➔ 下載 MyPhotoCompressor-IPA.zip ➔ 於「檔案」App 解壓縮 ➔ 匯入 LiveContainer / SideStore 覆蓋安裝即可。")
                        .font(.caption).foregroundColor(.secondary)
                }

                Section(header: Text("📖 推薦設定與邏輯說明")) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("• 相片設定（推薦 75% 品質 + 100% 尺寸）").bold()
                        Text("保留原始長闊像素，僅消除多餘色彩冗餘，手機放大睇極清晰但容量減走 60%-75%。").font(.caption).foregroundColor(.secondary)
                        Text("• 輸出格式（保持原格式 / JPEG / HEIF）").bold()
                        Text("選「保持原本格式」會自動按原圖格式壓縮；選「HEIF」體積比 JPEG 再細 30%；選「JPEG」兼容性最高。").font(.caption).foregroundColor(.secondary)
                        Text("• 影片畫質（推薦 1080p + HEVC 編碼）").bold()
                        Text("具備防放大保護：4K 影片會縮至 1080p；若原片低於 1080p（如 720p），則自動保持原解像度壓縮碼率，絕不強行拉大。").font(.caption).foregroundColor(.secondary)
                    }.padding(.vertical, 4)
                }

                Section(header: Text("👆 手勢操作教學")) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("• 普通模式：輕點單選 / 長按 0.25 秒全螢幕睇大圖及播片（支援兩指縮放、左右滑動及單張直刪）。").font(.caption)
                        Text("• 滑動多選模式：開啟右上角「滑動多選」後，手指橫掃或上下掃即可連續選取（反方向掃自動取消），拖至螢幕最頂或最底邊緣會自動捲動列表。").font(.caption)
                    }.padding(.vertical, 4)
                }
            }
            .navigationTitle("使用教學與更新")
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("完成") { dismiss() } } }
        }
    }

    private func checkGitHubActions() {
        isChecking = true
        guard let apiURL = URL(string: "https://github.com") else { return }
        URLSession.shared.dataTask(with: apiURL) { data, _, _ in
            DispatchQueue.main.async {
                isChecking = false
                guard let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let runs = json["workflow_runs"] as? [[String: Any]],
                      let first = runs.first else {
                    latestStatus = "無法自動讀取（若為私人倉庫請直接點下方前往網頁）"
                    return
                }
                let status = first["conclusion"] as? String ?? (first["status"] as? String ?? "未知")
                let dateStr = (first["created_at"] as? String ?? "").replacingOccurrences(of: "T", with: " ").replacingOccurrences(of: "Z", with: "")
                if let htmlStr = first["html_url"] as? String, let u = URL(string: htmlStr) { latestRunURL = u }
                latestStatus = status == "success" ? "✅ 最新版本已編譯成功（\(dateStr)）" : "⏳ 狀態：\(status)（\(dateStr)）"
            }
        }.resume()
    }
}
