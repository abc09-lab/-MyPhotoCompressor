import SwiftUI
import Photos
import Vision

struct SimilarPhotoGroup: Identifiable {
    let id = UUID()
    let items: [MediaItem]
    let bestID: String

    var redundantIDs: [String] {
        items.filter { $0.id != bestID }.map(\.id)
    }
}

enum AIPhotoCleanerEngine {
    static func scanSimilarGroups(
        from items: [MediaItem],
        onProgress: @escaping @MainActor (String) -> Void
    ) async -> [SimilarPhotoGroup] {
        let candidates = Array(items.filter { !$0.isVideo }.prefix(250))
        guard candidates.count >= 2 else { return [] }

        var features: [(item: MediaItem, observation: VNFeaturePrintObservation)] = []
        for (idx, item) in candidates.enumerated() {
            if idx % 20 == 0 {
                await onProgress("正在分析視覺特徵 (\(idx)/\(candidates.count))…")
            }
            if let obs = await extractFeaturePrint(for: item.asset) {
                features.append((item, obs))
            }
        }

        await onProgress("正在比對相似連拍組…")
        var visited = Set<String>()
        var results: [SimilarPhotoGroup] = []

        for i in 0..<features.count {
            let base = features[i]
            if visited.contains(base.item.id) { continue }
            var cluster: [MediaItem] = [base.item]

            for j in (i + 1)..<features.count {
                let target = features[j]
                if visited.contains(target.item.id) { continue }
                var distance: Float = 1.0
                try? base.observation.computeDistance(&distance, to: target.observation)
                if distance < 0.45 {
                    cluster.append(target.item)
                    visited.insert(target.item.id)
                }
            }

            if cluster.count >= 2 {
                visited.insert(base.item.id)
                let best = cluster.max(by: { $0.fileSize < $1.fileSize }) ?? cluster[0]
                results.append(SimilarPhotoGroup(items: cluster, bestID: best.id))
            }
        }
        return results
    }
    private static func extractFeaturePrint(for asset: PHAsset) async -> VNFeaturePrintObservation? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = .fastFormat
            options.isNetworkAccessAllowed = false
            options.isSynchronous = false

            PHImageManager.default().requestImage(
                for: asset,
                targetSize: CGSize(width: 224, height: 224),
                contentMode: .aspectFill,
                options: options
            ) { image, info in
                let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                if isDegraded { return }
                guard let cgImage = image?.cgImage else {
                    continuation.resume(returning: nil)
                    return
                }
                let request = VNGenerateImageFeaturePrintRequest()
                let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                do {
                    try handler.perform([request])
                    continuation.resume(returning: request.results?.first as? VNFeaturePrintObservation)
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}

struct AICleanerSheet: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ObservedObject var vm: AppViewModel
    let isEN: Bool

    @State private var isScanning = false
    @State private var scanStatus = ""
    @State private var groups: [SimilarPhotoGroup] = []
    @State private var checkedIDs: Set<String> = []

    private var brandAccent: Color { AppThemeTokens.brandAccent(for: scheme) }
    private var signalSuccess: Color { AppThemeTokens.signalSuccess(for: scheme) }
    private var signalDestructive: Color { AppThemeTokens.signalDestructive(for: scheme) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                if isScanning {
                    Spacer()
                    ProgressView().scaleEffect(1.3)
                    Text(scanStatus)
                        .font(.subheadline.bold())
                        .foregroundStyle(.secondary)
                        .padding(.top, 8)
                    Spacer()
                } else if groups.isEmpty {
                    emptyStateView
                } else {
                    resultsListView
                }
            }
            .liquidAmbientBackground()
            .navigationTitle(isEN ? "AI Smart Cleaner" : "AI 相似連拍清理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isEN ? "Close" : "關閉") { dismiss() }
                        .frame(minWidth: 44, minHeight: 44)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEN ? "Done" : "完成") { dismiss() }
                        .bold()
                        .tint(brandAccent)
                        .frame(minWidth: 44, minHeight: 44)
                }
            }
            .onAppear { if groups.isEmpty { startScan() } }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var emptyStateView: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "sparkles").font(.largeTitle).foregroundStyle(brandAccent)
            Text(isEN ? "No Duplicate Shots Found" : "相簿好整齊，未發現重複連拍相！").font(.headline)
            Button(isEN ? "Rescan Recent 250 Photos" : "重新掃描最近 250 張相片") { startScan() }
                .buttonStyle(.borderedProminent)
                .tint(brandAccent)
                .frame(minHeight: 44)
            Spacer()
        }
    }

    private var resultsListView: some View {
        VStack(spacing: 10) {
            HStack {
                Text(isEN ? "Found \(groups.count) similar sets" : "發現 \(groups.count) 組相似連拍（已自動勾選重複相）")
                    .font(.caption.bold()).foregroundStyle(.secondary)
                Spacer()
                Button(isEN ? "Select All Redundant" : "全選重複相") {
                    checkedIDs = Set(groups.flatMap(\.redundantIDs))
                }
                .font(.caption.bold())
                .foregroundStyle(brandAccent)
                .frame(minHeight: 44)
            }
            .padding(.horizontal)

            ScrollView {
                LazyVStack(spacing: 14) {
                    ForEach(groups) { grp in groupCardView(grp) }
                }
                .padding(.horizontal)
            }

            if !checkedIDs.isEmpty {
                LiquidSlideToConfirm(
                    title: isEN ? "Slide to Delete \(checkedIDs.count) Duplicates" : "向右滑動清理 \(checkedIDs.count) 張重複相",
                    icon: "trash.fill",
                    accentColor: signalDestructive
                ) { deleteChecked() }
                .padding(.horizontal)
                .padding(.bottom, 6)
            }
        }
    }

    private func groupCardView(_ grp: SimilarPhotoGroup) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(isEN ? "Similar Group (\(grp.items.count) photos)" : "相似連拍組（共 \(grp.items.count) 張）")
                .font(.caption.bold()).foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(grp.items) { item in
                        photoThumbnailCard(item: item, isBest: item.id == grp.bestID)
                    }
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(reduceTransparency ? AnyShapeStyle(Color(uiColor: .secondarySystemGroupedBackground)) : AnyShapeStyle(.regularMaterial))
        )
    }

    private func photoThumbnailCard(item: MediaItem, isBest: Bool) -> some View {
        let isChecked = checkedIDs.contains(item.id)
        let borderColor: Color = isBest ? signalSuccess : (isChecked ? signalDestructive : .clear)
        return Button {
            if isChecked { checkedIDs.remove(item.id) } else { checkedIDs.insert(item.id) }
        } label: {
            ZStack(alignment: .topTrailing) {
                MediaThumbnailCell(item: item, isSelected: false)
                    .frame(width: 96, height: 112)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(borderColor, lineWidth: 2.5))
                if isBest {
                    Label("最佳", systemImage: "star.fill")
                        .font(.caption2.bold()).padding(.horizontal, 6).padding(.vertical, 3)
                        .background(signalSuccess).foregroundStyle(.white).clipShape(Capsule()).padding(5)
                } else {
                    Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                        .font(.title3).foregroundStyle(isChecked ? signalDestructive : .white)
                        .shadow(radius: 2).padding(6)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isBest ? "最佳推薦相片，\(item.filename)" : "\(item.filename)，\(isChecked ? "已勾選清理" : "未勾選")")
        .accessibilityAddTraits(isChecked ? .isSelected : [])
    }

    private func startScan() {
        isScanning = true
        scanStatus = "正在啟動 Vision 神經網路引擎…"
        Task {
            let res = await AIPhotoCleanerEngine.scanSimilarGroups(from: vm.allItems) { msg in scanStatus = msg }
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
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                checkedIDs.removeAll()
                vm.loadPhotoLibrary(force: true)
                dismiss()
            }
        }
    }
}
