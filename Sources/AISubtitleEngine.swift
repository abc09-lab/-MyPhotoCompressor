import Foundation
import AVFoundation
import Speech

enum AISubtitleEngine {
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

    static func generateSubtitles(from composition: AVMutableComposition, localeID: String = "zh-HK") async throws -> [SubtitleOverlayItem] {
        // 1. 請求本機語音辨識權限
        let authGuard = ResumeGuard()
        let authStatus = await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { status in
                guard authGuard.tryConsume() else { return }
                cont.resume(returning: status)
            }
        }
        guard authStatus == .authorized else {
            throw NSError(domain: "AISubtitle", code: 1, userInfo: [NSLocalizedDescriptionKey: "請先在系統設定允許「語音辨識」權限"])
        }

        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeID)), recognizer.isAvailable else {
            throw NSError(domain: "AISubtitle", code: 2, userInfo: [NSLocalizedDescriptionKey: "目前裝置不支援本機語音辨識"])
        }

        // 2. 將時間軸音軌匯出為暫存 m4a 檔
        let tempAudio = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "_speech.m4a")
        defer { try? FileManager.default.removeItem(at: tempAudio) }

        guard let export = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetAppleM4A) else {
            throw NSError(domain: "AISubtitle", code: 3, userInfo: [NSLocalizedDescriptionKey: "無法建立音軌提取工作"])
        }
        export.outputURL = tempAudio
        export.outputFileType = .m4a
        await export.export()
        guard export.status == .completed else {
            throw NSError(domain: "AISubtitle", code: 4, userInfo: [NSLocalizedDescriptionKey: "影片沒有有效音軌可辨識"])
        }
        // 3. 強制 100% 離線語音辨識並按詞組停頓自動分段
        let request = SFSpeechURLRecognitionRequest(url: tempAudio)
        request.shouldReportPartialResults = false
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }
        if #available(iOS 16.0, *) {
            request.addsPunctuation = true
        }

        let recGuard = ResumeGuard()
        let result: SFSpeechRecognitionResult = try await withCheckedThrowingContinuation { cont in
            recognizer.recognitionTask(with: request) { res, err in
                if let err = err {
                    if recGuard.tryConsume() {
                        cont.resume(throwing: err)
                    }
                } else if let res = res, res.isFinal {
                    if recGuard.tryConsume() {
                        cont.resume(returning: res)
                    }
                }
            }
        }

        // 4. 將辨識結果轉成精準時間軸 SubtitleOverlayItem
        let segments = result.bestTranscription.segments
        guard !segments.isEmpty else { return [] }

        var items: [SubtitleOverlayItem] = []
        var curText = ""
        var curStart: Double = segments[0].timestamp
        var lastEnd: Double = curStart

        for seg in segments {
            let pause = seg.timestamp - lastEnd
            if !curText.isEmpty && (pause > 0.45 || curText.count >= 12) {
                items.append(SubtitleOverlayItem(
                    text: curText,
                    startSec: curStart,
                    endSec: max(curStart + 0.6, lastEnd)
                ))
                curText = seg.substring
                curStart = seg.timestamp
            } else {
                curText += seg.substring
            }
            lastEnd = seg.timestamp + max(0.2, seg.duration)
        }

        if !curText.isEmpty {
            items.append(SubtitleOverlayItem(
                text: curText,
                startSec: curStart,
                endSec: max(curStart + 0.6, lastEnd)
            ))
        }
        return items
    }
}
