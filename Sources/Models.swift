import Foundation
import Photos

struct AlbumOption: Identifiable, Hashable {
    let id: String; let title: String; let count: Int; let assetIDs: Set<String>
}

struct MediaItem: Identifiable, Hashable {
    let id: String; let asset: PHAsset; let filename: String; let fileSize: Int64
    let creationDate: Date; let isVideo: Bool; let isLivePhoto: Bool
    let formatExtension: String; let sourceCategory: SourceCategory

    enum SourceCategory: String, CaseIterable, Identifiable {
        case all = "全部來源", camera = "由我拍攝 (相機)", selfie = "自拍", livePhoto = "原況相片"
        case portrait = "人像", panorama = "全景畫面", screenshot = "螢幕截圖", screenRecording = "螢幕錄影"
        case webOrSaved = "最近儲存 / 網圖 / 輸入"
        var id: String { rawValue }
    }
}

enum SortField: String, CaseIterable { case fileSize = "檔案大細", date = "建立日期" }
enum SortOrder: String, CaseIterable { case descending = "由大到小 / 新到舊", ascending = "由小到大 / 舊到新" }
enum MediaTypeFilter: String, CaseIterable { case all = "全部", photo = "僅相片", video = "僅影片" }

enum MinSizeFilter: String, CaseIterable {
    case all = "不限大細"
    case over2MB = "> 2 MB"
    case over5MB = "> 5 MB"
    case over20MB = "> 20 MB"
    case over100MB = "> 100 MB"

    var minBytes: Int64 {
        switch self {
        case .all: return 0
        case .over2MB: return 2 * 1024 * 1024
        case .over5MB: return 5 * 1024 * 1024
        case .over20MB: return 20 * 1024 * 1024
        case .over100MB: return 100 * 1024 * 1024
        }
    }
}

enum OriginalActionMode: String, CaseIterable {
    case keepInPhotos = "保留原檔於相片 App"
    case moveToFiles = "搬移原檔至「檔案」App 並從相簿移除"
    case deleteDirect = "直接刪除原檔 (移入最近刪除)"
}

enum PhotoOutputFormat: String, CaseIterable {
    case original = "保持原本格式"
    case jpeg = "JPEG (推薦 • 兼容性高)"
    case heif = "HEIF / HEIC (體積最細)"
}

enum VideoCodecOption: String, CaseIterable {
    case hevc = "HEVC / H.265 (推薦 • 體積細)"
    case h264 = "H.264 / MP4 (兼容舊裝置)"
}

enum VideoResolutionOption: String, CaseIterable {
    case original = "保持原解像度 (配合自訂碼率)"
    case p4320 = "8K (4320p)", p2160 = "4K (2160p)", p1440 = "2K (1440p)"
    case p1080 = "1080p 高清 (推薦)", p720 = "720p (省空間)", p480 = "480p (標清)"
    case p360 = "360p (極小)", p240 = "240p (超小)", p144 = "144p (極限壓縮)"

    var maxLongSide: CGFloat {
        switch self {
        case .original: return 99999
        case .p4320: return 7680; case .p2160: return 3840; case .p1440: return 2560
        case .p1080: return 1920; case .p720: return 1280; case .p480: return 854
        case .p360: return 640; case .p240: return 426; case .p144: return 256
        }
    }
}
