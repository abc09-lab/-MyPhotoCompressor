import SwiftUI
import Photos
import Vision

struct SimilarPhotoGroup: Identifiable {
    let id = UUID()
    let items: [MediaItem]
    let bestID: String
    var redundantIDs: [String] { items.map(\.id).filter { $0 != bestID } }
}

enum AIPhotoCleanerEngine {
    static func scanSimilarGroups(from allItems: [MediaItem], limit: Int = 250, onProgress: @escaping (String) -> Void) async -> [SimilarPhotoGroup] {
        let photos = Array(allItems.filter { !$0.isVideo }.prefix(limit))
        guard photos.count >= 2 else { return [] }

        var features: [(item: MediaItem, print: VNFeaturePrintObservation, faceScore: Float)] = []
        let opts = PHImageRequestOptions()
        opts.deliveryMode = .fastFormat
        opts.isSynchronous = true
        opts.resizeMode = .fast

        for (idx, item) in photos.enumerated() {
            if Task.isCancelled { return [] }
            if idx % 15 == 0 {
                await MainActor.run { onProgress("AI 正在分析特徵 (\(idx + 1)/\(photos.count))…") }
            }
            _ = autoreleasepool {
                PHImageManager.default().requestImage(for: item.asset, targetSize: CGSize(width: 256, height: 256), contentMode: .aspectFit, options: opts) { img, _ in
                    guard let cg = img?.cgImage else { return }
                    let handler = VNImageRequestHandler(cgImage: cg, options: [:])
                    let fpReq = VNGenerateImageFeaturePrintRequest()
                    let faceReq = VNDetectFaceCaptureQualityRequest()
                    try? handler.perform([fpReq, faceReq])
                    if let obs = fpReq.results?.first {
                        let q = faceReq.results?.map { $0.faceCaptureQuality ?? 0 }.max() ?? 0
                        features.append((item, obs, q))
                    }
                }
            }
        }

        var used = Set<String>()
        var groups: [SimilarPhotoGroup] = []

        for i in 0..<features.count {
            let base = features[i]
            if used.contains(base.item.id) { continue }
            var cluster = [base]

            for j in (i + 1)..<features.count {
                let cand = features[j]
                if used.contains(cand.item.id) { continue }
                if j - i > 30 { break }
                var dist: Float = 99
                try? base.print.computeDistance(&dist, to: cand.print)
                if dist < 0.62 {
                    cluster.append(cand)
                }
            }

            if cluster.count >= 2 {
                cluster.forEach { used.insert($0.item.id) }
                let best = cluster.max { a, b in
                    if abs(a.faceScore - b.faceScore) > 0.05 { return a.faceScore < b.faceScore }
                    return a.item.fileSize < b.item.fileSize
                } ?? cluster[0]
                groups.append(SimilarPhotoGroup(items: cluster.map(\.item), bestID: best.item.id))
            }
        }
        return groups
    }
}
struct AICleanerSheet: View {
    @ObservedObject var vm: AppViewModel
    let isEN: Bool
    @Environment(\.dismiss) private var dismiss

    @State private var isScanning = false
    @State private var scanStatus = ""
    @State private var groups: [SimilarPhotoGroup] = []
    @State private var checkedIDs: Set<String> = []

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                if isScanning {
                    Spacer()
                    ProgressView().scaleEffect(1.3)
                    Text(scanStatus).font(.subheadline.bold()).foregroundColor(.secondary).padding(.top, 8)
                    Spacer()
                } else if groups.isEmpty {
                    emptyStateView
                } else {
                    resultsListView
                }
            }
            .liquidAmbientBackground()
            .navigationTitle(isEN ? "AI Smart Photo Cleaner" : "✨ AI 相似連拍清理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isEN ? "Done" : "完成") { dismiss() }
                }
            }
            .onAppear { if groups.isEmpty { startScan() } }
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "sparkles").font(.system(size: 44)).foregroundColor(.purple)
            Text(isEN ? "No Duplicate Shots Found" : "相簿好整齊，未發現重複連拍相！").font(.headline)
            Button(isEN ? "Rescan Recent 250 Photos" : "重新掃描最近 250 張相片") { startScan() }
                .buttonStyle(.borderedProminent).tint(.purple)
            Spacer()
        }
    }

    private var resultsListView: some View {
        VStack(spacing: 10) {
            HStack {
                Text(isEN ? "Found \(groups.count) similar sets" : "發現 \(groups.count) 組相似連拍（已自動勾選重複相）")
                    .font(.caption.bold()).foregroundColor(.secondary)
                Spacer()
                Button(isEN ? "Select All Redundant" : "全選重複相") {
                    checkedIDs = Set(groups.flatMap(\.redundantIDs))
                }.font(.caption.bold())
            }
            .padding(.horizontal)

            ScrollView {
                LazyVStack(spacing: 14) {
                    ForEach(groups) { grp in
                        groupCardView(grp)
                    }
                }
                .padding(.horizontal)
            }

            if !checkedIDs.isEmpty {
                LiquidSlideToConfirm(
                    title: isEN ? "Slide to Delete \(checkedIDs.count) Duplicates" : "向右滑動清理 \(checkedIDs.count) 張重複相",
                    icon: "trash.fill",
                    accentColor: .red
                ) {
                    deleteChecked()
                }
                .padding(.horizontal)
                .padding(.bottom, 6)
            }
        }
    }

    private func groupCardView(_ grp: SimilarPhotoGroup) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(isEN ? "Similar Group (\(grp.items.count) photos)" : "相似連拍組（共 \(grp.items.count) 張）")
                .font(.caption.bold())
                .foregroundColor(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(grp.items) { item in
                        photoThumbnailCard(item: item, isBest: item.id == grp.bestID)
                    }
                }
            }
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private func photoThumbnailCard(item: MediaItem, isBest: Bool) -> some View {
        let isChecked = checkedIDs.contains(item.id)
        let borderColor: Color = isBest ? .green : (isChecked ? .red : .clear)
        return ZStack(alignment: .topTrailing) {
            MediaThumbnailCell(item: item, isSelected: false)
                .frame(width: 96, height: 112)
                .cornerRadius(12)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(borderColor, lineWidth: 2.5))
                .onTapGesture {
                    if isChecked { checkedIDs.remove(item.id) } else { checkedIDs.insert(item.id) }
                }

            if isBest {
                Text("✨ 最佳")
                    .font(.system(size: 10, weight: .bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Color.green)
                    .foregroundColor(.white)
                    .clipShape(Capsule())
                    .padding(5)
            } else {
                Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundColor(isChecked ? .red : .white)
                    .shadow(radius: 2)
                    .padding(6)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(isBest ? "最佳推薦相片，\(item.filename)" : "\(item.filename)，\(isChecked ? "已勾選清理" : "未勾選")")
        .accessibilityAddTraits(isChecked ? .isSelected : [])
    }

    private func startScan() {
        isScanning = true
        scanStatus = "正在啟動 Vision 神經網路引擎…"
        Task {
            let res = await AIPhotoCleanerEngine.scanSimilarGroups(from: vm.allItems) { msg in
                scanStatus = msg
            }
            await MainActor.run {
                groups = res
                checkedIDs = Set(res.flatMap(\.redundantIDs))
                isScanning = false
            }
        }
    }

    private func deleteChecked() {
        let assetsToDelete = vm.allItems.filter { checkedIDs.contains($0.id) }.map(\.asset)
        guard !assetsToDelete.isEmpty else { return }
        Task {
            try? await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(assetsToDelete as NSFastEnumeration)
            }
            await MainActor.run {
                checkedIDs.removeAll()
                vm.loadPhotoLibrary(force: true)
                dismiss()
            }
        }
    }
}
