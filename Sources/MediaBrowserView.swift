import SwiftUI
import Photos

struct MediaBrowserSheet: View {
    @Environment(\.dismiss) var dismiss
    @Binding var selectedIDs: Set<String>
    @Binding var isLoading: Bool
    @Binding var searchText: String
    @Binding var mediaTypeFilter: MediaTypeFilter
    @Binding var sourceFilter: MediaItem.SourceCategory
    @Binding var formatFilter: String
    @Binding var sortField: SortField
    @Binding var sortOrder: SortOrder

    let availableFormats: [String]
    let filteredItems: [MediaItem]
    let onReload: () -> Void

    @State private var previewTarget: MediaItem?

    private let columns = [GridItem(.flexible(), spacing: 4), GridItem(.flexible(), spacing: 4), GridItem(.flexible(), spacing: 4)]

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                VStack(spacing: 8) {
                    Picker("類型", selection: $mediaTypeFilter) {
                        ForEach(MediaTypeFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)

                    HStack {
                        Menu {
                            ForEach(MediaItem.SourceCategory.allCases) { cat in Button(cat.rawValue) { sourceFilter = cat } }
                        } label: {
                            Label(sourceFilter.rawValue, systemImage: "folder").font(.caption).padding(6).background(Color(.systemGray5)).cornerRadius(8)
                        }
                        Menu {
                            ForEach(availableFormats, id: \.self) { fmt in Button(fmt) { formatFilter = fmt } }
                        } label: {
                            Label(formatFilter, systemImage: "doc.text").font(.caption).padding(6).background(Color(.systemGray5)).cornerRadius(8)
                        }
                        Spacer()
                        Menu {
                            ForEach(SortField.allCases, id: \.self) { f in Button(f.rawValue) { sortField = f } }
                            Divider()
                            ForEach(SortOrder.allCases, id: \.self) { o in Button(o.rawValue) { sortOrder = o } }
                        } label: {
                            Label("\(sortField.rawValue) \(sortOrder == .descending ? "↓" : "↑")", systemImage: "arrow.up.arrow.down")
                                .font(.caption).padding(6).background(Color.blue.opacity(0.15)).foregroundColor(.blue).cornerRadius(8)
                        }
                    }

                    HStack {
                        Text("符合：\(filteredItems.count) 項（已選 \(selectedIDs.count)）").font(.caption).foregroundColor(.secondary)
                        Spacer()
                        Button("全選") { filteredItems.forEach { selectedIDs.insert($0.id) } }.font(.caption).bold()
                        if !selectedIDs.isEmpty {
                            Button("取消") { selectedIDs.removeAll() }.font(.caption).foregroundColor(.secondary).padding(.leading, 4)
                            Button("直接刪除(\(selectedIDs.count))") { deleteAssets(items: filteredItems.filter { selectedIDs.contains($0.id) }) }
                                .font(.caption).bold().foregroundColor(.red).padding(.leading, 6)
                        }
                    }
                }.padding(.horizontal).padding(.vertical, 8).background(Color(.systemGroupedBackground))

                if isLoading {
                    Spacer(); ProgressView("正在掃描相簿..."); Spacer()
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 4) {
                            ForEach(filteredItems) { item in
                                MediaThumbnailCell(
                                    item: item,
                                    isSelected: selectedIDs.contains(item.id)
                                )
                                .onTapGesture {
                                    toggleSelection(item.id)
                                }
                                .onLongPressGesture(minimumDuration: 0.25) {
                                    previewTarget = item
                                }
                            }
                        }.padding(4)
                    }
                }
            }
            .navigationTitle("點選多選 • 長按預覽").navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "搜尋原檔案名（如 IMG_8671）")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { Button(action: onReload) { Image(systemName: "arrow.clockwise") } }
                ToolbarItem(placement: .navigationBarTrailing) { Button("完成 (\(selectedIDs.count))") { dismiss() }.bold() }
            }
            .fullScreenCover(item: $previewTarget) { target in
                let startIdx = filteredItems.firstIndex(where: { $0.id == target.id }) ?? 0
                MediaPreviewSheet(items: filteredItems, currentIndex: startIdx, selectedIDs: $selectedIDs) { singleItem in
                    deleteAssets(items: [singleItem])
                }
            }
        }
    }

    private func toggleSelection(_ id: String) {
        if selectedIDs.contains(id) { selectedIDs.remove(id) } else { selectedIDs.insert(id) }
    }

    private func deleteAssets(items: [MediaItem]) {
        let assets = items.map { $0.asset }
        PHPhotoLibrary.shared().performChanges({
            PHAssetChangeRequest.deleteAssets(assets as NSFastEnumeration)
        }) { success, _ in
            if success {
                DispatchQueue.main.async {
                    items.forEach { selectedIDs.remove($0.id) }
                    onReload()
                }
            }
        }
    }
}
