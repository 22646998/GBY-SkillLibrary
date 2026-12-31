import Foundation
import Translation
import NaturalLanguage

enum Chinese {
    static func containsHan(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x3400...0x9fff).contains($0.value) }
    }
    static let terms = [
        "image":"图片","images":"图片","photo":"照片","photos":"照片","remove":"去除","background":"背景","remover":"去除","bg":"背景",
        "generate":"生成","generator":"生成器","generating":"生成","design":"设计","designer":"设计","art":"美术","graphics":"图形","icon":"图标","icons":"图标",
        "skill":"技能","skills":"技能","agent":"助手","agents":"助手","prompt":"提示词","library":"资料库","app":"应用","mobile":"移动端",
        "create":"创建","creator":"创建器","build":"构建","builder":"构建器","dev":"开发","development":"开发","code":"代码","coding":"编程","review":"审查","reviewer":"审查",
        "audit":"检查","security":"安全","checker":"检查","test":"测试","testing":"测试","unit":"单元","debug":"调试","performance":"性能","optimize":"优化","optimizer":"优化",
        "assistant":"助手","helper":"助手","tool":"工具","tools":"工具","toolkit":"工具箱","expert":"专家","specialist":"专家","manager":"管理","management":"管理",
        "web":"网页","site":"站点","website":"网站","browser":"浏览器","search":"搜索","research":"研究","deep":"深度","data":"数据","chart":"图表","charts":"图表",
        "analysis":"分析","analytics":"分析","analyze":"分析","analyzer":"分析","report":"报告","reports":"报告","visualization":"可视化","dashboard":"仪表盘",
        "document":"文档","documents":"文档","docs":"文档","reader":"阅读","writer":"写作","write":"写作","writing":"写作","copywriting":"文案","content":"内容",
        "summarizer":"摘要","summary":"摘要","summarize":"总结","extract":"提取","extraction":"提取","extractor":"提取","converter":"转换","convert":"转换",
        "translation":"翻译","translate":"翻译","translator":"翻译","chinese":"中文","english":"英文","language":"语言","file":"文件","files":"文件","folder":"文件夹",
        "edit":"编辑","editing":"编辑","editor":"编辑器","video":"视频","audio":"音频","music":"音乐","sound":"声音","speech":"语音","voice":"人声","text":"文字",
        "game":"游戏","animation":"动画","motion":"动效","3d":"3D","2d":"2D","color":"配色","palette":"色板","font":"字体","typography":"排版","frontend":"前端","backend":"后端",
        "note":"笔记","notes":"笔记","meeting":"会议","project":"项目","plan":"计划","planner":"规划","task":"任务","tasks":"任务","email":"邮件","mail":"邮件","calendar":"日历",
        "automation":"自动化","automator":"自动化","workflow":"工作流","workflows":"工作流","marketing":"营销","social":"社交","media":"媒体","post":"发布","publish":"发布",
        "store":"商店","seo":"搜索优化","finance":"财务","financial":"财务","stock":"股票","price":"价格","weather":"天气","map":"地图","maps":"地图","travel":"旅行",
        "download":"下载","downloader":"下载器","sync":"同步","backup":"备份","cloud":"云端","clean":"清理","cleaner":"清理","install":"安装","installer":"安装器",
        "compression":"压缩","compress":"压缩","compressor":"压缩","resize":"调整大小","batch":"批量","screenshot":"截图","screenshots":"截图","table":"表格","database":"数据库",
        "presentation":"演示文稿","slides":"幻灯片","spreadsheet":"电子表格","diagram":"流程图","invoice":"发票","invoiceparser":"发票解析","parser":"解析","parse":"解析","to":"转","and":"与",
        "product":"产品","requirements":"需求","customer":"客户","sales":"销售","log":"日志","logs":"日志","server":"服务端","cloudflare":"Cloudflare","github":"GitHub",
        "todo":"待办","commit":"提交","message":"消息","git":"Git","pdf":"PDF","xlsx":"Excel","csv":"CSV","json":"JSON","swiftui":"SwiftUI","ios":"iOS","macos":"macOS","api":"API","ui":"界面","ux":"用户体验","ai":"AI"
    ]
    private static let categories: [(String,String)] = [
        ("苹果开发","swift swiftui xcode ios macos watchos appkit uikit apple 苹果开发"),
        ("Sketch","sketch"),
        ("Figma","figma"),
        ("游戏制作","game games unity godot unreal 游戏"),
        ("摄影","photography camera lightroom photo photos 相机 摄影 照片"),
        ("音频与视频","audio video music voice speech movie podcast 音频 视频 音乐 播客 配音"),
        ("图片生成","image images photoshop illustration drawing picture 图片 图像 插画 生图"),
        ("图标与排版","icon icons logo svg typography font layout 图标 字体 排版 界面 字号 层级 ui interface"),
        ("网站制作","website web frontend html css react vue 网站 网页 前端"),
        ("办公文档","pdf word excel docx pptx xlsx document spreadsheet presentation slides 文档 表格 演示 会议 纪要 meeting transcript"),
        ("产品与上架","product marketing store seo launch 产品 营销 上架"),
        ("开发辅助","code coding git github review test tests debug python api rust typescript javascript 编程 代码 测试 调试"),
        ("辅助工具","automation workflow translate translation file files sync backup 自动化 翻译 文件 备份")
    ]

    static func category(name:String,goal:String) -> String {
        let title = SkillIntent.Terms(name)
        let task = SkillIntent.Terms(goal)
        let ranked = categories.map { category,hints in
            (category, 3 * task.count(hints) + 2 * title.count(hints))
        }.sorted { $0.1 > $1.1 }
        guard let first = ranked.first, first.1 > 0, first.1 > ranked[1].1 else {return "其他"}
        return first.0
    }

    static func fallbackExamples(_ title:String) -> [(title:String,text:String)] {
        [("确认范围","根据「\(title)」的原始说明，哪些任务可以直接做，哪些需要我补充材料？"),
         ("试用技能","用一份虚构的小样本演示「\(title)」，把输入和结果放在一起让我对照。"),
         ("检查限制","我准备第一次使用「\(title)」。请列出需要的文件、权限或依赖，缺少的逐项标明。")]
    }

    // When a task is outside the indexed examples, use its own action and
    // subject. Never copy a full instruction or a command from SKILL.md.
    private static func examples(for title:String, purpose:String) -> [(title:String,text:String)] {
        let terms = SkillIntent.Terms(purpose + " " + title)
        if terms.count("文件 目录 文件夹") > 0 && terms.count("整理 归档 归类 移动 重命名") > 0 {
            return [("预览目录","先用三份示例文件演示「\(title)」，列出原路径和目标路径，不要移动我的文件。"),
                    ("检查冲突","如果目标文件夹里有同名文件，怎么区分不同版本？请用两个例子说明。"),
                    ("核对结果","对比整理前后的目录清单，列出缺失、重复或位置异常的文件。")]
        }
        if terms.count("分析 统计 汇总 对比") > 0 {
            return [("明确口径","针对「\(title)」，看一下我这份数据还缺哪些字段，先确定统计口径。"),
                    ("核实数据","从原始数据里挑三条记录，演示它们怎样影响「\(title)」的结果。"),
                    ("解释异常","把最反常的两项结果列出来，逐项附上原始记录，区分数据错误和实际变化。")]
        }
        if terms.count("修复 检测 诊断 定位 排查 检查") > 0 {
            return [("复现现象","根据我提供的记录，用「\(title)」找出触发问题的最短操作步骤。"),
                    ("核对原因","从现有记录里找出第一个异常点，说明它和最终现象有什么关系。"),
                    ("对照验证","对照修复前后的两份记录，标出仍然存在的异常和需要补测的场景。")]
        }
        if terms.count("撰写 改写 写作 起草 创作") > 0 {
            return [("整理素材","根据我的材料为「\(title)」写一份提纲，事实和待核实的内容分开放。"),
                    ("对比开头","针对同一位读者，分别从具体问题和真实场景切入，各写一个 80 字以内的开头。"),
                    ("核对原稿","对照原始材料检查成稿，标出没有出处的数据和容易被误读的句子。")]
        }
        return fallbackExamples(title)
    }

    static func draft(_ item:Skill, inferred:SkillIntent? = nil, translated:String? = nil) -> Guide {
        var g = item.guide
        let original = item.original
        let label = item.name == g.title ? item.name : item.name + " " + g.title
        let focus = SkillIntent.focus(original)
        let intent = inferred ?? SkillIntent.match(label,focus)
        let chinese = containsHan(original) ? original : translated
        if g.category.isEmpty {
            g.category = intent?.category ?? category(name:label,goal:focus)
            if g.category == "其他", let translated {
                g.category = category(name:"",goal:SkillIntent.focus(translated))
            }
        }
        if !containsHan(g.title) {
            if let intent { g.title = intent.title }
            else if let chinese, containsHan(chinese) {
                let phrase = SkillIntent.focus(chinese).replacingOccurrences(
                    of:#"^(?:该技能|此技能|这个技能|本工具|此工具)?(?:可用于|用于|可以帮助你|帮助用户|能够|可以|支持)\s*"#,
                    with:"",options:.regularExpression)
                if !phrase.isEmpty { g.title = PromptTitle.extract(phrase) }
            } else {
                let words = g.title.split { !$0.isLetter && !$0.isNumber }
                let mapped = words.compactMap { terms[$0.lowercased()] }
                if !mapped.isEmpty && mapped.count == words.count {g.title = mapped.joined()}
            }
        }
        if containsHan(original) {
            g.summary = String(original.prefix(380))
        } else if let intent {g.summary = intent.scene}
        else if let translated, containsHan(translated) {g.summary = translated}
        else {g.summary = original.isEmpty ? "作者没有提供用途说明，可查看下方的 SKILL.md。" : String(original.prefix(380))}
        let rows = intent?.examples ?? examples(for:g.title,purpose:chinese ?? "")
        g.exampleTitles = rows.map(\.title)
        g.example = rows[0].text
        g.suggestions = rows.dropFirst().map(\.text)
        if let intent {g.keywords = intent.title + " " + intent.scene}
        return g
    }
}

struct LocalTranslation: Codable, Equatable, Sendable {
    let name: String
    let title: String
    let source: String
    let guide: Guide
    let languagePack: Bool

    func matches(_ item:Skill) -> Bool {
        name == item.name && title == item.guide.title && source == item.original
    }
}

actor Translator {
    static let from = Locale.Language(identifier:"en")
    static let to = Locale.Language(identifier:"zh-Hans")
    private var indices = [NLLanguage:IntentIndex]()
    func installed() async -> Bool {
        await LanguageAvailability().status(from:Self.from,to:Self.to) == .installed
    }

    func analyze(_ item: Skill, languagePack:Bool) async -> LocalTranslation {
        let goal = SkillIntent.focus(item.original)
        let label = item.name + " " + item.guide.title
        let language: NLLanguage = Chinese.containsHan(goal) ? .simplifiedChinese : .english
        var intent = SkillIntent.match(label,goal)
        var translated: String?
        if intent == nil && goal.count >= 6 {
            if indices[language] == nil {indices[language] = IntentIndex(language)}
            intent = indices[language]?.match(goal)
        }
        if #available(macOS 26,*), languagePack, intent == nil, language == .english,
           !goal.isEmpty, !Chinese.containsHan(item.original) {
            let session = TranslationSession(installedSource:Self.from,target:Self.to)
            // Translate the statement of purpose, never an opaque skill ID in isolation.
            translated = try? await session.translate(goal).targetText
            if let text = translated {
                if goal.contains("Sketch") {
                    translated = text.replacingOccurrences(of:"草图",with:"Sketch")
                }
                intent = SkillIntent.match(label,SkillIntent.focus(translated ?? text))
            }
        }
        let guide = Chinese.draft(item,inferred:intent,translated:translated)
        return LocalTranslation(name:item.name,title:item.guide.title,source:item.original,
                                guide:guide,languagePack:languagePack)
    }
}
