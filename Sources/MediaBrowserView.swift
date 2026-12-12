import SwiftUI
import Photos

struct MediaBrowserSheet: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) var dismiss
    @Binding var selectedIDs: Set<String>
    @Binding var isLoading: Bool
    @Binding var searchText: String
    @Binding var mediaTypeFilter: MediaTypeFilter
    @Binding var sourceFilter: MediaItem.SourceCategory
    @Binding var selectedAlbum: AlbumOption?
    @Binding var formatFilter: String
    @Binding var minSizeFilter: MinSizeFilter
    @Binding var sortField: SortField
    @Binding var sortOrder: SortOrder
    let albums: [AlbumOption]
    let availableFormats: [String]
    let filteredItems: [MediaItem]
    let onReload: () -> Void

    @State private var previewTarget: MediaItem?
    @State private var isDragSelectMode = false
    @State private var showOnlySelected = false
    @State private var showDeleteConfirm = false
    @State private var itemFrames: [String: CGRect] = [:]
    @State private var gridHeight: CGFloat = 600
    @StateObject private var dragCtrl = DragScrollController()

    private var brandAccent: Color { AppThemeTokens.brandAccent(for: scheme) }
    private var signalDestructive: Color { AppThemeTokens.signalDestructive(for: scheme) }

    /// 自適應多欄：標準 iPhone 維持 3 欄，iPhone Duo 展開或 iPad 自動擴展
    private let columns = [
        GridItem(.adaptive(minimum: 112, maximum: 180), spacing: 4)
    ]

    private var displayedItems: [MediaItem] {
        showOnlySelected ? filteredItems.filter { selectedIDs.contains($0.id) } : filteredItems
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !showOnlySelected {
                    filterHeaderView
                }

                if isLoading {
                    Spacer()
                    ProgressView("正在掃描相簿與分類...")
                    Spacer()
                } else if displayedItems.isEmpty {
                    Spacer()
                    Text(showOnlySelected ? "尚未選取任何項目" : "找不到符合條件的相片或影片")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if showOnlySelected {
                        Button("返回全部相簿") {
                            withAnimation { showOnlySelected = false }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(brandAccent)
                        .padding(.top, 8)
                    }
                    Spacer()
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVGrid(columns: columns, spacing: 4) {
                                ForEach(displayedItems) { item in
                                    MediaThumbnailCell(
                                        item: item,
                                        isSelected: selectedIDs.contains(item.id),
                                        onToggleSelect: { toggleSelection(for: item) }
                                    )
                                    .id(item.id)
                                    .background(
                                        GeometryReader { g in
                                            Color.clear.preference(
                                                key: CellFrameKey.self,
                                                value: [item.id: g.frame(in: .named("GridSpace"))]
                                            )
                                        }
                                    )
                                    .onTapGesture {
                                        toggleSelection(for: item)
                                    }
                                    .onLongPressGesture(minimumDuration: 0.25) {
                                        previewTarget = item
                                    }
                                }
                            }
                            .padding(4)
                            .padding(.bottom, selectedIDs.isEmpty ? 12 : 84)
                        }
                        .scrollDisabled(isDragSelectMode && !showOnlySelected)
                        .background(
                            GeometryReader { g in
                                Color.clear
                                    .onAppear { gridHeight = g.size.height }
                                    .onChange(of: g.size.height) { _, h in gridHeight = h }
                            }
                        )
                        .coordinateSpace(name: "GridSpace")
                        .onPreferenceChange(CellFrameKey.self) { itemFrames = $0 }
                        .highPriorityGesture(
                            DragGesture(minimumDistance: 2)
                                .onChanged { val in
                                    guard val.startLocation.x > 24 else { return }
                                    if dragCtrl.dragStartID == nil {
                                        dragCtrl.startTimer { dir in handleAutoScroll(dir: dir, proxy: proxy) }
                                    }
                                    dragCtrl.handleDrag(
                                        val: val,
                                        frames: itemFrames,
                                        items: displayedItems,
                                        selectedIDs: &selectedIDs,
                                        gridHeight: gridHeight,
                                        proxy: proxy
                                    )
                                }
                                .onEnded { _ in dragCtrl.stopTimer() },
                            including: (isDragSelectMode && !showOnlySelected) ? .all : .subviews
                        )
                    }
                }
            }

            .liquidAmbientBackground()
            .overlay(alignment: .bottom) {
                if !selectedIDs.isEmpty {
                    bottomSelectionBar
                }
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .navigationTitle(
                showOnlySelected
                    ? "已選項目清單 (\(selectedIDs.count))"
                    : (isDragSelectMode ? "滑動多選中" : "點選多選 • 長按預覽")
            )
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "搜尋原檔案名（如 IMG_8671）")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: onReload) {
                        Label("重新掃描", systemImage: "arrow.clockwise")
                    }
                    .accessibilityLabel("重新掃描相簿")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成 (\(selectedIDs.count))") {
                        dismiss()
                    }
                    .bold()
                    .foregroundStyle(brandAccent)
                    .monospacedDigit()
                }
            }
            .confirmationDialog(
                "確定要從系統相簿刪除這 \(selectedIDs.count) 個項目嗎？",
                isPresented: $showDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button("移至「最近刪除」", role: .destructive) {
                    deleteAssets(items: filteredItems.filter { selectedIDs.contains($0.id) })
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("刪除後項目將移至 iOS「相片」App 的「最近刪除」相簿。")
            }
            .fullScreenCover(item: $previewTarget) { target in
                let startIdx = displayedItems.firstIndex(where: { $0.id == target.id }) ?? 0
                MediaPreviewSheet(items: displayedItems, currentIndex: startIdx, selectedIDs: $selectedIDs) {
                    deleteAssets(items: [$0])
                }
            }
        }
    }

    private func toggleSelection(for item: MediaItem) {
        if selectedIDs.contains(item.id) {
            selectedIDs.remove(item.id)
        } else {
            selectedIDs.insert(item.id)
        }
        if selectedIDs.isEmpty && showOnlySelected {
            showOnlySelected = false
        }
    }

    private var filterHeaderView: some View {
        VStack(spacing: 8) {
            HStack {
                Picker("類型", selection: $mediaTypeFilter) {
                    ForEach(MediaTypeFilter.allCases, id: \.self) {
                        Text($0.rawValue).tag($0)
                    }
                }
                .pickerStyle(.segmented)

                Toggle(isOn: $isDragSelectMode) {
                    Label("滑動多選", systemImage: "hand.draw")
                        .font(.caption.bold())
                }
                .toggleStyle(.button)
                .tint(brandAccent)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Menu {
                        ForEach(MinSizeFilter.allCases, id: \.self) { sz in
                            Button(sz.rawValue) { minSizeFilter = sz }
                        }
                    } label: {
                        filterChipLabel(text: minSizeFilter.rawValue, icon: "internaldrive", isActive: minSizeFilter != .all)
                    }

                    Menu {
                        Button("全部相簿") { selectedAlbum = nil }
                        ForEach(albums) { alb in
                            Button("\(alb.title) (\(alb.count))") { selectedAlbum = alb }
                        }
                    } label: {
                        filterChipLabel(text: selectedAlbum?.title ?? "全部相簿", icon: "rectangle.stack", isActive: selectedAlbum != nil)
                    }

                    Menu {
                        ForEach(MediaItem.SourceCategory.allCases) { cat in
                            Button(cat.rawValue) { sourceFilter = cat }
                        }
                    } label: {
                        filterChipLabel(text: sourceFilter.rawValue, icon: "camera.filters", isActive: sourceFilter != .all)
                    }

                    Menu {
                        ForEach(availableFormats, id: \.self) { fmt in
                            Button(fmt) { formatFilter = fmt }
                        }
                    } label: {
                        filterChipLabel(text: formatFilter, icon: "doc.text", isActive: formatFilter != "全部格式")
                    }

                    Menu {
                        ForEach(SortField.allCases, id: \.self) { f in
                            Button(f.rawValue) { sortField = f }
                        }
                        Divider()
                        ForEach(SortOrder.allCases, id: \.self) { o in
                            Button(o.rawValue) { sortOrder = o }
                        }
                    } label: {
                        filterChipLabel(
                            text: "\(sortField.rawValue) \(sortOrder == .descending ? "↓" : "↑")",
                            icon: "arrow.up.arrow.down",
                            isActive: true
                        )
                    }
                }
            }

            HStack {
                Text("符合：\(filteredItems.count)（已選 \(selectedIDs.count)）")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                Spacer()
                Button("全選") {
                    filteredItems.forEach { selectedIDs.insert($0.id) }
                }
                .font(.caption.bold())
                .foregroundStyle(brandAccent)

                if !selectedIDs.isEmpty {
                    Button("清空") {
                        selectedIDs.removeAll()
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 6)
                }
            }
        }
        .padding(10)
        .liquidGlassCard(cornerRadius: 18, interactive: false)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    private func filterChipLabel(text: String, icon: String, isActive: Bool) -> some View {
        Label(text, systemImage: icon)
            .font(.caption.bold())
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                isActive ? brandAccent.opacity(0.18) : Color.primary.opacity(0.06),
                in: Capsule()
            )
            .overlay(
                Capsule().stroke(isActive ? brandAccent.opacity(0.4) : Color.primary.opacity(0.08), lineWidth: 0.6)
            )
            .foregroundStyle(isActive ? brandAccent : .primary)
    }

    private var selectedTotalSizeText: String {
        let total = filteredItems
            .filter { selectedIDs.contains($0.id) }
            .reduce(Int64(0)) { $0 + $1.fileSize }
        return ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
    }

    private var bottomSelectionBar: some View {
        HStack(spacing: 0) {
            Button {
                selectedIDs.removeAll()
                showOnlySelected = false
            } label: {
                Image(systemName: "xmark")
                    .font(.headline)
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(LiquidSpringButtonStyle())
            .accessibilityLabel("取消全部選取")

            Divider()
                .frame(height: 24)

            Button {
                withAnimation(.spring(response: 0.3)) { showOnlySelected.toggle() }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: showOnlySelected ? "square.grid.3x3" : "checkmark.circle.fill")
                        .foregroundStyle(showOnlySelected ? brandAccent : AppThemeTokens.signalSuccess(for: scheme))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(showOnlySelected ? "返回全部相片" : "顯示已選 (\(selectedIDs.count))")
                            .font(.subheadline.bold())
                            .monospacedDigit()
                        Text("共 \(selectedTotalSizeText)")
                            .font(.caption2.bold())
                            .foregroundStyle(brandAccent)
                            .monospacedDigit()
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: 50)
                .foregroundStyle(.primary)
                .contentShape(Rectangle())
            }
            .buttonStyle(LiquidSpringButtonStyle())

            Divider()
                .frame(height: 24)

            Button {
                showDeleteConfirm = true
            } label: {
                Image(systemName: "trash")
                    .font(.headline)
                    .foregroundStyle(signalDestructive)
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(LiquidSpringButtonStyle())
            .accessibilityLabel("刪除已選項目")
        }
        .padding(.horizontal, 4)
        .liquidFloatingDock(cornerRadius: 26)
        .padding(.bottom, 8)
    }

    private func handleAutoScroll(dir: Int, proxy: ScrollViewProxy) {
        guard let loc = dragCtrl.lastDragLocation,
              let curID = itemFrames.first(where: { $0.value.contains(loc) })?.key,
              let curIdx = displayedItems.firstIndex(where: { $0.id == curID }) else { return }
        let targetIdx = max(0, min(displayedItems.count - 1, curIdx + (dir * 6)))
        withAnimation(.linear(duration: 0.12)) {
            proxy.scrollTo(displayedItems[targetIdx].id, anchor: dir > 0 ? .bottom : .top)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            dragCtrl.updateSelection(at: loc, frames: itemFrames, items: displayedItems, selectedIDs: &selectedIDs)
        }
    }

    private func deleteAssets(items: [MediaItem]) {
        PHPhotoLibrary.shared().performChanges({
            PHAssetChangeRequest.deleteAssets(items.map { $0.asset } as NSFastEnumeration)
        }) { ok, _ in
            if ok {
                DispatchQueue.main.async {
                    items.forEach { selectedIDs.remove($0.id) }
                    if selectedIDs.isEmpty { showOnlySelected = false }
                    onReload()
                }
            }
        }
    }
}

struct CellFrameKey: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}
