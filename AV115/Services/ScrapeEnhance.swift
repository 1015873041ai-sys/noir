import Foundation
import Network
import SwiftUI

/// 2.9.0 刮削增强（照 Peach 思路在 Noir 内重写，不含其代码）：
/// 多源补刮合并、双源核对进待审核、防封退避、断网补刮、
/// 片商分组、全量重新刮削。已有备份/导入/合并条目逻辑不动。

enum EnhanceKeys {
    static let multiSource = "enhance_multi_source"
    static let dualReview = "enhance_dual_review"
    static let throttle = "enhance_throttle"
    static let offlineRetry = "enhance_offline_retry"
    /// 默认关：重刮时也替换手动封面。关时手动封面永不替换。
    static let replaceManualCover = "enhance_replace_manual_cover"
    static func bool(_ key: String) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? true
    }
}

// MARK: - 防封节奏：源被限流/拦截后指数退避暂停

final class SourceThrottle {
    static let shared = SourceThrottle()
    private var pausedUntil: [String: Date] = [:]
    private var failures: [String: Int] = [:]
    private let lock = NSLock()

    func isPaused(_ source: String) -> Bool {
        guard EnhanceKeys.bool(EnhanceKeys.throttle) else { return false }
        lock.lock(); defer { lock.unlock() }
        if let until = pausedUntil[source], until > Date() { return true }
        return false
    }

    func recordSuccess(_ source: String) {
        lock.lock(); defer { lock.unlock() }
        failures[source] = 0
        pausedUntil[source] = nil
    }

    /// 只对限流/拦截类失败退避（403/429/Cloudflare/封控），
    /// 普通无结果不暂停。首次15分钟，翻倍，上限6小时。
    func recordFailure(_ source: String, reason: String) {
        let lower = reason.lowercased()
        let blocked = ["403", "429", "cloudflare", "封", "限流",
                       "blocked", "too many", "验证码", "风控"]
            .contains { lower.contains($0) }
        guard blocked else { return }
        lock.lock(); defer { lock.unlock() }
        let count = (failures[source] ?? 0) + 1
        failures[source] = count
        let minutes = min(15.0 * pow(2.0, Double(count - 1)), 360)
        pausedUntil[source] = Date().addingTimeInterval(minutes * 60)
    }
}

// MARK: - 双源核对：不一致进待审核

struct PendingReviewItem: Codable, Identifiable {
    var id: String { entryID }
    var entryID: String
    var code: String
    var field: String
    var currentValue: String
    var candidateValue: String
    var candidateSource: String
    var createdAt: Date
}

final class PendingReviewStore: ObservableObject {
    static let shared = PendingReviewStore()
    @Published private(set) var items: [PendingReviewItem] = []
    private let key = "enhance_pending_reviews"

    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode(
               [PendingReviewItem].self, from: data) {
            items = decoded
        }
    }

    func add(_ item: PendingReviewItem) {
        items.removeAll {
            $0.entryID == item.entryID && $0.field == item.field
        }
        items.append(item)
        persist()
    }

    func remove(_ item: PendingReviewItem) {
        items.removeAll { $0.id == item.id && $0.field == item.field }
        persist()
    }

    func clear() { items = []; persist() }

    private func persist() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

// MARK: - 断网自动补刮

final class OfflineRetryMonitor {
    static let shared = OfflineRetryMonitor()
    private let monitor = NWPathMonitor()
    private var wasOffline = false
    private let key = "enhance_offline_pending_codes"
    var onReconnect: (() -> Void)?

    func start() {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            if path.status == .satisfied, self.wasOffline {
                self.wasOffline = false
                if EnhanceKeys.bool(EnhanceKeys.offlineRetry),
                   !self.pendingCodes.isEmpty {
                    DispatchQueue.main.async { self.onReconnect?() }
                }
            } else if path.status != .satisfied {
                self.wasOffline = true
            }
        }
        monitor.start(queue: DispatchQueue(label: "noir.offline.retry"))
    }

    var pendingCodes: [String] {
        UserDefaults.standard.stringArray(forKey: key) ?? []
    }

    func enqueue(_ codes: [String]) {
        var set = Set(pendingCodes)
        set.formUnion(codes)
        UserDefaults.standard.set(Array(set), forKey: key)
    }

    func clear() { UserDefaults.standard.removeObject(forKey: key) }
}

// MARK: - 全量重新刮削状态（真实进度，可暂停/取消）

@MainActor
final class FullRescrapeState: ObservableObject {
    static let shared = FullRescrapeState()
    @Published var isRunning = false
    @Published var isPaused = false
    @Published var done = 0
    @Published var total = 0
    @Published var succeeded = 0
    @Published var failed = 0
    @Published var currentCode = ""
    var cancelled = false

    var fraction: Double {
        total > 0 ? Double(done) / Double(total) : 0
    }
}

// MARK: - LibraryStore 增强

extension LibraryStore {

    /// 片商分组：按 maker 分组，数量降序。无片商的不进。
    var studioGroups: [(value: String, entries: [LibraryEntry])] {
        var groups: [String: [LibraryEntry]] = [:]
        for entry in visibleEntries {
            let maker = (entry.metadata?.maker ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !maker.isEmpty else { continue }
            groups[maker, default: []].append(entry)
        }
        return groups
            .map { (value: $0.key, entries: $0.value) }
            .sorted {
                $0.entries.count != $1.entries.count
                    ? $0.entries.count > $1.entries.count
                    : $0.value < $1.value
            }
    }

    /// 观看记录全量（继续观看 + 已看完），按最近播放排序。
    var watchHistory: [(entry: LibraryEntry, progress: PlaybackProgress)] {
        playbackProgressByCode.values
            .sorted { $0.updatedAt > $1.updatedAt }
            .compactMap { progress in
                entry(code: progress.code).map { ($0, progress) }
            }
    }

    /// 多源补刮合并 + 双源核对：主源结果缺字段时依次问
    /// 兜底源只补缺失；第二源与主源在主演/片商上不一致时
    /// 不覆盖，进待审核。剧照按 DMM 官方图规律补候选。
    func enhanceMetadata(_ primary: MovieMetadata,
                         code: String,
                         entryID: String?) async -> MovieMetadata {
        var result = primary
        if result.stillURLs == nil || result.stillURLs?.isEmpty == true {
            result.stillURLs = Self.dmmStillURLs(code: code)
        }
        guard EnhanceKeys.bool(EnhanceKeys.multiSource) else {
            return result
        }
        let needsFill = (result.maker ?? "").isEmpty
            || result.actresses.isEmpty
            || (result.coverURL ?? "").isEmpty
            || (result.series ?? "").isEmpty
        // 字段齐全时只对 JavDB 主源做一次双源核对，
        // 避免全量重刮时每部都连环请求全部兜底源。
        let primaryIsJavDB = (result.source ?? "").contains("JavDB")
        if !needsFill,
           !(EnhanceKeys.bool(EnhanceKeys.dualReview) && primaryIsJavDB) {
            return result
        }
        var checkedSecond = false
        for source in FallbackSource.allCases
        where source.isEnabled && source.applies(to: code) {
            if !needsFill && checkedSecond { break }
            if SourceThrottle.shared.isPaused(source.displayName) {
                continue
            }
            // 主源就是该源时不重复问。
            if result.source == source.displayName { continue }
            do {
                let other = try await source.scrape(code: code)
                SourceThrottle.shared.recordSuccess(source.displayName)
                guard CodeExtractor.normalizeKey(other.code)
                        == CodeExtractor.normalizeKey(code) else {
                    continue
                }
                // 双源核对：主演/片商不一致进待审核，不覆盖。
                if EnhanceKeys.bool(EnhanceKeys.dualReview),
                   let entryID {
                    if let lead = result.leadActress,
                       let otherLead = other.leadActress,
                       lead != otherLead {
                        PendingReviewStore.shared.add(PendingReviewItem(
                            entryID: entryID, code: code, field: "主演",
                            currentValue: lead,
                            candidateValue: otherLead,
                            candidateSource: source.displayName,
                            createdAt: Date()))
                    }
                    if let maker = result.maker, !maker.isEmpty,
                       let otherMaker = other.maker,
                       !otherMaker.isEmpty, maker != otherMaker {
                        PendingReviewStore.shared.add(PendingReviewItem(
                            entryID: entryID, code: code, field: "片商",
                            currentValue: maker,
                            candidateValue: otherMaker,
                            candidateSource: source.displayName,
                            createdAt: Date()))
                    }
                }
                checkedSecond = true
                // 只补缺失字段，绝不覆盖已有。
                if (result.maker ?? "").isEmpty { result.maker = other.maker }
                if (result.series ?? "").isEmpty {
                    result.series = other.series
                }
                if result.actresses.isEmpty {
                    result.actresses = other.actresses
                }
                if (result.coverURL ?? "").isEmpty {
                    result.coverURL = other.coverURL
                    result.coverReferer = other.coverReferer
                }
                if (result.thumbURL ?? "").isEmpty {
                    result.thumbURL = other.thumbURL
                }
                if result.releaseDate == nil {
                    result.releaseDate = other.releaseDate
                }
                if result.duration == nil { result.duration = other.duration }
                if result.tags.isEmpty { result.tags = other.tags }
                if result.seller == nil { result.seller = other.seller }
                if (result.stillURLs ?? []).isEmpty,
                   let stills = other.stillURLs, !stills.isEmpty {
                    result.stillURLs = stills
                }
                if !needsFill { break }
            } catch {
                SourceThrottle.shared.recordFailure(
                    source.displayName,
                    reason: error.localizedDescription)
                continue
            }
        }
        return result
    }

    /// DMM 官方剧照 URL 规律（jp-1…jp-10），详情页懒加载，
    /// 加载不到的自动隐藏，不预下载。
    static func dmmStillURLs(code: String) -> [String]? {
        guard let cid = FallbackScrapers.contentID(from: code) else {
            return nil
        }
        return (1...10).map {
            "https://pics.dmm.co.jp/digital/video/\(cid)/\(cid)jp-\($0).jpg"
        }
    }

    /// 增量补刮：只补缺片商/剧照/演员资料的条目，后台串行，
    /// 可取消（cancelWork）。不全量重刮。
    func backfillMissingFields() {
        guard !isScanning, !isScraping else { return }
        let targets = entries.filter { entry in
            guard let metadata = entry.metadata,
                  !metadata.isFilenameFallback else { return false }
            return (metadata.maker ?? "").isEmpty
                || (metadata.stillURLs ?? []).isEmpty
        }.map { $0.id }
        guard !targets.isEmpty else {
            progressText = "没有缺片商/剧照的条目，无需补刮"
            return
        }
        isScraping = true
        progressText = "正在增量补刮 \(targets.count) 部…"
        Task { @MainActor in
            defer { isScraping = false }
            var done = 0
            for id in targets {
                if Task.isCancelled { break }
                guard let entry = entry(code: id) else { continue }
                progressText = "增量补刮 \(entry.code)（\(done + 1)/\(targets.count)）"
                if let fresh = try? await scrapeOne(
                    code: entry.code, downloadCovers: false) {
                    if let index = entryIndex(identityOrCode: id),
                       var metadata = entries[index].metadata {
                        if (metadata.maker ?? "").isEmpty {
                            metadata.maker = fresh.maker
                        }
                        if (metadata.stillURLs ?? []).isEmpty {
                            metadata.stillURLs = fresh.stillURLs
                        }
                        if (metadata.series ?? "").isEmpty {
                            metadata.series = fresh.series
                        }
                        entries[index].metadata = metadata
                    }
                }
                done += 1
                if done % 10 == 0 { saveCache() }
                try? await Task.sleep(nanoseconds: 800_000_000)
            }
            saveCache()
            enrichActressProfiles()
            progressText = "增量补刮完成（\(done)/\(targets.count)）"
        }
    }

    /// 演员资料自动补：把刮削到的主演头像收进档案候选，
    /// 自定义头像不覆盖。别名/事务所暂无可靠免费源，
    /// 字段已预留并随备份走，不假装已补。
    func enrichActressProfiles() {
        var changed = false
        for entry in entries {
            guard let metadata = entry.metadata,
                  let lead = metadata.leadActress,
                  let avatar = metadata.leadActressAvatarURL,
                  !avatar.isEmpty else { continue }
            var profile = actressProfiles[lead]
                ?? ActressProfile(name: lead)
            var candidates = profile.avatarCandidates ?? []
            if !candidates.contains(avatar) {
                candidates.append(avatar)
                profile.avatarCandidates = candidates
                actressProfiles[lead] = profile
                changed = true
            }
        }
        if changed { saveCache() }
    }

    /// 全量重新刮削：用户手动触发。保留手动内容——自定义头像、
    /// 女优/女演员分类、手动匹配/归类/合并条目关系、观看记录
    /// 全部不碰，只更新元数据字段；封面只换更好的；
    /// 手动匹配条目跳过（不覆盖用户匹配）。
    func startFullRescrape() {
        let state = FullRescrapeState.shared
        guard !state.isRunning, !isScanning, !isScraping else { return }
        let targets = entries.filter {
            $0.files.contains { $0.code != nil }
        }.map { $0.id }
        let replaceManualCover = UserDefaults.standard
            .bool(forKey: EnhanceKeys.replaceManualCover)
        state.isRunning = true
        state.isPaused = false
        state.cancelled = false
        state.done = 0
        state.total = targets.count
        state.succeeded = 0
        state.failed = 0
        isScraping = true
        Task { @MainActor in
            defer {
                state.isRunning = false
                isScraping = false
                saveCache()
            }
            for id in targets {
                if state.cancelled { break }
                while state.isPaused && !state.cancelled {
                    try? await Task.sleep(nanoseconds: 400_000_000)
                }
                if state.cancelled { break }
                guard let entry = entry(code: id) else {
                    state.done += 1
                    continue
                }
                state.currentCode = entry.code
                progressText = "全量重新刮削 \(entry.code)（\(state.done + 1)/\(state.total)）"
                do {
                    // 手动封面默认不替换：不下载封面，
                    // 只补剧照/片商/资料等其他字段。
                    let protectCover = entry.hasManualCover
                        && !replaceManualCover
                    let fresh = try await scrapeOne(
                        code: entry.code,
                        forceCoverDownload: !protectCover,
                        downloadCovers: !protectCover,
                        coverCacheKey: id,
                        coverOnlyBetter: true)
                    if let index = entryIndex(identityOrCode: id) {
                        var merged = fresh
                        if protectCover,
                           let old = entries[index].metadata {
                            // 封面与手动匹配内容保留旧的，
                            // 只补缺失的其他字段。
                            merged.coverURL = old.coverURL
                            merged.thumbURL = old.thumbURL
                            merged.coverReferer = old.coverReferer
                            if entries[index].manuallyMatched {
                                merged.title = old.title
                                merged.actresses = old.actresses
                                if (merged.maker ?? "").isEmpty {
                                    merged.maker = old.maker
                                }
                                if (merged.stillURLs ?? []).isEmpty {
                                    merged.stillURLs = old.stillURLs
                                }
                            }
                        }
                        // 手动主演保留在名单第一位。
                        if let manual = entries[index].manualLeadActress,
                           !manual.isEmpty {
                            var actresses = merged.actresses.filter {
                                $0.trimmingCharacters(
                                    in: .whitespacesAndNewlines) != manual
                            }
                            actresses.insert(manual, at: 0)
                            merged.actresses = actresses
                        }
                        // 只换元数据；条目本身的手动字段/文件关系不动。
                        entries[index].metadata = merged
                        entries[index].state = .success
                    }
                    state.succeeded += 1
                } catch {
                    // 失败保留旧元数据，不落文件名兜底、不丢数据。
                    state.failed += 1
                    let reason = error.localizedDescription.lowercased()
                    if reason.contains("network")
                        || reason.contains("offline")
                        || reason.contains("网络") {
                        OfflineRetryMonitor.shared.enqueue([id])
                    }
                }
                state.done += 1
                if state.done % 10 == 0 { saveCache() }
                // 防封节奏：串行间隔。
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
            progressText = state.cancelled
                ? "全量重新刮削已取消（完成 \(state.done)/\(state.total)，成功 \(state.succeeded)，失败 \(state.failed)）"
                : "全量重新刮削完成：成功 \(state.succeeded)，失败 \(state.failed)（失败保留旧数据）"
        }
    }
}

// MARK: - 片商官方品牌图

enum StudioBrand {
    /// 已知片商官网域名，取官网图标作品牌图；无图走渐变兜底。
    private static let domains: [String: String] = [
        "Prestige": "prestige-av.com", "プレステージ": "prestige-av.com",
        "S1": "s1s1s1.com", "エスワン": "s1s1s1.com",
        "MOODYZ": "moodyz.com", "ムーディーズ": "moodyz.com",
        "IdeaPocket": "ideapocket.com",
        "アイデアポケット": "ideapocket.com",
        "Madonna": "madonna-av.com", "マドンナ": "madonna-av.com",
        "Attackers": "attackers.net", "アタッカーズ": "attackers.net",
        "Das!": "dasdas.jp", "FALENO": "faleno.jp",
        "DAHLIA": "dahlia-av.jp", "MGStage": "mgstage.com",
        "シロウトTV": "mgstage.com", "Tokyo Hot": "tokyo-hot.com",
        "一本道": "1pondo.tv", "HEYZO": "heyzo.com",
        "Caribbeancom": "caribbeancom.com",
        "カリビアンコム": "caribbeancom.com",
    ]

    static func logoURL(for studio: String) -> String? {
        guard let domain = domains[studio] else { return nil }
        return "https://www.google.com/s2/favicons?domain=\(domain)&sz=128"
    }

    static func cacheKey(for studio: String) -> String {
        "studio-" + studio.replacingOccurrences(of: "/", with: "_")
    }

    /// 品牌色渐变兜底：按名字稳定取色。
    static func gradientColors(for studio: String) -> [Color] {
        let palette: [[Color]] = [
            [.purple, .pink], [.blue, .cyan], [.orange, .red],
            [.green, .teal], [.indigo, .purple], [.brown, .orange],
        ]
        let hash = studio.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return palette[hash % palette.count]
    }
}

// MARK: - 自主网盘选择扫描（新增入口，不动现有导入/核对）

@MainActor
final class FolderScanState: ObservableObject {
    static let shared = FolderScanState()
    @Published var isRunning = false
    @Published var done = 0
    @Published var total = 0
    @Published var currentName = ""
    var cancelled = false
    var fraction: Double { total > 0 ? Double(done) / Double(total) : 0 }
}

extension LibraryStore {
    /// 扫描所选文件夹视频：已在库只补资料/剧照/片商，
    /// 不重复建条目；新文件建条目并按番号刮削，刮不到
    /// 落文件名进未归类。手动封面不覆盖。
    func scanFolderAndScrape(folder: DriveItem,
                             includeSubfolders: Bool,
                             videos: [VideoFile]) {
        let state = FolderScanState.shared
        guard !state.isRunning, !isScanning, !isScraping else { return }
        state.isRunning = true
        state.cancelled = false
        state.done = 0
        state.total = videos.count
        isScraping = true
        let replaceManualCover = UserDefaults.standard
            .bool(forKey: EnhanceKeys.replaceManualCover)
        Task { @MainActor in
            defer {
                state.isRunning = false
                isScraping = false
                saveCache()
            }
            var existingKeys = Set<String>()
            for entry in entries {
                for file in entry.files {
                    existingKeys.insert(file.dedupeKey)
                }
            }
            var newIDs: [String] = []
            for video in videos {
                if state.cancelled { break }
                state.currentName = video.name
                progressText = "文件夹扫描 \(state.done + 1)/\(state.total)：\(video.name)"
                if existingKeys.contains(video.dedupeKey) {
                    // 已在库：只补缺失字段，手动封面不覆盖。
                    if let entry = entries.first(where: {
                        $0.files.contains {
                            $0.dedupeKey == video.dedupeKey
                        }
                    }), let code = video.code ?? entry.files.first?.code,
                       (entry.metadata?.maker ?? "").isEmpty
                        || (entry.metadata?.stillURLs ?? []).isEmpty {
                        let protect = entry.hasManualCover
                            && !replaceManualCover
                        if let fresh = try? await scrapeOne(
                            code: code,
                            downloadCovers: !protect,
                            coverCacheKey: entry.id,
                            coverOnlyBetter: true),
                           let index = entryIndex(
                               identityOrCode: entry.id),
                           var metadata = entries[index].metadata {
                            if (metadata.maker ?? "").isEmpty {
                                metadata.maker = fresh.maker
                            }
                            if (metadata.stillURLs ?? []).isEmpty {
                                metadata.stillURLs = fresh.stillURLs
                            }
                            if (metadata.series ?? "").isEmpty {
                                metadata.series = fresh.series
                            }
                            if metadata.seller == nil {
                                metadata.seller = fresh.seller
                            }
                            entries[index].metadata = metadata
                        }
                    }
                } else {
                    // 新文件：建条目，未刮削先落文件名，
                    // 随后统一刮削，成功进识别、失败留未归类。
                    let code = video.code
                        ?? Self.filenameTitle(for: video)
                    if let index = entries.firstIndex(where: {
                        CodeExtractor.normalizeKey($0.code)
                            == CodeExtractor.normalizeKey(code)
                            && !$0.checkExtracted
                    }) {
                        if !entries[index].files.contains(where: {
                            $0.dedupeKey == video.dedupeKey
                        }) {
                            entries[index].files.append(video)
                        }
                        newIDs.append(entries[index].id)
                    } else {
                        var entry = LibraryEntry(
                            code: code, files: [video],
                            metadata: nil, state: .pending)
                        entry.metadata = filenameFallbackMetadataPublic(
                            for: entry)
                        entry.state = .success
                        entries.append(entry)
                        newIDs.append(entry.id)
                    }
                    existingKeys.insert(video.dedupeKey)
                }
                state.done += 1
                if state.done % 10 == 0 { saveCache() }
            }
            saveCache()
            if !state.cancelled, !newIDs.isEmpty {
                progressText = "新文件 \(newIDs.count) 部，正在刮削…"
                isScraping = false
                await scrapePendingPublic(onlyCodes: Set(newIDs))
                isScraping = true
            }
            progressText = state.cancelled
                ? "文件夹扫描已取消（\(state.done)/\(state.total)）"
                : "文件夹扫描完成：共 \(state.total) 个视频，新文件 \(newIDs.count) 部"
        }
    }

    /// 列出文件夹视频（确认总数用）：含子文件夹递归，
    /// 否则只列直属。
    func listFolderVideos(folder: DriveItem,
                          includeSubfolders: Bool) async throws
        -> [VideoFile] {
        if includeSubfolders {
            return try await client().scanVideos(
                rootCID: folder.cid) { _, _ in }
        }
        let items = try await client().listAll(cid: folder.cid)
        return items.filter { $0.isVideo }.map {
            Pan115Client.videoFile(from: $0, parentCID: folder.cid)
        }
    }
}
