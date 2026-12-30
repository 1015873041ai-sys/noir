import SwiftUI
import UIKit

// MARK: - 2.8.6：按番号分类分流多渠道（学 Peach 规律自写），删关注新作，115离线保留
// 2.8.4 的 MGStage/DUGA/JavBus/JavDB 剧照渠道已彻底撤掉
// （串片、不高清、全归 MGStage）。
// 硬规矩：刮不到不显示绝不瞎加；刮到的必须和番号对上；
// 2.8.9：库里已有 maker 直接进片商标签行（用户已匹配到的才有
// maker，未匹配空着不瞎加），不要求手动确认、不靠 IP。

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
    /// 片商日英别名统一（2.8.8）：同一片商在 DMM/AVBase/JavBus
    /// 写法不一（エスワン / S1 NO.1 STYLE / S1），先归一成官网
    /// 显示名再比对、分组、显示，避免双源一致被写法差异丢弃，
    /// 也避免首页同片商拆成两张卡。只认整名别名，不做子串猜测。
    static func canonicalName(_ studio: String) -> String {
        let trimmed = studio.trimmingCharacters(
            in: .whitespacesAndNewlines)
        let key = normalizedKey(trimmed)
        for group in aliasGroups
        where group.aliases.contains(where: {
            normalizedKey($0) == key
        }) {
            return group.display
        }
        return trimmed
    }

    private static func normalizedKey(_ value: String) -> String {
        value.lowercased()
            .replacingOccurrences(of: "株式会社", with: "")
            .filter { $0.isLetter || $0.isNumber }
    }

    private static let aliasGroups:
        [(display: String, aliases: [String])] = [
        ("S1 NO.1 STYLE",
         ["S1", "S1 NO.1 STYLE", "S1 No.1 Style", "エスワン",
          "エスワン ナンバーワンスタイル", "エスワンナンバーワンスタイル"]),
        ("MOODYZ", ["MOODYZ", "Moodyz", "ムーディーズ"]),
        ("IDEAPOCKET",
         ["IDEAPOCKET", "IdeaPocket", "アイデアポケット"]),
        ("Prestige", ["Prestige", "PRESTIGE", "プレステージ"]),
        ("Attackers", ["Attackers", "アタッカーズ"]),
        ("Madonna", ["Madonna", "マドンナ"]),
        ("FALENO", ["FALENO", "Faleno", "ファレノ"]),
        ("kawaii*", ["kawaii*", "kawaii", "カワイイ"]),
        ("WANZ FACTORY",
         ["WANZ FACTORY", "Wanz Factory", "ワンズファクトリー"]),
        ("Das!", ["Das!", "DAS", "ダスッ！", "ダスッ"]),
        ("本中", ["本中", "Honnaka", "HONNAKA"]),
        ("PREMIUM", ["PREMIUM", "Premium", "プレミアム"]),
        ("kira☆kira",
         ["kira☆kira", "KiraKira", "キラ☆キラ", "キラキラ"]),
        ("OPPAI", ["OPPAI", "おっぱい"]),
        ("SOD", ["SOD", "Soft On Demand", "ソフト・オン・デマンド",
                 "ソフトオンデマンド"]),
        ("Tokyo-Hot", ["Tokyo-Hot", "Tokyo Hot", "东京热", "東京熱"]),
        ("一本道", ["一本道", "1pondo", "1Pondo"]),
        ("Caribbeancom",
         ["Caribbeancom", "カリビアンコム", "加勒比"]),
        ("HEYZO", ["HEYZO", "Heyzo"]),
        ("MGStage", ["MGStage", "MGS", "エムジーステージ"]),
        // 2.8.8 全厂商：主要メーカー/レーベル日英别名尽量全，
        // 能刮到的厂商都归一同步，不只 S1。未收录的原名照常
        // 进首页片商行+详情片商行，只是不合并别名。
        ("SODクリエイト", ["SODクリエイト", "SOD Create", "SODCREATE", "ソフト・オン・デマンド", "Soft On Demand"]),
        ("TMA", ["TMA", "Total Media Agency"]),
        ("Fitch", ["Fitch", "フィッチ"]),
        ("ドグマ", ["ドグマ", "Dogma", "DOGMA"]),
        ("クリスタル映像", ["クリスタル映像", "Crystal Eizo", "Crystal Eizou", "CRYSTAL EX", "CRYSTAL NEXT"]),
        ("ROOKIE", ["ROOKIE", "Rookie", "ルーキ"]),
        ("BeFree", ["BeFree", "ビーフリー"]),
        ("Hunter", ["Hunter", "ハンター"]),
        ("E-BODY", ["E-BODY", "E BODY", "イーボディ"]),
        ("エムズビデオグループ", ["エムズビデオグループ", "M's Video Group", "Ms Video Group", "M's"]),
        ("TAMEIKE", ["TAMEIKE", "溜池ゴロー", "Tameike Goro"]),
        ("痴女ヘブン", ["痴女ヘブン", "Chijo Heaven"]),
        ("デジタルアーク", ["デジタルアーク", "Digital Ark"]),
        ("ビビアン", ["ビビアン", "bibian", "Bibian"]),
        ("無垢", ["無垢", "Muku", "ムク"]),
        ("MUTEKI", ["MUTEKI", "ムテキ"]),
        ("アロマ企画", ["アロマ企画", "Aroma Planning", "Aroma Kikaku"]),
        ("FAプロ", ["FAプロ", "FA Pro", "FAPro"]),
        ("セレブの友", ["セレブの友", "Celeb no Tomo"]),
        ("ディープス", ["ディープス", "Deep's", "Deeps"]),
        ("はじめ企画", ["はじめ企画", "Hajime Kikaku"]),
        ("隼エージェンシー", ["隼エージェンシー", "Hayabusa Agency"]),
        ("マルクス兄弟", ["マルクス兄弟", "Marx Brothers"]),
        ("桃太郎映像出版", ["桃太郎映像出版", "Momotaro Eizo"]),
        ("U&K", ["U&K", "U and K"]),
        ("アリスJAPAN", ["アリスJAPAN", "Alice Japan", "ALICE JAPAN"]),
        ("MAX-A", ["MAX-A", "Max A", "マックスエー"]),
        ("ジャパンホームビデオ", ["ジャパンホームビデオ", "Japan Home Video", "JHV"]),
        ("ROYAL", ["ROYAL", "ロイヤル"]),
        ("ATOM", ["ATOM", "アトム"]),
        ("アイエナジー", ["アイエナジー", "Ienergy", "IENERGY"]),
        ("AKNR", ["AKNR", "アキノリ"]),
        ("サディスティックヴィレッジ", ["サディスティックヴィレッジ", "Sadistic Village"]),
        ("SILK LABO", ["SILK LABO", "シルクラボ"]),
        ("DANDY", ["DANDY", "Dandy", "ダンディ"]),
        ("ナチュラルハイ", ["ナチュラルハイ", "Natural High", "NATURAL HIGH"]),
        ("ヒビノ", ["ヒビノ", "Hibino"]),
        ("ROCKET", ["ROCKET", "Rocket", "ロケット"]),
        ("グローリークエスト", ["グローリークエスト", "Glory Quest", "GLORY QUEST"]),
        ("センタービレッジ", ["センタービレッジ", "Center Village"]),
        ("VENUS", ["VENUS", "Venus", "ヴィーナス"]),
        ("タカラ映像", ["タカラ映像", "Takara Eizo"]),
        ("ルビー", ["ルビー", "Ruby", "RUBY"]),
        ("ながえスタイル", ["ながえスタイル", "Nagae Style"]),
        ("KMプロデュース", ["KMプロデュース", "K M Produce", "KM Produce", "ケイエムプロデュース"]),
        ("プラネットプラス", ["プラネットプラス", "Planet Plus", "PLANET PLUS"]),
        ("GIGA", ["GIGA", "ギガ"]),
        ("JET映像", ["JET映像", "JET Eizo"]),
        ("カルマ", ["カルマ", "Karma", "KARMA"]),
        ("レッド", ["レッド", "Red", "RED"]),
        ("DAHLIA", ["DAHLIA", "Dahlia", "ダリア"]),
        ("ワープエンタテインメント", ["ワープエンタテインメント", "Waap Entertainment", "Waap"]),
        ("マキシング", ["マキシング", "Maxing", "MAXING"]),
        ("シネマジック", ["シネマジック", "Cinemagic", "CINEMAGIC"]),
        ("アウローラ・プロジェクト", ["アウローラ・プロジェクト", "Aurora Project", "アウローラプロジェクト"]),
        ("h.m.p", ["h.m.p", "HMP", "エイチエムピー"]),
        ("リアルワークス", ["リアルワークス", "Real Works"]),
        ("ケイ・エム・プロデュース", ["ケイ・エム・プロデュース"]),
        ("Mr.michiru", ["Mr.michiru", "Mr. Michiru", "Mr Michiru", "ミスターみちる"]),
        ("素人TV", ["素人TV", "Shirouto TV", "しろうとTV"]),
        ("ナンパTV", ["ナンパTV", "Nanpa TV", "200GANA"]),
        ("DOC", ["DOC", "ドック"]),
        ("HHHグループ", ["HHHグループ", "HHH Group"]),
        ("青春クリエイター", ["青春クリエイター", "Seishun Creator"]),
        ("V&Rプロダクツ", ["V&Rプロダクツ", "V&R PRODUCE", "V and R Produce"]),
        ("アパッチ", ["アパッチ", "Apache", "APACHE"]),
        ("パラダイステレビ", ["パラダイステレビ", "Paradise TV"]),
        ("ホットエンターテイメント", ["ホットエンターテイメント", "Hot Entertainment"]),
        ("ピーターズ", ["ピーターズ", "Peters", "PETERS"]),
        ("バルタン", ["バルタン", "Baltan", "BALTAN"]),
        ("中嶋興業", ["中嶋興業", "Nakajima Kogyo"]),
        ("コスモス映像", ["コスモス映像", "Cosmos Eizo"]),
        ("ゴールデンタイム", ["ゴールデンタイム", "Golden Time"]),
        ("ファーストスター", ["ファーストスター", "First Star"]),
        ("なでしこ", ["なでしこ", "Nadeshiko"]),
        ("熟女はつらいよ", ["熟女はつらいよ", "Jukujo ha Tsurai yo"]),
        ("変態紳士倶楽部", ["変態紳士倶楽部", "Hentai Shinshi Club"]),
        ("セックスエージェント", ["セックスエージェント", "SEX Agent"]),
        ("Daydreamers", ["Daydreamers", "デイドリーマーズ"]),
        ("AVS collector's", ["AVS collector's", "AVS Collectors"]),
        ("Global Media Entertainment", ["Global Media Entertainment", "GME"]),
        ("FALENO TUBE", ["FALENO TUBE", "Faleno Tube"]),
        ("SODSTAR", ["SODSTAR", "SOD STAR"]),
        ("SENZ", ["SENZ", "センズ"]),
        ("MAGIC", ["MAGIC", "マジック"]),
        ("マジックミラー号", ["マジックミラー号", "Magic Mirror"]),
    ]

    /// 官网标：日文名（库里 maker 实际写法）+ 英文名映射到
    /// 片商官网真 logo 图（2.8.7 从各官网首页实抓并验 200；
    /// 旧 apple-touch-icon 地址大半 404，是没官网标的根源）。
    /// 官网标啥样卡片啥样，不画色块；没映射的片商只显名字。
    static func logoURL(for studio: String) -> URL? {
        let map: [(keys: [String], url: String)] = [
            (["プレステージ", "Prestige"],
             "https://upload.wikimedia.org/wikipedia/commons/e/ef/PRESTIGE_ROGO.png"),
            (["エスワン", "S1 NO.1", "S1"],
             "https://cdn.up-timely.com/image/2/site_design/base/logo_image/Z9ZZskoDQRlTE4UBVQKiEvxlrU1h9tSRW4TIYP96.png"),
            (["ムーディーズ", "Moodyz", "MOODYZ"],
             "https://cdn.up-timely.com/image/30/site_design/base/logo_image/XPZsYJz1mWS2gZWiHe8ItKzyI78SuHhFrbk5Umyk.png"),
            (["アイデアポケット", "IdeaPocket", "IDEAPOCKET"],
             "https://cdn.up-timely.com/image/4/site_design/base/logo_image/g3mwbZSWpdR7apWDpXfPjTVw9zaHJ575QRPXd6AS.png"),
            (["アタッカーズ", "Attackers"],
             "https://cdn.up-timely.com/image/15/site_design/base/logo_image/PYOm4S3qP5RvzUzJsu8oGttaYT6TdkCPl4OlUj4W.png"),
            (["マドンナ", "Madonna"],
             "https://cdn.up-timely.com/image/10/ico_madonna_logo.png"),
            (["ファレノ", "Faleno", "FALENO"],
             "https://faleno.jp/top/wp-content/themes/faleno/common/img/logo.png"),
            (["kawaii", "カワイイ"],
             "https://cdn.up-timely.com/image/32/site_design/base/logo_image/xXVXwl8XDs7BXXmCuJidKQttQ67jyuVvQsEPGFWO.png"),
            (["ワンズファクトリー", "Wanz Factory"],
             "https://cdn.up-timely.com/image/31/site_design/base/logo_image/f7q28pRKxBOEtdNdEj2dNcdWXW7gtVjq2LYtolvC.png"),
            (["ダスッ", "Das!"],
             "https://cdn.up-timely.com/image/17/site_design/base/logo_image/QQkWhXICzqqyeeQA5yqczbMmNoHRsStlTbvX02HJ.jpg"),
            (["本中", "Honnaka"],
             "https://cdn.up-timely.com/image/25/site_design/base/logo_image/MTbIeAhJDw6XIrhHyXhmQkVaVlTdS4xs1GVZ2ulz.png"),
            (["プレミアム", "Premium"],
             "https://cdn.up-timely.com/image/8/site_design/base/logo_image/F59I1xFYE2IeMt0OLIgpxH3biYHFZ2RvWfjdMGUj.png"),
            (["キラ☆キラ", "kira☆kira", "KiraKira"],
             "https://cdn.up-timely.com/image/3/site_design/base/logo_image/3ogRdNuzknZdAzSzhK4RFkC8gNtHWiPB5SvJjtTs.png"),
            (["OPPAI", "おっぱい"],
             "https://cdn.up-timely.com/image/20/site_design/base/logo_image/L3WuQ3dmjEgvcCtfl6ZWiJDC6RU42TEOilvIajun.png"),
            // 2.8.8 官网首页实抓并验 200 的真 logo（全厂商扩充）
            (["Fitch", "フィッチ"],
             "https://cdn.up-timely.com/image/12/site_design/base/logo_image/jCFXRA4RmpNkl01XKzCjX4wVeQK27ivsyvMaNwq2.png"),
            (["TAMEIKE", "溜池ゴロー"],
             "https://cdn.up-timely.com/image/11/site_design/base/logo_image/Z4auZhghS8niLWfJCgXTKsPKi5ImJXWHc5bZRN2u.jpg"),
            (["はじめ企画", "Hajime Kikaku"],
             "https://cdn.up-timely.com/image/28/site_design/base/logo_image/d2Bfj1fF8wUhZC7mCo4Ul6qxjvIkDUNrnKGWgf0z.png"),
            (["ビビアン", "bibian"],
             "https://cdn.up-timely.com/image/24/site_design/base/logo_image/N43WfNuGlZZ8x7M6rp12WNn4LYELkFGahZ6chrjZ.png"),
            (["ナチュラルハイ", "Natural High"],
             "https://www.naturalhigh.co.jp/wp-content/uploads/top_age_logo-1-1.png"),
            (["VENUS", "ヴィーナス"],
             "https://venus-av.com/wp-content/themes/nicotinepower/common/img/header/logo.png"),
            (["グローリークエスト", "Glory Quest"],
             "https://gloryquest.tv/images/favicon.ico"),
            (["ワープエンタテインメント", "Waap"],
             "https://www.waap.co.jp/favicon.ico"),
        ]
        let canonical = canonicalName(studio)
        for item in map where item.keys.contains(where: {
            canonical.localizedCaseInsensitiveContains($0)
                || studio.localizedCaseInsensitiveContains($0)
        }) {
            return URL(string: item.url)
        }
        return nil
    }

    /// logo 候选链：已验真 logo → 官网 apple-touch-icon →
    /// 官网 favicon。官网域名只收实测可达的官方站，
    /// 没映射的厂商卡片显名字（不画色块、不拿错标凑）。
    static func logoCandidates(for studio: String) -> [URL] {
        var urls: [URL] = []
        if let logo = logoURL(for: studio) { urls.append(logo) }
        let canonical = canonicalName(studio)
        if let domain = officialDomains[canonical] {
            for path in ["/apple-touch-icon.png", "/favicon.png",
                         "/favicon.ico"] {
                if let url = URL(string: "https://\(domain)\(path)"),
                   !urls.contains(url) {
                    urls.append(url)
                }
            }
        }
        return urls
    }

    private static let officialDomains: [String: String] = [
        "Fitch": "fitch-av.com",
        "TAMEIKE": "tameikegoro.jp",
        "はじめ企画": "hajimekikaku.com",
        "ビビアン": "bibian-av.com",
        "ナチュラルハイ": "www.naturalhigh.co.jp",
        "VENUS": "venus-av.com",
        "グローリークエスト": "gloryquest.tv",
        "ワープエンタテインメント": "www.waap.co.jp",
        "マキシング": "www.maxing.jp",
        "センタービレッジ": "www.centervillage.co.jp",
        "シネマジック": "www.cinemagic.co.jp",
        "ROCKET": "rocket-av.com",
        "FALENO": "faleno.jp",
        "Prestige": "www.prestige-av.com",
        "S1 NO.1 STYLE": "www.s1s1s1.com",
    ]
}

/// 片商 logo 图：候选链逐个试，官网标啥样显啥样；
/// 全失败显厂商名，不画色块。
struct StudioLogoView: View {
    let studio: String
    @State private var image: UIImage?
    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                Text(StudioBrand.canonicalName(studio))
                    .font(.headline)
                    .foregroundStyle(.black)
                    .lineLimit(1)
                    .padding(8)
            }
        }
        .task(id: studio) {
            for url in StudioBrand.logoCandidates(for: studio) {
                if let loaded = await StillImageLoader.load(
                    url.absoluteString) {
                    image = loaded
                    return
                }
            }
        }
    }
}

extension LibraryStore {
    /// 片商标签行（2.8.9 一次解决不显示）：库里已有 maker
    /// 直接分组显示，别名归一、官网 logo 白底卡，不要求
    /// studioConfirmed、不靠 IP 重新刮。没匹配到的条目 maker
    /// 为空，不进任何片商、不瞎加。手动刮削确认过的片商
    /// 排前面，其余按部数排。
    var studioGroups: [(value: String, entries: [LibraryEntry])] {
        var dict: [String: [LibraryEntry]] = [:]
        var confirmed: [String: Int] = [:]
        for entry in visibleEntries {
            let maker = StudioBrand.canonicalName(
                entry.metadata?.maker ?? "")
            guard !maker.isEmpty else { continue }
            dict[maker, default: []].append(entry)
            if entry.metadata?.studioConfirmed == true {
                confirmed[maker, default: 0] += 1
            }
        }
        return dict.map { (value: $0.key, entries: $0.value) }
            .sorted {
                let a = confirmed[$0.value] ?? 0
                let b = confirmed[$1.value] ?? 0
                if (a > 0) != (b > 0) { return a > 0 }
                return $0.entries.count > $1.entries.count
            }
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
            // 2.8.9 并发 4 部：渠道并行+短超时，一个不再一分钟。
            // 每部独立番号核对，结果按原序回填，不串片。
            var cursor = 0
            while cursor < ids.count {
                if !isScraping { break }
                let chunk = Array(ids[cursor..<min(cursor + 4, ids.count)])
                cursor += chunk.count
                var jobs: [(id: String, code: String)] = []
                for id in chunk {
                    if let entry = entry(code: id) {
                        jobs.append((id, entry.code))
                    } else { done += 1 }
                }
                progressText = "全量刮削（\(done)/\(ids.count)）"
                    + (jobs.first.map { " \($0.code)" } ?? "")
                let results = await withTaskGroup(
                    of: (Int, StillScraper.Result).self
                ) { group in
                    for (offset, job) in jobs.enumerated() {
                        group.addTask {
                            (offset, await StillScraper.scrape(code: job.code))
                        }
                    }
                    var collected: [(Int, StillScraper.Result)] = []
                    for await item in group { collected.append(item) }
                    return collected.sorted { $0.0 < $1.0 }
                }
                for (offset, result) in results {
                    let job = jobs[offset]
                    if let index = entryIndex(identityOrCode: job.id) {
                        if entries[index].metadata == nil {
                            entries[index].metadata = MovieMetadata(
                                code: job.code, title: job.code,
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
                                if oldMaker.isEmpty || !wasConfirmed
                                    || StudioBrand.canonicalName(oldMaker)
                                        == StudioBrand.canonicalName(maker) {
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
                        } else { missed.append(job.code) }
                        if !(result.maker ?? "").isEmpty { studioOK += 1 }
                    }
                    done += 1
                }
                saveCache()
                progressText = "全量刮削（\(done)/\(ids.count)）"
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
            // 2.8.9 并发 3 部 + JavDB 刮到的 maker 直接标确认进标签。
            var cursor = 0
            while cursor < ids.count {
                if !isScraping { break }
                let chunk = Array(ids[cursor..<min(cursor + 3, ids.count)])
                cursor += chunk.count
                var jobs: [(id: String, code: String)] = []
                for id in chunk {
                    if let entry = entry(code: id) {
                        jobs.append((id, entry.code))
                    } else { done += 1 }
                }
                progressText = "JavDB 刮削（\(done)/\(ids.count)）"
                let results = await withTaskGroup(
                    of: (Int, MovieMetadata?).self
                ) { group in
                    for (offset, job) in jobs.enumerated() {
                        group.addTask { @MainActor in
                            (offset, try? await self.scrapeOne(
                                code: job.code, downloadCovers: false))
                        }
                    }
                    var collected: [(Int, MovieMetadata?)] = []
                    for await item in group { collected.append(item) }
                    return collected.sorted { $0.0 < $1.0 }
                }
                for (offset, fresh) in results {
                    let job = jobs[offset]
                    if let fresh,
                       let index = entryIndex(identityOrCode: job.id) {
                        let old = entries[index].metadata
                        var merged = fresh
                        if (merged.stillURLs ?? []).isEmpty {
                            merged.stillURLs = old?.stillURLs
                            merged.stillSource = old?.stillSource
                        }
                        if old?.studioConfirmed == true,
                           let oldMaker = old?.maker, !oldMaker.isEmpty {
                            // 手动确认优先，不被 JavDB 覆盖。
                            merged.maker = oldMaker
                            merged.studioConfirmed = true
                            merged.studioSource = old?.studioSource
                        } else if let maker = merged.maker,
                                  !maker.isEmpty {
                            merged.maker = StudioBrand.canonicalName(maker)
                            merged.studioConfirmed = true
                            merged.studioSource = merged.source ?? "JavDB"
                        }
                        entries[index].metadata = merged
                        entries[index].state = .success
                        ok += 1
                    }
                    done += 1
                }
                saveCache()
            }
            saveCache()
            isScraping = false
            progressText = "JavDB 刮削完成：成功 \(ok)/\(done) 部"
        }
    }
}

extension LibraryStore {
    /// 手动 JavDB 刮剧照（2.8.8）：正常渠道先刮、没刮到列清单后，
    /// 用户自己选中再点这个。只抓 JavDB 详情页剧照区、番号核对
    /// 页面，来源标注「JavDB手动」；不动片商/元数据/封面。
    /// 无码/老片正常渠道空着时也走这里，绝不自动跑。
    func manualJavDBStills(entryIDs: Set<String>) {
        guard !isScanning, !isScraping else { return }
        let ids = Array(entryIDs)
        guard !ids.isEmpty else { return }
        isScraping = true
        progressText = "JavDB手动刮剧照（0/\(ids.count)）"
        Task { @MainActor in
            var done = 0
            var ok = 0
            var missed: [String] = []
            for id in ids {
                if !isScraping { break }
                guard let entry = entry(code: id) else {
                    done += 1; continue
                }
                progressText = "JavDB手动刮剧照 \(entry.code)"
                    + "（\(done + 1)/\(ids.count)）"
                let stills = try? await JavDBScraper()
                    .scrapeStills(code: entry.code)
                if let stills, !stills.isEmpty,
                   let index = entryIndex(identityOrCode: id) {
                    if entries[index].metadata == nil {
                        entries[index].metadata = MovieMetadata(
                            code: entry.code, title: entry.code,
                            coverURL: nil, actresses: [],
                            releaseDate: nil, duration: nil,
                            maker: nil, series: nil, tags: [],
                            rating: nil, detailURL: nil,
                            scrapedAt: Date(),
                            stillURLs: stills,
                            stillSource: "JavDB手动")
                    } else {
                        entries[index].metadata?.stillURLs = stills
                        entries[index].metadata?.stillSource =
                            "JavDB手动"
                    }
                    ok += 1
                } else {
                    missed.append(entry.code)
                }
                done += 1
                if done % 5 == 0 { saveCache() }
            }
            saveCache()
            isScraping = false
            progressText = "JavDB手动刮剧照完成：成功 \(ok)/\(done) 部"
                + (missed.isEmpty ? ""
                   : "；没刮到：" + missed.joined(separator: "、"))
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
        config.timeoutIntervalForRequest = 6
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

    /// GET 首段验真图（JavDB 图床常拒 HEAD）：200/206 且图片类型。
    static func imageReachable(_ urlString: String,
                               referer: String? = nil) async -> Bool {
        guard let url = URL(string: urlString),
              !urlString.contains("now_printing")
        else { return false }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("bytes=0-2047", forHTTPHeaderField: "Range")
        if let referer {
            request.setValue(referer, forHTTPHeaderField: "Referer")
        }
        guard let (_, response) = try? await noRedirectSession
            .data(for: request),
              let http = response as? HTTPURLResponse
        else { return false }
        let type = http.value(forHTTPHeaderField: "Content-Type") ?? ""
        return (http.statusCode == 200 || http.statusCode == 206)
            && type.contains("image")
    }

    static func fetchHTML(_ urlString: String,
                          referer: String? = nil,
                          cookie: String? = nil) async -> String? {
        guard let url = URL(string: urlString) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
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
        // 2.8.9：剧照链与片商链并行，不再串行等超时。
        async let stillsTask = stillsChain(code: code, kind: kind)
        async let makerTask = makerChain(code: code, kind: kind)
        let (stills, source) = await stillsTask
        let m = await makerTask
        return Result(stills: (stills?.isEmpty == false) ? stills : nil,
                      source: (stills?.isEmpty == false) ? source : nil,
                      maker: m?.name, makerSource: m?.source)
    }

    private static func stillsChain(
        code: String, kind: FallbackScrapers.CodeKind
    ) async -> ([String]?, String?) {
        switch kind {
        case .fc2, .uncensored:
            return (nil, nil)
        case .amateur:
            var stills = await mgstageDirectStills(code: code)
            if stills == nil {
                stills = await mgstagePageStills(code: code)
            }
            return (stills, stills == nil ? nil : "MGStage 官网")
        case .censored:
            // DMM 与 MGStage 直链并行，DMM 优先（官网高清）。
            async let dmm = dmmStills(code: code)
            async let mgs = mgstageDirectStills(code: code)
            if let stills = await dmm { return (stills, "DMM") }
            if let stills = await mgs { return (stills, "MGStage 官网") }
            if let stills = await mgstagePageStills(code: code) {
                return (stills, "MGStage 官网")
            }
            let stills = await r18Stills(code: code)
            return (stills, stills == nil ? nil : "r18.dev")
        }
    }

    /// 一组图片 URL 并行验真，返回从头连续验过的那段
    /// （中间缺一张就截断，不拿后面的凑）。
    private static func verifiedPrefix(
        _ urls: [String], referer: String
    ) async -> [String] {
        let flags = await withTaskGroup(of: (Int, Bool).self) { group in
            for (i, url) in urls.enumerated() {
                group.addTask {
                    (i, await StillHTTP.imageExists(url, referer: referer))
                }
            }
            var collected: [(Int, Bool)] = []
            for await item in group { collected.append(item) }
            return collected.sorted { $0.0 < $1.0 }.map { $0.1 }
        }
        var out: [String] = []
        for (url, ok) in zip(urls, flags) {
            guard ok else { break }
            out.append(url)
        }
        return out
    }

    /// DMM：cid 与 1+cid 两种拼法，jp-1 验真后逐张验，
    /// 302 占位绝不存。
    private static func dmmStills(code: String) async -> [String]? {
        guard let cid = FallbackScrapers.contentID(from: code)
        else { return nil }
        let variants = [cid, "1" + cid, "h_118" + cid,
                        "118" + cid, "2" + cid, "6" + cid]
        // 六种 cid 拼法并行验首图，按原优先序取第一个真图。
        let hits = await withTaskGroup(of: (Int, Bool).self) { group in
            for (i, variant) in variants.enumerated() {
                group.addTask {
                    let first = "https://pics.dmm.co.jp/digital/video/"
                        + "\(variant)/\(variant)jp-1.jpg"
                    return (i, await StillHTTP.imageExists(
                        first, referer: "https://www.dmm.co.jp/"))
                }
            }
            var collected: [(Int, Bool)] = []
            for await item in group { collected.append(item) }
            return collected.sorted { $0.0 < $1.0 }
        }
        guard let hit = hits.first(where: { $0.1 }) else { return nil }
        let variant = variants[hit.0]
        let urls = (1...12).map {
            "https://pics.dmm.co.jp/digital/video/"
                + "\(variant)/\(variant)jp-\($0).jpg"
        }
        let stills = await verifiedPrefix(
            urls, referer: "https://www.dmm.co.jp/")
        return stills.isEmpty ? nil : stills
    }

    /// r18.dev 剧照补漏：目录 JSON 的 sample 图，
    /// content_id 必须含目标番号才收，逐张验真。
    private static func r18Stills(code: String) async -> [String]? {
        let url = "https://r18.dev/videos/vod/movies/detail/-/"
            + "dvd_id=\(code)/json"
        guard let html = await StillHTTP.fetchHTML(
            url, referer: "https://r18.dev/") else { return nil }
        let key = CodeExtractor.normalizeKey(code)
        guard pageContainsCode(html, code: code) else { return nil }
        var found: [String] = []
        for img in extractImages(html, base: "https://r18.dev") {
            let flat = img.uppercased()
                .filter { $0.isLetter || $0.isNumber }
            guard flat.contains(key), !found.contains(img)
            else { continue }
            if await StillHTTP.imageExists(
                img, referer: "https://r18.dev/") {
                found.append(img)
            }
            if found.count >= 12 { break }
        }
        return found.isEmpty ? nil : found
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
        // maker 段并行验首图（错段 403 不串片），按优先序取。
        let hits = await withTaskGroup(of: (Int, Bool).self) { group in
            for (i, segment) in segments.enumerated() {
                group.addTask {
                    let first = "https://image.mgstage.com/images/\(segment)/"
                        + "\(label)/\(number)/cap_e_0_\(fileCode).jpg"
                    return (i, await StillHTTP.imageExists(
                        first, referer: "https://www.mgstage.com/"))
                }
            }
            var collected: [(Int, Bool)] = []
            for await item in group { collected.append(item) }
            return collected.sorted { $0.0 < $1.0 }
        }
        guard let hit = hits.first(where: { $0.1 }) else { return nil }
        let segment = segments[hit.0]
        let urls = (0...19).map {
            "https://image.mgstage.com/images/\(segment)/"
                + "\(label)/\(number)/cap_e_\($0)_\(fileCode).jpg"
        }
        let stills = await verifiedPrefix(
            urls, referer: "https://www.mgstage.com/")
        return stills.isEmpty ? nil : stills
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
                ? [.prestige, .fanza, .r18dev]
                : [.fanza, .r18dev]
        case .amateur:
            officials = [.mgstage, .fanza, .r18dev]
        case .uncensored:
            officials = [.onepondo, .caribbean, .heyzo, .tokyohot]
        case .fc2:
            officials = []
        }
        // 2.8.9 官网源并行问，按优先序取第一个带片商的；
        // 番号严格核对，取不到不默认填、不串片。
        let applicable = officials.filter { $0.applies(to: code) }
        let officialHits = await withTaskGroup(
            of: (Int, String?).self
        ) { group in
            for (i, source) in applicable.enumerated() {
                group.addTask {
                    guard let meta = try? await source.scrape(code: code),
                          CodeExtractor.normalizeKey(meta.code)
                            == CodeExtractor.normalizeKey(code),
                          let maker = meta.maker?.trimmingCharacters(
                            in: .whitespacesAndNewlines),
                          !maker.isEmpty
                    else { return (i, nil) }
                    return (i, maker)
                }
            }
            var collected: [(Int, String?)] = []
            for await item in group { collected.append(item) }
            return collected.sorted { $0.0 < $1.0 }
        }
        for (i, maker) in officialHits {
            if let maker {
                return (StudioBrand.canonicalName(maker),
                        applicable[i].displayName)
            }
        }
        if kind == .uncensored { return nil }
        // 社区源并行，双源归一别名后一致才采用。
        let community = [FallbackSource.avbase, .javbus]
            .filter { $0.applies(to: code) }
        let makers = await withTaskGroup(of: String?.self) { group in
            for source in community {
                group.addTask {
                    guard let meta = try? await source.scrape(code: code),
                          CodeExtractor.normalizeKey(meta.code)
                            == CodeExtractor.normalizeKey(code),
                          let maker = meta.maker?.trimmingCharacters(
                            in: .whitespacesAndNewlines),
                          !maker.isEmpty
                    else { return nil }
                    return maker
                }
            }
            var collected: [String] = []
            for await item in group {
                if let item { collected.append(item) }
            }
            return collected
        }
        if makers.count == 2,
           StudioBrand.canonicalName(makers[0])
            == StudioBrand.canonicalName(makers[1]) {
            return (StudioBrand.canonicalName(makers[0]),
                    "AVBase+JavBus 双源一致")
        }
        // 2.8.9 兜底：JavDB 片商（用户手动 JavDB 刮削同口径，
        // 番号严格核对）。官网/双源都取不到时才用，不覆盖官网。
        if let meta = try? await JavDBScraper().scrape(code: code),
           CodeExtractor.normalizeKey(meta.code)
            == CodeExtractor.normalizeKey(code),
           let maker = meta.maker?.trimmingCharacters(
            in: .whitespacesAndNewlines), !maker.isEmpty {
            return (StudioBrand.canonicalName(maker), "JavDB")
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
        request.timeoutInterval = 8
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
        c.totalCostLimit = 600 * 1024 * 1024
        return c
    }()
    /// 在途请求去重：预加载和显示撞同一张图时只下一次，
    /// 不重复下载抢带宽（滑动卡顿根源之一）。
    private static var inflight: [String: Task<UIImage?, Never>] = [:]
    private static let lock = NSLock()
    static func load(_ urlString: String) async -> UIImage? {
        if let hit = cache.object(forKey: urlString as NSString) {
            return hit
        }
        lock.lock()
        if let task = inflight[urlString] {
            lock.unlock()
            return await task.value
        }
        let task = Task { await fetch(urlString) }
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
        let image = await raw.byPreparingForDisplay() ?? raw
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
                // 进详情就把全部剧照后台预下载+预解码，
                // 点开大图左右滑直接跟手不卡。
                for url in stills {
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
                DragGesture(minimumDistance: 40)
                    .onChanged { value in
                        // 只接竖直下滑，横滑切图不受影响
                        if value.translation.height > 0,
                           abs(value.translation.height)
                            > abs(value.translation.width) * 2 {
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
        for j in stills.indices {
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
        // 官网标啥样卡片啥样：白底卡，官网 logo 大图居中，
        // 下面片商名+部数；没官网标映射的只显名字，不画色块。
        VStack(spacing: 6) {
            ZStack {
                Color.white
                StudioLogoView(studio: studio)
                    .padding(10)
            }
            .frame(width: 150, height: 64)
            .cornerRadius(12)
            HStack(spacing: 4) {
                Text(studio).font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary).lineLimit(1)
                Text("\(count) 部").font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 150, alignment: .leading)
        }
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
                    StudioLogoView(studio: group.value)
                        .frame(width: 52, height: 36)
                        .background(Color.white.opacity(0.92))
                        .cornerRadius(8)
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


// MARK: - 人物资料三源（2.8.7 补齐十七渠道）
// minnano-av：女优资料/别名/事务所；素人系総合Wiki 与
// av_neme（seesaawiki）：素人化名背后的艺名/别名。
// 只填空不覆盖，名字对不上不收。

enum PersonScraper {
    struct Result {
        var aliases: [String] = []
        var agency: String?
        var birthday: String?
        var source: String?
    }

    static func scrape(name: String) async -> Result {
        var result = Result()
        if let r = await minnano(name: name) {
            result = r
        }
        // Wiki 两源补别名（素人化名→艺名）
        for wiki in [await seesaaDirect(name: name),
                     await seesaaSearch(name: name)] {
            guard let wiki else { continue }
            for alias in wiki.aliases
            where !result.aliases.contains(alias) && alias != name {
                result.aliases.append(alias)
            }
            if result.source == nil { result.source = wiki.source }
            else if let src = wiki.source,
                    !(result.source ?? "").contains(src) {
                result.source = (result.source ?? "") + "+" + src
            }
        }
        return result
    }

    private static func field(_ html: String,
                              _ label: String) -> String? {
        let pattern = "<span>" + label + "</span>\\s*<p>(.*?)</p>"
        guard let raw = JavDBScraper.firstCapture(
            pattern: pattern, in: html,
            options: [.dotMatchesLineSeparators]) else { return nil }
        let text = JavDBScraper.stripTags(raw)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    private static func minnano(name: String) async -> Result? {
        let encoded = name.addingPercentEncoding(
            withAllowedCharacters: .alphanumerics) ?? name
        let url = "https://www.minnano-av.com/search_result.php"
            + "?search_scope=actress&search_word=" + encoded
        guard let html = await StillHTTP.fetchHTML(
            url, referer: "https://www.minnano-av.com/"),
              html.contains(name) else { return nil }
        var r = Result(source: "minnano-av")
        if let alias = field(html, "別名") {
            r.aliases = alias.components(separatedBy: "（")
                .first.map { [$0.trimmingCharacters(
                    in: .whitespaces)] } ?? []
        }
        r.agency = field(html, "所属事務所")
        if let birth = field(html, "生年月日") {
            r.birthday = birth.components(separatedBy: "（")
                .first?.trimmingCharacters(in: .whitespaces)
        }
        return (r.aliases.isEmpty && r.agency == nil
                && r.birthday == nil) ? nil : r
    }

    private static func seesaaDirect(name: String) async -> Result? {
        // seesaawiki 页名 EUC-JP 编码
        guard let data = name.data(using: .japaneseEUC) else {
            return nil
        }
        let encoded = data.map { String(format: "%%%02x", $0) }
            .joined()
        let url = "https://seesaawiki.jp/av_neme/d/" + encoded
        guard let html = await StillHTTP.fetchHTML(
            url, referer: "https://seesaawiki.jp/av_neme/"),
              html.contains(name) else { return nil }
        return Result(aliases: wikiAliases(html, name: name),
                      source: "素人系総合Wiki")
    }

    private static func seesaaSearch(name: String) async -> Result? {
        let encoded = name.addingPercentEncoding(
            withAllowedCharacters: .alphanumerics) ?? name
        let url = "https://seesaawiki.jp/av_neme/search?keywords="
            + encoded
        guard let html = await StillHTTP.fetchHTML(
            url, referer: "https://seesaawiki.jp/av_neme/"),
              html.contains(name) else { return nil }
        return Result(aliases: wikiAliases(html, name: name),
                      source: "av_neme")
    }

    /// Wiki 页里「別名/旧名/本名」行后的名字，只收短名。
    private static func wikiAliases(_ html: String,
                                    name: String) -> [String] {
        var aliases: [String] = []
        for label in ["別名", "旧名", "本名", "改名前"] {
            let pattern = label + "[：:]\\s*([^<\\n]{2,20})"
            for m in JavDBScraper.regexMatches(
                pattern: pattern, in: html) where m.count > 1 {
                let alias = JavDBScraper.stripTags(m[1])
                    .trimmingCharacters(in: .whitespaces)
                if !alias.isEmpty, alias != name,
                   !aliases.contains(alias) {
                    aliases.append(alias)
                }
            }
        }
        return aliases
    }
}

extension LibraryStore {
    /// 长按演员「补全人物资料」：三源刮别名/事务所/生日，
    /// 只填空不覆盖，结果进档案并随备份走。
    func completeActressProfile(name: String) {
        Task { @MainActor in
            progressText = "补全人物资料 \(name)…"
            let r = await PersonScraper.scrape(name: name)
            var profile = actressProfiles[name]
                ?? ActressProfile(name: name)
            if (profile.aliases ?? []).isEmpty, !r.aliases.isEmpty {
                profile.aliases = r.aliases
            }
            if profile.agency == nil { profile.agency = r.agency }
            if profile.birthday == nil {
                profile.birthday = r.birthday
            }
            if r.source != nil { profile.profileSource = r.source }
            profile.updatedAt = Date()
            actressProfiles[name] = profile
            saveCache()
            let got = [r.aliases.isEmpty ? nil : "别名",
                       r.agency == nil ? nil : "事务所",
                       r.birthday == nil ? nil : "生日"]
                .compactMap { $0 }.joined(separator: "、")
            progressText = got.isEmpty
                ? "人物资料没刮到（\(name)），三源都无"
                : "人物资料已补全 \(name)：\(got)"
                    + "（\(r.source ?? "")）"
        }
    }
}
