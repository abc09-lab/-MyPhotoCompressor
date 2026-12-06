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
    @Binding var sortField: SortField
    @Binding var sortOrder: SortOrder

    let albums: [AlbumOption]
    let availableFormats: [String]
    let filteredItems: [MediaItem]
    let onReload: () -> Void

    @State private var previewTarget: MediaItem?
    @State private var isDragSelectMode = false
    @State private var itemFrames: [String: CGRect] = [:]
    @State private var gridHeight: CGFloat = 600
    @StateObject private var dragCtrl = DragScrollController()

    private let columns = [GridItem(.flexible(), spacing: 4), GridItem(.flexible(), spacing: 4), GridItem(.flexible(), spacing: 4)]

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                VStack(spacing: 6) {
                    HStack {
                        Picker("類型", selection: $mediaTypeFilter) {
                            ForEach(MediaTypeFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented)
                        Toggle(isOn: $isDragSelectMode) {
                            Label("滑動多選", systemImage: "hand.draw").font(.caption).bold()
                        }.toggleStyle(.button).tint(.orange)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            Menu {
                                Button("全部相簿") { selectedAlbum = nil }
                                ForEach(albums) { alb in Button("\(alb.title) (\(alb.count))") { selectedAlbum = alb } }
                            } label: {
                                Label(selectedAlbum?.title ?? "全部相簿", systemImage: "rectangle.stack")
                                    .font(.caption).padding(6).background(selectedAlbum != nil ? Color.purple.opacity(0.2) : Color(.systemGray5)).cornerRadius(8)
                            }
                            Menu {
                                ForEach(MediaItem.SourceCategory.allCases) { cat in Button(cat.rawValue) { sourceFilter = cat } }
                            } label: {
                                Label(sourceFilter.rawValue, systemImage: "camera.filters").font(.caption).padding(6).background(Color(.systemGray5)).cornerRadius(8)
                            }
                            Menu {
                                ForEach(availableFormats, id: \.self) { fmt in Button(fmt) { formatFilter = fmt } }
                            } label: {
                                Label(formatFilter, systemImage: "doc.text").font(.caption).padding(6).background(Color(.systemGray5)).cornerRadius(8)
                            }
                            Menu {
                                ForEach(SortField.allCases, id: \.self) { f in Button(f.rawValue) { sortField = f } }
                                Divider()
                                ForEach(SortOrder.allCases, id: \.self) { o in Button(o.rawValue) { sortOrder = o } }
                            } label: {
                                Label("\(sortField.rawValue) \(sortOrder == .descending ? "↓" : "↑")", systemImage: "arrow.up.arrow.down")
                                    .font(.caption).padding(6).background(Color.blue.opacity(0.15)).foregroundColor(.blue).cornerRadius(8)
                            }
                        }
                    }

                    HStack {
                        Text("符合：\(filteredItems.count)（已選 \(selectedIDs.count)）").font(.caption).foregroundColor(.secondary)
                        Spacer()
                        Button("全選") { filteredItems.forEach { selectedIDs.insert($0.id) } }.font(.caption).bold()
                        if !selectedIDs.isEmpty {
                            Button("取消") { selectedIDs.removeAll() }.font(.caption).foregroundColor(.secondary).padding(.leading, 4)
                            Button("刪除(\(selectedIDs.count))") { deleteAssets(items: filteredItems.filter { selectedIDs.contains($0.id) }) }
                                .font(.caption).bold().foregroundColor(.red).padding(.leading, 6)
                        }
                    }
                }.padding(.horizontal).padding(.vertical, 6).background(Color(.systemGroupedBackground))

                if isLoading {
                    Spacer(); ProgressView("正在掃描相簿與分類..."); Spacer()
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVGrid(columns: columns, spacing: 4) {
                                ForEach(filteredItems) { item in
                                    MediaThumbnailCell(item: item, isSelected: selectedIDs.contains(item.id))
                                        .id(item.id)
                                        .background(GeometryReader { geo in
                                            Color.clear.preference(key: CellFrameKey.self, value: [item.id: geo.frame(in: .named("GridSpace"))])
                                        })
                                        .onTapGesture {
                                            if selectedIDs.contains(item.id) { selectedIDs.remove(item.id) } else { selectedIDs.insert(item.id) }
                                        }
                                        .onLongPressGesture(minimumDuration: 0.25) { previewTarget = item }
                                }
                            }.padding(4)
                        }
                        .scrollDisabled(isDragSelectMode)
                        .background(GeometryReader { g in Color.clear.onAppear { gridHeight = g.size.height }.onChange(of: g.size.height) { gridHeight = $0 } })
                        .coordinateSpace(name: "GridSpace")
                        .onPreferenceChange(CellFrameKey.self) { itemFrames = $0 }
                        .highPriorityGesture(isDragSelectMode ? makeDragGesture(proxy: proxy) : nil)
                    }
                }
            }
            .navigationTitle(isDragSelectMode ? "滑動多選中（拖至頂/底自動捲動）" : "點選多選 • 長按預覽").navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "搜尋原檔案名（如 IMG_8671）")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { Button(action: onReload) { Image(systemName: "arrow.clockwise") } }
                ToolbarItem(placement: .navigationBarTrailing) { Button("完成 (\(selectedIDs.count))") { dismiss() }.bold() }
            }
            .fullScreenCover(item: $previewTarget) { target in
                let startIdx = filteredItems.firstIndex(where: { $0.id == target.id }) ?? 0
                MediaPreviewSheet(items: filteredItems, currentIndex: startIdx, selectedIDs: $selectedIDs) { deleteAssets(items: [$0]) }
            }
        }
    }

    private func makeDragGesture(proxy: ScrollViewProxy) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { val in
                if dragCtrl.dragStartID == nil {
                    if let hit = itemFrames.first(where: { $0.value.contains(val.startLocation) })?.key {
                        dragCtrl.dragStartID = hit
                        dragCtrl.dragIsSelecting = !selectedIDs.contains(hit)
                        dragCtrl.dragInitialSelected = selectedIDs
                        dragCtrl.startTimer { dir in
                            handleAutoScroll(dir: dir, proxy: proxy)
                        }
                    }
                }
                dragCtrl.lastDragLocation = val.location
                if val.location.y < 70 { dragCtrl.autoScrollDirection = -1 }
                else if val.location.y > gridHeight - 70 { dragCtrl.autoScrollDirection = 1 }
                else { dragCtrl.autoScrollDirection = 0 }
                updateSelection(at: val.location)
            }
            .onEnded { _ in dragCtrl.stopTimer() }
    }

    private func handleAutoScroll(dir: Int, proxy: ScrollViewProxy) {
        guard let loc = dragCtrl.lastDragLocation,
              let curID = itemFrames.first(where: { $0.value.contains(loc) })?.key,
              let curIdx = filteredItems.firstIndex(where: { $0.id == curID }) else { return }
        let targetIdx = max(0, min(filteredItems.count - 1, curIdx + (dir * 6)))
        withAnimation(.linear(duration: 0.12)) { proxy.scrollTo(filteredItems[targetIdx].id, anchor: dir > 0 ? .bottom : .top) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { updateSelection(at: loc) }
    }

    private func updateSelection(at point: CGPoint) {
        guard let startID = dragCtrl.dragStartID,
              let startIdx = filteredItems.firstIndex(where: { $0.id == startID }),
              let curID = itemFrames.first(where: { $0.value.contains(point) })?.key,
              let curIdx = filteredItems.firstIndex(where: { $0.id == curID }) else { return }
        var nextSet = dragCtrl.dragInitialSelected
        for idx in min(startIdx, curIdx)...max(startIdx, curIdx) {
            let id = filteredItems[idx].id
            if dragCtrl.dragIsSelecting { nextSet.insert(id) } else { nextSet.remove(id) }
        }
        selectedIDs = nextSet
    }

    private func deleteAssets(items: [MediaItem]) {
        PHPhotoLibrary.shared().performChanges({ PHAssetChangeRequest.deleteAssets(items.map { $0.asset } as NSFastEnumeration) }) { ok, _ in
            if ok { DispatchQueue.main.async { items.forEach { selectedIDs.remove($0.id) }; onReload() } }
        }
    }
}

struct CellFrameKey: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
