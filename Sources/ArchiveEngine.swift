import Foundation
import Photos
import SWCompression
import ZIPFoundation

enum ArchiveEngine {
    private static let maxInMemoryArchiveSize: Int64 = 450 * 1024 * 1024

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

    static func extractArchive(from fileURL: URL) throws -> (folderName: String, fileCount: Int) {
        let access = fileURL.startAccessingSecurityScopedResource()
        defer { if access { fileURL.stopAccessingSecurityScopedResource() } }

        let ext = fileURL.pathExtension.lowercased()
        let baseName = fileURL.deletingPathExtension().lastPathComponent

        guard let docsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            throw NSError(domain: "Archive", code: 1, userInfo: [NSLocalizedDescriptionKey: "無法存取文件目錄"])
        }
        let targetDir = docsURL.appendingPathComponent("Extracted_\(baseName)", isDirectory: true)
        try FileManager.default.createDirectory(at: targetDir, withIntermediateDirectories: true)
        let sandboxPrefix = targetDir.standardizedFileURL.path + "/"

        if ext == "zip" {
            try FileManager.default.unzipItem(at: fileURL, to: targetDir)
            let items = (try? FileManager.default.subpathsOfDirectory(atPath: targetDir.path)) ?? []
            return (targetDir.lastPathComponent, items.count)
        }

        let fileAttr = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        let fileSize = fileAttr[.size] as? Int64 ?? 0
        if fileSize > maxInMemoryArchiveSize {
            throw NSError(domain: "Archive", code: -100, userInfo: [
                NSLocalizedDescriptionKey: "壓縮包過大(\(ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)))，7z/tar 不支援串流解壓。請改用 ZIP 格式（ZIP 支援串流，無大小限制）。"
            ])
        }

        let data = try Data(contentsOf: fileURL)
        var count = 0

        if ext == "7z" {
            let container = try SevenZipContainer.open(container: data)
            for entry in container where entry.info.type != .directory {
                let entryName = entry.info.name
                guard !entryName.isEmpty else { continue }
                let outURL = targetDir.appendingPathComponent(entryName).standardizedFileURL
                guard outURL.path.hasPrefix(sandboxPrefix) else {
                    throw NSError(domain: "Archive", code: -200, userInfo: [NSLocalizedDescriptionKey: "檢測到惡意跳脫路徑，已攔截解壓"])
                }
                try autoreleasepool {
                    try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                    if let fileData = entry.data {
                        try fileData.write(to: outURL)
                        count += 1
                    }
                }
            }
        } else if ["tar", "gz", "tgz", "bz2", "xz"].contains(ext) {
            let tarData: Data
            switch ext {
            case "gz", "tgz": tarData = try GzipArchive.unarchive(archive: data)
            case "bz2": tarData = try BZip2.decompress(data: data)
            case "xz": tarData = try XZArchive.unarchive(archive: data)
            default: tarData = data
            }
            let tarContainer = try TarContainer.open(container: tarData)
            for entry in tarContainer where entry.info.type != .directory {
                let entryName = entry.info.name
                guard !entryName.isEmpty else { continue }
                let outURL = targetDir.appendingPathComponent(entryName).standardizedFileURL
                guard outURL.path.hasPrefix(sandboxPrefix) else {
                    throw NSError(domain: "Archive", code: -200, userInfo: [NSLocalizedDescriptionKey: "檢測到惡意跳脫路徑，已攔截解壓"])
                }
                try autoreleasepool {
                    try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                    if let fileData = entry.data {
                        try fileData.write(to: outURL)
                        count += 1
                    }
                }
            }
        } else {
            throw NSError(domain: "Archive", code: 2, userInfo: [NSLocalizedDescriptionKey: "暫不支援 .\(ext) 格式"])
        }
        return (targetDir.lastPathComponent, count)
    }

    static func packAssetsToZip(items: [MediaItem], zipName: String) async -> URL? {
        guard let docsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        let outURL = docsURL.appendingPathComponent("\(zipName).zip")
        try? FileManager.default.removeItem(at: outURL)
        guard let archive = try? Archive(url: outURL, accessMode: .create) else { return nil }

        var addedCount = 0
        var usedNames: Set<String> = []
        for item in items {
            guard let (tempFile, origName) = await writeAssetToTempFile(asset: item.asset) else { continue }
            defer { try? FileManager.default.removeItem(at: tempFile) }
            let cleanEntryName = uniqueEntryName(origName, used: &usedNames)
            do {
                try archive.addEntry(with: cleanEntryName, fileURL: tempFile)
                addedCount += 1
            } catch {
                continue
            }
        }
        return addedCount > 0 ? outURL : nil
    }

    private static func uniqueEntryName(_ raw: String, used: inout Set<String>) -> String {
        if !used.contains(raw) {
            used.insert(raw)
            return raw
        }
        let url = URL(fileURLWithPath: raw)
        let base = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension
        var idx = 1
        while true {
            let candidate = ext.isEmpty ? "\(base)_\(idx)" : "\(base)_\(idx).\(ext)"
            if !used.contains(candidate) {
                used.insert(candidate)
                return candidate
            }
            idx += 1
        }
    }

    private static func writeAssetToTempFile(asset: PHAsset) async -> (URL, String)? {
        let resources = PHAssetResource.assetResources(for: asset)
        guard let res = resources.first else { return nil }
        let opts = PHAssetResourceRequestOptions()
        opts.isNetworkAccessAllowed = true
        let origName = res.originalFilename.isEmpty ? "media.dat" : res.originalFilename
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "_" + origName)
        let resumeGuard = ResumeGuard()
        return await withCheckedContinuation { cont in
            PHAssetResourceManager.default().writeData(for: res, toFile: tempURL, options: opts) { err in
                guard resumeGuard.tryConsume() else { return }
                if err != nil {
                    try? FileManager.default.removeItem(at: tempURL)
                    cont.resume(returning: nil)
                } else {
                    cont.resume(returning: (tempURL, origName))
                }
            }
        }
    }
}
