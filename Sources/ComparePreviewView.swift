import SwiftUI
struct ComparePreviewSheet: View {
    @Environment(\.dismiss) var dismiss
    let item: MediaItem
    let format: PhotoOutputFormat
    let quality: Double
    let scale: Double
    @State private var origImage: UIImage?
    @State private var compImage: UIImage?
    @State private var origSize: Int = 0
    @State private var compSize: Int = 0
    @State private var splitRatio: CGFloat = 0.5
    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                if let oImg = origImage, let cImg = compImage {
                    HStack {
                        VStack { Text("壓縮前原圖").font(.caption).foregroundColor(.secondary); Text(ByteCountFormatter.string(fromByteCount: Int64(origSize), countStyle: .file)).bold() }
                        Spacer()
                        let pct = origSize > 0 ? Int((1.0 - Double(compSize) / Double(origSize)) * 100) : 0
                        Text("節省 \(max(0, pct))%").font(.headline).padding(.horizontal, 12).padding(.vertical, 6).foregroundColor(.green).liquidGlassCapsule(interactive: false)
                        Spacer()
                        VStack { Text("壓縮後效果").font(.caption).foregroundColor(.secondary); Text(ByteCountFormatter.string(fromByteCount: Int64(compSize), countStyle: .file)).bold().foregroundColor(.blue) }
                    }
                    .padding(12)
                    .liquidGlassCard(cornerRadius: 18, interactive: false)
                    .padding(.horizontal)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Image(uiImage: cImg).resizable().scaledToFit().frame(width: geo.size.width, height: geo.size.height)
                            Image(uiImage: oImg).resizable().scaledToFit().frame(width: geo.size.width, height: geo.size.height)
                                .mask(HStack(spacing: 0) { Rectangle().frame(width: geo.size.width * splitRatio); Spacer(minLength: 0) })
                            Rectangle().fill(Color.yellow).frame(width: 3, height: geo.size.height).offset(x: geo.size.width * splitRatio)
                        }
                        .gesture(DragGesture(minimumDistance: 0).onChanged { val in
                            splitRatio = min(1.0, max(0.0, val.location.x / geo.size.width))
                        })
                    }
                    Text("👆 左右拖動黃色分隔線對比畫質（左：原圖 / 右：壓縮後）").font(.caption).foregroundColor(.secondary)
                        .padding(.horizontal, 14).padding(.vertical, 6).liquidGlassCapsule(interactive: false)
                } else {
                    Spacer(); ProgressView("正在生成即時壓縮對比..."); Spacer()
                }
            }
            .padding(.bottom, 8)
            .liquidAmbientBackground()
            .navigationTitle("畫質與容量對比").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("關閉") { dismiss() } } }
        }
        .task {
            if let (oData, cData) = await CompressionEngine.previewPhotoCompress(asset: item.asset, originalExt: item.formatExtension, format: format, quality: quality, scale: scale) {
                origSize = oData.count; compSize = cData.count
                origImage = UIImage(data: oData); compImage = UIImage(data: cData)
            }
        }
    }
}