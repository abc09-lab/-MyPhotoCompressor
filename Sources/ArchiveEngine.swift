import Foundation
import Photos
import SWCompression

enum ArchiveEngine {
    static func extractArchive(from fileURL: URL) throws -> (folderName: String, fileCount: Int) {
        let access = fileURL.startAccessingSecurityScopedResource()
        defer { if access { fileURL.stopAccessingSecurityScopedResource() } }

        let data = try Data(contentsOf: fileURL)
        let ext = fileURL.pathExtension.lowercased()
        let baseName = fileURL.deletingPathExtension().lastPathComponent

        guard let docsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            throw NSError(domain: "Archive", code: 1, userInfo: [NSLocalizedDescriptionKey: "無法存取文件目錄"])
        }
        let targetDir = docsURL.appendingPathComponent("Extracted_\(baseName)", isDirectory: true)
        try FileManager.default.createDirectory(at: targetDir, withIntermediateDirectories: true)

        var count = 0
        if ext == "zip" {
            let entries = try ZipContainer.open(container: data)
            for entry in entries {
                if entry.info.type == .directory { continue }
                let outURL = targetDir.appendingPathComponent(entry.info.name)
                try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                if let fileData = entry.data { try fileData.write(to: outURL); count += 1 }
            }
        } else if ext == "7z" {
            let entries = try SevenZipContainer.open(container: data)
            for entry in entries {
                if entry.info.type == .directory { continue }
                let outURL = targetDir.appendingPathComponent(entry.info.name)
                try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                if let fileData = entry.data { try fileData.write(to: outURL); count += 1 }
            }
        } else if ext == "tar" || ext == "gz" || ext == "tgz" || ext == "bz2" || ext == "xz" {
            let tarData: Data
            if ext == "gz" || ext == "tgz" { tarData = try GzipArchive.unarchive(archive: data) }
            else if ext == "bz2" { tarData = try BZip2.decompress(data: data) }
            else if ext == "xz" { tarData = try XZArchive.unarchive(archive: data) }
            else { tarData = data }

            let entries = try TarContainer.open(container: tarData)
            for entry in entries {
                if entry.info.type == .directory { continue }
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
        var zipEntries: [ZipEntry] = []

        for item in items {
            if let (data, filename) = await fetchRawResource(for: item.asset) {
                let info = ZipEntryInfo(name: filename, modificationTime: item.creationDate)
                zipEntries.append(ZipEntry(info: info, data: data))
            }
        }
        guard !zipEntries.isEmpty, let zipData = try? ZipContainer.create(from: zipEntries) else { return nil }
        try? zipData.write(to: outURL)
        return outURL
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
