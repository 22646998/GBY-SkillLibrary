import Foundation
import NaturalLanguage

// Keep the action paired with its object. A reference to a screenshot, for
// example, isn't enough to conclude that a skill generates pictures.
struct SkillIntent: Sendable {
    let title: String
    let category: String
    let scene: String
    let english: String
    let objects: String
    let actions: String
    let examples: [(title:String,text:String)]

    init(_ title:String, _ category:String, _ scene:String, _ english:String, _ objects:String,
         _ actions:String, _ examples:[(String,String)]) {
        self.title = title
        self.category = category
        self.scene = scene
        self.english = english
        self.objects = objects
        self.actions = actions
        self.examples = examples
    }

    static let all = [
        SkillIntent("截图转 Sketch 设计稿","Sketch","把截图还原成可编辑的 Sketch 画板，保留文字和图层。",
            "Recreate screenshots as editable Sketch artboards and layers.",
            "sketch","screenshot screenshots 截图 参考图",[
                ("还原页面","按这张截图还原一个 Sketch 画板，保持原有尺寸，所有文字都能编辑。"),
                ("整理图层","把截图里的导航、内容和底部操作分组，给重复的列表行建立组件。"),
                ("核对细节","将还原的画板和原截图逐项对照，标出字号、间距和对齐差异。")]),
        SkillIntent("去除图片背景","图片生成","把照片主体从背景中分离出来，方便更换底色或制作商品图。",
            "Remove backgrounds from photographs to isolate the subject.",
            "background backgrounds 背景 底色","remove remover removal isolate cutout 去除 移除 抠图 去掉",[
                ("抠出主体","去掉这张商品照的背景，保留商品本身的颜色和轮廓。"),
                ("保留边缘","分离照片里的人物和背景，注意保留发丝和衣物边缘。"),
                ("检查残留","检查这张抠图在深色底上有没有白边，修正后输出透明图片。")]),
        SkillIntent("生成字幕","音频与视频","把音频或视频中的对白转成字幕，按说话的节奏断句。",
            "Transcribe recorded speech into timed captions and subtitles.",
            "subtitles subtitle captions 字幕","transcribe generate create make 生成 制作 转录 转成 提取",[
                ("转录对白","把这段访谈的前两分钟转成字幕，听不清的词用方括号标记。"),
                ("调整断句","按说话人的停顿分行，避免把一个人名拆到两条字幕里。"),
                ("校对时间","核对字幕和录音，把提前出现或停留太久的句子列出来。")]),
        SkillIntent("查找重复文件","辅助工具","清理文件夹前，先找出内容相同的文件，区分同名的不同版本。",
            "Find duplicate copies of files and identify redundant data.",
            "files file 文件","duplicates duplicate deduplicate 查重 重复",[
                ("列出副本","扫描所选文件夹，把内容相同的文件分组，列出路径，先不要删除。"),
                ("核对同名文件","检查同名文件的内容是否相同，大小或内容不同的版本单独列出。"),
                ("估算空间","每组重复文件保留一份，计算预计可以节省多少空间，只给我清单。")]),
        SkillIntent("查询天气预报","辅助工具","出行前查看当地天气，比较气温、降水和风力变化。",
            "Look up a local weather forecast and compare temperatures over several days.",
            "weather 天气","forecast 明天 气温 预报",[
                ("安排出行","查一下杭州明天早晚的气温和降雨概率，帮我判断是否要带伞。"),
                ("比较日期","对比杭州未来三天的天气，哪天更适合在户外拍照？"),
                ("关注降温","看一下未来几天气温变化，标出降温最明显的一天。")]),
        SkillIntent("提取财报数据","办公文档","从财务报告中提取关键数字，核对统计口径、币种和单位。",
            "Extract financial figures and metrics from annual earnings reports.",
            "financial 财报 财务","extract extraction 提取 摘录",[
                ("提取指标","从这份年报里提取营收、净利润和经营现金流，注明币种与单位。"),
                ("对比年度","把报告中本期和上期的数据并排列出，标明哪些指标换了统计口径。"),
                ("核对来源","找出这组财务数字对应的原表和页码，查不到的留空。")]),
        SkillIntent("分析订单数据","办公文档","按时间或商品汇总订单，比较销量和退货情况。",
            "Analyze ecommerce orders and calculate sales and return rates by month.",
            "orders 订单 退货率","analysis analyze calculate 分析 统计 汇总",[
                ("按月汇总","按下单月份汇总订单数、成交金额和退款金额，取消订单单列。"),
                ("计算退货率","按商品统计退货订单占比，说明分母是否包含取消的订单。"),
                ("查找异常","找出退货率突然上升的月份，再按商品列出对变化影响最大的三项。")]),
        SkillIntent("生成发票","办公文档","根据明细整理发票草稿，核对每项的数量、单价和金额。",
            "Prepare an invoice draft from itemized billing data.",
            "invoice invoices 发票","create generate prepare 生成 创建 制作",[
                ("制作草稿","根据这张明细表整理发票草稿，缺少的抬头和税号先留空。"),
                ("核对金额","逐行核对数量和单价，标出与合计金额不一致的条目。"),
                ("拆分明细","按客户拆分这批订单，给每位客户生成一份独立草稿。")]),
        SkillIntent("界面设计优化","图标与排版","复查页面布局和视觉层级，调整字号、间距和配色，让用户一眼看到主要操作。",
            "Polish an AI-generated interface and improve its visual hierarchy, layout, spacing and typography.",
            "ui interface screen layout typography 界面 页面 排版 版式 视觉层级 字距 行距",
            "polish improve review critique redesign spacing hierarchy refine audit designed 优化 调整 复查 改进 层级 间距 留白 重排 诊断 检查 设计 评审",[
                ("定位问题","看这张截图，指出最容易让人点错的地方，解释原因并给出改法。"),
                ("调整层级","主操作被次要信息淹没了。请保留文案，调整标题、正文和按钮的字号与间距。"),
                ("对照改稿","比较这两版页面，说明哪一版更容易找到下一步操作，圈出仍需修改的位置。")]),
        SkillIntent("润色中文文案","图标与排版","把生硬的中文改成自然、具体的表达，保留原意和必要术语。",
            "Rewrite awkward Chinese copy to sound natural, concise and clear.",
            "copy copywriting wording prose 文案 措辞 译文 中文表达 文字 翻译腔",
            "polish edit rewrite simplify improve 润色 改写 精简 去掉 去除 优化 校对",[
                ("去掉套话","把这段产品介绍改得像人在说话，写清楚能帮谁做什么，删掉空泛的形容词。"),
                ("精简提示","把这条报错改成两句话，第一句说明发生了什么，第二句告诉用户怎么恢复。"),
                ("统一称呼","核对这三个页面里的同义词，同一个操作只保留一种叫法，给我修改前后的对照。")]),
        SkillIntent("图片压缩","图片生成","图片太大无法上传时，缩小文件并比较压缩前后的画质。",
            "Compress pictures and reduce the file size of images without losing detail.",
            "image images photo photos png jpeg jpg 图片 图像 照片", "compress compression compressor shrink reduce 压缩 瘦身 减小体积",[
                ("控制大小","把这张图压缩到 500 KB 以内，保留原图，告诉我最终大小。"),
                ("批量处理","批量压缩这个文件夹里的图片，另存到新目录，文件名保持不变。"),
                ("比较画质","给这张图片试两档压缩质量，比较文字边缘清晰度和文件大小。")]),
        SkillIntent("提取 PDF 内容","办公文档","从 PDF 中提取文字、数据或表格，并标出所在页码。",
            "Extract text and tables from PDF documents and scanned pages.",
            "pdf 扫描件","extract extraction extractor read parse ocr 识别 读取 抽取 提取 解析",[
                ("提取正文","提取这份 PDF 第 2 到第 5 页的正文，按原顺序排列，去掉重复的页眉页脚。"),
                ("定位条款","从这份合同里找出与退款期限有关的原文，逐条附上页码。"),
                ("核查数字","按页提取这份 PDF 中的金额和日期，识别不清的数字请标记出来。")]),
        SkillIntent("整理会议纪要","办公文档","把会议记录整理成决定、待办事项和需要确认的问题。",
            "Turn a meeting transcript into minutes, decisions and action items.",
            "meeting meetings transcript 会议 访谈 例会 开会","minutes notes summarize summary decisions 纪要 总结 提炼 整理 归纳",[
                ("整理决议","读完这份例会记录，按议题列出已确认的决定，讨论中的想法单独放。"),
                ("提取待办","把会上分配的任务整理成表格，列出负责人和截止日期，没说的留空。"),
                ("跟进分歧","找出会上还没达成一致的三件事，整理成下次会议要确认的问题。")]),
        SkillIntent("审查代码","开发辅助","提交前检查代码改动，找出可能出错的场景和缺失的测试。",
            "Review a code diff or pull request for regressions, bugs and missing tests.",
            "code diff pr commit repository 代码 提交 合并请求 拉取请求 仓库","review reviewer audit inspect 审查 评审 检查 复核",[
                ("检查改动","审查这次提交，只报告这次改动引入的问题，附文件名和行号。"),
                ("复现问题","挑出最可能影响用户的一处问题，写出触发它的输入和复现步骤。"),
                ("补足测试","对照这份代码和已有测试，列出还没覆盖的边界条件和预期结果。")]),
        SkillIntent("修复 CI 检查","开发辅助","构建或测试失败时，读日志找到原因，再验证修复方案。",
            "Diagnose and fix failing continuous integration checks and build logs.",
            "ci pipeline 持续集成 构建流水线","fix failing failure failed debug 修复 失败 排查",[
                ("定位错误","从这份 CI 日志里找出第一个真正导致任务失败的报错。"),
                ("复现失败","列出复现这个失败任务所需的环境版本和本地测试命令。"),
                ("验证修复","针对这次 CI 失败给出最小修改，列出修复后应该通过的检查。")]),
        SkillIntent("优化 SwiftUI 性能","苹果开发","滚动卡顿或界面频繁刷新时，定位导致重复计算的 SwiftUI 视图。",
            "Diagnose scrolling stutters and performance problems in SwiftUI views.",
            "swiftui","performance stutter slow 性能 卡顿 掉帧",[
                ("检查刷新","找出这个列表里可能引起整页重绘的状态变化，说明如何确认。"),
                ("定位卡顿","滚动时有掉帧，请找出视图中阻塞主线程的操作，按耗时排序。"),
                ("比较改动","对照这两段 SwiftUI 实现，说明哪些视图的刷新次数会减少，怎么测量。")]),
        SkillIntent("翻译文字","辅助工具","需要在不同语言之间转换文字，并保留专有名词和原文格式时使用。",
            "Translate written content between languages and preserve terminology.",
            "translate translation translator 翻译 互译 本地化","",[
                ("翻译正文","把这封邮件翻成自然的中文，保留人名、型号和日期。"),
                ("统一术语","按附带的词表翻译这段产品说明，同一功能在各段用同一个译名。"),
                ("核对译文","对照原文逐句检查这份翻译，指出漏译、数字错误和意思相反的地方。")]),
        SkillIntent("生成图片","图片生成","根据文字描述绘制插画、封面或产品配图。",
            "Generate illustrations and images from text descriptions.",
            "image images illustration pictures 图片 图像 插画 配图 海报", "generate generator generation create creator draw 绘制 生成 画一 制作",[
                ("绘制封面","生成一张横版封面，雨后的街角有一家暖黄色书店，左侧留出标题位置。"),
                ("比较风格","用同一个咖啡杯分别画一张水彩插画和一张写实静物，保持构图相同。"),
                ("制作配图","给一篇介绍城市骑行的文章画一张方形插图，突出自行车和沿河小路，不加文字。")]),
        SkillIntent("整理表格数据","办公文档","清理表格里的重复记录，核对缺失值和数据格式。",
            "Clean a spreadsheet, remove duplicate rows and standardize column formats.",
            "spreadsheet excel csv xlsx 表格 数据表","clean deduplicate normalize 整理 清洗 去重 清理",[
                ("查找重复项","按订单编号找出重复行，把金额不一致的记录单独列出。"),
                ("统一格式","把日期列统一成相同格式，不能确定月日顺序的单元格先标记出来。"),
                ("检查缺失值","统计每一列缺失的记录数，附上对应行号，先不要填补。")]),
        SkillIntent("设计图标","图标与排版","为应用或工具栏设计图标，检查不同尺寸下的辨识度。",
            "Design clear icons for an application or toolbar.",
            "icon icons 图标","design draw generate create 设计 绘制 制作 生成",[
                ("探索造型","为阅读应用设计三种书签图标，用不同的轮廓表现已收藏。"),
                ("统一风格","把这组工具栏图标的线宽和圆角调成一致，保留原来的含义。"),
                ("检查小尺寸","检查这个图标缩小到 16 像素后哪些细节看不清，给出简化方案。")])
    ]

    // Only the stated goal and the name contribute to intent. Ignore optional
    // capabilities, negative examples and lists of supported tools further down.
    static func focus(_ original:String) -> String {
        let text = String(original.prefix(360))
            .replacingOccurrences(of:#"^(?:use (?:this (?:skill|tool)|it) (?:to|when)|when)\s+(?:(?:the )?users? (?:wants?|needs?|asks?) to\s+)?"#,
                                  with:"",options:[.caseInsensitive,.regularExpression])
            .replacingOccurrences(of:"翻译腔",with:"生硬的措辞")
            .replacingOccurrences(of:#"^(?:不要|无需|不需要|do not |don't )[^，,。；;\n]*[，,。；;\n]\s*"#,with:"",options:[.caseInsensitive,.regularExpression])
        let boundary = text.range(of:#"[。！？；;\n]|\.\s|(?:[,，]\s*)?(?:可选|另外|也可以|还可|必要时|无需|不要|不需要|也支持|可另行|\boptionally\b|\bwithout\b|\bdo not\b|\bdon['’]t\b|\bcan also\b|\band can\b|\bas well as\b)"#,
                                  options:[.regularExpression,.caseInsensitive])
        return String(text[..<(boundary?.lowerBound ?? text.endIndex)]).trimmingCharacters(in:.whitespacesAndNewlines)
    }

    static func match(_ name:String, _ goal:String) -> SkillIntent? {
        let description = Terms(goal)
        let label = Terms(name)
        var best: SkillIntent?
        var score = 0
        for intent in all {
            let object = description.count(intent.objects) > 0
            let action = intent.actions.isEmpty || description.count(intent.actions) > 0
            let nameObject = label.count(intent.objects) > 0
            let nameAction = !intent.actions.isEmpty && label.count(intent.actions) > 0
            guard (object || nameObject) && (action || nameAction) else { continue }
            let value = (object ? 4 : 0) + (action && !intent.actions.isEmpty ? 3 : 0)
                      + (nameObject ? 2 : 0) + (nameAction ? 1 : 0)
            if value > score { score = value; best = intent }
        }
        return best
    }

    struct Terms {
        let text: String
        let words: Set<Substring>
        init(_ text:String) {
            self.text = text.lowercased()
            words = Set(self.text.split { !$0.isASCII || (!$0.isLetter && !$0.isNumber) })
        }
        func count(_ hints:String) -> Int {
            hints.split(separator:" ").reduce(0) { n, token in
                n + ((token.first?.isASCII == true ? words.contains(token) : text.contains(token)) ? 1 : 0)
            }
        }
    }
}

// Short descriptions are often paraphrases with no matching verb. Center the
// contextual vectors on this task set and require a clear lead over the runner-up.
// This index stays on the translator actor, outside layout and synchronous scans.
struct IntentIndex {
    private let language: NLLanguage
    private let model: NLContextualEmbedding
    private let mean: [Double]
    private let anchors: [[Double]]

    init?(_ language:NLLanguage) {
        guard let model = NLContextualEmbedding(language:language), model.hasAvailableAssets,
              (try? model.load()) != nil else {return nil}
        let vectors = SkillIntent.all.compactMap { intent in
            let sample = language == .english ? intent.english : intent.title + " " + intent.scene
            return Self.vector(sample,model,language)
        }
        guard vectors.count == SkillIntent.all.count else {return nil}
        let sum = vectors.reduce(Array(repeating:0.0,count:model.dimension)) { zip($0,$1).map(+) }
        let mean = sum.map {$0 / Double(vectors.count)}
        self.language = language
        self.model = model
        self.mean = mean
        anchors = vectors.map {Self.normalize($0,mean)}
    }

    private static func vector(_ text:String,_ model:NLContextualEmbedding,_ language:NLLanguage) -> [Double]? {
        guard let result = try? model.embeddingResult(for:text,language:language) else {return nil}
        var sum = Array(repeating:0.0,count:model.dimension)
        var count = 0
        result.enumerateTokenVectors(in:text.startIndex..<text.endIndex) { vector,range in
            if text[range].contains(where: \.isLetter) {
                for i in sum.indices {sum[i] += vector[i]}
                count += 1
            }
            return true
        }
        return count == 0 ? nil : sum.map { $0 / Double(count) }
    }

    private static func normalize(_ vector:[Double],_ mean:[Double]) -> [Double] {
        let centered = zip(vector,mean).map(-)
        let length = max(1e-10,sqrt(centered.reduce(0){ $0 + $1 * $1 }))
        return centered.map { $0 / length }
    }

    func match(_ text:String) -> SkillIntent? {
        guard let vector = Self.vector(text,model,language) else {return nil}
        let query = Self.normalize(vector,mean)
        let scores = anchors.map { zip($0,query).map(*).reduce(0,+) }
        let order = scores.indices.sorted { scores[$0] > scores[$1] }
        let winner = order[0]
        let intent = SkillIntent.all[winner]
        let words = SkillIntent.Terms(text)
        let supported = words.count(intent.objects) > 0
        guard scores[winner] >= (supported ? 0.30 : 0.42),
              scores[winner] - scores[order[1]] >= 0.10 else {return nil}
        // Do not introduce specific products or file formats from the reference.
        if !supported && ["优化 SwiftUI 性能","提取 PDF 内容","修复 CI 检查","截图转 Sketch 设计稿"].contains(intent.title) {return nil}
        return intent
    }
}
