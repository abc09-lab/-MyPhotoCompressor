import Foundation
import Photos

enum FilesExportHelper {
    private final class ResumeGuard: @unchecked Sendable {
        private let lock = NSLock()
        private var hasResumed = false

        func tryConsume() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            guard !hasResumed else { return false }
            hasResumed = true
            return true
        }
    }

    static func exportOriginalToFilesApp(asset: PHAsset) async -> Bool {
        guard let docsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return false }
        let backupDir = docsURL.appendingPathComponent("Originals_Backup", isDirectory: true)
        try? FileManager.default.createDirectory(at: backupDir, withIntermediateDirectories: true)

        let resources = PHAssetResource.assetResources(for: asset)
        guard let mainRes = resources.first(where: { $0.type == .fullSizePhoto || $0.type == .fullSizeVideo })
                ?? resources.first(where: { $0.type == .photo || $0.type == .video })
                ?? resources.first else { return false }

        let origName = mainRes.originalFilename
        var destURL = backupDir.appendingPathComponent(origName)

        // 若檔案名重複則自動加時間戳避免覆蓋
        if FileManager.default.fileExists(atPath: destURL.path) {
            let base = (origName as NSString).deletingPathExtension
            let ext = (origName as NSString).pathExtension
            destURL = backupDir.appendingPathComponent("\(base)_\(Int(Date().timeIntervalSince1970)).\(ext)")
        }

        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = true

        let resumeGuard = ResumeGuard()
        let written: Bool = await withCheckedContinuation { cont in
            PHAssetResourceManager.default().writeData(for: mainRes, toFile: destURL, options: options) { error in
                guard resumeGuard.tryConsume() else { return }
                cont.resume(returning: error == nil)
            }
        }

        // 強制寫入原本的建立日期至檔案屬性
        if written, let cDate = asset.creationDate {
            try? FileManager.default.setAttributes([.creationDate: cDate, .modificationDate: cDate], ofItemAtPath: destURL.path)
        }
        return written
    }
}
