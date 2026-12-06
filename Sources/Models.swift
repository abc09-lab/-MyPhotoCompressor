import Foundation
import Photos

struct AlbumOption: Identifiable, Hashable {
    let id: String
    let title: String
    let count: Int
    let assetIDs: Set<String>
}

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
        case camera = "由我拍攝 (相機)"
        case selfie = "自拍"
        case livePhoto = "原況相片"
        case portrait = "人像"
        case panorama = "全景畫面"
        case screenshot = "螢幕截圖"
        case screenRecording = "螢幕錄影"
        case webOrSaved = "最近儲存 / 網圖 / 輸入"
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
