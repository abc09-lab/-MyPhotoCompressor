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
    @State private var dragStartID: String?
    @State private var dragIsSelecting = true
    @State private var dragInitialSelected: Set<String> = []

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
                            Label("滑動多選", systemImage: "hand.draw")
                                .font(.caption).bold()
                        }
                        .toggleStyle(.button)
                        .tint(.orange)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            Menu {
                                Button("全部相簿") { selectedAlbum = nil }
                                ForEach(albums) { alb in
                                    Button("\(alb.title) (\(alb.count))") { selectedAlbum = alb }
                                }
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
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 4) {
                            ForEach(filteredItems) { item in
                                MediaThumbnailCell(item: item, isSelected: selectedIDs.contains(item.id))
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
                    .coordinateSpace(name: "GridSpace")
                    .onPreferenceChange(CellFrameKey.self) { itemFrames = $0 }
                    .simultaneousGesture(isDragSelectMode ? dragSelectGesture : nil)
                }
            }
            .navigationTitle(isDragSelectMode ? "手指橫/上下掃多選" : "點選多選 • 長按預覽").navigationBarTitleDisplayMode(.inline)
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

    private var dragSelectGesture: some Gesture {
        DragGesture(minimumDistance: 5)
            .onChanged { val in
                if dragStartID == nil {
                    if let hit = itemFrames.first(where: { $0.value.contains(val.startLocation) })?.key {
                        dragStartID = hit
                        dragIsSelecting = !selectedIDs.contains(hit)
                        dragInitialSelected = selectedIDs
                    }
                }
                guard let startID = dragStartID,
                      let startIdx = filteredItems.firstIndex(where: { $0.id == startID }),
                      let curID = itemFrames.first(where: { $0.value.contains(val.location) })?.key,
                      let curIdx = filteredItems.firstIndex(where: { $0.id == curID }) else { return }

                let range = min(startIdx, curIdx)...max(startIdx, curIdx)
                var nextSet = dragInitialSelected
                for idx in range {
                    let id = filteredItems[idx].id
                    if dragIsSelecting { nextSet.insert(id) } else { nextSet.remove(id) }
                }
                selectedIDs = nextSet
            }
            .onEnded { _ in dragStartID = nil }
    }

    private func deleteAssets(items: [MediaItem]) {
        PHPhotoLibrary.shared().performChanges({ PHAssetChangeRequest.deleteAssets(items.map { $0.asset } as NSFastEnumeration) }) { ok, _ in
            if ok { DispatchQueue.main.async { items.forEach { selectedIDs.remove($0.id) }; onReload() } }
        }
    }
}

struct CellFrameKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) { value.merge(nextValue()) { $1 } }
}
