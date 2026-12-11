struct AICleanerSheet: View {
    @Environment(\.colorScheme) private var scheme
    @ObservedObject var vm: AppViewModel
    let isEN: Bool
    @Environment(\.dismiss) private var dismiss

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
                    Text(scanStatus).font(.subheadline.bold()).foregroundColor(.secondary).padding(.top, 8)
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
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isEN ? "Done" : "完成") { dismiss() }
                        .foregroundColor(brandAccent)
                }
            }
            .onAppear { if groups.isEmpty { startScan() } }
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "sparkles").font(.largeTitle).foregroundColor(brandAccent)
            Text(isEN ? "No Duplicate Shots Found" : "相簿好整齊，未發現重複連拍相！").font(.headline)
            Button(isEN ? "Rescan Recent 250 Photos" : "重新掃描最近 250 張相片") { startScan() }
                .buttonStyle(.borderedProminent).tint(brandAccent)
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
                }
                .font(.caption.bold())
                .foregroundColor(brandAccent)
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
                    accentColor: signalDestructive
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
        .liquidGlassCard(cornerRadius: 18, interactive: false)
    }

    private func photoThumbnailCard(item: MediaItem, isBest: Bool) -> some View {
        let isChecked = checkedIDs.contains(item.id)
        let borderColor: Color = isBest ? signalSuccess : (isChecked ? signalDestructive : .clear)
        return ZStack(alignment: .topTrailing) {
            MediaThumbnailCell(item: item, isSelected: false)
                .frame(width: 96, height: 112)
                .cornerRadius(12)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(borderColor, lineWidth: 2.5))
                .onTapGesture {
                    if isChecked { checkedIDs.remove(item.id) } else { checkedIDs.insert(item.id) }
                }

            if isBest {
                Text("最佳")
                    .font(.caption2.bold())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(signalSuccess)
                    .foregroundColor(.white)
                    .clipShape(Capsule())
                    .padding(5)
            } else {
                Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundColor(isChecked ? signalDestructive : .white)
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
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                checkedIDs.removeAll()
                vm.loadPhotoLibrary(force: true)
                dismiss()
            }
        }
    }
}
