import SwiftUI
import Photos
import AVKit

struct MediaPreviewSheet: View {
    @Environment(\.dismiss) var dismiss
    let items: [MediaItem]
    @State var currentIndex: Int
    @Binding var selectedIDs: Set<String>
    let onDeleteSingle: (MediaItem) -> Void

    var body: some View {
        NavigationView {
            ZStack {
                Color.black.ignoresSafeArea()
                if items.indices.contains(currentIndex) {
                    TabView(selection: $currentIndex) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            SingleAssetViewer(item: item)
                                .tag(index)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("關閉") { dismiss() }
                }
                ToolbarItem(placement: .principal) {
                    if items.indices.contains(currentIndex) {
                        let cur = items[currentIndex]
                        VStack(spacing: 1) {
                            Text(cur.filename).font(.caption).bold().foregroundColor(.white)
                            Text("\(ByteCountFormatter.string(fromByteCount: cur.fileSize, countStyle: .file)) • \(cur.formatExtension)")
                                .font(.caption2).foregroundColor(.gray)
                        }
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if items.indices.contains(currentIndex) {
                        let cur = items[currentIndex]
                        HStack(spacing: 16) {
                            Button {
                                if selectedIDs.contains(cur.id) { selectedIDs.remove(cur.id) } else { selectedIDs.insert(cur.id) }
                            } label: {
                                Image(systemName: selectedIDs.contains(cur.id) ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(selectedIDs.contains(cur.id) ? .green : .white)
                            }
                            Button(role: .destructive) {
                                let target = cur
                                onDeleteSingle(target)
                                if items.count <= 1 { dismiss() }
                                else if currentIndex >= items.count - 1 { currentIndex = max(0, items.count - 2) }
                            } label: {
                                Image(systemName: "trash").foregroundColor(.red)
                            }
                        }
                    }
                }
            }
        }
    }
}

struct SingleAssetViewer: View {
    let item: MediaItem
    @State private var fullImage: UIImage?
    @State private var player: AVPlayer?
    @State private var scale: CGFloat = 1.0

    var body: some View {
        ZStack {
            if item.isVideo {
                if let player = player {
                    VideoPlayer(player: player)
                } else {
                    ProgressView().tint(.white)
                }
            } else {
                if let img = fullImage {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .scaleEffect(scale)
                        .gesture(MagnificationGesture().onChanged { val in scale = max(1.0, val) }.onEnded { _ in withAnimation { scale = 1.0 } })
                        .onTapGesture(count: 2) { withAnimation { scale = scale > 1.0 ? 1.0 : 2.5 } }
                } else {
                    ProgressView().tint(.white)
                }
            }
        }
        .onAppear { loadFullMedia() }
        .onDisappear { player?.pause() }
    }

    private func loadFullMedia() {
        if item.isVideo {
            let opts = PHVideoRequestOptions(); opts.isNetworkAccessAllowed = true
            PHImageManager.default().requestPlayerItem(forVideo: item.asset, options: opts) { pItem, _ in
                if let pItem = pItem { DispatchQueue.main.async { self.player = AVPlayer(playerItem: pItem) } }
            }
        } else {
            let opts = PHImageRequestOptions(); opts.deliveryMode = .highQualityFormat; opts.isNetworkAccessAllowed = true
            PHImageManager.default().requestImage(for: item.asset, targetSize: PHImageManagerMaximumSize, contentMode: .aspectFit, options: opts) { img, _ in
                if let img = img { DispatchQueue.main.async { self.fullImage = img } }
            }
        }
    }
}
