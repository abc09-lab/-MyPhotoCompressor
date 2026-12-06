import SwiftUI
import Photos

struct MediaThumbnailCell: View {
    let item: MediaItem
    let isSelected: Bool
    let onToggleSelect: () -> Void
    @State private var thumbnail: UIImage?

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
                    Color.gray.opacity(0.25)
                }
            }
            .aspectRatio(1, contentMode: .fit)

            VStack(alignment: .trailing, spacing: 2) {
                Text(ByteCountFormatter.string(fromByteCount: item.fileSize, countStyle: .file))
                    .font(.system(size: 10, weight: .bold))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(Color.black.opacity(0.75))
                    .foregroundColor(item.isVideo ? .yellow : .white)
                    .cornerRadius(4)

                Text(item.formatExtension)
                    .font(.system(size: 9, weight: .semibold))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(Color.blue.opacity(0.8))
                    .foregroundColor(.white)
                    .cornerRadius(3)
            }
            .padding(4)

            VStack {
                Spacer()
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.filename)
                            .font(.system(size: 9, weight: .medium))
                            .lineLimit(1)
                        Text(Self.dateFormatter.string(from: item.creationDate))
                            .font(.system(size: 8))
                            .opacity(0.85)
                    }
                    .foregroundColor(.white)

                    Spacer()

                    Button(action: onToggleSelect) {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(isSelected ? .green : .white)
                            .font(.system(size: 20))
                            .padding(6)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.leading, 4)
                .padding(.bottom, 2)
                .background(LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .top, endPoint: .bottom))
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(isSelected ? Color.green : Color.clear, lineWidth: 3))
        .cornerRadius(4)
        .onAppear { loadThumbnail() }
    }

    private func loadThumbnail() {
        guard thumbnail == nil else { return }
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.isNetworkAccessAllowed = true
        PHImageManager.default().requestImage(for: item.asset, targetSize: CGSize(width: 240, height: 240), contentMode: .aspectFill, options: options) { img, _ in
            if let img = img { self.thumbnail = img }
        }
    }
}
