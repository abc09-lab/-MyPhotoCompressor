import SwiftUI
import Photos

struct MediaBrowserSheet: View {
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
    @State private var itemFrames: [String: CGRect] = [:]
    @State private var gridHeight: CGFloat = 600
    @StateObject private var dragCtrl = DragScrollController()

    private let columns = [
        GridItem(.flexible(), spacing: 4),
        GridItem(.flexible(), spacing: 4),
        GridItem(.flexible(), spacing: 4)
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
                        .foregroundColor(.secondary)
                    if showOnlySelected {
                        Button("返回全部相簿") {
                            withAnimation { showOnlySelected = false }
                        }
                        .buttonStyle(.borderedProminent)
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
                            .padding(.bottom, selectedIDs.isEmpty ? 8 : 74)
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
            .overlay(alignment: .bottom) {
                if !selectedIDs.isEmpty {
                    bottomSelectionBar
                }
            }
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
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("重新掃描相簿")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成 (\(selectedIDs.count))") {
                        dismiss()
                    }
                    .bold()
                }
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
        VStack(spacing: 6) {
            HStack {
                Picker("類型", selection: $mediaTypeFilter) {
                    ForEach(MediaTypeFilter.allCases, id: \.self) {
                        Text($0.rawValue).tag($0)
                    }
                }
                .pickerStyle(.segmented)

                Toggle(isOn: $isDragSelectMode) {
                    Label("滑動多選", systemImage: "hand.draw")
                        .font(.caption)
                        .bold()
                }
                .toggleStyle(.button)
                .tint(.orange)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Menu {
                        ForEach(MinSizeFilter.allCases, id: \.self) { sz in
                            Button(sz.rawValue) { minSizeFilter = sz }
                        }
                    } label: {
                        Label(minSizeFilter.rawValue, systemImage: "internaldrive")
                            .font(.caption)
                            .padding(6)
                            .background(minSizeFilter != .all ? Color.orange.opacity(0.2) : Color(.systemGray5))
                            .cornerRadius(8)
                    }
                    Menu {
                        Button("全部相簿") { selectedAlbum = nil }
                        ForEach(albums) { alb in
                            Button("\(alb.title) (\(alb.count))") { selectedAlbum = alb }
                        }
                    } label: {
                        Label(selectedAlbum?.title ?? "全部相簿", systemImage: "rectangle.stack")
                            .font(.caption)
                            .padding(6)
                            .background(selectedAlbum != nil ? Color.purple.opacity(0.2) : Color(.systemGray5))
                            .cornerRadius(8)
                    }

                    Menu {
                        ForEach(MediaItem.SourceCategory.allCases) { cat in
                            Button(cat.rawValue) { sourceFilter = cat }
                        }
                    } label: {
                        Label(sourceFilter.rawValue, systemImage: "camera.filters")
                            .font(.caption)
                            .padding(6)
                            .background(Color(.systemGray5))
                            .cornerRadius(8)
                    }

                    Menu {
                        ForEach(availableFormats, id: \.self) { fmt in
                            Button(fmt) { formatFilter = fmt }
                        }
                    } label: {
                        Label(formatFilter, systemImage: "doc.text")
                            .font(.caption)
                            .padding(6)
                            .background(Color(.systemGray5))
                            .cornerRadius(8)
                    }

                    Menu {
                        ForEach(SortField.allCases, id: .self) { f in
                            Button(f.rawValue) { sortField = f }
                        }
                        Divider()
                        ForEach(SortOrder.allCases, id: .self) { o in
                            Button(o.rawValue) { sortOrder = o }
                        }
                    } label: {
                        Label("\(sortField.rawValue) \(sortOrder == .descending ? "↓" : "↑")", systemImage: "arrow.up.arrow.down")
                            .font(.caption)
                            .padding(6)
                            .background(Color.blue.opacity(0.15))
                            .foregroundColor(.blue)
                            .cornerRadius(8)
                    }
                }
            }

            HStack {
                Text("符合：\(filteredItems.count)（已選 \(selectedIDs.count)）")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Button("全選") {
                    filteredItems.forEach { selectedIDs.insert($0.id) }
                }
                .font(.caption)
                .bold()

                if !selectedIDs.isEmpty {
                    Button("清空") {
                        selectedIDs.removeAll()
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.leading, 6)
                }
            }
        }
        .padding(10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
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
                .frame(height: 22)

            Button {
                withAnimation(.spring(response: 0.3)) { showOnlySelected.toggle() }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: showOnlySelected ? "square.grid.3x3" : "checkmark.circle.fill")
                    Text(showOnlySelected ? "返回全部相片" : "顯示已選項目 (\(selectedIDs.count))")
                        .font(.subheadline.bold())
                }
                .padding(.horizontal, 16)
                .frame(height: 48)
                .foregroundColor(showOnlySelected ? .accentColor : .primary)
                .contentShape(Rectangle())
            }
            .buttonStyle(LiquidSpringButtonStyle())

            Divider()
                .frame(height: 22)

            Button {
                deleteAssets(items: filteredItems.filter { selectedIDs.contains($0.id) })
            } label: {
                Image(systemName: "trash")
                    .font(.headline)
                    .foregroundColor(.red)
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(LiquidSpringButtonStyle())
            .accessibilityLabel("刪除已選項目")
        }
        .padding(.horizontal, 4)
        .liquidGlassCapsule(interactive: true)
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
