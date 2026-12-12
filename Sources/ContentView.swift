import SwiftUI
import Photos

struct ContentView: View {
    @Environment(\.colorScheme) private var scheme
    @StateObject private var vm = AppViewModel()
    @AppStorage("appLanguage") private var appLang: AppLang = .zh
    @State private var selectedTab = 0
    @State private var searchText = ""
    @State private var mediaTypeFilter: MediaTypeFilter = .all
    @State private var sourceFilter: MediaItem.SourceCategory = .all
    @State private var selectedAlbum: AlbumOption? = nil
    @State private var formatFilter = "全部格式"
    @State private var minSizeFilter: MinSizeFilter = .all
    @State private var sortField: SortField = .fileSize
    @State private var sortOrder: SortOrder = .descending
    @State private var showPickerSheet = false
    @State private var showGuideSheet = false
    @State private var showCompareSheet = false
    @State private var showAICleaner = false
    @State private var photoFormat: PhotoOutputFormat = .original
    @State private var photoQuality: Double = 0.75
    @State private var photoScale: Double = 1.0
    @State private var convertLiveToStatic = true
    @State private var videoResolution: VideoResolutionOption = .p1080
    @State private var videoCodec: VideoCodecOption = .hevc
    @State private var targetMbps: Double = 0
    @State private var origActionMode: OriginalActionMode = .moveToFiles

    private var t: L10n { L10n(lang: appLang) }
    private var brandAccent: Color { AppThemeTokens.brandAccent(for: scheme) }
    private var auroraSecondary: Color { AppThemeTokens.auroraSecondary(for: scheme) }
    private var signalSuccess: Color { AppThemeTokens.signalSuccess(for: scheme) }
    private var signalDestructive: Color { AppThemeTokens.signalDestructive(for: scheme) }

    private var availableFormats: [String] {
        ["全部格式"] + Set(vm.allItems.map { $0.formatExtension.uppercased() }).filter { !$0.isEmpty }.sorted()
    }

    private var filteredAndSortedItems: [MediaItem] {
        vm.allItems.filter { item in
            item.fileSize >= minSizeFilter.minBytes &&
            (selectedAlbum == nil || selectedAlbum!.assetIDs.contains(item.id)) &&
            (mediaTypeFilter == .all || (mediaTypeFilter == .photo && !item.isVideo) || (mediaTypeFilter == .video && item.isVideo)) &&
            (sourceFilter == .all || item.sourceCategory == sourceFilter) &&
            (formatFilter == "全部格式" || item.formatExtension.uppercased() == formatFilter) &&
            (searchText.isEmpty || item.filename.localizedCaseInsensitiveContains(searchText))
        }.sorted { a, b in
            sortField == .fileSize
                ? (sortOrder == .descending ? a.fileSize > b.fileSize : a.fileSize < b.fileSize)
                : (sortOrder == .descending ? a.creationDate > b.creationDate : a.creationDate < b.creationDate)
        }
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            compressTabView
                .tabItem { Label(appLang == .en ? "Compress" : "壓縮", systemImage: "arrow.down.circle.fill") }
                .tag(0)
            ArchiveCenterView(selectedItems: vm.selectedItemsList, isEN: appLang == .en, showDoneButton: false)
                .tabItem { Label(appLang == .en ? "Archive" : "封存", systemImage: "archivebox.fill") }
                .tag(1)
            ToolboxTabView(vm: vm, isEN: appLang == .en, onOpenBrowser: openBrowser) { newAssetId in
                selectedTab = 0
                vm.loadPhotoLibrary(force: true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    vm.selectedIDs = [newAssetId]
                }
            }
            .tabItem { Label(appLang == .en ? "Toolbox" : "工具", systemImage: "square.grid.2x2.fill") }
            .tag(2)
        }
        .tint(brandAccent)
        .sheet(isPresented: $showPickerSheet) {
            MediaBrowserSheet(
                selectedIDs: $vm.selectedIDs,
                isLoading: $vm.isLoadingLibrary,
                searchText: $searchText,
                mediaTypeFilter: $mediaTypeFilter,
                sourceFilter: $sourceFilter,
                selectedAlbum: $selectedAlbum,
                formatFilter: $formatFilter,
                minSizeFilter: $minSizeFilter,
                sortField: $sortField,
                sortOrder: $sortOrder,
                albums: vm.albums,
                availableFormats: availableFormats,
                filteredItems: filteredAndSortedItems,
                onReload: { vm.loadPhotoLibrary(force: true) }
            )
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showGuideSheet) {
            GuideAndUpdateSheet()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showCompareSheet) {
            if let sample = vm.selectedItemsList.first(where: { !$0.isVideo }) {
                ComparePreviewSheet(item: sample, format: photoFormat, quality: photoQuality, scale: photoScale)
                    .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: $showAICleaner) {
            AICleanerSheet(vm: vm, isEN: appLang == .en)
                .presentationDragIndicator(.visible)
        }
        .onAppear {
            cleanTempDirectory()
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
                if (status == .authorized || status == .limited) && vm.allItems.isEmpty {
                    Task { @MainActor in vm.loadPhotoLibrary() }
                }
            }
        }
        .alert(appLang == .en ? "Notice" : "處理提示", isPresented: Binding(
            get: { vm.batchErrorMsg != nil },
            set: { if !$0 { vm.batchErrorMsg = nil } }
        )) {
            Button(appLang == .en ? "OK" : "明白", role: .cancel) { vm.batchErrorMsg = nil }
        } message: {
            Text(vm.batchErrorMsg ?? "")
        }
    }

    private func cleanTempDirectory() {
        let tmp = FileManager.default.temporaryDirectory
        if let files = try? FileManager.default.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil) {
            files.forEach { try? FileManager.default.removeItem(at: $0) }
        }
    }

    private func openBrowser() {
        if vm.allItems.isEmpty && !vm.isLoadingLibrary { vm.loadPhotoLibrary() }
        showPickerSheet = true
    }

    private func shortFormatTitle(_ fmt: PhotoOutputFormat) -> String {
        switch fmt {
        case .original: return appLang == .en ? "Original" : "保持原格式"
        case .jpeg: return "JPEG"
        case .heif: return "HEIF / HEIC"
        }
    }

    private var compressTabView: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    selectionHeroCard
                    aiCleanerEntryCard
                    presetChipsRow
                    compressionSettingsCard
                }
                .padding(.horizontal)
                .padding(.top, 4)
                .padding(.bottom, 175)
            }
            .allowsHitTesting(!vm.isProcessing)
            .liquidAmbientBackground()
            .navigationTitle(t.appTitle)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { appLang = (appLang == .zh ? .en : .zh) } label: {
                        Label(appLang == .zh ? "EN" : "繁中", systemImage: "globe").font(.caption.bold())
                    }
                    .accessibilityLabel(appLang == .zh ? "Switch to English" : "切換至繁體中文")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showGuideSheet = true } label: {
                        Label(t.guideBtn, systemImage: "questionmark.circle")
                    }
                }
            }
            .safeAreaInset(edge: .bottom) { bottomActionBar }
        }
    }

    private var selectionHeroCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(vm.selectedIDs.isEmpty ? t.openBrowser : t.selectedCount(vm.selectedIDs.count))
                        .font(.title3.bold())
                    Text(vm.selectedIDs.isEmpty
                         ? (appLang == .en ? "Tap to scan & batch select large files" : "點擊前往相簿篩選大檔案")
                         : "\(t.selectedSizeLabel) \(ByteCountFormatter.string(fromByteCount: vm.selectedTotalSize, countStyle: .file))")
                        .font(.subheadline)
                        .foregroundStyle(vm.selectedIDs.isEmpty ? AnyShapeStyle(.secondary) : AnyShapeStyle(brandAccent))
                }
                Spacer()
                Button(action: openBrowser) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(brandAccent)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(LiquidSpringButtonStyle())
                .accessibilityLabel(t.openBrowser)
            }
            if !vm.selectedIDs.isEmpty {
                HStack(spacing: 8) {
                    Text(vm.selectedFormatBadge)
                        .font(.caption.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(brandAccent.opacity(0.15))
                        .foregroundStyle(brandAccent)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    if vm.selectedItemsList.contains(where: { !$0.isVideo }) {
                        Button { showCompareSheet = true } label: {
                            Label(appLang == .en ? "Compare" : "畫質對比", systemImage: "rectangle.split.2x1")
                                .font(.caption.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Color.secondary.opacity(0.15))
                                .foregroundStyle(.primary)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(LiquidSpringButtonStyle())
                    }
                    Spacer()
                    Button(t.clearSelection, role: .destructive) { vm.selectedIDs.removeAll() }
                        .font(.caption.bold())
                        .foregroundStyle(signalDestructive)
                        .frame(minHeight: 32)
                }
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.primary.opacity(0.06), lineWidth: 1))
    }


    private var aiCleanerEntryCard: some View {
        Button {
            if vm.allItems.isEmpty && !vm.isLoadingLibrary { vm.loadPhotoLibrary() }
            showAICleaner = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.title3)
                    .foregroundStyle(auroraSecondary)
                    .frame(width: 34, height: 34)
                    .background(auroraSecondary.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(appLang == .en ? "AI Smart Burst & Duplicate Cleaner" : "AI 智能篩選相似連拍相")
                        .font(.subheadline.bold())
                        .foregroundStyle(.primary)
                    Text(appLang == .en ? "Auto-pick best portrait & clear duplicates" : "自動挑出最佳人像，一鍵清理重複連拍")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.primary.opacity(0.06), lineWidth: 1))
        }
        .buttonStyle(LiquidSpringButtonStyle())
    }

    private var presetChipsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                presetChip(appLang == .en ? "Light (85%)" : "無感微壓", icon: "sparkles") {
                    photoQuality = 0.85; photoScale = 1.0; videoResolution = .p1080; targetMbps = 0
                }
                presetChip(appLang == .en ? "Social Share" : "社交傳送", icon: "paperplane") {
                    photoQuality = 0.70; photoScale = 0.8; videoResolution = .p1080; targetMbps = 8
                }
                presetChip(appLang == .en ? "Max Save" : "極限清位", icon: "bolt") {
                    photoQuality = 0.55; photoScale = 0.7; videoResolution = .p720; targetMbps = 4; convertLiveToStatic = true
                }
            }
        }
    }

    private var compressionSettingsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Text(t.sec2Title).font(.headline)
                Picker(t.outputFormat, selection: $photoFormat) {
                    ForEach(PhotoOutputFormat.allCases, id: \.self) { Text(shortFormatTitle($0)).tag($0) }
                }
                .pickerStyle(.segmented)

                VStack(alignment: .leading, spacing: 4) {
                    Text(t.photoQuality(Int(photoQuality * 100))).font(.subheadline).monospacedDigit()
                    Slider(value: $photoQuality, in: 0.3...0.95, step: 0.05).tint(brandAccent)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(t.photoScale(Int(photoScale * 100))).font(.subheadline).monospacedDigit()
                    Slider(value: $photoScale, in: 0.5...1.0, step: 0.1).tint(brandAccent)
                }
                Toggle(appLang == .en ? "Live to Static (\(vm.selectedLivePhotoCount))" : "原況相片轉靜態（已選 \(vm.selectedLivePhotoCount) 張）", isOn: $convertLiveToStatic)
                    .font(.subheadline).tint(brandAccent)
            }

            Divider()

            VStack(alignment: .leading, spacing: 12) {
                Text(t.sec3Title).font(.headline)
                HStack {
                    Text(t.maxRes).font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    Picker(t.maxRes, selection: $videoResolution) {
                        ForEach(VideoResolutionOption.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .tint(brandAccent)
                }
                HStack {
                    Text(t.videoCodec).font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    Picker(t.videoCodec, selection: $videoCodec) {
                        ForEach(VideoCodecOption.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .tint(brandAccent)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(targetMbps == 0 ? (appLang == .en ? "Bitrate: Auto" : "目標碼率：自動最佳化") : "目標碼率上限：\(Int(targetMbps)) Mbps")
                        .font(.subheadline).monospacedDigit()
                    Slider(value: $targetMbps, in: 0...30, step: 2).tint(brandAccent)
                    Text(appLang == .en ? "Note: iOS export bitrate is a target estimate." : "註：iOS 系統匯出碼率為參考上限，實際大小視畫面複雜度而定")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }

            Divider()

            HStack {
                Text(appLang == .en ? "Original Action" : "原檔處理").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                Picker(appLang == .en ? "Original Action" : "原檔處理", selection: $origActionMode) {
                    ForEach(OriginalActionMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .tint(brandAccent)
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.primary.opacity(0.06), lineWidth: 1))
    }

    private func presetChip(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.caption.bold())
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .foregroundStyle(.primary)
                .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                .overlay(Capsule().stroke(Color.primary.opacity(0.08), lineWidth: 1))
        }
        .buttonStyle(LiquidSpringButtonStyle())
    }

    private var isDestructiveMode: Bool {
        origActionMode.rawValue.contains("刪") || origActionMode.rawValue.lowercased().contains("delete")
    }

    private var bottomActionBar: some View {
        let est = vm.estimateCompressedSize(
            photoFormat: photoFormat, photoQuality: photoQuality, photoScale: photoScale,
            convertLiveToStatic: convertLiveToStatic, videoRes: videoResolution,
            videoCodec: videoCodec, targetMbps: targetMbps
        )

        return VStack(spacing: 8) {
            if vm.isProcessing {
                VStack(spacing: 5) {
                    HStack(spacing: 8) {
                        Text(vm.progressText).font(.caption2.bold()).foregroundStyle(.primary).lineLimit(1)
                        Spacer()
                        Text("\(Int(vm.batchProgress * 100))%")
                            .font(.caption2.bold().monospacedDigit())
                            .foregroundStyle(brandAccent)
                        Button { vm.cancelBatchProcessing() } label: {
                            Label(appLang == .en ? "Stop" : "停止", systemImage: "stop.circle.fill")
                                .font(.caption2.bold()).padding(.horizontal, 8).padding(.vertical, 3)
                                .background(signalDestructive.opacity(0.16)).foregroundStyle(signalDestructive).clipShape(Capsule())
                        }
                        .buttonStyle(LiquidSpringButtonStyle())
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.primary.opacity(0.10))
                            Capsule()
                                .fill(LinearGradient(colors: [brandAccent, auroraSecondary], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(8, geo.size.width * CGFloat(vm.batchProgress)))
                                .animation(.easeOut(duration: 0.25), value: vm.batchProgress)
                        }
                    }
                    .frame(height: 5)
                }
            } else if !vm.selectedIDs.isEmpty && est.savedBytes > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.down.right.circle.fill")
                        .font(.caption)
                        .foregroundStyle(signalSuccess)
                    let estStr = ByteCountFormatter.string(fromByteCount: est.estimatedBytes, countStyle: .file)
                    let saveStr = ByteCountFormatter.string(fromByteCount: est.savedBytes, countStyle: .file)
                    Text(appLang == .en ? "Est. \(estStr) (Save ~\(saveStr))" : "預計壓縮後約 \(estStr)（可省下 ~\(saveStr)）")
                        .font(.caption.bold())
                        .foregroundStyle(signalSuccess)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Spacer()
                }
            } else if vm.savedBytes > 0 || !vm.progressText.isEmpty {
                HStack(spacing: 8) {
                    Text(vm.progressText).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    Spacer()
                    if vm.savedBytes > 0 {
                        Text(t.savedTotal(ByteCountFormatter.string(fromByteCount: vm.savedBytes, countStyle: .file)))
                            .font(.caption2.bold()).foregroundStyle(signalSuccess).monospacedDigit()
                    }
                }
            }

            if isDestructiveMode && !vm.selectedIDs.isEmpty && !vm.isProcessing {
                LiquidSlideToConfirm(
                    title: appLang == .en ? "Slide to Compress & Delete" : "向右滑動壓縮並刪除原片",
                    icon: "trash.fill",
                    accentColor: signalDestructive
                ) { runCompression() }
            } else {
                Button(action: runCompression) {
                    HStack {
                        if vm.isProcessing { ProgressView().tint(.white).padding(.trailing, 6) }
                        Text(vm.isProcessing ? t.processingBtn : t.startBtn(vm.selectedIDs.count))
                            .font(.headline).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .foregroundStyle(vm.selectedIDs.isEmpty ? Color.secondary : Color.white)
                }
                .buttonStyle(LiquidGlassProminentButtonStyle(accent: brandAccent, isDisabled: vm.selectedIDs.isEmpty || vm.isProcessing))
                .disabled(vm.selectedIDs.isEmpty || vm.isProcessing)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .liquidFloatingDock(cornerRadius: 24)
        .padding(.horizontal, 12).padding(.bottom, 6)
    }

    private func runCompression() {
        vm.startBatchCompression(
            photoFormat: photoFormat, photoQuality: photoQuality, photoScale: photoScale,
            convertLiveToStatic: convertLiveToStatic, videoRes: videoResolution,
            videoCodec: videoCodec, targetMbps: targetMbps, origMode: origActionMode
        )
    }
}
