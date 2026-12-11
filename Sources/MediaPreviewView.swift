import SwiftUI
import Photos
import AVKit

struct MediaPreviewSheet: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) var dismiss
    let items: [MediaItem]
    @State var currentIndex: Int
    @Binding var selectedIDs: Set<String>
    let onDeleteSingle: (MediaItem) -> Void
    @State private var showDeleteConfirm = false

    private var signalSuccess: Color { AppThemeTokens.signalSuccess(for: scheme) }
    private var signalDestructive: Color { AppThemeTokens.signalDestructive(for: scheme) }

    var body: some View {
        NavigationStack {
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
                    .ignoresSafeArea()
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: {
                        Label("關閉", systemImage: "xmark")
                    }
                }
                ToolbarItem(placement: .principal) {
                    if items.indices.contains(currentIndex) {
                        let cur = items[currentIndex]
                        VStack(spacing: 1) {
                            Text(cur.filename)
                                .font(.caption)
                                .bold()
                                .foregroundColor(.white)
                            Text("\(ByteCountFormatter.string(fromByteCount: cur.fileSize, countStyle: .file)) • \(cur.formatExtension)")
                                .font(.caption2)
                                .foregroundColor(.gray)
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if items.indices.contains(currentIndex) {
                        let cur = items[currentIndex]
                        HStack(spacing: 14) {
                            Button {
                                if selectedIDs.contains(cur.id) {
                                    selectedIDs.remove(cur.id)
                                } else {
                                    selectedIDs.insert(cur.id)
                                }
                            } label: {
                                Label(
                                    selectedIDs.contains(cur.id) ? "已選取" : "選取",
                                    systemImage: selectedIDs.contains(cur.id) ? "checkmark.circle.fill" : "circle"
                                )
                                .labelStyle(.iconOnly)
                                .foregroundColor(selectedIDs.contains(cur.id) ? signalSuccess : .white)
                            }
                            .accessibilityLabel(selectedIDs.contains(cur.id) ? "取消選取" : "選取此項目")

                            Button(role: .destructive) {
                                showDeleteConfirm = true
                            } label: {
                                Label("刪除", systemImage: "trash")
                                    .labelStyle(.iconOnly)
                                    .foregroundColor(signalDestructive)
                            }
                            .accessibilityLabel("刪除目前項目")
                        }
                    }
                }
            }
            .confirmationDialog(
                "確定要刪除這個項目嗎？",
                isPresented: $showDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button("移至「最近刪除」", role: .destructive) {
                    guard items.indices.contains(currentIndex) else { return }
                    let target = items[currentIndex]
                    onDeleteSingle(target)
                    if items.count <= 1 {
                        dismiss()
                    } else if currentIndex >= items.count - 1 {
                        currentIndex = max(0, items.count - 2)
                    }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("刪除後項目將移至 iOS「相片」App 的「最近刪除」相簿。")
            }
        }
    }
}
struct SingleAssetViewer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let item: MediaItem
    @State private var fullImage: UIImage?
    @State private var player: AVPlayer?
    @State private var scale: CGFloat = 1.0
    @State private var requestID: PHImageRequestID = PHInvalidImageRequestID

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
                        .gesture(
                            MagnificationGesture()
                                .onChanged { val in scale = max(1.0, val) }
                                .onEnded { _ in
                                    withAnimation(reduceMotion ? nil : .spring()) { scale = 1.0 }
                                }
                        )
                        .onTapGesture(count: 2) {
                            withAnimation(reduceMotion ? nil : .spring()) {
                                scale = scale > 1.0 ? 1.0 : 2.5
                            }
                        }
                } else {
                    ProgressView().tint(.white)
                }
            }
        }
        .onAppear { loadFullMedia() }
        .onDisappear { cleanupMedia() }
    }

    private func loadFullMedia() {
        guard requestID == PHInvalidImageRequestID else { return }
        if item.isVideo {
            let opts = PHVideoRequestOptions()
            opts.isNetworkAccessAllowed = true
            requestID = PHImageManager.default().requestPlayerItem(forVideo: item.asset, options: opts) { pItem, _ in
                DispatchQueue.main.async {
                    self.requestID = PHInvalidImageRequestID
                    if let pItem = pItem {
                        self.player = AVPlayer(playerItem: pItem)
                    }
                }
            }
        } else {
            let opts = PHImageRequestOptions()
            opts.deliveryMode = .highQualityFormat
            opts.isNetworkAccessAllowed = true
            requestID = PHImageManager.default().requestImage(
                for: item.asset,
                targetSize: PHImageManagerMaximumSize,
                contentMode: .aspectFit,
                options: opts
            ) { img, info in
                DispatchQueue.main.async {
                    if let img = img {
                        self.fullImage = img
                    }
                    let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                    if !isDegraded {
                        self.requestID = PHInvalidImageRequestID
                    }
                }
            }
        }
    }

    private func cleanupMedia() {
        player?.pause()
        if requestID != PHInvalidImageRequestID {
            PHImageManager.default().cancelImageRequest(requestID)
            requestID = PHInvalidImageRequestID
        }
    }
}
