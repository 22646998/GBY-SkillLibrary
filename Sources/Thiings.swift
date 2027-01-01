import Foundation
import ImageIO
import UniformTypeIdentifiers

// Each row is a set of related images in preference order. Keep alternatives
// within the same subject, even when the online catalog isn't available.
enum ThiingsMatcher {
    private static let topics: [(String,String)] = [
        ("outcome 目标导向 交付目标", "finish-flag flag target"),
        ("premise assumption 前提 假设", "balance-scale scale magnifying-glass search"),
        ("boundary boundaries 边界 防错", "security-shield shield-check ruler tape-measure"),
        ("lever reusable 可复用", "hammer toolbox gear settings"),
        ("encode-lessons 规则固化 结构检查", "gear settings sliders"),
        ("design-space 界面设计方案 交互方案", "sample-swatch-book digital-whiteboard split-view layout-dashboard"),
        ("experience ux 产品体验", "touch mouse-pointer-click handshake users"),
        ("explain-the-number 度量 性能数字", "gauge speedometer activity calculator"),
        ("root-causes root-cause 根因", "bug bug-viewer magnifying-glass search"),
        ("foundational 基础结构 数据结构设计", "building-blocks blocks blueprint layers"),
        ("context-window 上下文窗口 用量限制", "memory-card memory-stick dashboard gauge"),
        ("laziness 精简重构", "sales-funnel-chart chart-funnel puzzle-piece puzzle"),
        ("idempotent retry retries 幂等 重试", "refresh-icon sync rotate-cw sync-icon"),
        ("migrate migration 迁移", "link-icon arrow-left-right upload-icon link sync-icon"),
        ("domain 业务领域 领域模型", "puzzle-cube cube building-blocks blocks"),
        ("nonblocking never-block 可逆 汇报结果", "handshake users feedback-icon message-circle"),
        ("prove-it 核验交付 验收", "file-with-checkmark badge-verified checkmark circle-check"),
        ("redesign 第一性原理 重新设计", "blueprint pencil-ruler sketch-pad drawing-tablet"),
        ("concurrency concurrent shared-state 并发任务 共享状态", "neural-network network cpu"),
        ("sequence steps 步骤 时序", "timeline chart-gantt workflow list-ordered"),
        ("subtract 减法", "calculator circle-minus ruler"),
        ("behavior assertion assertions 断言 行为测试", "erlenmeyer-flask flask clipboard-check file-with-checkmark"),
        ("algorithm 算法", "workflow sitemap graph brain cpu"),
        ("type-system typescript 类型设计", "code-bracket braces code file-code"),
        ("dictation 语音转文字 听写", "digital-voice-recorder typewriter keyboard retro-microphone mic"),
        ("read-aloud 朗读", "smart-speaker megaphone headphones"),
        ("debug-voice 语音会话", "audio-waveform headphones headset"),
        ("benchmark 性能基准 基准测试", "stopwatch gauge speedometer timer"),
        ("impact blast-radius 影响范围", "network-traffic-map graph chart-line network"),
        ("learning-path 学习路径", "treasure-map map graduation-cap open-book book-open"),
        ("morning 早间 日报", "sun alarm-clock calendar-days newspaper"),
        ("transaction transactions 交易 转账", "safe budget banknote calculator"),
        ("debate adversarial arena 对抗式 多方案", "two-swords chess-queen-black chess-king balance-scale scale"),
        ("learning training 复盘学习", "graduation-cap open-book book-open notebook flipchart"),
        ("technical-writing 技术文档", "fountain-pen typewriter pen notebook"),
        ("reference-docs api-docs api参考 参考文档", "open-book book-open file-folder notebook"),
        ("documentation-site 文档站", "web-site globe retro-web-browser-interface app-window"),
        ("decision-log 决策日志", "notebook notebook-pen signed-document"),
        ("formal-verification 形式化验证", "digital-certificate signed-document certificate calculator"),
        ("proof 证明 证明状态图", "graph sitemap mind-map"),
        ("vpn tailscale 组网 远程连接", "globe network server link-icon"),
        ("loop-on 轮询", "dashboard activity timer gauge"),
        ("help 指引 帮助", "info-icon circle-help open-book book-open notebook"),
        ("cleanup redundant deslop 冗余 清理", "eraser sales-funnel-chart chart-funnel magic-wand sparkles"),
        ("quality 质量", "magnifying-glass search gauge badge-verified clipboard"),
        ("lint 规范", "ruler tape-measure file-with-checkmark spell-check"),
        ("feedback comments 评审意见 反馈", "feedback-icon message-circle chat-bubble messages-square"),
        ("workflow 工作流", "workflow gear robot settings sitemap bot"),
        ("video movie film 视频 电影 剪辑", "video cinema-clapperboard clapperboard camera-on-gimbal film-reel"),
        ("config configure setup 配置 设置", "settings gear smart-plug sliders control-unit screwdriver toolbox"),
        ("compiler compilation 编译", "cpu code-bracket file-code terminal"),
        ("scaffold 脚手架", "building-blocks blocks hammer toolbox"),
        ("architecture architect 架构 模块结构", "blueprint building-blocks layers sitemap"),
        ("canvas whiteboard 画布 白板", "digital-whiteboard whiteboard flipchart presentation"),
        ("memory recall 记忆 回忆", "memory-card memory-stick hard-drive brain notebook"),
        ("ci 持续集成", "workflow server sync-icon terminal rocket"),
        ("merge conflict conflicts 合并冲突", "link-icon merge link puzzle-piece"),
        ("branch 分支", "graph workflow split network"),
        ("monitor watcher 监控", "dashboard activity timer gauge"),
        ("cancel stop pause 停止 暂停", "pause-icon toggle-switch circle-x settings"),
        ("loop iteration 循环 迭代", "loop-symbol-icon refresh-icon rotate-cw sync-icon"),
        ("orchestrate swarm parallel 编排 并行", "neural-network network workflow cpu sitemap"),
        ("smoke regression tdd 冒烟 回归测试", "test-tube-rack erlenmeyer-flask flask bug test-tube"),
        ("verification verify 校验 验证", "checkmark file-with-checkmark signed-document clipboard certificate clipboard-check"),
        ("issues issue triage 缺陷 问题报告", "bug bug-viewer feedback-icon message-circle clipboard"),
        ("fix repair 修复 修理", "wrench hammer toolbox screwdriver gear"),
        ("ship release deploy 上线 发布代码 部署", "rocket upload-icon cloud-upload finish-flag flag"),
        ("weekly 每周 周报", "calendar-week calendar calendar-plus calendar-days"),
        ("retrospective recap 复盘 回顾 近期已完成", "timeline calendar-days flipchart presentation notebook"),
        ("advisor advice 顾问 建议", "handshake users chat-bubble message-circle"),
        ("statechart flowchart 状态图 流程图", "graph workflow chart-line sitemap"),
        ("voice 语音", "retro-microphone smart-speaker mic boom-microphone headphones"),
        ("api sdk 接口", "data-terminal code-bracket terminal braces plug-adapter puzzle"),
        ("ui interface layout 界面 交互设计 页面", "retro-web-browser-interface app-window digital-drawing-tablet touch layout-dashboard mouse-pointer-click"),
        ("weather forecast 天气 气象 气温 降雨", "rain sun cloud-sun cloud-rain"),
        ("travel tourism trip flight aviation 旅行 旅游 航班 飞机", "airplane globe"),
        ("map maps gps navigation 地图 导航 路线", "map treasure-map"),
        ("translation translations translate translator bilingual 翻译 双语", "translate-icon languages open-book book-open globe"),
        ("email mail inbox smtp 邮件 邮箱", "envelope mail mailbox inbox"),
        ("calendar reminder schedule 日历 提醒 日程", "calendar calendar-plus calendar-days calendar-week"),
        ("music song melody midi 音乐 编曲 歌曲", "eighth-note music headphones"),
        ("tts speech podcast transcription 播客 转写 配音", "retro-microphone mic smart-speaker podcast headphones"),
        ("audio sound 音频 音效 声音", "audio-waveform headphones"),
        ("animation motion animate 动画 动效", "cinema-clapperboard clapperboard film video"),
        ("screenshot capture 截图 录屏", "camera digital-drawing-tablet"),
        ("photo photography camera 照片 摄影 相机", "camera camera-lens"),
        ("image images picture photoshop 图片 图像 生图 抠图", "photo-editing-app image photo-album images camera-lens camera"),
        ("svg vector 矢量 钢笔", "fountain-pen pen-tool stylus-pen pen"),
        ("icon icons emoji logo 图标 标志", "puzzle-cube shapes puzzle-piece puzzle"),
        ("palette color colors 颜色 配色", "paint-set palette artist-palette sample-swatch-book"),
        ("3d blender modeling 三维 建模", "3d-modeling cube"),
        ("figma sketch art drawing 绘画 绘图 插画", "artist-palette palette digital-drawing-tablet sketch-pad drawing-tablet"),
        ("game games unity godot gaming 游戏", "game-controller handheld-game-console gamepad game-cartridge"),
        ("finance money budget accounting 记账 财务 预算", "budget calculator banknote"),
        ("trading stock investment 股票 投资 证券", "forex-trading-chart stock-trading-arrow trending-up chart-line"),
        ("shop commerce ecommerce store 淘宝 商店 购物 电商", "shopping-cart briefcase"),
        ("food cooking recipe recipes 美食 菜谱 烹饪 餐饮", "chef-hat notebook"),
        ("fitness gym workout 运动 健身 锻炼", "dumbbell stopwatch"),
        ("health medical 医疗 健康", "hospital security-shield"),
        ("database mysql postgres sql redis sqlite 数据库", "database database-icon server hard-drive"),
        ("excel csv xlsx spreadsheets spreadsheet sheets 表格 电子表格", "spreadsheet-file file-spreadsheet table"),
        ("chart graph analytics analysis dashboard 统计 图表 分析 可视化", "bar-chart graph glass-chart dashboard chart-bar chart-line chart-pie"),
        ("ppt pptx powerpoint slides presentation 演示 幻灯片", "presentation keynote-presentation slideshow presentation-file-icon"),
        ("pdf pdfs", "pdf-icon file-pdf"),
        ("word docx document docs 文档", "document file-text file-folder file signed-document notebook files"),
        ("markdown md 笔记 知识库 notes notion obsidian", "notebook notebook-pen document file-text"),
        ("write writer writing copywriting authoring 写作 撰写 文案 改写", "fountain-pen pen typewriter pencil stylus-pen pen-tool"),
        ("book reading ebook reader 读书 书籍 阅读", "open-book book-open reading-glasses glasses"),
        ("education learn teaching 学习 教育 教学", "graduation-cap open-book"),
        ("chat chats message slack discord wechat 微信 消息 对话 聊天 沟通", "chat-bubble message-square feedback-icon messages-square envelope mail"),
        ("research search seo lookup 搜索 调研 检索 查找", "magnifying-glass search camera-lens"),
        ("security privacy encrypt 安全 隐私", "security-shield shield-check lock-icon lock"),
        ("debug bugs bug 调试 故障", "bug bug-viewer magnifying-glass search"),
        ("audit review pr 检测 审查 评审 审计", "file-with-checkmark magnifying-glass signed-document clipboard feedback-icon search file-diff clipboard-check"),
        ("test tests testing 测试", "erlenmeyer-flask file-with-checkmark bug stopwatch flask test-tube"),
        ("swift swiftui mac macos xcode 苹果开发", "laptop desktop-computer apple"),
        ("ios android iphone mobile 手机 移动端", "smartphone tablet tablet-smartphone"),
        ("web browser html website frontend 网站 前端 网页", "web-site globe retro-web-browser-interface app-window"),
        ("git github gitlab commit 版本 代码库", "link-icon link workflow split"),
        ("shell terminal cli bash 终端 命令行", "command-line-terminal data-terminal terminal code laptop"),
        ("automation automate pipeline 自动化", "workflow gear robot settings sitemap bot"),
        ("agent bot assistants llm ai 智能体 机器人 人工智能", "robot bot neural-network cpu brain"),
        ("plugin plugins 插件", "plug-adapter puzzle smart-plug puzzle-piece component"),
        ("download installer 下载 安装", "download-icon download hard-drive"),
        ("cloud sync backup 同步 备份 云端", "sync-icon sync cloud hard-drive server"),
        ("plan task todo 计划 任务 待办", "clipboard clipboard-check calendar-plus notebook list-checks"),
        ("file files folder archive 文件 归档", "folder file-folder file files"),
        ("code python developer programming 编程 代码 开发", "code-bracket code braces command-line-terminal laptop cpu file-code"),
        ("design 设计", "artist-palette palette blueprint sketch-pad pencil-ruler"),
        ("tool tools 工具", "gear hammer toolbox settings")
    ]
    private static let rules = topics.map { rule in
        (words:rule.0.components(separatedBy:" "), files:rule.1.components(separatedBy:" "))
    }
    private static let byWord = Dictionary(grouping:rules.indices.flatMap { i in
        rules[i].words.map { ($0,i) }
    }, by:{ $0.0 }).mapValues { $0.map(\.1) }
    private static let chinese = byWord.keys.filter { !$0.utf8.allSatisfy { $0 < 128 } }

    private static func terms(_ text:String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    private static func matches(_ text:String) -> [[String]] {
        let words = terms(text)
        let pairs = zip(words,words.dropFirst()).map { $0 + "-" + $1 }
        let triples = zip(pairs,words.dropFirst(2)).map { $0 + "-" + $1 }
        var keys = words + pairs + triples
        if !text.utf8.allSatisfy({ $0 < 128 }) {
            let lower = text.lowercased()
            keys += chinese.filter { lower.contains($0) }
        }
        return Set(keys.flatMap { byWord[$0] ?? [] }).sorted().map { rules[$0].files }
    }

    struct Choices: Sendable {
        let series: String?
        let groups: [[String]]
    }

    // Match against the visible title, including local edits and completed
    // translations. Never use private notes or example prompts for icon lookup.
    struct Subject: Equatable, Sendable {
        let name, title, summary, description, category: String

        init(_ skill:Skill) {
            name = skill.name
            title = skill.guide.title
            summary = skill.guide.summary
            description = skill.original
            category = skill.category
        }

        var choices: Choices {
            let tokens = terms(name)
            let slug = tokens.joined(separator:"-")
            var groups = tokens.count > 1 ? [[slug]] : []
            groups += matches(name + " " + title)
            // An isolated series name (e.g. "principle") should never override
            // the task. For unrecognized names try specific suffixes first.
            let ignored: Set<String> = ["principle","agent","skill","skills","tools","tool","assistant","helper",
                "manager","create","generator","get","app","for","the","and","pro","new","use","auto","make",
                "maker","build","with","from","expert","guide","creator","smart","edit","check","dev","kit","open","quick","my"]
            let pairs = zip(tokens,tokens.dropFirst()).map { $0 + "-" + $1 }
            let nouns = tokens.dropFirst().filter { $0.count >= 3 && !ignored.contains($0) }
            groups += pairs.reversed().map { [$0] }
            groups += nouns.reversed().map { [$0] }
            groups += matches(String(summary.prefix(220)))
            if summary != description { groups += matches(String(description.prefix(350))) }
            if let prefix = tokens.first, prefix.count >= 3, !ignored.contains(prefix) {
                groups.append([prefix])
            }
            groups += matches(category)
            return Choices(series:tokens.count > 1 ? tokens.first : nil,groups:groups)
        }
    }

    // Assign against the whole library, independently of filtering or list order.
    // Skills with fewer choices get first pick. Never borrow an unrelated image
    // just to make the cards different.
    static func assign(_ choices:[String:Choices], available:(String) -> Bool) -> [String:String] {
        var pool = [(id:String, series:String?, files:[String])]()
        for (id,choice) in choices {
            for group in choice.groups {
                let files = group.filter(available)
                if files.isEmpty {continue}
                pool.append((id,choice.series,files))
                break
            }
        }
        pool.sort { $0.files.count == $1.files.count ? $0.id < $1.id : $0.files.count < $1.files.count }
        // Both illustrations are the same green/blue arrows in reverse order.
        func motif(_ file:String) -> String { file == "sync-icon" ? "refresh-icon" : file }
        var uses = [String:Int]()
        var seriesUses = [String:[String:Int]]()
        var result = [String:String]()
        for entry in pool {
            let siblings = entry.series.flatMap {seriesUses[$0]} ?? [:]
            func frequency(_ file:String) -> (Int,Int) {
                (siblings[motif(file),default:0],uses[motif(file),default:0])
            }
            if let file = entry.files.min(by:{frequency($0) < frequency($1)}) {
                result[entry.id] = file
                uses[motif(file),default:0] += 1
                if let series = entry.series {seriesUses[series,default:[:]][motif(file),default:0] += 1}
            }
        }
        return result
    }
}

// A skill never becomes a URL or a search request. Resolve names locally
// against the site's public index, then fetch only an existing asset ID.
actor ThiingsLookup {
    private let folder: URL
    private let session: URLSession
    private let indexURL = URL(string:"https://www.thiings.co/sitemap.xml")!
    private var index: [String:String] = [:]
    private var checked = Date.distantPast

    init(folder: URL = URL.cachesDirectory.appending(path:"com.gby.skilllibrary/Thiings")) {
        self.folder = folder
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 30
        session = URLSession(configuration:config)
    }

    static func parseIndex(_ xml: String) -> [String:String] {
        let pattern = #/<loc>https:\/\/www\.thiings\.co\/things\/([a-z0-9-]{1,128})<\/loc>\s*<image:image>\s*<image:loc>https:\/\/thiings-assets\.com\/i\/([a-zA-Z0-9_-]{1,128})\/original\.png<\/image:loc>/#
        var items: [String:String] = [:]
        for match in xml.matches(of:pattern) {
            items[String(match.1)] = String(match.2)
        }
        return items
    }

    private func fetch(_ url:URL, limit:Int) async throws -> Data {
        let (data,response) = try await session.data(from:url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url?.scheme == "https",http.url?.host == url.host,
              !data.isEmpty,data.count <= limit else {throw URLError(.badServerResponse)}
        return data
    }

    private func loadIndex(online: Bool) async {
        let url = folder.appending(path:"index.xml")
        if index.isEmpty,let data = try? Data(contentsOf:url) {
            index = Self.parseIndex(String(decoding:data,as:UTF8.self))
            checked = (try? url.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        }
        guard online, checked.timeIntervalSinceNow < -86400, !Task.isCancelled else {return}
        guard let data = try? await fetch(indexURL,limit:16_000_000), !Task.isCancelled else {return}
        let latest = Self.parseIndex(String(decoding:data,as:UTF8.self))
        if !latest.isEmpty {
            index = latest
            checked = Date()
            try? data.write(to:url,options:.atomic)
        }
    }

    private func cached(_ file:URL) -> Bool {
        guard let source = CGImageSourceCreateWithURL(file as CFURL,nil) else {return false}
        return CGImageSourceGetCount(source) > 0 && CGImageSourceCreateImageAtIndex(source,0,nil) != nil
    }

    private func save(_ data:Data, to url:URL) throws {
        let options: [CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,
            kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:224]
        let png = UTType.png.identifier as CFString
        let output = NSMutableData()
        guard let src = CGImageSourceCreateWithData(data as CFData,nil),
              CGImageSourceGetType(src) == png,
              let bitmap = CGImageSourceCreateThumbnailAtIndex(src,0,options as CFDictionary),
              let target = CGImageDestinationCreateWithData(output,png,1,nil) else {throw URLError(.cannotDecodeContentData)}
        CGImageDestinationAddImage(target,bitmap,nil)
        guard CGImageDestinationFinalize(target) else {throw URLError(.cannotDecodeContentData)}
        try (output as Data).write(to:url,options:.atomic)
    }

    func resolve(_ choices:[String:ThiingsMatcher.Choices],online:Bool) async -> [String:CardArtwork] {
        guard !choices.isEmpty else {return [:]}
        try? FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        await loadIndex(online:online)
        var images = CardArtwork.byFile
        var checkedFiles = Set<String>()
        func loadCached(_ slug:String) -> Bool {
            if images[slug] != nil {return true}
            guard let id = index[slug], checkedFiles.insert(slug).inserted else {return false}
            let local = folder.appending(path:id + ".png")
            guard cached(local) else {return false}
            images[slug] = CardArtwork(file:slug,size:64,cachedURL:local)
            return true
        }
        if online {
            let picks = ThiingsMatcher.assign(choices) { images[$0] != nil || index[$0] != nil }
            for slug in Set(picks.values).sorted() {
                if Task.isCancelled {return [:]}
                guard !loadCached(slug), let id = index[slug],
                      let url = URL(string:"https://thiings-assets.com/i/" + id + "/original.png") else {continue}
                let local = folder.appending(path:id + ".png")
                guard let data = try? await fetch(url,limit:10_000_000), !Task.isCancelled,
                      (try? save(data,to:local)) != nil else {continue}
                images[slug] = CardArtwork(file:slug,size:64,cachedURL:local)
            }
        }
        // Offline or failed downloads must not crowd out usable alternatives.
        let picks = ThiingsMatcher.assign(choices,available:loadCached)
        return picks.compactMapValues { images[$0] }
    }
}
