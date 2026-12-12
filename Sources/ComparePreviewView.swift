import SwiftUI

struct ComparePreviewSheet: View {
    @Environment(\.colorScheme) private var scheme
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

    private var brandAccent: Color { AppThemeTokens.brandAccent(for: scheme) }
    private var signalSuccess: Color { AppThemeTokens.signalSuccess(for: scheme) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                if let oImg = origImage, let cImg = compImage {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("壓縮前原圖")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(ByteCountFormatter.string(fromByteCount: Int64(origSize), countStyle: .file))
                                .font(.subheadline.bold())
                                .monospacedDigit()
                        }
                        Spacer()
                        let pct = origSize > 0 ? Int((1.0 - Double(compSize) / Double(origSize)) * 100) : 0
                        Text("節省 \(max(0, pct))%")
                            .font(.headline)
                            .monospacedDigit()
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .foregroundStyle(signalSuccess)
                            .background(signalSuccess.opacity(0.16), in: Capsule())
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("壓縮後效果")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(ByteCountFormatter.string(fromByteCount: Int64(compSize), countStyle: .file))
                                .font(.subheadline.bold())
                                .monospacedDigit()
                                .foregroundStyle(brandAccent)
                        }
                    }
                    .padding(14)
                    .liquidGlassCard(cornerRadius: 18, interactive: false)
                    .padding(.horizontal)

                    GeometryReader { geo in
                        let width = max(1, geo.size.width)
                        ZStack(alignment: .leading) {
                            Image(uiImage: cImg)
                                .resizable()
                                .scaledToFit()
                                .frame(width: geo.size.width, height: geo.size.height)

                            Image(uiImage: oImg)
                                .resizable()
                                .scaledToFit()
                                .frame(width: geo.size.width, height: geo.size.height)
                                .mask(
                                    HStack(spacing: 0) {
                                        Rectangle().frame(width: geo.size.width * splitRatio)
                                        Spacer(minLength: 0)
                                    }
                                )

                            ZStack {
                                Rectangle()
                                    .fill(Color.white)
                                    .frame(width: 2.5, height: geo.size.height)
                                    .shadow(color: .black.opacity(0.45), radius: 3)
                                Circle()
                                    .fill(brandAccent)
                                    .frame(width: 32, height: 32)
                                    .overlay(
                                        Image(systemName: "arrow.left.and.right")
                                            .font(.caption2.bold())
                                            .foregroundStyle(.white)
                                    )
                                    .overlay(Circle().stroke(Color.white, lineWidth: 2))
                                    .shadow(color: .black.opacity(0.35), radius: 4)
                            }
                            .offset(x: min(max(0, geo.size.width - 32), max(0, (geo.size.width * splitRatio) - 16)))
                        }
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { val in
                                    splitRatio = min(1.0, max(0.0, val.location.x / width))
                                }
                        )
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("畫質分屏對比滑桿")
                        .accessibilityValue("原圖顯示比例 \(Int(splitRatio * 100))%")
                        .accessibilityAdjustableAction { direction in
                            switch direction {
                            case .increment: splitRatio = min(1.0, splitRatio + 0.1)
                            case .decrement: splitRatio = max(0.0, splitRatio - 0.1)
                            @unknown default: break
                            }
                        }
                        .onChange(of: geo.size.width) { _, _ in
                            splitRatio = 0.5
                        }
                    }

                    Text("左右拖動分隔線對比畫質（左：原圖 / 右：壓縮後）")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .liquidGlassCapsule(interactive: false)
                } else {
                    Spacer()
                    ProgressView("正在生成即時壓縮對比...")
                    Spacer()
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 12)
            .liquidAmbientBackground()
            .navigationTitle("畫質與容量對比")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("關閉") { dismiss() }
                        .bold()
                        .tint(brandAccent)
                        .frame(minWidth: 44, minHeight: 44)
                }
            }
        }
        .task(id: item.id) {
            splitRatio = 0.5
            if let (oData, cData) = await CompressionEngine.previewPhotoCompress(
                asset: item.asset,
                originalExt: item.formatExtension,
                format: format,
                quality: quality,
                scale: scale
            ) {
                origSize = oData.count
                compSize = cData.count
                origImage = UIImage(data: oData)
                compImage = UIImage(data: cData)
            }
        }
    }
}
