import SwiftUI
import UIKit

// MARK: - 2.8.6：按番号分类分流多渠道（学 Peach 规律自写），删关注新作，115离线保留
// 2.8.4 的 MGStage/DUGA/JavBus/JavDB 剧照渠道已彻底撤掉
// （串片、不高清、全归 MGStage）。
// 硬规矩：刮不到不显示绝不瞎加；刮到的必须和番号对上；
// 片商没手动全量刮削确认不进分类，不许自己同步。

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
    /// 官网标：日文名（库里 maker 实际写法）+ 英文名映射到
    /// 片商官网 logo/icon png（不用 favicon.ico，AsyncImage
    /// 解不了）。加载失败回退品牌色渐变，不显示破图。
    static func logoURL(for studio: String) -> URL? {
        let map: [(keys: [String], url: String)] = [
            (["プレステージ", "Prestige"],
             "https://www.prestige-av.com/apple-touch-icon.png"),
            (["エスワン", "S1 NO.1", "S1"],
             "https://www.s1s1s1.com/apple-touch-icon.png"),
            (["ムーディーズ", "Moodyz", "MOODYZ"],
             "https://www.moodyz.com/apple-touch-icon.png"),
            (["アイデアポケット", "IdeaPocket", "IDEAPOCKET"],
             "https://www.ideapocket.com/apple-touch-icon.png"),
            (["アタッカーズ", "Attackers"],
             "https://www.attackers.net/apple-touch-icon.png"),
            (["マドンナ", "Madonna"],
             "https://www.madonna-av.com/apple-touch-icon.png"),
            (["ファレノ", "Faleno", "FALENO"],
             "https://faleno.jp/top/wp-content/uploads/2019/01/favicon.png"),
            (["kawaii", "カワイイ"],
             "https://www.kawaiikawaii.jp/apple-touch-icon.png"),
            (["エムズビデオ", "M's Video"],
             "https://www.mv-group.jp/apple-touch-icon.png"),
            (["ワンズファクトリー", "Wanz Factory"],
             "https://www.wanz-factory.com/apple-touch-icon.png"),
            (["ダスッ", "Das!"],
             "https://www.dasdas.jp/apple-touch-icon.png"),
            (["本中", "Honnaka"],
             "https://www.honnaka.jp/apple-touch-icon.png"),
            (["溜池ゴロー", "Tameike"],
             "https://www.tameike-goro.jp/apple-touch-icon.png"),
        ]
        for item in map where item.keys.contains(where: {
            studio.localizedCaseInsensitiveContains($0)
        }) {
            return URL(string: item.url)
        }
        return nil
    }
}

extension LibraryStore {
    /// 片商分类只统计用户手动全量刮削确认过的条目
    /// （studioConfirmed），旧 maker 不直接进分类。
    var studioGroups: [(value: String, entries: [LibraryEntry])] {
        var dict: [String: [LibraryEntry]] = [:]
        for entry in visibleEntries {
            guard entry.metadata?.studioConfirmed == true
            else { continue }
            let maker = (entry.metadata?.maker ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !maker.isEmpty else { continue }
            dict[maker, default: []].append(entry)
        }
        return dict.map { (value: $0.key, entries: $0.value) }
            .sorted { $0.entries.count > $1.entries.count }
    }

    /// 全量刮削（所选）：只刮剧照和片商，刮完按片商归类。
    /// 刮不到剧照不瞎加（清掉旧占位图）；片商只有正规
    /// 渠道确认到才标 studioConfirmed 进分类。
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
            var missed: [String] = []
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
                            stillSource: result.source,
                            studioConfirmed: result.maker != nil
                                ? true : nil,
                            studioSource: result.makerSource)
                    } else {
                        if let stills = result.stills, !stills.isEmpty {
                            entries[index].metadata?.stillURLs = stills
                            entries[index].metadata?.stillSource =
                                result.source
                        } else {
                            // 刮不到不显示：清掉旧占位/失效图，
                            // 不拿白图凑数。
                            let old = entries[index].metadata?
                                .stillURLs ?? []
                            let real = old.filter {
                                !$0.contains("now_printing")
                            }
                            entries[index].metadata?.stillURLs =
                                real.isEmpty ? nil : real
                            if real.isEmpty {
                                entries[index].metadata?
                                    .stillSource = nil
                            }
                        }
                        if let maker = result.maker, !maker.isEmpty {
                            let oldMaker = entries[index].metadata?
                                .maker ?? ""
                            let wasConfirmed = entries[index]
                                .metadata?.studioConfirmed == true
                            // 只填空不覆盖已确认片商
                            if oldMaker.isEmpty || !wasConfirmed
                                || oldMaker == maker {
                                entries[index].metadata?.maker = maker
                                entries[index].metadata?
                                    .studioConfirmed = true
                                entries[index].metadata?
                                    .studioSource = result.makerSource
                            }
                        }
                    }
                    if !(result.stills ?? []).isEmpty {
                        stillOK += 1
                    } else {
                        missed.append(entry.code)
                    }
                    if !(result.maker ?? "").isEmpty { studioOK += 1 }
                }
                done += 1
                if done % 5 == 0 { saveCache() }
                try? await Task.sleep(nanoseconds: 600_000_000)
            }
            saveCache()
            isScraping = false
            progressText = "全量刮削完成：成功 \(stillOK)/\(done) 部，"
                + "片商 \(studioOK) 部"
                + (missed.isEmpty ? ""
                   : "；没刮到："
                     + missed.joined(separator: "、"))
        }
    }

    /// 批量 JavDB 刮削（所选）：走原 scrapeOne，只更新元数据，
    /// 手动封面/手动归类/剧照/片商确认不被覆盖。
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
                    let old = entries[index].metadata
                    var merged = fresh
                    if (merged.stillURLs ?? []).isEmpty {
                        merged.stillURLs = old?.stillURLs
                        merged.stillSource = old?.stillSource
                    }
                    if merged.studioConfirmed != true,
                       old?.studioConfirmed == true {
                        merged.maker = old?.maker ?? merged.maker
                        merged.studioConfirmed = true
                        merged.studioSource = old?.studioSource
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

// MARK: - 不跟重定向的会话（302 = 无图，占位图绝不存）

final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

enum StillHTTP {
    static let noRedirectSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 12
        return URLSession(configuration: config,
                          delegate: NoRedirectDelegate(),
                          delegateQueue: nil)
    }()
    static let userAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) "
        + "AppleWebKit/605.1.15 (KHTML, like Gecko) "
        + "Version/17.0 Mobile/15E148 Safari/604.1"

    /// 真图判定：200 且是图片类型且不跳占位图。
    static func imageExists(_ urlString: String,
                            referer: String? = nil) async -> Bool {
        guard let url = URL(string: urlString),
              !urlString.contains("now_printing")
        else { return false }
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        if let referer {
            request.setValue(referer, forHTTPHeaderField: "Referer")
        }
        guard let (_, response) = try? await noRedirectSession
            .data(for: request),
              let http = response as? HTTPURLResponse
        else { return false }
        let type = http.value(forHTTPHeaderField: "Content-Type") ?? ""
        return http.statusCode == 200 && type.contains("image")
    }

    static func fetchHTML(_ urlString: String,
                          referer: String? = nil,
                          cookie: String? = nil) async -> String? {
        guard let url = URL(string: urlString) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("zh-CN,zh;q=0.9,ja;q=0.8,en;q=0.7",
                         forHTTPHeaderField: "Accept-Language")
        if let referer {
            request.setValue(referer, forHTTPHeaderField: "Referer")
        }
        if let cookie {
            request.setValue(cookie, forHTTPHeaderField: "Cookie")
        }
        guard let (data, response) = try? await URLSession.shared
            .data(for: request),
              let http = response as? HTTPURLResponse,
              http.statusCode == 200
        else { return nil }
        return String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .shiftJIS)
    }
}

// MARK: - 剧照/片商多渠道刮削（正规官网/售卖渠道优先）

enum StillScraper {
    struct Result {
        var stills: [String]?
        var source: String?
        var maker: String?
        var makerSource: String?
    }

    /// 2.8.6 分类分流：剧照只认出版方（有码 DMM→MGStage 直链补
    /// Prestige 等 DMM 不上架厂牌，素人 MGStage，FC2/无码不刮）；
    /// 片商官网优先，社区源双源一致才信，取不到空着绝不默认填。
    static func scrape(code: String) async -> Result {
        let kind = FallbackScrapers.codeKind(code)
        var stills: [String]?
        var source: String?
        switch kind {
        case .fc2, .uncensored:
            stills = nil
        case .amateur:
            stills = await mgstageDirectStills(code: code)
            if stills == nil {
                stills = await mgstagePageStills(code: code)
            }
            source = stills == nil ? nil : "MGStage 官网"
        case .censored:
            stills = await dmmStills(code: code)
            source = stills == nil ? nil : "DMM"
            if stills == nil {
                stills = await mgstageDirectStills(code: code)
                if stills == nil {
                    stills = await mgstagePageStills(code: code)
                }
                source = stills == nil ? nil : "MGStage 官网"
            }
        }
        let m = await makerChain(code: code, kind: kind)
        return Result(stills: (stills?.isEmpty == false) ? stills : nil,
                      source: (stills?.isEmpty == false) ? source : nil,
                      maker: m?.name, makerSource: m?.source)
    }

    /// DMM：cid 与 1+cid 两种拼法，jp-1 验真后逐张验，
    /// 302 占位绝不存。
    private static func dmmStills(code: String) async -> [String]? {
        guard let cid = FallbackScrapers.contentID(from: code)
        else { return nil }
        for variant in [cid, "1" + cid] {
            let first = "https://pics.dmm.co.jp/digital/video/"
                + "\(variant)/\(variant)jp-1.jpg"
            guard await StillHTTP.imageExists(
                first, referer: "https://www.dmm.co.jp/")
            else { continue }
            var stills = [first]
            for n in 2...12 {
                let url = "https://pics.dmm.co.jp/digital/video/"
                    + "\(variant)/\(variant)jp-\(n).jpg"
                if await StillHTTP.imageExists(
                    url, referer: "https://www.dmm.co.jp/") {
                    stills.append(url)
                } else { break }
            }
            return stills
        }
        return nil
    }

    /// MGStage 图片直链：文件名带完整番号，逐张验真；
    /// maker 段候选逐个试，错段 403 不会串片。
    private static func mgstageDirectStills(code: String) async -> [String]? {
        let upper = code.uppercased()
        guard let g = JavDBScraper.regexMatches(
            pattern: #"^(\d{3})?([A-Z]{2,6})[-_ ]?(\d{2,5})$"#,
            in: upper).first, g.count > 3 else { return nil }
        let label = ((g[1]) + g[2]).lowercased()
        let number = g[3]
        let fileCode = "\(label)-\(number)"
        var segments: [String] = []
        if FallbackScrapers.isPrestigeLabel(code) { segments.append("prestige") }
        if label == "siro" || label == "stp" || label == "stn" {
            segments.append("shirouto")
        }
        if label.hasSuffix("gana") { segments.append("nanpatv") }
        for extra in ["prestige", "shirouto", "nanpatv", "mgstage",
                      "realworks", "hmp", "bibian"]
        where !segments.contains(extra) { segments.append(extra) }
        for segment in segments {
            let first = "https://image.mgstage.com/images/\(segment)/"
                + "\(label)/\(number)/cap_e_0_\(fileCode).jpg"
            guard await StillHTTP.imageExists(
                first, referer: "https://www.mgstage.com/")
            else { continue }
            var stills = [first]
            for n in 1...19 {
                let url = "https://image.mgstage.com/images/\(segment)/"
                    + "\(label)/\(number)/cap_e_\(n)_\(fileCode).jpg"
                if await StillHTTP.imageExists(
                    url, referer: "https://www.mgstage.com/") {
                    stills.append(url)
                } else { break }
            }
            return stills
        }
        return nil
    }

    /// MGStage 商品页：只收 href 里含本番号的 sample 图，
    /// 推荐位其他影片图一律不收（2.8.4 串片教训）。
    private static func mgstagePageStills(code: String) async -> [String]? {
        let url = "https://www.mgstage.com/product/product_detail/\(code)/"
        guard let html = await StillHTTP.fetchHTML(
            url, referer: "https://www.mgstage.com/", cookie: "adc=1")
        else { return nil }
        let key = CodeExtractor.normalizeKey(code)
        var found: [String] = []
        for img in extractImages(html, base: "https://www.mgstage.com") {
            let flat = img.uppercased().filter { $0.isLetter || $0.isNumber }
            guard flat.contains(key), img.contains("cap_e"),
                  !found.contains(img) else { continue }
            if await StillHTTP.imageExists(
                img, referer: "https://www.mgstage.com/") {
                found.append(img)
            }
        }
        return found.isEmpty ? nil : found
    }

    /// 片商链：官网/出版方优先；社区源 AVBase+JavBus 双源一致才信。
    private static func makerChain(
        code: String, kind: FallbackScrapers.CodeKind
    ) async -> (name: String, source: String)? {
        if kind == .fc2 { return nil }
        let officials: [FallbackSource]
        switch kind {
        case .censored:
            officials = FallbackScrapers.isPrestigeLabel(code)
                ? [.prestige, .r18dev, .fanza]
                : [.r18dev, .fanza]
        case .amateur:
            officials = [.mgstage]
        case .uncensored:
            officials = [.onepondo, .caribbean, .heyzo, .tokyohot]
        case .fc2:
            officials = []
        }
        for source in officials where source.applies(to: code) {
            if let meta = try? await source.scrape(code: code),
               CodeExtractor.normalizeKey(meta.code)
                == CodeExtractor.normalizeKey(code),
               let maker = meta.maker?.trimmingCharacters(
                   in: .whitespacesAndNewlines), !maker.isEmpty {
                return (maker, source.displayName)
            }
        }
        if kind == .uncensored { return nil }
        // 社区双源一致才自动采用，单源/不一致宁可空着。
        var makers: [String] = []
        for source in [FallbackSource.avbase, .javbus]
        where source.applies(to: code) {
            if let meta = try? await source.scrape(code: code),
               CodeExtractor.normalizeKey(meta.code)
                == CodeExtractor.normalizeKey(code),
               let maker = meta.maker?.trimmingCharacters(
                   in: .whitespacesAndNewlines), !maker.isEmpty {
                makers.append(maker)
            }
        }
        if makers.count == 2,
           makers[0].lowercased() == makers[1].lowercased() {
            return (makers[0], "AVBase+JavBus 双源一致")
        }
        return nil
    }

    private static func makerFromPage(_ html: String) -> String? {
        for label in ["メーカー", "レーベル", "制作商", "片商"] {
            let pattern = "\(label)[:：]?\\s*</t[hd]>\\s*<td[^>]*>"
                + "(?:<a[^>]*>)?([^<]{1,40})"
            if let raw = JavDBScraper.firstCapture(
                pattern: pattern, in: html) {
                let text = JavDBScraper.stripTags(raw)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { return text }
            }
        }
        return nil
    }

    static func pageContainsCode(_ text: String,
                                 code: String) -> Bool {
        let key = CodeExtractor.normalizeKey(code)
        let flat = text.uppercased()
            .filter { $0.isLetter || $0.isNumber }
        return flat.contains(key)
    }

    static func absolute(_ raw: String, base: String) -> String? {
        let cleaned = raw.replacingOccurrences(of: "&amp;",
                                               with: "&")
        if cleaned.hasPrefix("http") { return cleaned }
        if cleaned.hasPrefix("//") { return "https:" + cleaned }
        if cleaned.hasPrefix("/") { return base + cleaned }
        return base + "/" + cleaned
    }

    /// 提取图片 URL（含相对路径），去重保序。
    static func extractImages(_ html: String,
                              base: String) -> [String] {
        var results: [String] = []
        let pattern = #"(?:src|href|data-src)="([^"]+\.(?:jpg|jpeg|png|webp)[^"]*)""#
        let matches = JavDBScraper.regexMatches(
            pattern: pattern, in: html,
            options: [.caseInsensitive])
        for m in matches where m.count > 1 {
            if let abs = absolute(m[1], base: base),
               !abs.contains("now_printing"),
               !results.contains(abs) {
                results.append(abs)
            }
        }
        return results
    }
}

// MARK: - 115 离线添加（状态分清）

enum Pan115Offline {
    /// 清洗链接：拆多行、大小写不敏感、磁力 hash 规范化
    /// （base32 转 hex）。返回可提交链接列表。
    static func cleanedLinks(_ raw: String) -> [String] {
        raw.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(
                in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { normalize($0) }
    }

    static func normalize(_ link: String) -> String {
        let lower = link.lowercased()
        if lower.hasPrefix("magnet:") {
            // 提取 btih hash
            if let hash = JavDBScraper.firstCapture(
                pattern: #"btih:([A-Za-z0-9]+)"#, in: link) {
                var hex = hash
                if hash.count == 32, let decoded = base32ToHex(hash) {
                    hex = decoded
                }
                return "magnet:?xt=urn:btih:\(hex.lowercased())"
            }
            return "magnet:" + String(link.dropFirst(7))
        }
        if lower.hasPrefix("ed2k://") {
            return "ed2k://" + String(link.dropFirst(7))
        }
        return link
    }

    private static func base32ToHex(_ text: String) -> String? {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
        var bits = 0
        var value = 0
        var bytes: [UInt8] = []
        for ch in text.uppercased() {
            guard let idx = alphabet.firstIndex(of: ch)
            else { return nil }
            value = (value << 5) | idx
            bits += 5
            if bits >= 8 {
                bytes.append(UInt8((value >> (bits - 8)) & 0xFF))
                bits -= 8
            }
        }
        guard bytes.count == 20 else { return nil }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    static func addTask(link: String, cookie: String) async -> String {
        let links = cleanedLinks(link)
        guard !links.isEmpty else { return "没粘贴链接" }
        var messages: [String] = []
        for item in links {
            messages.append(await addOne(link: item, cookie: cookie))
        }
        return messages.joined(separator: "\n")
    }

    private static func addOne(link: String,
                               cookie: String) async -> String {
        let lower = link.lowercased()
        guard lower.hasPrefix("magnet:")
                || lower.hasPrefix("ed2k://")
                || lower.hasPrefix("http")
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
        request.setValue(StillHTTP.userAgent,
                         forHTTPHeaderField: "User-Agent")
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let encoded = link.addingPercentEncoding(
            withAllowedCharacters: allowed) ?? link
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
            let code = CodeExtractor.extract(from: link)
            let codeText = code.map { "（识别番号 \($0)）" } ?? ""
            // 解析 JSON 分原因
            var state: Bool?
            var errorMsg = ""
            if let obj = try? JSONSerialization.jsonObject(
                with: data) as? [String: Any] {
                state = obj["state"] as? Bool
                errorMsg = (obj["error_msg"] as? String)
                    ?? (obj["msg"] as? String)
                    ?? (obj["message"] as? String) ?? ""
            }
            if state == true {
                let status = await taskStatus(
                    link: link, cookie: cookie)
                return "添加成功\(codeText)，\(status)"
            }
            let msg = errorMsg.isEmpty ? text : errorMsg
            if msg.contains("已存在") || msg.contains("重复")
                || msg.lowercased().contains("exist") {
                let status = await taskStatus(
                    link: link, cookie: cookie)
                return "115 里已有这个任务\(codeText)，\(status)"
            }
            if msg.contains("配额") || msg.contains("上限")
                || msg.contains("quota") {
                return "添加失败：115 离线配额用完了\(codeText)"
            }
            if msg.contains("登录") || msg.lowercased()
                .contains("login") {
                return "添加失败：115 登录已过期，重新登录后再试"
            }
            if msg.contains("频繁") || msg.contains("风控")
                || msg.contains("验证") {
                return "添加失败：115 风控拦截，稍后再试\(codeText)"
            }
            return "添加失败：115 返回「"
                + String(msg.prefix(80)) + "」\(codeText)"
        } catch {
            return "添加失败：\(error.localizedDescription)"
        }
    }

    /// 查离线任务列表匹配 hash/文件名，分清下载中/失败。
    private static func taskStatus(link: String,
                                   cookie: String) async -> String {
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        guard let url = URL(string:
            "https://115.com/web/lixian/?ct=lixian"
            + "&ac=task_lists&page=1")
        else { return "下载状态去 115 离线列表看" }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue(cookie, forHTTPHeaderField: "Cookie")
        request.setValue(StillHTTP.userAgent,
                         forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared
            .data(for: request),
              let obj = try? JSONSerialization.jsonObject(
                with: data) as? [String: Any]
        else { return "下载状态去 115 离线列表看" }
        let tasks = (obj["tasks"] as? [[String: Any]])
            ?? (obj["data"] as? [[String: Any]]) ?? []
        let hash = JavDBScraper.firstCapture(
            pattern: #"btih:([A-Za-z0-9]+)"#, in: link)?
            .lowercased()
        for task in tasks {
            let taskHash = ((task["info_hash"] as? String)
                ?? (task["hash"] as? String) ?? "").lowercased()
            let name = (task["name"] as? String) ?? ""
            let matched = (hash != nil && taskHash == hash)
                || (!name.isEmpty && link.contains(name))
            guard matched else { continue }
            let percent = (task["percent_done"] as? NSNumber)?
                .doubleValue
                ?? Double(task["percent_done"] as? String ?? "")
                ?? 0
            let status = (task["status"] as? NSNumber)?.intValue
                ?? Int(task["status"] as? String ?? "") ?? 0
            if percent >= 100 || status == 2 {
                return "已下载完成"
            }
            if status < 0 {
                return "115 下载失败（没资源/没种子），"
                    + "换个链接试试"
            }
            return "115 下载中（\(Int(percent))%）"
        }
        return "已进 115 离线列表，下载状态在 115 里看"
    }
}

// MARK: - 剧照图片（带 Referer，防盗链）

struct StillImageView: View {
    let urlString: String
    @State private var image: UIImage?
    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                Color.gray.opacity(0.2)
                    .overlay { ProgressView() }
            }
        }
        .task(id: urlString) {
            image = await StillImageLoader.load(urlString)
        }
    }
}

enum StillImageLoader {
    private static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.totalCostLimit = 400 * 1024 * 1024
        return c
    }()
    private static let lock = NSLock()
    private static var inflight: [String: Task<UIImage?, Never>] = [:]
    static func load(_ urlString: String) async -> UIImage? {
        if let hit = cache.object(forKey: urlString as NSString) {
            return hit
        }
        lock.lock()
        if let task = inflight[urlString] {
            lock.unlock()
            return await task.value
        }
        let task = Task<UIImage?, Never> { await fetch(urlString) }
        inflight[urlString] = task
        lock.unlock()
        let image = await task.value
        lock.lock(); inflight[urlString] = nil; lock.unlock()
        return image
    }
    private static func fetch(_ urlString: String) async -> UIImage? {
        guard let url = URL(string: urlString),
              !urlString.contains("now_printing")
        else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue(StillHTTP.userAgent,
                         forHTTPHeaderField: "User-Agent")
        if let host = url.host {
            request.setValue("https://\(host)/",
                             forHTTPHeaderField: "Referer")
        }
        guard let (data, response) = try? await StillHTTP
            .noRedirectSession.data(for: request),
              let http = response as? HTTPURLResponse,
              http.statusCode == 200,
              let raw = UIImage(data: data)
        else { return nil }
        // 后台预解码，滑动时不再边滑边解码卡顿；
        // preparingForDisplay 保持原图质量不降采样。
        let image = raw.byPreparingForDisplay() ?? raw
        let cost = Int(image.size.width * image.size.height * 4)
        cache.setObject(image, forKey: urlString as NSString, cost: cost)
        return image
    }
}

// MARK: - 视图：剧照横排（完整显示不裁切）

struct StillsRowView: View {
    let entry: LibraryEntry
    @State private var selectedIndex: Int?
    private var stills: [String] {
        (entry.metadata?.stillURLs ?? [])
            .filter { !$0.contains("now_printing") }
    }
    var body: some View {
        if !stills.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("剧照").font(.headline)
                    Spacer()
                    Text("高清 · \(entry.metadata?.stillSource ?? "")")
                        .font(.caption).foregroundStyle(.secondary)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 8) {
                        ForEach(Array(stills.enumerated()),
                                id: \.offset) { index, urlString in
                            StillImageView(urlString: urlString)
                                .frame(width: 280, height: 180)
                                .background(Color.gray.opacity(0.12))
                                .cornerRadius(10)
                                .onTapGesture {
                                    selectedIndex = index
                                }
                        }
                    }
                }
            }
            .onAppear {
                for url in stills.prefix(4) {
                    Task { _ = await StillImageLoader.load(url) }
                }
            }
            .fullScreenCover(item: Binding(
                get: { selectedIndex.map { StillPage(index: $0) } },
                set: { selectedIndex = $0?.index })) { page in
                StillPagerView(stills: stills,
                               startIndex: page.index)
            }
        }
    }
    private struct StillPage: Identifiable {
        var index: Int
        var id: Int { index }
    }
}

/// 大图：左右滑动分页 + 捏合/双击放大。
struct StillPagerView: View {
    let stills: [String]
    @State private var index: Int
    @State private var dragOffset: CGFloat = 0
    @Environment(\.dismiss) private var dismiss
    init(stills: [String], startIndex: Int) {
        self.stills = stills
        _index = State(initialValue: startIndex)
    }
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            TabView(selection: $index) {
                ForEach(Array(stills.enumerated()),
                        id: \.offset) { i, urlString in
                    ZoomableStillView(urlString: urlString)
                        .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .automatic))
            .offset(y: dragOffset)
            .simultaneousGesture(
                DragGesture(minimumDistance: 30)
                    .onChanged { value in
                        // 只接竖直下滑，横滑切图不受影响
                        if value.translation.height > 0,
                           abs(value.translation.height)
                            > abs(value.translation.width) {
                            dragOffset = value.translation.height
                        }
                    }
                    .onEnded { value in
                        if value.translation.height > 110 {
                            dismiss()
                        } else {
                            withAnimation(.spring()) {
                                dragOffset = 0
                            }
                        }
                    }
            )
            .onAppear { preload(around: index) }
            .onChange(of: index) { preload(around: $0) }
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title)
                    .foregroundStyle(.white.opacity(0.85))
            }
            .padding()
        }
    }
    /// 预加载相邻图，左右滑动跟手不卡。
    private func preload(around i: Int) {
        for j in [i - 2, i - 1, i + 1, i + 2] where stills.indices.contains(j) {
            let url = stills[j]
            Task { _ = await StillImageLoader.load(url) }
        }
    }
}

struct ZoomableStillView: View {
    let urlString: String
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    var body: some View {
        StillImageView(urlString: urlString)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .scaleEffect(scale)
            .gesture(
                MagnificationGesture()
                    .onChanged { value in
                        scale = min(max(lastScale * value, 1), 5)
                    }
                    .onEnded { _ in
                        lastScale = scale
                        if scale <= 1 { scale = 1; lastScale = 1 }
                    }
            )
            .onTapGesture(count: 2) {
                withAnimation {
                    scale = scale > 1 ? 1 : 2.5
                    lastScale = scale
                }
            }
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
                            .frame(width: 56, height: 56)
                            .padding(6)
                            .background(Color.white.opacity(0.92))
                            .cornerRadius(12)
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
                HStack(spacing: 10) {
                    if let logo = StudioBrand.logoURL(
                        for: group.value) {
                        AsyncImage(url: logo) { phase in
                            if let image = phase.image {
                                image.resizable()
                                    .aspectRatio(contentMode: .fit)
                            } else {
                                Color.clear
                            }
                        }
                        .frame(width: 36, height: 36)
                        .background(Color.white.opacity(0.92))
                        .cornerRadius(8)
                    }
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
