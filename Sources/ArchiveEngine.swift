import Foundation
import Photos
import SWCompression
import ZIPFoundation

enum ArchiveEngine {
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

        if ext == "zip" {
            try FileManager.default.unzipItem(at: fileURL, to: targetDir)
            let items = (try? FileManager.default.subpathsOfDirectory(atPath: targetDir.path)) ?? []
            return (targetDir.lastPathComponent, items.count)
        }

        let data = try Data(contentsOf: fileURL)
        var count = 0
        if ext == "7z" {
            for entry in try SevenZipContainer.open(container: data) where entry.info.type != .directory {
                let outURL = targetDir.appendingPathComponent(entry.info.name)
                try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                if let fileData = entry.data { try fileData.write(to: outURL); count += 1 }
            }
        } else if ["tar", "gz", "tgz", "bz2", "xz"].contains(ext) {
            let tarData: Data = (ext == "gz" || ext == "tgz") ? try GzipArchive.unarchive(archive: data) :
                (ext == "bz2" ? try BZip2.decompress(data: data) : (ext == "xz" ? try XZArchive.unarchive(archive: data) : data))
            for entry in try TarContainer.open(container: tarData) where entry.info.type != .directory {
                let outURL = targetDir.appendingPathComponent(entry.info.name)
                try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                if let fileData = entry.data { try fileData.write(to: outURL); count += 1 }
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
        for item in items {
            if let (data, filename) = await fetchRawResource(for: item.asset) {
                try? archive.addEntry(with: filename, type: .file, uncompressedSize: Int64(data.count), provider: { pos, size in
                    let start = Int(pos), end = min(data.count, start + size)
                    return data.subdata(in: start..<end)
                })
                addedCount += 1
            }
        }
        return addedCount > 0 ? outURL : nil
    }

    private static func fetchRawResource(for asset: PHAsset) async -> (Data, String)? {
        let resources = PHAssetResource.assetResources(for: asset)
        guard let res = resources.first else { return nil }
        let opts = PHAssetResourceRequestOptions(); opts.isNetworkAccessAllowed = true
        return await withCheckedContinuation { cont in
            var buffer = Data()
            PHAssetResourceManager.default().requestData(for: res, options: opts, dataReceivedHandler: { buffer.append($0) }) { err in
                cont.resume(returning: err == nil ? (buffer, res.originalFilename) : nil)
            }
        }
    }
}
