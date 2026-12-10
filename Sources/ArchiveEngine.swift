        if fileSize > maxInMemoryArchiveSize {
            throw NSError(domain: "Archive", code: -100, userInfo: [
                NSLocalizedDescriptionKey: "壓縮包過大(\(ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)))，7z/tar 不支援串流解壓。請改用 ZIP 格式（ZIP 支援串流，無大小限制）。"
            ])
        }