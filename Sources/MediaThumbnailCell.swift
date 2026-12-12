import SwiftUI
import Photos

struct MediaThumbnailCell: View {
    @Environment(\.colorScheme) private var scheme
    let item: MediaItem
    let isSelected: Bool
    var onToggleSelect: (() -> Void)? = nil

    @State private var thumbnail: UIImage?
    @State private var requestID: PHImageRequestID = PHInvalidImageRequestID

    private var brandAccent: Color { AppThemeTokens.brandAccent(for: scheme) }
    private var signalSuccess: Color { AppThemeTokens.signalSuccess(for: scheme) }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yy/MM/dd"
        return f
    }()

    var body: some View {
        ZStack(alignment: .topTrailing) {
            GeometryReader { geo in
                if let img = thumbnail {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                } else {
                    Color.secondary.opacity(0.18)
                }
            }
            .aspectRatio(1, contentMode: .fit)

            VStack(alignment: .trailing, spacing: 3) {
                Text(ByteCountFormatter.string(fromByteCount: item.fileSize, countStyle: .file))
                    .font(.caption2.bold())
                    .monospacedDigit()
                    .minimumScaleFactor(0.8)
                    .lineLimit(1)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .foregroundStyle(item.isVideo ? Color.yellow : Color.white)

                Text(item.formatExtension)
                    .font(.caption2.weight(.semibold))
                    .minimumScaleFactor(0.75)
                    .lineLimit(1)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(brandAccent.opacity(0.9), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .foregroundStyle(.white)
            }
            .padding(5)

            VStack {
                Spacer()
                HStack(alignment: .bottom, spacing: 0) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.filename)
                            .font(.caption2.weight(.medium))
                            .minimumScaleFactor(0.75)
                            .lineLimit(1)
                        Text(Self.dateFormatter.string(from: item.creationDate))
                            .font(.caption2)
                            .monospacedDigit()
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)
                            .opacity(0.85)
                    }
                    .foregroundStyle(.white)
                    .padding(.leading, 6)
                    .padding(.bottom, 5)

                    Spacer(minLength: 2)

                    if let onToggleSelect {
                        Button(action: onToggleSelect) {
                            checkmarkBadge
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isSelected ? "取消選取 \(item.filename)" : "選取 \(item.filename)")
                    } else {
                        checkmarkBadge
                    }
                }
                .background(
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.84)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(isSelected ? signalSuccess : Color.clear, lineWidth: 2.5)
        )
        .shadow(color: isSelected ? signalSuccess.opacity(0.35) : .clear, radius: 4, y: 1)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.isVideo ? "影片" : "相片")，\(item.filename)，大小 \(ByteCountFormatter.string(fromByteCount: item.fileSize, countStyle: .file))")
        .accessibilityHint("點按選取或取消選取，長按可全螢幕預覽")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .onAppear { loadThumbnail() }
        .onDisappear { cancelThumbnailRequest() }
    }

    private var checkmarkBadge: some View {
        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(isSelected ? signalSuccess : .white)
            .font(.title3.weight(.semibold))
            .shadow(color: .black.opacity(0.45), radius: 2, x: 0, y: 1)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    private func loadThumbnail() {
        guard thumbnail == nil, requestID == PHInvalidImageRequestID else { return }
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.isNetworkAccessAllowed = true
        requestID = PHImageManager.default().requestImage(
            for: item.asset,
            targetSize: CGSize(width: 240, height: 240),
            contentMode: .aspectFill,
            options: options
        ) { img, info in
            if let img = img {
                self.thumbnail = img
            }
            let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
            if !isDegraded {
                self.requestID = PHInvalidImageRequestID
            }
        }
    }

    private func cancelThumbnailRequest() {
        if requestID != PHInvalidImageRequestID {
            PHImageManager.default().cancelImageRequest(requestID)
            requestID = PHInvalidImageRequestID
        }
    }
}
