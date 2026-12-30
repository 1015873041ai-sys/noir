import SwiftUI

/// 2.9.0 新增页面：片商分类、剧照图集、观看记录、
/// 待审核、刮削增强设置。简洁风格，二级页承载。

// MARK: - 片商

struct StudioCardView: View {
    let studio: String
    let count: Int

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(
                colors: StudioBrand.gradientColors(for: studio),
                startPoint: .topLeading, endPoint: .bottomTrailing)
            if let logo = StudioBrand.logoURL(for: studio) {
                CachedImageView(
                    code: StudioBrand.cacheKey(for: studio),
                    urlString: logo,
                    cacheKey: StudioBrand.cacheKey(for: studio),
                    mode: .fit, backdrop: .clear,
                    maxPixelDimension: 256)
                    .frame(width: 44, height: 44)
                    .padding(12)
                    .frame(maxWidth: .infinity,
                           maxHeight: .infinity,
                           alignment: .topLeading)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(studio)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text("\(count) 部")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
            }
            .padding(12)
        }
        .frame(height: 96)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

struct StudioListView: View {
    @EnvironmentObject private var store: LibraryStore
    @State private var query = ""

    private var groups: [(value: String, entries: [LibraryEntry])] {
        let all = store.studioGroups
        guard !query.isEmpty else { return all }
        return all.filter {
            $0.value.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                TextField("搜索片商", text: $query)
                    .padding(10)
                    .background(Color.secondary.opacity(0.12),
                                in: RoundedRectangle(cornerRadius: 11))
                if groups.isEmpty {
                    Text("暂无片商数据，重新刮削后自动按片商分类。")
                        .foregroundStyle(.secondary)
                } else {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 160),
                                           spacing: 12)],
                        spacing: 12) {
                        ForEach(groups, id: \.value) { group in
                            NavigationLink {
                                EntryGridView(
                                    title: group.value,
                                    entries: group.entries,
                                    sortStorageKey: "studio:\(group.value)")
                            } label: {
                                StudioCardView(
                                    studio: group.value,
                                    count: group.entries.count)
                            }
                            .buttonStyle(PressScaleButtonStyle(scale: 0.98))
                        }
                    }
                }
            }
            .padding(.horizontal, AppTheme.pagePadding)
            .padding(.top, 126 + noirIPadTopExtra)
            .padding(.bottom, 120)
        }
        .fullBleedScroll()
        .background(AppTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

// MARK: - 剧照图集

struct StillsView: View {
    let entry: LibraryEntry
    @State private var index = 0

    private var urls: [String] { entry.metadata?.stillURLs ?? [] }

    var body: some View {
        Group {
            if urls.isEmpty {
                EmptyStateView(
                    systemImage: "photo.on.rectangle",
                    title: "暂无剧照",
                    message: "重新刮削后会补官方剧照。")
            } else {
                TabView(selection: $index) {
                    ForEach(Array(urls.enumerated()), id: \.offset) {
                        offset, url in
                        CachedImageView(
                            code: "\(entry.id)-still-\(offset)",
                            urlString: url,
                            cacheKey: "\(entry.id)-still-\(offset)",
                            mode: .fit, backdrop: .black,
                            maxPixelDimension: 1600)
                            .tag(offset)
                    }
                }
                .tabViewStyle(.page)
                .background(Color.black)
                .overlay(alignment: .bottom) {
                    Text("\(index + 1) / \(urls.count)")
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.55),
                                    in: Capsule())
                        .padding(.bottom, 24)
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

// MARK: - 观看记录

struct WatchHistoryView: View {
    @EnvironmentObject private var store: LibraryStore
    @State private var playbackRequest: PlaybackRequest?
    @State private var showClearConfirm = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if store.watchHistory.isEmpty {
                    EmptyStateView(
                        systemImage: "clock.arrow.circlepath",
                        title: "暂无观看记录")
                } else {
                    ForEach(store.watchHistory, id: \.entry.id) { item in
                        Button {
                            let file = item.entry.files.first {
                                $0.id == item.progress.fileID
                            } ?? item.entry.preferredPlayableFile
                            if let file {
                                playbackRequest = PlaybackRequest(
                                    code: item.entry.id, file: file)
                            }
                        } label: {
                            HStack(spacing: 12) {
                                CachedImageView(
                                    code: item.entry.code,
                                    urlString: item.entry.posterURL,
                                    cacheKey: item.entry.posterCacheKey,
                                    mode: .fill,
                                    backdrop: AppTheme.background,
                                    maxPixelDimension: 400,
                                    revision: store.coverRevision)
                                    .frame(width: 54, height: 76)
                                    .clipped()
                                    .cornerRadius(9)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.entry.code)
                                        .font(.system(size: 15,
                                                      weight: .semibold))
                                        .foregroundStyle(.primary)
                                    Text(historySubtitle(item.progress))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    if let fraction = item.progress.fraction {
                                        PlaybackProgressBar(
                                            fraction: fraction)
                                    }
                                }
                                Spacer()
                                Image(systemName: "play.circle.fill")
                                    .foregroundStyle(AppTheme.accent)
                            }
                            .padding(.vertical, 8)
                            .hitRect()
                        }
                        .buttonStyle(PressScaleButtonStyle(scale: 0.99))
                        .contextMenu {
                            NavigationLink {
                                DetailView(entry: item.entry)
                            } label: {
                                Label("查看详情",
                                      systemImage: "info.circle")
                            }
                            Button(role: .destructive) {
                                store.clearProgress(code: item.entry.id)
                            } label: {
                                Label("删除这条记录", systemImage: "trash")
                            }
                        }
                        Divider()
                    }
                    Button(role: .destructive) {
                        showClearConfirm = true
                    } label: {
                        Text("清空观看记录")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                }
            }
            .padding(.horizontal, AppTheme.pagePadding)
            .padding(.top, 126 + noirIPadTopExtra)
            .padding(.bottom, 120)
        }
        .fullBleedScroll()
        .background(AppTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .playerCover(item: $playbackRequest, store: store)
        .confirmationDialog("清空全部观看记录？",
                            isPresented: $showClearConfirm,
                            titleVisibility: .visible) {
            Button("清空", role: .destructive) {
                store.clearPlaybackCache()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("只清观看记录和续播进度，不影响影片库。")
        }
    }

    private func historySubtitle(_ progress: PlaybackProgress) -> String {
        let date = progress.updatedAt.formatted(
            date: .abbreviated, time: .shortened)
        if let fraction = progress.fraction, fraction >= 0.95 {
            return "\(date) · 已看完"
        }
        return "\(date) · 看到 \(progress.positionText)"
            + (progress.duration > 0
               ? " / \(progress.durationText)" : "")
    }
}

// MARK: - 待审核（双源核对不一致）

struct PendingReviewView: View {
    @EnvironmentObject private var store: LibraryStore
    @ObservedObject private var reviews = PendingReviewStore.shared

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if reviews.items.isEmpty {
                    EmptyStateView(
                        systemImage: "checkmark.seal",
                        title: "没有待审核",
                        message: "双源核对一致时自动写入，不一致的会出现在这里。")
                } else {
                    ForEach(reviews.items) { item in
                        VStack(alignment: .leading, spacing: 8) {
                            Text("\(item.code) · \(item.field)")
                                .font(.headline)
                            Text("当前：\(item.currentValue)")
                                .foregroundStyle(.secondary)
                            Text("\(item.candidateSource)：\(item.candidateValue)")
                            HStack(spacing: 10) {
                                Button("保留当前") {
                                    reviews.remove(item)
                                }
                                .buttonStyle(GlassCapsuleButtonStyle(
                                    kind: .normal, compact: true))
                                Button("采用\(item.candidateSource)") {
                                    apply(item)
                                    reviews.remove(item)
                                }
                                .buttonStyle(GlassCapsuleButtonStyle(
                                    kind: .selected, compact: true))
                            }
                        }
                        .padding(14)
                        .surfaceCard()
                    }
                }
            }
            .padding(.horizontal, AppTheme.pagePadding)
            .padding(.top, 126 + noirIPadTopExtra)
            .padding(.bottom, 120)
        }
        .fullBleedScroll()
        .background(AppTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private func apply(_ item: PendingReviewItem) {
        guard let index = store.entries.firstIndex(
            where: { $0.id == item.entryID }),
              var metadata = store.entries[index].metadata else { return }
        if item.field == "片商" {
            metadata.maker = item.candidateValue
        } else if item.field == "主演" {
            var actresses = metadata.actresses.filter {
                $0 != item.candidateValue
            }
            actresses.insert(item.candidateValue, at: 0)
            metadata.actresses = actresses
        }
        store.entries[index].metadata = metadata
        store.saveCache()
    }
}

// MARK: - 刮削增强设置

struct ScrapeEnhanceView: View {
    @EnvironmentObject private var store: LibraryStore
    @ObservedObject private var rescrape = FullRescrapeState.shared
    @ObservedObject private var reviews = PendingReviewStore.shared
    @AppStorage(EnhanceKeys.multiSource) private var multiSource = true
    @AppStorage(EnhanceKeys.dualReview) private var dualReview = true
    @AppStorage(EnhanceKeys.throttle) private var throttle = true
    @AppStorage(EnhanceKeys.offlineRetry) private var offlineRetry = true
    @AppStorage(EnhanceKeys.replaceManualCover) private var replaceManualCover = false
    @State private var showFullConfirm = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                SettingsGroup(
                    title: "刮削增强", icon: "wand.and.stars",
                    iconColor: .teal,
                    footer: "多源补刮只补缺失字段；双源不一致进待审核不覆盖；防封节奏在源被限流时自动暂停退避。") {
                    toggleRow("多源补刮", isOn: $multiSource)
                    SettingsDivider()
                    toggleRow("双源核对", isOn: $dualReview)
                    SettingsDivider()
                    toggleRow("防封节奏", isOn: $throttle)
                    SettingsDivider()
                    toggleRow("断网自动补刮", isOn: $offlineRetry)
                    SettingsDivider()
                    toggleRow("重刮时也替换手动封面", isOn: $replaceManualCover)
                    SettingsDivider()
                    NavigationLink {
                        PendingReviewView()
                    } label: {
                        HStack {
                            Text("待审核")
                                .foregroundStyle(.primary)
                            Spacer()
                            Text("\(reviews.items.count) 条")
                                .foregroundStyle(.secondary)
                            Image(systemName: "chevron.right")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 16)
                        .frame(minHeight: 52)
                        .hitRect()
                    }
                }

                SettingsGroup(
                    title: "补刮与重刮", icon: "arrow.clockwise",
                    iconColor: .orange,
                    footer: "增量补刮只补缺片商/剧照的条目。全量重新刮削保留自定义头像、女优/女演员分类、手动匹配与合并关系、观看记录，封面只换更好的；手动匹配/手动换的封面默认不替换，只补剧照/片商/资料；打开上方开关才会替换。默认不自动全量重刮。") {
                    NavigationLink {
                        FolderScanPickerView(cid: "0", title: "115 网盘")
                    } label: {
                        HStack(spacing: 12) {
                            SettingsIcon(systemImage: "folder.badge.gearshape",
                                         color: .blue)
                            Text("从网盘选择文件夹扫描")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(Color.accentColor)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 16)
                        .frame(minHeight: 52)
                        .hitRect()
                    }
                    SettingsDivider()
                    SettingsButtonRow(
                        icon: "plus.circle", iconColor: .teal,
                        title: "增量补刮缺失字段",
                        disabled: store.isScraping || rescrape.isRunning) {
                        store.backfillMissingFields()
                    }
                    SettingsDivider()
                    if rescrape.isRunning {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("全量重新刮削 \(rescrape.currentCode)（\(rescrape.done)/\(rescrape.total)）")
                                .font(.subheadline)
                            ProgressView(value: rescrape.fraction)
                            Text("成功 \(rescrape.succeeded) · 失败 \(rescrape.failed)（失败保留旧数据）")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 10) {
                                Button(rescrape.isPaused ? "继续" : "暂停") {
                                    rescrape.isPaused.toggle()
                                }
                                .buttonStyle(GlassCapsuleButtonStyle(
                                    kind: .normal, compact: true))
                                Button("取消", role: .destructive) {
                                    rescrape.cancelled = true
                                    rescrape.isPaused = false
                                }
                                .buttonStyle(GlassCapsuleButtonStyle(
                                    kind: .destructive, compact: true))
                            }
                        }
                        .padding(16)
                    } else {
                        SettingsButtonRow(
                            icon: "arrow.triangle.2.circlepath",
                            iconColor: .orange,
                            title: "全量重新刮削",
                            disabled: store.isScraping) {
                            showFullConfirm = true
                        }
                    }
                    if !store.progressText.isEmpty {
                        SettingsDivider()
                        Text(store.progressText)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                    }
                }
            }
            .padding(.horizontal, AppTheme.pagePadding)
            .padding(.top, 126 + noirIPadTopExtra)
            .padding(.bottom, 120)
            .frame(maxWidth: AppTheme.pageMaxWidth)
            .frame(maxWidth: .infinity)
        }
        .fullBleedScroll()
        .background(AppTheme.groupedBackground.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog(
            "全量重新刮削全部影片？",
            isPresented: $showFullConfirm,
            titleVisibility: .visible) {
            Button("开始重新刮削") { store.startFullRescrape() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将逐部重新刮削 \(store.entries.count) 部，耗时较长且需要 VPN。自定义头像、分类、手动匹配、合并关系和观看记录不会被覆盖，封面只换更好的。可以随时暂停或取消。")
        }
    }

    private func toggleRow(_ title: String,
                           isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            Text(title).font(.system(size: 15))
            Spacer()
            Toggle("", isOn: isOn).labelsHidden()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .hitRect()
    }
}

// MARK: - 从网盘选择文件夹扫描

struct FolderScanPickerView: View {
    @EnvironmentObject private var store: LibraryStore
    @ObservedObject private var scan = FolderScanState.shared
    let cid: String
    let title: String
    @State private var items: [DriveItem] = []
    @State private var isLoading = true
    @State private var loadError: String?
    @State private var includeSubfolders = true
    @State private var pendingFolder: DriveItem?
    @State private var pendingVideos: [VideoFile] = []
    @State private var counting = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("包含子文件夹")
                    Spacer()
                    Toggle("", isOn: $includeSubfolders)
                        .labelsHidden()
                }
                .padding(.vertical, 10)
                if scan.isRunning {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("扫描刮削 \(scan.done)/\(scan.total)")
                            .font(.subheadline)
                        ProgressView(value: scan.fraction)
                        Text(scan.currentName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Button("取消", role: .destructive) {
                            scan.cancelled = true
                        }
                        .buttonStyle(GlassCapsuleButtonStyle(
                            kind: .destructive, compact: true))
                    }
                    .padding(.vertical, 10)
                }
                if !store.isLoggedIn {
                    EmptyStateView(
                        systemImage: "cloud.slash",
                        title: "未登录 115",
                        message: "登录后才能选文件夹扫描。")
                } else if isLoading {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("正在加载目录…")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 20)
                } else if let loadError {
                    EmptyStateView(
                        systemImage: "exclamationmark.triangle",
                        title: "加载失败", message: loadError,
                        buttonTitle: "重试",
                        buttonAction: { Task { await load() } })
                } else {
                    ForEach(items.filter { $0.isDirectory }) { item in
                        HStack(spacing: 12) {
                            Image(systemName: "folder.fill")
                                .foregroundStyle(AppTheme.folderBlue)
                            Text(item.name)
                                .lineLimit(1)
                            Spacer()
                            Button("扫描此文件夹") {
                                Task { await count(item) }
                            }
                            .buttonStyle(GlassCapsuleButtonStyle(
                                kind: .selected, compact: true))
                            .disabled(counting || scan.isRunning)
                            NavigationLink {
                                FolderScanPickerView(
                                    cid: item.cid, title: item.name)
                            } label: {
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 10)
                        Divider()
                    }
                    if items.allSatisfy({ !$0.isDirectory }) {
                        Text("此目录没有子文件夹，可返回上一级扫描当前文件夹。")
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 16)
                    }
                }
            }
            .padding(.horizontal, AppTheme.pagePadding)
            .padding(.top, 126 + noirIPadTopExtra)
            .padding(.bottom, 120)
        }
        .fullBleedScroll()
        .background(AppTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
        .confirmationDialog(
            "扫描「\(pendingFolder?.name ?? "")」？",
            isPresented: Binding(
                get: { pendingFolder != nil },
                set: { if !$0 { pendingFolder = nil } }),
            titleVisibility: .visible) {
            Button("开始扫描刮削") {
                if let folder = pendingFolder {
                    store.scanFolderAndScrape(
                        folder: folder,
                        includeSubfolders: includeSubfolders,
                        videos: pendingVideos)
                }
                pendingFolder = nil
            }
            Button("取消", role: .cancel) { pendingFolder = nil }
        } message: {
            Text("共 \(pendingVideos.count) 个视频文件\(includeSubfolders ? "（含子文件夹）" : "（仅本文件夹）")。已在库的只补资料/剧照/片商，不重复建条目；新文件建条目刮削，刮不到进未归类。手动封面不覆盖。")
        }
    }

    private func load() async {
        guard store.isLoggedIn else { isLoading = false; return }
        isLoading = true
        do {
            items = try await store.client().listAll(cid: cid)
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
        isLoading = false
    }

    private func count(_ folder: DriveItem) async {
        counting = true
        defer { counting = false }
        do {
            pendingVideos = try await store.listFolderVideos(
                folder: folder,
                includeSubfolders: includeSubfolders)
            pendingFolder = folder
        } catch {
            loadError = error.localizedDescription
        }
    }
}
