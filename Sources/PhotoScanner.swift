import Foundation
import Photos

enum PhotoScanner {
    static func fetchAlbums() -> [AlbumOption] {
        var loadedAlbums: [AlbumOption] = []
        let smartSubtypes: [PHAssetCollectionSubtype] = [
            .smartAlbumFavorites, .smartAlbumSelfPortraits, .smartAlbumLivePhotos,
            .smartAlbumDepthEffect, .smartAlbumPanoramas, .smartAlbumScreenshots,
            .smartAlbumSlomoVideos, .smartAlbumTimelapses, .smartAlbumRecentlyAdded, .smartAlbumAnimated
        ]
        for sub in smartSubtypes {
            let cols = PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: sub, options: nil)
            cols.enumerateObjects { col, _, _ in
                let assets = PHAsset.fetchAssets(in: col, options: nil)
                if assets.count > 0 {
                    var ids = Set<String>(); assets.enumerateObjects { a, _, _ in ids.insert(a.localIdentifier) }
                    loadedAlbums.append(AlbumOption(id: col.localIdentifier, title: col.localizedTitle ?? "智慧相簿", count: assets.count, assetIDs: ids))
                }
            }
        }
        let userCols = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
        userCols.enumerateObjects { col, _, _ in
            let assets = PHAsset.fetchAssets(in: col, options: nil)
            if assets.count > 0 {
                var ids = Set<String>(); assets.enumerateObjects { a, _, _ in ids.insert(a.localIdentifier) }
                loadedAlbums.append(AlbumOption(id: col.localIdentifier, title: "📁 \(col.localizedTitle ?? "自訂相簿")", count: assets.count, assetIDs: ids))
            }
        }
        return loadedAlbums
    }

    static func buildFastItems(albums: [AlbumOption]) -> [MediaItem] {
        let selfieIDs = albums.first(where: { $0.title.contains("自拍") || $0.title.lowercased().contains("selfie") })?.assetIDs ?? []
        let recordingIDs = albums.first(where: { $0.title.contains("螢幕錄影") || $0.title.lowercased().contains("screen recording") })?.assetIDs ?? []

        let opts = PHFetchOptions(); opts.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let res = PHAsset.fetchAssets(with: opts)
        var list: [MediaItem] = []; list.reserveCapacity(res.count)

        res.enumerateObjects { asset, _, _ in
            let name = (asset.value(forKey: "filename") as? String) ?? "Unknown"
            let ext = (name as NSString).pathExtension.uppercased()
            let sub = asset.mediaSubtypes
            let isLive = sub.contains(.photoLive)
            let cat: MediaItem.SourceCategory = sub.contains(.photoScreenshot) ? .screenshot :
                (recordingIDs.contains(asset.localIdentifier) ? .screenRecording :
                (selfieIDs.contains(asset.localIdentifier) ? .selfie :
                (isLive ? .livePhoto : (sub.contains(.photoDepthEffect) ? .portrait :
                (sub.contains(.photoPanorama) ? .panorama :
                ((name.hasPrefix("IMG_") || name.hasPrefix("VID_")) && !["PNG", "WEBP", "GIF"].contains(ext) ? .camera : .webOrSaved))))))

            list.append(MediaItem(id: asset.localIdentifier, asset: asset, filename: name, fileSize: 0, creationDate: asset.creationDate ?? .distantPast, isVideo: asset.mediaType == .video, isLivePhoto: isLive, formatExtension: ext, sourceCategory: cat))
        }
        return list
    }
}
