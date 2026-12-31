import Foundation
import ImageIO
import UniformTypeIdentifiers

// Rules are ordered from specific tasks to broad topics. Each line ends with
// an offline option when the closest public illustration isn't in the bundle.
enum ThiingsMatcher {
    private static let topics: [(String,String)] = [
        ("weather forecast 天气 气象 气温 降雨", "rain sun"),
        ("travel tourism trip flight aviation 旅行 旅游 航班 飞机", "airplane globe"),
        ("map maps gps navigation 地图 导航 路线", "map treasure-map"),
        ("translation translations translate translator bilingual 翻译 双语", "translate-icon open-book"),
        ("email mail inbox smtp 邮件 邮箱", "envelope"),
        ("calendar reminder schedule 日历 提醒 日程", "calendar"),
        ("music song melody midi 音乐 编曲 歌曲", "eighth-note headphones"),
        ("voice tts speech podcast transcription 语音 播客 转写 配音", "retro-microphone"),
        ("audio sound 音频 音效 声音", "audio-waveform headphones"),
        ("video movie film 视频 电影 剪辑", "video"),
        ("animation motion animate 动画 动效", "cinema-clapperboard"),
        ("screenshot capture 截图 录屏", "camera digital-drawing-tablet"),
        ("photo photography camera 照片 摄影 相机", "camera camera-lens"),
        ("image images picture photoshop 图片 图像 生图 抠图", "photo-editing-app"),
        ("svg vector 矢量 钢笔", "fountain-pen"),
        ("icon icons emoji logo 图标 标志", "puzzle-cube"),
        ("palette color colors 颜色 配色", "paint-set"),
        ("3d blender modeling 渲染 建模 模型", "3d-modeling"),
        ("figma sketch design art drawing 设计 绘画 绘图 插画", "artist-palette"),
        ("game games unity godot gaming 游戏", "game-controller handheld-game-console"),
        ("finance money budget accounting 记账 财务 预算", "budget"),
        ("trading stock investment 股票 投资 证券", "forex-trading-chart"),
        ("shop commerce ecommerce store 淘宝 商店 购物 电商", "shopping-cart briefcase"),
        ("food cooking recipe recipes 美食 菜谱 烹饪 餐饮", "chef-hat notebook"),
        ("fitness gym workout 运动 健身 锻炼", "dumbbell stopwatch"),
        ("health medical 医疗 健康", "hospital security-shield"),
        ("database mysql postgres sql redis sqlite 数据库", "database server"),
        ("excel csv xlsx spreadsheets spreadsheet sheets 表格 电子表格", "spreadsheet-file"),
        ("chart graph analytics analysis dashboard 统计 图表 分析 可视化", "bar-chart"),
        ("ppt pptx powerpoint slides presentation 演示 幻灯片", "presentation"),
        ("pdf pdfs", "pdf-icon"),
        ("word docx document docs 文档", "document"),
        ("markdown md 笔记 知识库 notes notion obsidian", "notebook"),
        ("write writer writing copywriting 写作 撰写 文案", "fountain-pen"),
        ("book reading ebook reader 读书 书籍 阅读", "open-book"),
        ("education learn teaching 学习 教育 教学", "graduation-cap open-book"),
        ("chat message slack discord wechat 微信 消息 对话 聊天", "chat-bubble"),
        ("research search seo lookup 搜索 调研 检索 查找", "magnifying-glass"),
        ("security privacy encrypt 安全 隐私", "security-shield"),
        ("debug bugs bug 调试 故障", "bug"),
        ("test tests testing audit review 检测 测试 审查", "file-with-checkmark"),
        ("swift swiftui mac macos xcode 苹果开发", "laptop"),
        ("ios android iphone mobile 手机 移动端", "smartphone"),
        ("web browser html website frontend 网站 前端 网页", "web-site"),
        ("git github gitlab commit 版本 代码库", "link-icon"),
        ("shell terminal cli bash 终端 命令行", "command-line-terminal"),
        ("code python api developer programming 编程 代码 开发", "code-bracket"),
        ("automation automate pipeline workflow 自动化 工作流", "workflow"),
        ("agent bot assistants llm ai 智能体 机器人 人工智能", "robot"),
        ("plugin plugins 插件", "plug-adapter"),
        ("download installer 下载 安装", "download-icon"),
        ("cloud sync backup 同步 备份 云端", "sync-icon"),
        ("plan task todo schedule 计划 任务 待办", "clipboard"),
        ("file files folder archive 文件 归档", "folder"),
        ("tool tools 工具 技能", "gear")
    ]
    private static let rules: [(words: [String], files: [String])] = topics.map {
        ($0.0.components(separatedBy:" "), $0.1.components(separatedBy:" "))
    }

    static func candidates(for skill: Skill) -> [String] {
        let topic = (skill.name + " " + skill.guide.title).lowercased()
        let words = topic.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        func matches(_ text: String, words: Set<String>) -> [String] {
            rules.flatMap { rule in
                rule.words.contains { word in
                    words.contains(word) || (!word.utf8.allSatisfy { $0 < 128 } && text.contains(word))
                } ? rule.files : []
            }
        }
        let tokens = skill.name.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        let ignore: Set<String> = ["agent","skill","skills","tools","tool","assistant","helper","manager","create","generator","get","app","for","the","and","pro","new","use","auto","make","maker","build","with","from","expert","design","review","guide","creator","smart","edit","check","code","dev","kit","open","quick","my"]
        let pairs = zip(tokens,tokens.dropFirst()).map { $0 + "-" + $1 }
        let nouns = tokens.filter { $0.count >= 3 && !ignore.contains($0) }
        let description = String(skill.original.prefix(350)).lowercased()
        let details = Set(description.split { !$0.isLetter && !$0.isNumber }.map(String.init))
        let first = [tokens.joined(separator:"-")] + pairs + nouns
        let suggestions = matches(topic,words:Set(words)) + matches(description,words:details)
        let category = skill.category.lowercased()
        var seen = Set<String>()
        return (first + suggestions + matches(category,words:[category])).filter { !$0.isEmpty && seen.insert($0).inserted }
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

    func resolve(_ skills:[Skill],online:Bool) async -> [String:CardArtwork] {
        var results = [String:CardArtwork]()
        guard !skills.isEmpty else {return results}
        try? FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        await loadIndex(online:online)
        for skill in skills {
            if Task.isCancelled {break}
            let candidates = ThiingsMatcher.candidates(for:skill)
            guard let slug = candidates.first(where:{ index[$0] != nil || CardArtwork.byFile[$0] != nil }) else {continue}
            if let bundled = CardArtwork.byFile[slug] {
                results[skill.id] = bundled
                continue
            }
            guard let id = index[slug], let url = URL(string:"https://thiings-assets.com/i/" + id + "/original.png") else {continue}
            let local = folder.appending(path:id + ".png")
            if !cached(local) {
                guard online, let data = try? await fetch(url,limit:10_000_000), !Task.isCancelled,
                      (try? save(data,to:local)) != nil else {continue}
            }
            results[skill.id] = CardArtwork(file:slug,size:64,cachedURL:local)
        }
        return results
    }
}
