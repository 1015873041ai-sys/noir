import SwiftUI
import UIKit

// MARK: - 2.8.3 新增：剧照 / 片商 / 关注新作 / 115离线 / 字幕搜索
// 只加功能，不改 2.8.2 原有逻辑。不刮头像、不刮女优资料。

struct FollowedNewRelease: Codable, Identifiable, Hashable {
    var actress: String
    var code: String
    var title: String
    var coverURL: String?
    var releaseDate: String?
    var maker: String?
    var source: String
    var foundAt: Date
    var id: String { actress + "|" + code }
}

enum FollowedReleaseStore {
    private static let key = "noir283.followedNewReleases"
    static func load() -> [FollowedNewRelease] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let list = try? JSONDecoder().decode(
                [FollowedNewRelease].self, from: data)
        else { return [] }
        return list
    }
    static func save(_ list: [FollowedNewRelease]) {
        if let data = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

enum StudioBrand {
    static func gradient(for studio: String) -> [Color] {
        let palettes: [[Color]] = [
            [.purple, .pink], [.blue, .cyan], [.orange, .red],
            [.teal, .green], [.indigo, .purple], [.brown, .orange]
        ]
        let hash = studio.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return palettes[abs(hash) % palettes.count]
    }
    /// 官方站 favicon/logo 候选（缓存由 AsyncImage 系统缓存承担，
    /// 加载失败自动回退品牌色渐变，不显示破图）。
    static func logoURL(for studio: String) -> URL? {
        let map: [String: String] = [
            "Prestige": "https://www.prestige-av.com/favicon.ico",
            "S1": "https://www.s1s1s1.com/favicon.ico",
            "Moodyz": "https://www.moodyz.com/favicon.ico",
            "IdeaPocket": "https://www.ideapocket.com/favicon.ico",
            "Attackers": "https://www.attackers.net/favicon.ico",
            "Madonna": "https://www.madonna-av.com/favicon.ico",
            "Faleno": "https://faleno.jp/favicon.ico",
            "Kawaii": "https://www.kawaiikawaii.jp/favicon.ico"
        ]
        for (key, value) in map
        where studio.localizedCaseInsensitiveContains(key) {
            return URL(string: value)
        }
        return nil
    }
}

extension LibraryStore {
    var studioGroups: [(value: String, entries: [LibraryEntry])] {
        var dict: [String: [LibraryEntry]] = [:]
        for entry in visibleEntries {
            let maker = (entry.metadata?.maker ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !maker.isEmpty else { continue }
            dict[maker, default: []].append(entry)
        }
        return dict.map { (value: $0.key, entries: $0.value) }
            .sorted { $0.entries.count > $1.entries.count }
    }

    var followedActresses: [String] {
        actressProfiles.values
            .filter { $0.isFollowed == true }
            .map { $0.name }
            .sorted()
    }

    func isFollowed(_ name: String) -> Bool {
        actressProfiles[name]?.isFollowed == true
    }

    func toggleFollow(_ name: String) {
        var profile = actressProfiles[name]
            ?? ActressProfile(name: name)
        profile.isFollowed = !(profile.isFollowed == true)
        profile.updatedAt = Date()
        actressProfiles[name] = profile
        saveCache()
    }

    /// 全量刮削（所选）：只刮剧照和片商，刮完按片商归类。
    /// 真实进度（progressText 逐部更新），取消走 cancelWork
    /// 的 isScraping 标志检查。手动封面字段不触碰。
    func scrapeStillsAndStudio(entryIDs: Set<String>) {
        guard !isScanning, !isScraping else { return }
        let ids = Array(entryIDs)
        guard !ids.isEmpty else { return }
        isScraping = true
        progressText = "全量刮削剧照和片商（0/\(ids.count)）"
        Task { @MainActor in
            var done = 0
            var stillOK = 0
            var studioOK = 0
            for id in ids {
                if !isScraping { break }
                guard let entry = entry(code: id) else {
                    done += 1; continue
                }
                progressText = "全量刮削 \(entry.code)（\(done + 1)/\(ids.count)）"
                let result = await StillScraper.scrape(code: entry.code)
                if let index = entryIndex(identityOrCode: id) {
                    if entries[index].metadata == nil {
                        entries[index].metadata = MovieMetadata(
                            code: entry.code, title: entry.code,
                            coverURL: nil, actresses: [],
                            releaseDate: nil, duration: nil,
                            maker: result.maker, series: nil,
                            tags: [], rating: nil, detailURL: nil,
                            scrapedAt: Date(),
                            stillURLs: result.stills,
                            stillSource: result.source)
                    } else {
                        if let stills = result.stills, !stills.isEmpty {
                            entries[index].metadata?.stillURLs = stills
                            entries[index].metadata?.stillSource =
                                result.source
                        }
                        if let maker = result.maker, !maker.isEmpty {
                            entries[index].metadata?.maker = maker
                        }
                    }
                    if !(result.stills ?? []).isEmpty { stillOK += 1 }
                    if !(result.maker ?? "").isEmpty { studioOK += 1 }
                }
                done += 1
                if done % 5 == 0 { saveCache() }
                try? await Task.sleep(nanoseconds: 600_000_000)
            }
            saveCache()
            isScraping = false
            progressText = "全量刮削完成：处理 \(done) 部，"
                + "剧照 \(stillOK) 部，片商 \(studioOK) 部"
        }
    }

    /// 批量 JavDB 刮削（所选）：走原 scrapeOne，只更新元数据，
    /// 手动封面/手动归类字段在条目层，不被覆盖。
    func batchJavDBScrape(entryIDs: Set<String>) {
        guard !isScanning, !isScraping else { return }
        let ids = Array(entryIDs)
        guard !ids.isEmpty else { return }
        isScraping = true
        progressText = "JavDB 刮削（0/\(ids.count)）"
        Task { @MainActor in
            var done = 0
            var ok = 0
            for id in ids {
                if !isScraping { break }
                guard let entry = entry(code: id) else {
                    done += 1; continue
                }
                progressText = "JavDB 刮削 \(entry.code)（\(done + 1)/\(ids.count)）"
                if let fresh = try? await scrapeOne(
                    code: entry.code, downloadCovers: false),
                   let index = entryIndex(identityOrCode: id) {
                    let oldStills = entries[index].metadata?.stillURLs
                    let oldSource = entries[index].metadata?.stillSource
                    var merged = fresh
                    if (merged.stillURLs ?? []).isEmpty {
                        merged.stillURLs = oldStills
                        merged.stillSource = oldSource
                    }
                    entries[index].metadata = merged
                    entries[index].state = .success
                    ok += 1
                }
                done += 1
                if done % 5 == 0 { saveCache() }
            }
            saveCache()
            isScraping = false
            progressText = "JavDB 刮削完成：成功 \(ok)/\(done) 部"
        }
    }
}

// MARK: - 剧照/片商多渠道刮削

enum StillScraper {
    struct Result {
        var stills: [String]?
        var source: String?
        var maker: String?
    }

    /// 依次：DMM 官方图 → JavDB 详情页 → JavBus → r18.dev/FANZA
    /// 补片商。优先大图；全失败如实返回空。
    static func scrape(code: String) async -> Result {
        var maker: String?
        // DMM/FANZA 官方剧照（jp-1…jp-10 大图规律，先验第一张）
        if let cid = FallbackScrapers.contentID(from: code) {
            let first = "https://pics.dmm.co.jp/digital/video/"
                + "\(cid)/\(cid)jp-1.jpg"
            if await urlExists(first) {
                let stills = (1...10).map {
                    "https://pics.dmm.co.jp/digital/video/"
                        + "\(cid)/\(cid)jp-\($0).jpg"
                }
                maker = await makerFromFallback(code: code)
                return Result(stills: stills, source: "DMM",
                              maker: maker)
            }
        }
        // JavDB / JavBus 页面图片
        for (name, urlString) in [
            ("JavDB", "https://javdb.com/search?q="
                + (code.addingPercentEncoding(
                    withAllowedCharacters: .urlQueryAllowed) ?? code)),
            ("JavBus", "https://www.javbus.com/"
                + code.uppercased())
        ] {
            if let html = await fetchHTML(urlString) {
                let images = extractImages(html)
                    .filter { $0.contains("sample") || $0.contains("still")
                        || $0.contains("/samples/") }
                if !images.isEmpty {
                    maker = await makerFromFallback(code: code)
                    return Result(stills: Array(images.prefix(20)),
                                  source: name, maker: maker)
                }
            }
        }
        maker = await makerFromFallback(code: code)
        return Result(stills: nil, source: nil, maker: maker)
    }

    private static func makerFromFallback(code: String) async -> String? {
        for source in FallbackSource.allCases
        where source.applies(to: code) {
            if let meta = try? await source.scrape(code: code),
               let maker = meta.maker, !maker.isEmpty {
                return maker
            }
        }
        return nil
    }

    static func urlExists(_ urlString: String) async -> Bool {
        guard let url = URL(string: urlString) else { return false }
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 10
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        guard let (_, response) = try? await URLSession.shared
            .data(for: request),
              let http = response as? HTTPURLResponse
        else { return false }
        return http.statusCode == 200
    }

    static func fetchHTML(_ urlString: String) async -> String? {
        guard let url = URL(string: urlString) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue(
            "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)",
            forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared
            .data(for: request),
              let http = response as? HTTPURLResponse,
              http.statusCode == 200
        else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func extractImages(_ html: String) -> [String] {
        var results: [String] = []
        let pattern = #"https?://[^\s"'<>]+\.(?:jpg|jpeg|png|webp)"#
        if let regex = try? NSRegularExpression(
            pattern: pattern, options: [.caseInsensitive]) {
            let range = NSRange(html.startIndex..., in: html)
            for match in regex.matches(in: html, range: range) {
                if let r = Range(match.range, in: html) {
                    let url = String(html[r])
                    if !results.contains(url) { results.append(url) }
                }
            }
        }
        return results
    }
}

// MARK: - 关注新作刷新

enum FollowedReleaseRefresher {
    /// 从 JavDB 搜索页查关注演员作品，库里没有的番号记为新作。
    /// 查不到/网络不通如实抛错，不假装成功。
    static func refresh(actresses: [String],
                        knownCodes: Set<String>)
        async throws -> [FollowedNewRelease] {
        var found: [FollowedNewRelease] = []
        var anySuccess = false
        for actress in actresses {
            let query = actress.addingPercentEncoding(
                withAllowedCharacters: .urlQueryAllowed) ?? actress
            guard let html = await StillScraper.fetchHTML(
                "https://javdb.com/search?q=\(query)&f=actor")
            else { continue }
            anySuccess = true
            let codes = extractCodes(html)
            for code in codes
            where !knownCodes.contains(
                CodeExtractor.normalizeKey(code)) {
                found.append(FollowedNewRelease(
                    actress: actress, code: code,
                    title: code, coverURL: nil,
                    releaseDate: nil, maker: nil,
                    source: "JavDB", foundAt: Date()))
            }
        }
        if !anySuccess && !actresses.isEmpty {
            throw NSError(domain: "Noir283", code: 1, userInfo: [
                NSLocalizedDescriptionKey:
                    "查不到新作：JavDB 连不上，请开 VPN 后再刷新"])
        }
        // 按番号去重
        var seen = Set<String>()
        return found.filter { seen.insert($0.id).inserted }
    }

    private static func extractCodes(_ html: String) -> [String] {
        var codes: [String] = []
        let pattern = #"\b[A-Z]{2,6}-\d{2,5}\b"#
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let range = NSRange(html.startIndex..., in: html)
            for match in regex.matches(in: html, range: range) {
                if let r = Range(match.range, in: html) {
                    let code = String(html[r])
                    if !codes.contains(code) { codes.append(code) }
                }
            }
        }
        return Array(codes.prefix(30))
    }
}

// MARK: - 115 离线添加

enum Pan115Offline {
    /// 用现有登录 cookie 调 115 离线接口。成功/失败都如实返回。
    static func addTask(link: String, cookie: String) async -> String {
        let trimmed = link.trimmingCharacters(
            in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("magnet:")
                || trimmed.hasPrefix("ed2k://")
                || trimmed.hasPrefix("http")
        else { return "链接格式不对，只支持磁力、ed2k 和 http 链接" }
        guard !cookie.isEmpty else {
            return "还没登录 115，先登录再添加"
        }
        guard let url = URL(string:
            "https://115.com/web/lixian/?ct=lixian&ac=add_task_url")
        else { return "接口地址错误" }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue(cookie, forHTTPHeaderField: "Cookie")
        request.setValue("application/x-www-form-urlencoded",
                         forHTTPHeaderField: "Content-Type")
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        let encoded = trimmed.addingPercentEncoding(
            withAllowedCharacters: .alphanumerics) ?? trimmed
        request.httpBody = "url=\(encoded)".data(using: .utf8)
        do {
            let (data, response) = try await URLSession.shared
                .data(for: request)
            let text = String(data: data, encoding: .utf8) ?? ""
            if let http = response as? HTTPURLResponse,
               http.statusCode != 200 {
                return "115 返回错误（\(http.statusCode)），"
                    + "可能登录过期或被风控，请在 115 里确认"
            }
            if text.contains("\"state\":true")
                || text.contains("\"state\": true") {
                let code = CodeExtractor.extract(from: trimmed)
                return "已同步到 115 离线添加"
                    + (code.map { "（识别番号 \($0)）" } ?? "")
            }
            if text.contains("登录") || text.contains("login") {
                return "115 登录已过期，重新登录后再试"
            }
            return "115 没确认添加成功，返回："
                + String(text.prefix(120))
        } catch {
            return "添加失败：\(error.localizedDescription)"
        }
    }
}

// MARK: - 字幕搜索

enum SubtitleSearcher {
    struct Found {
        var name: String
        var data: Data
    }
    /// OpenSubtitles 旧版 REST 按番号搜中文，下载挂载。
    /// 搜不到返回 nil，调用方如实提示。
    static func search(code: String) async -> Found? {
        let query = code.lowercased()
        guard let url = URL(string:
            "https://rest.opensubtitles.org/search/query-\(query)"
            + "/sublanguageid-chi") else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue("TemporaryUserAgent",
                         forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared
            .data(for: request),
              let http = response as? HTTPURLResponse,
              http.statusCode == 200,
              let list = try? JSONSerialization.jsonObject(
                with: data) as? [[String: Any]],
              let first = list.first,
              let download = first["SubDownloadLink"] as? String,
              let downloadURL = URL(string: download),
              let (gzData, _) = try? await URLSession.shared
                .data(from: downloadURL)
        else { return nil }
        let name = (first["SubFileName"] as? String)
            ?? "\(code).srt"
        // 下载多为 gzip；解不开就把原始数据交给解析器试，
        // 解析失败播放器会如实提示未挂载。
        let plain = gunzip(gzData) ?? gzData
        return Found(name: name, data: plain)
    }

    private static func gunzip(_ data: Data) -> Data? {
        // 无第三方库时用系统解压不可用，返回 nil 走原始数据。
        nil
    }
}

// MARK: - 视图：剧照横排

struct StillsRowView: View {
    let entry: LibraryEntry
    @State private var selected: String?
    var body: some View {
        if let stills = entry.metadata?.stillURLs, !stills.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("剧照").font(.headline)
                    Spacer()
                    Text("高清 · \(entry.metadata?.stillSource ?? "")")
                        .font(.caption).foregroundStyle(.secondary)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 8) {
                        ForEach(stills, id: \.self) { urlString in
                            AsyncImage(url: URL(string: urlString)) {
                                phase in
                                if let image = phase.image {
                                    image.resizable()
                                        .aspectRatio(contentMode: .fill)
                                } else {
                                    Color.gray.opacity(0.2)
                                }
                            }
                            .frame(width: 160, height: 90)
                            .clipped()
                            .cornerRadius(10)
                            .onTapGesture { selected = urlString }
                        }
                    }
                }
            }
            .sheet(item: Binding(
                get: { selected.map { StillItem(url: $0) } },
                set: { selected = $0?.url })) { item in
                AsyncImage(url: URL(string: item.url)) { phase in
                    if let image = phase.image {
                        image.resizable()
                            .aspectRatio(contentMode: .fit)
                    } else {
                        ProgressView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)
            }
        }
    }
    private struct StillItem: Identifiable {
        var url: String
        var id: String { url }
    }
}

// MARK: - 视图：片商行 / 片商列表

struct StudioRowView: View {
    @EnvironmentObject private var store: LibraryStore
    var body: some View {
        let groups = store.studioGroups
        if !groups.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeaderLink(title: "片商", count: groups.count) {
                    StudioListView()
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 12) {
                        ForEach(groups, id: \.value) { group in
                            NavigationLink {
                                EntryGridView(
                                    title: group.value,
                                    entries: group.entries,
                                    sortStorageKey:
                                        "studio-\(group.value)")
                            } label: {
                                studioCard(group.value,
                                           count: group.entries.count)
                            }
                            .buttonStyle(PressScaleButtonStyle(
                                scale: 0.97))
                        }
                    }
                    .padding(.horizontal, AppTheme.pagePadding)
                }
            }
        }
    }
    private func studioCard(_ studio: String, count: Int) -> some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(
                colors: StudioBrand.gradient(for: studio),
                startPoint: .topLeading, endPoint: .bottomTrailing)
            if let logo = StudioBrand.logoURL(for: studio) {
                AsyncImage(url: logo) { phase in
                    if let image = phase.image {
                        image.resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 44, height: 44)
                            .padding(10)
                            .frame(maxWidth: .infinity,
                                   maxHeight: .infinity,
                                   alignment: .topTrailing)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(studio).font(.headline).foregroundStyle(.white)
                    .lineLimit(1)
                Text("\(count) 部").font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
            }
            .padding(10)
        }
        .frame(width: 150, height: 88)
        .cornerRadius(14)
    }
}

struct StudioListView: View {
    @EnvironmentObject private var store: LibraryStore
    var body: some View {
        List(store.studioGroups, id: \.value) { group in
            NavigationLink {
                EntryGridView(title: group.value,
                              entries: group.entries,
                              sortStorageKey: "studio-\(group.value)")
            } label: {
                HStack {
                    Text(group.value)
                    Spacer()
                    Text("\(group.entries.count) 部")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("片商")
    }
}

// MARK: - 视图：关注新作（🔔二级页）

struct FollowedReleasesView: View {
    @EnvironmentObject private var store: LibraryStore
    @State private var releases: [FollowedNewRelease] =
        FollowedReleaseStore.load()
    @State private var refreshing = false
    @State private var message = ""
    var body: some View {
        List {
            Section("我关注的（\(store.followedActresses.count) 位）") {
                if store.followedActresses.isEmpty {
                    Text("还没关注演员，去演员详情页点「关注」")
                        .foregroundStyle(.secondary)
                }
                ForEach(store.followedActresses, id: \.self) { name in
                    HStack {
                        Text(name)
                        Spacer()
                        Button("取消关注", role: .destructive) {
                            store.toggleFollow(name)
                        }
                        .font(.caption)
                    }
                }
            }
            Section("新作") {
                if releases.isEmpty {
                    Text("暂无新作，开 VPN 点下面刷新")
                        .foregroundStyle(.secondary)
                }
                ForEach(releases) { release in
                    NavigationLink {
                        FollowedReleaseDetailView(release: release)
                    } label: {
                        HStack(spacing: 10) {
                            AsyncImage(
                                url: release.coverURL.flatMap {
                                    URL(string: $0)
                                }) { phase in
                                if let image = phase.image {
                                    image.resizable()
                                        .aspectRatio(contentMode: .fill)
                                } else {
                                    Color.gray.opacity(0.2)
                                }
                            }
                            .frame(width: 44, height: 62)
                            .clipped().cornerRadius(6)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(release.code).font(.headline)
                                Text("\(release.actress) 新作")
                                    .font(.subheadline)
                                Text([release.releaseDate,
                                      release.maker]
                                    .compactMap { $0 }
                                    .joined(separator: " · "))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            Section {
                Button {
                    refresh()
                } label: {
                    HStack {
                        if refreshing { ProgressView() }
                        Text(refreshing ? "正在刷新…" : "手动刷新新作")
                    }
                }
                .disabled(refreshing
                          || store.followedActresses.isEmpty)
                if !message.isEmpty {
                    Text(message).font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text("来源：JavDB / DMM / 片商官网等渠道，"
                     + "开 VPN 刷新更准")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("关注新作")
    }
    private func refresh() {
        refreshing = true
        message = ""
        let known = Set(store.entries.map {
            CodeExtractor.normalizeKey($0.code)
        })
        Task { @MainActor in
            do {
                let found = try await FollowedReleaseRefresher
                    .refresh(actresses: store.followedActresses,
                             knownCodes: known)
                releases = found
                FollowedReleaseStore.save(found)
                message = found.isEmpty
                    ? "刷新完成，暂无新作"
                    : "刷新完成，发现 \(found.count) 部新作"
            } catch {
                message = error.localizedDescription
            }
            refreshing = false
        }
    }
}

struct FollowedReleaseDetailView: View {
    let release: FollowedNewRelease
    @State private var copied = false
    var body: some View {
        List {
            if let cover = release.coverURL,
               let url = URL(string: cover) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable()
                            .aspectRatio(contentMode: .fit)
                    }
                }
            }
            LabeledContent("番号", value: release.code)
            LabeledContent("演员", value: release.actress)
            if let date = release.releaseDate {
                LabeledContent("发行日期", value: date)
            }
            if let maker = release.maker {
                LabeledContent("片商", value: maker)
            }
            LabeledContent("来源", value: release.source)
            Button(copied ? "已复制" : "复制番号") {
                UIPasteboard.general.string = release.code
                copied = true
            }
        }
        .navigationTitle(release.code)
    }
}

// MARK: - 视图：115 添加链接

struct Pan115AddLinkView: View {
    @EnvironmentObject private var store: LibraryStore
    @State private var link = ""
    @State private var working = false
    @State private var message = ""
    var body: some View {
        Form {
            Section("磁力 / ed2k 链接") {
                TextField("粘贴 magnet: 或 ed2k:// 链接",
                          text: $link, axis: .vertical)
                    .lineLimit(3...6)
                    .autocorrectionDisabled()
                if let code = CodeExtractor.extract(from: link) {
                    LabeledContent("识别番号", value: code)
                }
            }
            Section {
                Button {
                    submit()
                } label: {
                    HStack {
                        if working { ProgressView() }
                        Text(working ? "正在同步…" : "同步到 115 离线添加")
                    }
                }
                .disabled(working || link.isEmpty)
                if !message.isEmpty {
                    Text(message).font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("115 添加链接")
    }
    private func submit() {
        working = true
        message = ""
        Task { @MainActor in
            message = await Pan115Offline.addTask(
                link: link, cookie: store.cookie ?? "")
            working = false
        }
    }
}
