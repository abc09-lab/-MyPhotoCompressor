import SwiftUI
import Photos

struct ToolboxTabView: View {
    @ObservedObject var vm: AppViewModel
    let isEN: Bool
    let onOpenBrowser: () -> Void

    @State private var showCollageSheet = false
    @State private var audioName = "Extracted_Audio"
    @State private var audioStatus = ""
    @State private var audioURL: URL?

    @State private var ocrText = ""
    @State private var isWorking = false
    @State private var qrInput = "https://github.com"
    @State private var qrImage: UIImage?

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text(isEN ? "Selected Media (\(vm.selectedIDs.count))" : "當前已選項目（\(vm.selectedIDs.count) 項）")) {
                    Button(action: onOpenBrowser) {
                        Label(isEN ? "Select Photos / Videos from Browser" : "前往高級相簿挑選相片 / 影片", systemImage: "photo.badge.plus")
                    }
                }

                Section(header: Text(isEN ? "1. Multi-Photo Grid Collage & PDF" : "1. 多圖左右並排拼圖 / 合併 PDF + 修色")) {
                    Button { showCollageSheet = true } label: {
                        Label(isEN ? "Open Collage & Color Studio" : "開啟拼圖、修色與 PDF 工作坊", systemImage: "rectangle.grid.2x2.fill").font(.headline)
                    }.disabled(vm.selectedItemsList.filter { !$0.isVideo }.isEmpty)
                }

                Section(header: Text(isEN ? "2. Extract M4A Audio from Video" : "2. 影片無損提取純音訊 (.m4a)")) {
                    TextField(isEN ? "Audio Filename" : "輸入音訊檔名", text: $audioName)
                    Button { extractAudio() } label: {
                        Label(isEN ? "Extract Audio (.m4a)" : "從已選影片提取純音訊 (.m4a)", systemImage: "waveform")
                    }.disabled(vm.selectedItemsList.filter { $0.isVideo }.isEmpty || isWorking)
                    if !audioStatus.isEmpty { Text(audioStatus).font(.caption).foregroundColor(.green) }
                    if let u = audioURL { ShareLink(item: u) { Label(isEN ? "Share M4A Audio" : "分享 / 播放 M4A 音訊", systemImage: "square.and.arrow.up") } }
                }

                Section(header: Text(isEN ? "3. Offline OCR Text Scanner" : "3. 離線圖片文字辨識 (OCR 支援中英日)")) {
                    Button { runOCR() } label: {
                        Label(isEN ? "Scan Text from Selected Photo" : "提取已選相片入面嘅文字", systemImage: "text.viewfinder")
                    }.disabled(vm.selectedItemsList.filter { !$0.isVideo }.isEmpty || isWorking)
                    if !ocrText.isEmpty {
                        TextEditor(text: $ocrText).frame(height: 110).font(.caption)
                        Button(isEN ? "Copy Text" : "一鍵複製全部文字") { UIPasteboard.general.string = ocrText }.foregroundColor(.blue)
                    }
                }

                Section(header: Text(isEN ? "4. QR Code Generator" : "4. 萬能二維碼 (QR Code) 生成器")) {
                    TextField(isEN ? "Enter URL or Text" : "輸入網址、Wi-Fi 或任意文字", text: $qrInput)
                    Button(isEN ? "Generate QR Code" : "即時生成高清 QR Code") { qrImage = MediaToolsEngine.generateQRCode(from: qrInput) }
                    if let qImg = qrImage {
                        HStack { Spacer(); Image(uiImage: qImg).interpolation(.none).resizable().frame(width: 160, height: 160); Spacer() }
                        Button(isEN ? "Save QR to Photos" : "儲存 QR Code 至相片 App") {
                            PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.creationRequestForAsset(from: qImg) }
                        }.foregroundColor(.green)
                    }
                }
            }
            .navigationTitle(isEN ? "Media Toolbox" : "媒體工具箱")
            .sheet(isPresented: $showCollageSheet) { CollageAndColorSheet(selectedItems: vm.selectedItemsList, isEN: isEN) }
        }
    }

    private func extractAudio() {
        guard let vid = vm.selectedItemsList.first(where: { $0.isVideo }) else { return }
        isWorking = true; audioStatus = isEN ? "Extracting..." : "正在提取音訊..."
        Task {
            let url = await MediaToolsEngine.extractAudioM4A(from: vid.asset, outputName: audioName)
            await MainActor.run { audioURL = url; audioStatus = url != nil ? "✅ 已儲存至「檔案」App：\(audioName).m4a" : "❌ 提取失敗"; isWorking = false }
        }
    }

    private func runOCR() {
        guard let photo = vm.selectedItemsList.first(where: { !$0.isVideo }) else { return }
        isWorking = true
        Task {
            let imgs = await CollageAndColorEngine.loadImages(from: [photo])
            if let first = imgs.first {
                let res = await MediaToolsEngine.recognizeText(from: first)
                await MainActor.run { ocrText = res.isEmpty ? "（未偵測到文字）" : res; isWorking = false }
            }
        }
    }
}
