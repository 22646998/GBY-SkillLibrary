import Foundation
import NaturalLanguage
import Translation

/// Local extraction only. The prompt is treated as text and is never executed.
enum PromptTitle {
    static func suggest(_ input: String) async -> String {
        let excerpt = String(input.prefix(3200))
        if #available(macOS 26.0, *), !Chinese.containsHan(excerpt),
           NLLanguageRecognizer.dominantLanguage(for:excerpt) == .english,
           await LanguageAvailability().status(from: Translator.from, to: Translator.to) == .installed,
           !Task.isCancelled {
            let session = TranslationSession(installedSource:Translator.from, target:Translator.to)
            if let result = try? await session.translate(String(excerpt.prefix(600))).targetText,
               Chinese.containsHan(result) {
                return extract(result)
            }
        }
        return extract(excerpt)
    }

    private static let actions = [
        "生成","设计","制作","画出","绘制","创建","撰写","写出","写一","画一","做一","编写","改写","润色",
        "翻译","总结","整理","归纳","概括","提取","提炼","分析","识别","检查","审查","优化","修复","实现",
        "开发","构建","搭建","规划","策划","推荐","对比","压缩","去除","替换","转换","转成","做成","改成","还原"
    ]
    private static let results = [
        "海报","插画","头像","图标","壁纸","封面","照片","效果图","场景","模型","视频","动画","文案","文章",
        "脚本","报告","纪要","方案","计划","简历","邮件","表格","代码","界面","网页","应用","教程","标题","故事"
    ]

    static func extract(_ input: String) -> String {
        let sample = String(input.prefix(3200))
        let clauses = sample.components(separatedBy:CharacterSet(charactersIn:"，。；！？、：,:;!?\r\n"))
        var best = ""
        var bestScore = Int.min
        for part in clauses.prefix(48) {
            let line = part.trimmingCharacters(in:.whitespacesAndNewlines.union(CharacterSet(charactersIn:"#*-•> ")))
            guard !line.isEmpty else {continue}
            let action = actions.contains { line.contains($0) }
            let goal = results.contains { line.contains($0) }
            let generic = line.range(of:#"^(你是|你现在是|你将扮演|作为|扮演|角色|背景要求|注意事项|输出格式|要求|请勿|不要|禁止|保持|保留|参考|根据|使用|You are\b|Act as\b)"#, options:[.regularExpression,.caseInsensitive]) != nil
            let score = (action ? 6 : 0) + (goal ? 3 : 0) + (line.count >= 4 ? 2 : 0)
                - (generic ? 5 : 0) - (line.count > 60 ? 2 : 0)
            if score > bestScore {best = line; bestScore = score}
        }
        if best.isEmpty {best = sample.trimmingCharacters(in:.whitespacesAndNewlines)}
        let clean = best
            .replacingOccurrences(of:"应用程序",with:"应用")
            .replacingOccurrences(of:#"^(?:(?:请你|请|帮我|帮忙|麻烦你|麻烦|给我|为我|我想要|我想|我需要|你需要|请用|能否|可以|希望你|请使用|\$[\w:-]+)\s*)+"#,with:"",options:.regularExpression)
            .replacingOccurrences(of:#"^为(.{1,12})(?:创建|制作|设计|生成)(?:一个|一张|一款|一枚)(.+)$"#,with:"$1$2",options:.regularExpression)
            .replacingOccurrences(of:#"^(生成|设计|制作|绘制|创建|撰写|写|画|做|编写|策划|开发|构建|搭建)\s*(一[个张份只篇套幅枚段条款封部本组种座]|[0-9]+[个张份篇条])\s*"#,with:"$1",options:.regularExpression)
            .replacingOccurrences(of:#"^(?:把|将)?(?:以下|下面|这段|这篇|下列|所给的)(?:的)?(?:内容|文本|文字|文章|资料|文案)(?=翻译|总结|改写|整理|润色|转换)"#,with:"",options:.regularExpression)
            .replacingOccurrences(of:#"^写(?:关于|介绍)"#,with:"撰写",options:.regularExpression)
            .replacingOccurrences(of:#"\s+"#,with:" ",options:.regularExpression)
            .trimmingCharacters(in:.whitespacesAndNewlines)
        return concise(clean.isEmpty ? best : clean)
    }

    private static func concise(_ input: String) -> String {
        var line = input
        let limit = Chinese.containsHan(line) ? 18 : 42
        guard line.count > limit else {return line}
        if Chinese.containsHan(line) {
            line = line.replacingOccurrences(of:#"^(生成|绘制|创建|制作|撰写)"#,with:"",options:.regularExpression)
                .replacingOccurrences(of:"风格的",with:"")
                .replacingOccurrences(of:"色系",with:"色")
            if line.count <= limit {return line}
        }
        let tagger = NLTagger(tagSchemes:[.lexicalClass])
        tagger.string = line
        var words: [String] = []
        tagger.enumerateTags(in:line.startIndex..<line.endIndex,unit:.word,scheme:.lexicalClass,
                             options:[.omitWhitespace,.omitPunctuation,.joinNames]) { tag, range in
            if tag == .noun || tag == .adjective || tag == .verb || tag == .otherWord || tag == nil {
                let word = String(line[range])
                if !["进行","需要","能够","一个","使用","可以","非常","适合","具有","采用"].contains(word) {
                    words.append(word)
                }
            }
            return true
        }
        let space = Chinese.containsHan(line) ? "" : " "
        // Retain the requested action and the object at the end of a long brief.
        if let first = words.first, words.count >= 3 {
            var tail = ""
            for word in words.dropFirst().reversed() {
                let next = tail.isEmpty ? word : word + space + tail
                guard first.count + space.count + next.count <= limit else {break}
                tail = next
            }
            if !tail.isEmpty {return first + space + tail}
        }
        return String(line.prefix(limit-1)) + "…"
    }
}
