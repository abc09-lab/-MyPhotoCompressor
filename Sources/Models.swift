import Foundation
import Photos

struct MediaItem: Identifiable, Hashable {
    let id: String
    let asset: PHAsset
    let filename: String
    let fileSize: Int64
    let creationDate: Date
    let isVideo: Bool
    let formatExtension: String
    let sourceCategory: SourceCategory

    enum SourceCategory: String, CaseIterable, Identifiable {
        case all = "全部來源"
        case camera = "相機拍攝"
        case webOrSaved = "Safari / 網圖 / 儲存"
        case screenshot = "螢幕截圖"
        var id: String { rawValue }
    }
}

enum SortField: String, CaseIterable {
    case fileSize = "檔案大細"
    case date = "建立日期"
}

enum SortOrder: String, CaseIterable {
    case descending = "由大到小 / 新到舊"
    case ascending = "由小到大 / 舊到新"
}

enum MediaTypeFilter: String, CaseIterable {
    case all = "全部"
    case photo = "僅相片"
    case video = "僅影片"
}

enum VideoPresetOption: String, CaseIterable {
    case p1080 = "1080p 高清 (推薦)"
    case p720 = "720p 省空間"
    case medium = "中等畫質 (保持原解像度)"
}
