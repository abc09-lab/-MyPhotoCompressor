import Foundation

enum AppLang: String, CaseIterable {
    case zh = "繁中"
    case en = "EN"
}

struct L10n {
    let lang: AppLang
    var isEN: Bool { lang == .en }

    var appTitle: String { isEN ? "Lossless Date Compressor" : "全能無損日期壓縮" }
    var sec1Title: String { isEN ? "1. Select Photos & Videos" : "1. 篩選及選取相片 / 影片" }
    var openBrowser: String { isEN ? "Open Smart Browser (Size/Album/Filter)" : "開啟高級篩選相簿（相簿/分類/大細）" }
    func selectedCount(_ n: Int) -> String { isEN ? "Selected \(n) items" : "已選取 \(n) 個項目" }
    var selectedSizeLabel: String { isEN ? "Selected Size:" : "已選容量：" }
    var clearSelection: String { isEN ? "Clear Selection" : "清空已選項目" }

    var sec2Title: String { isEN ? "2. Photo Settings (Date & GPS Locked)" : "2. 相片壓縮設定（鎖死原日期與 GPS）" }
    var outputFormat: String { isEN ? "Output Format" : "輸出格式" }
    func photoQuality(_ q: Int) -> String { isEN ? "Photo Quality: \(q)% (Rec: 75%)" : "相片品質：\(q)%（推薦 75%）" }
    func photoScale(_ s: Int) -> String { isEN ? "Photo Scale: \(s)% (Rec: 100%)" : "相片尺寸：\(s)%（推薦 100%）" }

    var sec3Title: String { isEN ? "3. Video Settings (Anti-Upscale)" : "3. 影片壓縮設定（自動防放大保護）" }
    var maxRes: String { isEN ? "Max Resolution" : "最高解像度" }
    var videoCodec: String { isEN ? "Video Codec" : "影片編碼" }

    var sec4Title: String { isEN ? "4. Cleanup & Run" : "4. 清理與執行" }
    var deleteOrigToggle: String { isEN ? "Auto-delete originals after saving" : "壓縮成功後自動刪除原檔" }
    var processingBtn: String { isEN ? "Compressing..." : "正在批量壓縮中..." }
    func startBtn(_ n: Int) -> String { isEN ? "Start Batch Compress (\(n))" : "開始批量壓縮 (\(n))" }
    func savedTotal(_ s: String) -> String { isEN ? "Total Saved: \(s)" : "本次節省空間：\(s)" }
    var guideBtn: String { isEN ? "Guide/Update" : "教學/更新" }
}
