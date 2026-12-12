import Foundation
import Photos
struct ClipAutoDraft: Codable {
    let draftCreated: Date
    var draftModified: Date
    var clipSegments: [DraftVideoSegment]
    var subtitleItems: [SubtitleOverlayItem]
    var audioItems: [DraftAudioItem]
    var mosaicItems: [MosaicOverlayItem] = []
    var totalDuration: Double
    var currentPlayTime: Double
    var ratio: VideoAspectRatio
    var blurBg: Bool
    var splitFilterRatio: Double?
    var muteOriginal: Bool
    var originalVol: Float
}
struct DraftVideoSegment: Codable {
    let phAssetLocalId: String
    var maxAssetDuration: Double
    var trimStart: Double
    var trimEnd: Double
    var speed: Double
    var filter: VideoFilterStyle
    var filterIntensity: Double
    var mirror: Bool
    var transitionNext: ClipTransitionType
}
struct DraftAudioItem: Codable {
    let sandboxFileName: String
    var startSec: Double
    var durationSec: Double
    var volume: Float
    var fadeInSec: Double
    var fadeOutSec: Double
    var name: String
}
enum ClipDraftIO {
    static var draftJSONURL: URL {
        let docDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docDir.appendingPathComponent("last_autosave_draft.json")
    }
    static var draftAudioFolder: URL {
        let docDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let folder = docDir.appendingPathComponent("DraftAudio", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
    static func makeDraftAudioSandboxURL(originalName: String) -> (fileName: String, url: URL) {
        let uuid = UUID().uuidString
        let ext = URL(fileURLWithPath: originalName).pathExtension
        let fileName = "\(uuid).\(ext)"
        let url = draftAudioFolder.appendingPathComponent(fileName)
        return (fileName, url)
    }
    static func getAudioFileURL(sandboxFileName: String) -> URL {
        draftAudioFolder.appendingPathComponent(sandboxFileName)
    }
    static func saveAutoDraft(_ draft: ClipAutoDraft) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        let data = try encoder.encode(draft)
        try data.write(to: draftJSONURL, options: .atomic)
    }
    static func loadAutoDraft() throws -> ClipAutoDraft? {
        guard FileManager.default.fileExists(atPath: draftJSONURL.path) else { return nil }
        let data = try Data(contentsOf: draftJSONURL)
        let decoder = JSONDecoder()
        return try decoder.decode(ClipAutoDraft.self, from: data)
    }
    static func clearAutoDraft(alsoRemoveAudioFiles: Bool = true) throws {
        if FileManager.default.fileExists(atPath: draftJSONURL.path) {
            try FileManager.default.removeItem(at: draftJSONURL)
        }
        if alsoRemoveAudioFiles {
            let contents = try FileManager.default.contentsOfDirectory(at: draftAudioFolder, includingPropertiesForKeys: nil)
            for file in contents { try FileManager.default.removeItem(at: file) }
        }
    }
}