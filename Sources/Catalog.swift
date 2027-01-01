import Foundation

enum Origin: String, Codable, CaseIterable, Sendable {
    case mine = "个人技能", system = "系统技能", plugin = "插件技能"

    static let uncategorized = "未分类"

    // A previously renamed group can already be displayed as “未分类”.
    func uncategorizedKey(in sidebar:[Scope:SidebarPreference]) -> String {
        for (scope,preference) in sidebar where preference.name == Self.uncategorized {
            if case .category(self,let key) = scope {return key}
        }
        // The original key may itself have been renamed to a different folder.
        var key = Self.uncategorized
        var suffix = 2
        while let saved = sidebar[.category(self,key)],
              saved.deletedCategory != true && (key != Self.uncategorized || saved.name != nil) {
            key = "\(Self.uncategorized) \(suffix)"
            suffix += 1
        }
        return key
    }

    var categoryOrder: [String] {
        switch self {
        case .mine: ["游戏制作","图标与排版","苹果开发","Sketch","产品与上架","摄影","其他"]
        case .system: ["技能管理","图片生成","开发辅助","Codex 设置","其他"]
        case .plugin: ["Figma","苹果开发","办公文档","文档模板","Google 办公","页面协作","网站制作","音频与视频","桌面宠物","辅助工具"]
        }
    }

    func categories(in skills: [Skill], sidebar:[Scope:SidebarPreference] = [:]) -> [String] {
        var current = Set<String>()
        for skill in skills where skill.origin == self {
            current.insert(skill.category)
            if sidebar[.category(self,skill.automaticCategory)]?.deletedCategory != true {
                current.insert(skill.automaticCategory)
            }
        }
        for (scope,preference) in sidebar where preference.createdCategory == true {
            if case .category(self,let name) = scope {current.insert(name)}
        }
        let standard = categoryOrder.filter(current.contains)
        return standard + current.subtracting(standard).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    func categoryChoices(current:[String],sidebar:[Scope:SidebarPreference]) -> [String] {
        current + categoryOrder.filter { !current.contains($0) && sidebar[.category(self,$0)]?.deletedCategory != true }
    }
}

// A software group is independent of the editable topic on a skill card.
enum SkillSoftware: Hashable, Codable, Sendable {
    case tool(AgentSource), grok

    var name:String {
        switch self {
        case .tool(let tool): tool.title
        case .grok: "Grok"
        }
    }
    var icon:String {
        switch self {
        case .tool(let tool): tool.icon
        case .grok: "sparkles"
        }
    }
    var sections:[Scope] { [.softwareSection(self,.plugin),.softwareSection(self,.system)] }
}

enum Scope: Hashable, Codable {
    case all, favorites, source(Origin), category(Origin, String)
    case software(SkillSoftware), softwareSection(SkillSoftware,Origin)
    case promptShelf, promptCategory(UUID?)

    var isPromptScope: Bool {
        switch self {
        case .promptShelf, .promptCategory: true
        default: false
        }
    }

    var parent: Scope? {
        switch self {
        case .category(let origin, _): .source(origin)
        case .softwareSection(let app,_): .software(app)
        case .promptCategory: .promptShelf
        default: nil
        }
    }

    var isBranch: Bool {
        switch self {
        case .source, .software, .promptShelf: true
        default: false
        }
    }

    var canReorder: Bool {
        switch self {
        case .source, .category, .software, .softwareSection, .promptCategory: true
        case .all, .favorites, .promptShelf: false
        }
    }

    var canReorderSkills: Bool {
        switch self {
        case .favorites, .category, .softwareSection: true
        case .all, .source, .software, .promptShelf, .promptCategory: false
        }
    }

    func accepts(_ skill:Skill) -> Bool {
        guard case .category(let origin,let name) = self else {return false}
        return origin == skill.origin && !name.isEmpty && name != skill.category
    }

    static func sidebarRows(expanded: Set<Scope>, personal:[String], sources:[Scope], shelf: PromptStore,
                            order: SidebarOrder = SidebarOrder()) -> [Scope] {
        var rows: [Scope] = [.all, .favorites, .promptShelf]
        if expanded.contains(.promptShelf) {
            var prompts = shelf.categories.map { Scope.promptCategory($0.id) }
            if shelf.count(in:nil) > 0 { prompts.append(.promptCategory(nil)) }
            rows += order.arrange(prompts)
        }
        for source in order.arrange(sources) {
            rows.append(source)
            guard expanded.contains(source) else {continue}
            switch source {
            case .source(.mine): rows += order.arrange(personal.map { .category(.mine,$0) })
            case .software(let app): rows += order.arrange(app.sections)
            default: break
            }
        }
        return rows
    }

    func includes(_ skill: Skill, favorites: Set<String>) -> Bool {
        switch self {
        case .all: true
        case .favorites: favorites.contains(skill.id)
        case .promptShelf, .promptCategory: false
        case .source(let source): source == skill.origin
        case .software(let app): skill.software == app
        case .softwareSection(let app,let kind): skill.origin == kind && skill.software == app
        case .category(let source, let category): source == skill.origin && skill.category == category
        }
    }
}

// Keep the original scope keys even if a category is renamed or temporarily empty.
struct SidebarOrder: Equatable, Codable {
    private var saved: [Scope] = []
    var isEmpty: Bool {saved.isEmpty}
    private static let key = "sidebarOrder.v1"

    init() {}

    init(defaults: UserDefaults) {
        if let data = defaults.data(forKey:Self.key),
           let value = try? JSONDecoder().decode(Self.self,from:data) {
            self = value
        }
    }

    func save(to defaults:UserDefaults) {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data,forKey:Self.key)
        }
    }

    func arrange(_ items:[Scope]) -> [Scope] {
        var remaining = Set(items)
        let known = saved.filter { remaining.remove($0) != nil }
        return known + items.filter(remaining.contains)
    }

    mutating func remove(_ scope:Scope) {saved.removeAll { $0 == scope }}

    mutating func move(_ item:Scope, relativeTo target:Scope, after:Bool, in rows:[Scope]) {
        guard item.canReorder, target.canReorder, item.parent == target.parent, item != target else {return}
        let peers = rows.filter { $0.canReorder && $0.parent == item.parent }
        guard let from = peers.firstIndex(of:item), let to = peers.firstIndex(of:target),
              from != (after ? to + 1 : to - 1) else {return}
        let prior = Set(saved)
        saved += peers.filter { !prior.contains($0) }
        saved.removeAll { $0 == item }
        if let index = saved.firstIndex(of:target) {
            saved.insert(item,at:after ? index + 1 : index)
        }
    }
}

// Favorites and each category have independent orders. Ignore legacy all/source orders.
struct SkillCardOrder: Codable, Equatable {
    private static let key = "skillCardOrder.v1"
    private var saved: [Scope:[String]] = [:]
    var count: Int {saved.keys.filter(\.canReorderSkills).count}

    mutating func remove(_ scope:Scope) {saved[scope] = nil}

    mutating func removeSkill(_ id:String) {
        for scope in saved.keys {saved[scope]?.removeAll { $0 == id }}
    }

    init(defaults:UserDefaults) {
        if let data = defaults.data(forKey:Self.key),
           let order = try? JSONDecoder().decode(Self.self,from:data) {
            self = order
        }
    }

    func save(to defaults:UserDefaults) {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data,forKey:Self.key)
        }
    }

    func arrange(_ skills:[Skill],in scope:Scope) -> [Skill] {
        switch scope {
        case .all, .source, .software: return skills.sorted(by:Skill.newestFirst)
        default: break
        }
        guard scope.canReorderSkills, let ids = saved[scope] else {return skills}
        var remaining = Dictionary(uniqueKeysWithValues:skills.map { ($0.id,$0) })
        let known = ids.compactMap { remaining.removeValue(forKey:$0) }
        return known + skills.filter { remaining[$0.id] != nil }
    }

    mutating func move(_ id:String,relativeTo target:String,after:Bool,
                       in scope:Scope,visible:[Skill]) -> Bool {
        guard scope.canReorderSkills, id != target,
              let from = visible.firstIndex(where:{$0.id == id}),
              let to = visible.firstIndex(where:{$0.id == target}),
              from != (after ? to + 1 : to - 1) else {return false}
        // Keep temporarily absent skills in place. New arrivals follow the saved items.
        var ids = saved[scope] ?? []
        let known = Set(ids)
        ids += visible.map(\.id).filter { !known.contains($0) }
        ids.removeAll { $0 == id }
        guard let position = ids.firstIndex(of:target) else {return false}
        ids.insert(id,at:after ? position + 1 : position)
        saved[scope] = ids
        return true
    }
}

struct Guide: Codable, Equatable, Sendable {
    var title: String
    var summary: String
    var example = ""
    var keywords = ""
    var number = 0
    var category = ""
    var symbol = "square.stack.3d.up"
    var tip = ""
    var related = [String]()
    var suggestions: [String]?
    var exampleTitles: [String]?
    var artworkFile: String?
}

struct Annotation: Codable, Equatable {
    var title = ""
    var note = ""
    var example = ""
    var category = ""
}

enum InvocationFormat: String, CaseIterable, Sendable {
    case automatic, codex, slash, natural, plain

    var label: String {
        switch self {
        case .automatic: "按技能来源自动选择"
        case .codex: "Codex（$技能名）"
        case .slash: "Claude Code / Cursor（/技能名）"
        case .natural: "自然语言"
        case .plain: "仅复制正文"
        }
    }
}

struct PersonalPrompt: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var title = ""
    var text = ""
    var includeSkill = true

    var isBlank: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

// Stored independently of the editable default example and the source skill folder.
struct PromptBook: Equatable, Codable {
    private static let storageKey = "personalPrompts.v1"
    private var entries: [String: [PersonalPrompt]] = [:]

    init(defaults: UserDefaults) {
        if let data = defaults.data(forKey: Self.storageKey),
           let saved = try? JSONDecoder().decode([String:[PersonalPrompt]].self, from: data) {
            entries = saved
        }
    }

    subscript(_ skillID: String) -> [PersonalPrompt] { entries[skillID] ?? [] }
    var count: Int {entries.values.reduce(0) { $0 + $1.count }}

    mutating func save(_ prompt: PersonalPrompt, for skillID: String, in defaults: UserDefaults) {
        guard !prompt.isBlank else { return }
        var list = self[skillID]
        var value = prompt
        value.title = value.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if let index = list.firstIndex(where: { $0.id == value.id }) {
            list[index] = value
        } else {
            list.insert(value, at: 0)
        }
        store(list, for: skillID, in: defaults)
    }

    mutating func remove(_ id: UUID, for skillID: String, in defaults: UserDefaults) {
        store(self[skillID].filter { $0.id != id }, for: skillID, in: defaults)
    }

    private mutating func store(_ list: [PersonalPrompt], for skillID: String, in defaults: UserDefaults) {
        entries[skillID] = list.isEmpty ? nil : list
        save(to:defaults)
    }

    func save(to defaults:UserDefaults) {
        if let data = try? JSONEncoder().encode(entries) { defaults.set(data, forKey: Self.storageKey) }
    }
}

struct Skill: Equatable, Identifiable, Sendable {
    var id: String
    let name: String
    let origin: Origin
    let provider: String
    let folder: URL
    let original: String
    var guide: Guide
    var state: String
    var inLibrary: Bool
    var note = ""
    var artwork = CardArtwork.generic
    var addedAt: Date?
    // Only the scanned Markdown, never library notes, prompts or adjacent files.
    var skillBody = ""
    var sourceTitle: String?

    static func newestFirst(_ lhs: Skill, _ rhs: Skill) -> Bool {
        guard let left = lhs.addedAt else {return false}
        guard let right = rhs.addedAt else {return true}
        return left == right ? lhs.id < rhs.id : left > right
    }

    static func recent(in skills: [Skill]) -> [Skill] {
        Array(skills.filter { $0.addedAt != nil }.sorted(by:newestFirst).prefix(5))
    }

    var pluginDisplayName: String?
    var singleFile: URL?
    var installations = [SkillInstallation]()
    var software:SkillSoftware? {
        guard origin != .mine else {return nil}
        if origin == .plugin && pluginName == "grok-voice" {return .grok}
        // Old bundled Codex entries can predate installation metadata.
        let source = installations.first.flatMap { AgentSource(rawValue:$0.sourceID) } ?? .codex
        return .tool(source)
    }
    var navigationScope:Scope {
        if let software {return .softwareSection(software,origin)}
        return .category(.mine,category)
    }
    var file: URL { singleFile ?? folder.appendingPathComponent("SKILL.md") }
    var displayPath: URL { singleFile ?? folder }
    // Existing users may already have files in roots first supported in 1.10.
    // Keep those installs out of "new today" and automatic AI requests on upgrade.
    func isImported(from sources:Set<AgentSource>) -> Bool {
        guard let first = installations.first, let agent = AgentSource(rawValue:first.sourceID),
              sources.contains(agent) else {return false}
        switch agent {
        case .codex: return false
        case .claude, .cursor, .gemini, .opencode: return origin == .plugin
        case .shared: return singleFile != nil || !id.hasPrefix("mine:")
        default: return true
        }
    }
    var sourceNames: String {
        var seen = Set<String>()
        return ([provider] + installations.map(\.title)).filter {seen.insert($0).inserted}.joined(separator:" · ")
    }
    var identifier: String {
        // Agent Hub uses the store title as its provider, not a plugin namespace.
        origin == .plugin && software != .tool(.agentHub) ? pluginName + ":" + name : name
    }
    // Keep the editable first example and personal notes independent of the fixed suggestions.
    var examples: [String] { exampleRows.map(\.text) }
    var exampleRows: [(title:String, text:String)] {
        var rows = [(title:String, text:String)]()
        func append(_ raw:String, title:String) {
            var text = raw.trimmingCharacters(in:.whitespacesAndNewlines)
            for prefix in ["$" + identifier, "$" + name] where text.hasPrefix(prefix + " ") {
                text = String(text.dropFirst(prefix.count)).trimmingCharacters(in:.whitespacesAndNewlines)
                break
            }
            guard !text.isEmpty, !rows.contains(where: { $0.text == text }) else { return }
            rows.append((title,text))
        }
        let titles = guide.exampleTitles ?? []
        for (i, text) in ([guide.example] + (guide.suggestions ?? [])).enumerated() where rows.count < 3 {
            append(text,title:i < titles.count ? titles[i] : "")
        }
        if rows.count < 3 {
            for row in Chinese.fallbackExamples(guide.title) where rows.count < 3 {
                append(row.text,title:row.title)
            }
        }
        return rows
    }
    var invocationFormat = InvocationFormat.automatic
    var copyPrefix: String {
        var format = invocationFormat
        if format == .automatic {
            let installed = installations.compactMap { AgentSource(rawValue:$0.sourceID) }.filter { $0 != .shared }
            let agent = installed.first ?? AgentSource.allCases.first { $0.title == provider }
            switch agent {
            case .claude, .cursor: format = .slash
            case .codex, .shared, nil: format = .codex
            default: format = .natural
            }
        }
        switch format {
        case .codex: return "$" + identifier
        case .slash: return "/" + (origin == .plugin && installations.first?.sourceID == "claude" ? identifier : name)
        case .natural: return "请使用「\(name)」技能，"
        case .automatic, .plain: return ""
        }
    }

    func copyText(for prompt:PersonalPrompt) -> String {
        let prefix = copyPrefix
        guard prompt.includeSkill, !prefix.isEmpty else { return prompt.text }
        var text = prompt.text
        for old in ["$" + identifier, "$" + name, "/" + identifier, "/" + name, "请使用「\(name)」技能，"] {
            guard text == old || text.hasPrefix(old + " ") || (old.hasSuffix("，") && text.hasPrefix(old)) else {continue}
            if old == prefix {return text}
            text = String(text.dropFirst(old.count)).trimmingCharacters(in:.whitespaces)
            break
        }
        if prefix.hasPrefix("$") && text.contains(prefix) {return text}
        return prefix + (text.isEmpty || prefix.hasSuffix("，") ? "" : " ") + text
    }
    func copyText(for example:String) -> String {
        copyText(for:PersonalPrompt(text:example))
    }
    var exampleToCopy: String { copyText(for:examples[0]) }
    var pluginName: String { provider.components(separatedBy: " · ").first ?? provider }
    private(set) var manualCategory = ""
    var category: String {manualCategory.isEmpty ? automaticCategory : manualCategory}
    var automaticCategory: String {
        switch origin {
        case .mine:
            return guide.category.isEmpty ? "其他" : guide.category
        case .system:
            switch name {
            case "skill-creator", "skill-installer": return "技能管理"
            case "imagegen": return "图片生成"
            case "openai-docs", "review-agent": return "开发辅助"
            case "create-statusline", "match-settings-to-the-task": return "Codex 设置"
            default: return guide.category.isEmpty ? "其他" : guide.category
            }
        case .plugin:
            // Group by the stable provider name, without the installed version.
            switch pluginName {
            case "figma": return "Figma"
            case "build-ios-apps": return "苹果开发"
            case "documents", "pdf", "spreadsheets", "presentations": return "办公文档"
            case "openai-templates", "template-creator": return "文档模板"
            case "google-drive": return "Google 办公"
            case "pages": return "页面协作"
            case "sites": return "网站制作"
            case "audiogen", "video-tool": return "音频与视频"
            case "work-pets": return "桌面宠物"
            case "plugin-management", "plan", "visualize": return "辅助工具"
            default:
                if !guide.category.isEmpty && guide.category != "其他" { return guide.category }
                return pluginName.isEmpty ? "其他" : pluginName
            }
        }
    }

    func applying(_ edit: Annotation?, sidebar:[Scope:SidebarPreference] = [:]) -> Skill {
        var result = self
        if let edit {
            if !edit.title.isEmpty {result.guide.title = edit.title}
            if !edit.example.isEmpty && edit.example != guide.example {
                result.guide.example = edit.example
                result.guide.exampleTitles = ["自定义用法"] + (guide.exampleTitles ?? []).dropFirst()
            }
            result.manualCategory = edit.category
            result.note = edit.note
        }
        // Also cover newly installed skills and assignments restored from another Mac.
        if sidebar[.category(origin,result.category)]?.deletedCategory == true {
            result.manualCategory = origin.uncategorizedKey(in:sidebar)
        }
        return result
    }
}

struct SkillChanges {
    let added: Int
    let removed: Int
    let updated: Int
    init(before:[Skill],after:[Skill]) {
        let old = Dictionary(uniqueKeysWithValues:before.map { ($0.id,$0) })
        added = after.filter { old[$0.id] == nil }.count
        removed = before.count - (after.count - added)
        updated = after.filter { row in
            guard let previous = old[row.id] else {return false}
            return previous.original != row.original || previous.name != row.name ||
                previous.guide.title != row.guide.title || previous.provider != row.provider ||
                previous.displayPath != row.displayPath || previous.installations != row.installations
        }.count
    }
    var message:String {
        let total = added + removed + updated
        if total == 0 {return "已刷新，无变化"}
        if added == total {return "新增 \(added) 个技能"}
        if removed == total {return "移除 \(removed) 个技能"}
        return "更新 \(total) 个技能"
    }
}

enum Search {
    static func normalize(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }
    static func matching(_ raw: String, in items: [Skill], browsing scope: Scope = .all,
                         favorites: Set<String> = [], prompts: PromptBook? = nil,
                         aliases: (Skill) -> [String] = { _ in [] }) -> [Skill] {
        guard !scope.isPromptScope else { return [] }
        let q = normalize(raw)
        // The sidebar limits browsing only. A search always ranks the full skill catalog.
        if q.isEmpty {
            return scope == .all ? items : items.filter { scope.includes($0, favorites:favorites) }
        }
        let intents: [(String, [Int])] = [
            ("截图转设计稿",[30]), ("设计稿转代码",[31]), ("游戏地图",[10,5,1]), ("游戏动画",[13,1]),
            ("游戏图标",[14,12]), ("app图标",[15,16,17]), ("动态图标",[33]), ("3d图标",[16]),
            ("做图标",[17,33,16,15]), ("画图标",[17,33,16,15]), ("做游戏",[4,9,3,10,14]),
            ("上架",[32]), ("卡顿",[19]), ("快捷指令",[28,27]), ("swiftui",[21,20])
        ]
        let ordered = intents.first(where: { q.contains($0.0) })?.1 ?? []
        let words = raw.lowercased().split(whereSeparator: \.isWhitespace).map { normalize(String($0)) }.filter { !$0.isEmpty }
        let n = Int(q.trimmingCharacters(in: CharacterSet(charactersIn:"第项号个")))
        if let n, n>0, let exact = items.first(where:{$0.guide.number == n}) {return [exact]}
        let scored = items.enumerated().compactMap { (idx, row) -> (Int,Int,Skill)? in
            let g = row.guide
            let custom = prompts?[row.id].flatMap { [$0.title, $0.text] } ?? []
            let usage = (g.suggestions ?? []) + (g.exampleTitles ?? [])
            let fields = ([row.name, g.title, g.keywords, row.note, g.summary, row.sourceNames, row.category, g.example, row.identifier, row.original, row.pluginDisplayName ?? ""] + usage + custom + aliases(row)).map(normalize)
            var score = 0
            if fields[0] == q || fields[1] == q || (g.number > 0 && n == g.number) {
                score = 500
            } else if let p = ordered.firstIndex(of: g.number), g.number > 0 {
                score = 380 - p
            } else if let p = fields.firstIndex(where: { $0.contains(q) }) {
                score = 300 - p
            } else if words.count > 1 && words.allSatisfy({ w in fields.contains { $0.contains(w) } }) {
                score = 200
            } else if q.count >= 4 && q.count <= 60 && q.contains(where: { !$0.isASCII }) {
                let pairs = zip(q, q.dropFirst()).map { String([$0, $1]) }.filter { $0.contains(where: { !$0.isASCII }) }
                let count = pairs.filter { pair in fields.prefix(5).contains { $0.contains(pair) } }.count
                if count > 0 && count * 3 >= pairs.count { score = 10 + count }
            }
            return score > 0 ? (score, idx, row) : nil
        }.sorted { $0.0 == $1.0 ? $0.1 < $1.1 : $0.0 > $1.0 }
        let direct = (scored.first?.0 ?? 0) >= 200
        return scored.filter{ !direct || $0.0 >= 200 }.map { $0.2 }
    }
}

// Only metadata is read. No script, hook, or instruction from a skill is evaluated.
struct Header: Sendable {
    var fields = [String:String]()
    var closedFrontmatter = false
    var intro = ""
    var body = ""
    init(_ source: String) {
        let lines = source.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy:"\n")
        var front = lines.first?.trimmingCharacters(in:.whitespacesAndNewlines) == "---"
        if !front {
            body = source
        } else if let end = lines.indices.dropFirst().first(where: { lines[$0].trimmingCharacters(in:.whitespaces) == "---" }) {
            closedFrontmatter = true
            body = lines.dropFirst(end + 1).joined(separator:"\n")
        }
        var multi: String?
        for (index,line) in lines.enumerated() where index > 0 || !front {
            let s = line.trimmingCharacters(in:.whitespacesAndNewlines)
            if front {
                if s == "---" { front = false; continue }
                if let m = multi, line.first?.isWhitespace == true {
                    if !s.isEmpty { fields[m,default:""] += " " + s }
                    continue
                }
                multi = nil
                guard let split = s.firstIndex(of:":") else { continue }
                let k = String(s[..<split])
                if !["name","description","description_zh","display_name","display_name_zh","version","alias"].contains(k) { continue }
                if line.first?.isWhitespace == true && ["name","description","alias"].contains(k) { continue }
                let value = s[s.index(after:split)...].trimmingCharacters(in:.whitespaces)
                if ["|",">","|-",">-","|+",">+",""].contains(value) { multi = k; fields[k] = "" }
                else { fields[k] = value.trimmingCharacters(in:CharacterSet(charactersIn:"\"'")) }
            } else if !s.isEmpty && !s.hasPrefix("#") && !s.hasPrefix("---") {
                intro = s; break
            }
        }
    }
    func get(_ key:String) -> String? {
        guard let v = fields[key]?.trimmingCharacters(in:.whitespacesAndNewlines), !v.isEmpty else { return nil }
        return v
    }
}

struct Locations: Sendable {
    let home: URL
    var codex: URL { home.appendingPathComponent(".codex/skills") }
    var agents: URL { home.appendingPathComponent(".agents/skills") }
    var system: URL { codex.appendingPathComponent(".system") }
    var plugins: URL { home.appendingPathComponent(".codex/plugins/cache") }
    var localStorage: URL { home.appending(path:"Library/Application Support/com.gby.skilllibrary",directoryHint:.isDirectory) }
    var defaultLibrary: URL { localStorage.appending(path:"Skills",directoryHint:.isDirectory) }
    var synologyLibrary: URL { home.appendingPathComponent("SynologyDrive/技能库/技能库",isDirectory:true) }
    var personal: [URL] { [codex,agents] }
    static let local = Locations(home: FileManager.default.homeDirectoryForCurrentUser)
}

struct Report: Sendable {
    var skills = [Skill]()
    var messages = [String]()
    var copied = [String]()
    var pending = false
    var hasFolder = false
    var statuses = [String:ScanStatus]()
    var aliases = [String:String]()
}

actor LibraryScanner {
    let locations: Locations
    let guide: [String:Guide]
    private let fm = FileManager.default
    private var previous = [String: (String, Date)]()
    private var cached = [URL:(Date, Int, Header)]()
    private var sameFiles = [String:String]()
    init(locations: Locations, guide: [String:Guide]) { self.locations = locations; self.guide = guide }

    private func dirs(_ url: URL) -> [URL] {
        ((try? fm.contentsOfDirectory(at:url,includingPropertiesForKeys:[.isDirectoryKey], options:[.skipsHiddenFiles])) ?? [])
            .filter { $0.hasDirectoryPath || directory($0) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }
    private func directory(_ u: URL) -> Bool {
        var flag: ObjCBool = false
        return fm.fileExists(atPath:u.path,isDirectory:&flag) && flag.boolValue
    }
    private func read(_ dir: URL, singleFile: URL? = nil) -> Header? {
        let file = singleFile ?? dir.appendingPathComponent("SKILL.md")
        guard let info = try? file.resourceValues(forKeys:[.contentModificationDateKey,.fileSizeKey,.isRegularFileKey]),
              info.isRegularFile == true, let updated = info.contentModificationDate, let bytes = info.fileSize, bytes > 0 else {return nil}
        if let old = cached[file], old.0 == updated && old.1 == bytes { return old.2 }
        guard let h = try? FileHandle(forReadingFrom:file) else {return nil}
        defer { try? h.close() }
        guard let data = try? h.read(upToCount: 65536) else {return nil}
        let parsed = Header(String(decoding:data,as:UTF8.self))
        cached[file] = (updated,bytes,parsed)
        return parsed
    }
    private func entry(_ folder:URL, origin:Origin, provider:String, key:String, state:String, archived:Bool = false, singleFile:URL? = nil, agentHub:Bool = false) -> Skill? {
        guard let meta = read(folder,singleFile:singleFile) else { return nil }
        let fallback = singleFile?.deletingPathExtension().lastPathComponent ?? folder.lastPathComponent
        let name = meta.get("name") ?? fallback
        let main = meta.get("description_zh") ?? meta.get("description") ?? meta.intro
        let storeName = agentHub ? (agentHubTitle(in:folder) ?? meta.get("alias")) : nil
        let alias = meta.get("display_name_zh") ?? storeName ?? meta.get("display_name") ?? name
        var g = guide[name] ?? guide[fallback] ?? Guide(title:alias,summary:main.isEmpty ? "打开 SKILL.md 查看说明。" : String(main.prefix(380)))
        if let title = meta.get("display_name_zh") ?? storeName { g.title = title }
        if let summary = meta.get("description_zh") { g.summary = String(summary.prefix(380)) }
        if origin != .mine { g.number = 0 }
        if g.example.isEmpty && !g.summary.isEmpty {
            g.example = "我想使用「\(g.title)」。请给我一个具体例子，并说明需要提供哪些材料。"
        }
        return Skill(id:key,name:name,origin:origin,provider:provider,folder:folder,original:main,
                     guide:g,state:state,inLibrary:archived,
                     skillBody:meta.body,sourceTitle:alias,singleFile:singleFile)
    }

    // Compare directory metadata while an installer may still be writing files.
    private func snapshot(_ dir: URL) throws -> String {
        let props: Set<URLResourceKey> = [.isSymbolicLinkKey,.isRegularFileKey,.isDirectoryKey,.fileSizeKey,.contentModificationDateKey]
        var lines = [String]()
        var failure: Error?
        guard let it = fm.enumerator(at:dir,includingPropertiesForKeys:Array(props),options:[],errorHandler:{_,err in failure=err;return false}) else { throw CocoaError(.fileReadUnknown) }
        while let url = it.nextObject() as? URL {
            let attr = try url.resourceValues(forKeys:props)
            let relative = String(url.path.dropFirst(dir.path.count))
            if attr.isSymbolicLink == true {
                let link = try fm.destinationOfSymbolicLink(atPath:url.path)
                guard !link.hasPrefix("/"), url.resolvingSymlinksInPath().path.hasPrefix(dir.path + "/") else { throw CopyIssue.link }
                lines.append(relative + " -> " + link)
            } else if attr.isRegularFile == true {
                let stamp = (attr.contentModificationDate?.timeIntervalSince1970 ?? 0)
                lines.append("\(relative)\t\(attr.fileSize ?? 0)\t\(stamp)")
            } else if attr.isDirectory != true { throw CopyIssue.special }
        }
        if let failure { throw failure }
        return lines.sorted().joined(separator:"\n")
    }
    enum CopyIssue: LocalizedError {
        case link, special, changed
        var errorDescription: String? {
            switch self {
            case .link: "包含指向外部的链接，已跳过"
            case .special: "包含特殊文件，已跳过"
            case .changed: "安装文件还在变化，将稍后重试"
            }
        }
    }
    private func publish(_ source:URL, to target:URL, signature:String) throws {
        let tmp = target.deletingLastPathComponent().appendingPathComponent(".gby-\(UUID().uuidString)")
        defer { try? fm.removeItem(at:tmp) }
        try fm.copyItem(at:source,to:tmp)
        guard try snapshot(source) == signature, read(tmp) != nil, fm.contentsEqual(atPath:source.path,andPath:tmp.path) else {
            throw CopyIssue.changed
        }
        // Same-volume, atomic and exclusive. A concurrently created destination always wins.
        guard renamex_np(tmp.path,target.path,UInt32(RENAME_EXCL)) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue:errno) ?? .EIO)
        }
    }
    func scan(destination:URL, copyNew: Bool, now:Date = Date(), knownDates:[String:Date]? = nil,
              preferences:ScanPreferences = .init(), aliases:[String:String] = [:], forceReload:Bool = false,
              importingSources:Set<AgentSource> = []) -> Report {
        // Synced edits can preserve both byte count and modification time.
        if forceReload {
            cached.removeAll(keepingCapacity:true)
            sameFiles.removeAll(keepingCapacity:true)
        }
        var report = Report()
        let sources = preferences.sources(in:locations)
        let archive = destination.resolvingSymlinksInPath().standardizedFileURL
        let reserved = sources.flatMap(\.roots).map(\.url) + [locations.home.appendingPathComponent(".codex/plugins")]
        let safe = !reserved.contains { foldersOverlap(archive,$0) }
        for source in sources {
            report.statuses[source.id] = status(for:source,enabled:preferences.enabled(source))
        }
        let codexEnabled = !preferences.disabled.contains(AgentSource.codex.rawValue)
        report.hasFolder = directory(archive) && safe
        if !safe { report.messages.append("请将同步目录与技能扫描目录分开。") }
        else if !report.hasFolder {
            if copyNew || destination != locations.defaultLibrary {report.messages.append("找不到同步目录。请检查连接或在设置中另选文件夹。")}
        }
        else if !fm.isReadableFile(atPath:archive.path) {report.messages.append("没有读取技能库的权限。");report.hasFolder=false}
        var active = Set<String>()
        var seen = Set<String>()
        var seenPaths = Set<String>()
        var mine = [Skill]()
        // Only Codex and Agents participate in automatic copying.
        for kind in [AgentSource.codex,.shared] where !preferences.disabled.contains(kind.rawValue) {
            let location = kind.folder(in:locations)
            for path in dirs(location) {
                let src = path.resolvingSymlinksInPath().standardizedFileURL
                let key = path.lastPathComponent, target = archive.appendingPathComponent(key)
                let provider = kind == .codex ? "Codex" : "Agents"
                let install = SkillInstallation(sourceID:kind.rawValue,title:provider,file:path.appendingPathComponent("SKILL.md"),
                                                personalRoot:location)
                if seenPaths.contains(src.path), let first = mine.firstIndex(where:{$0.folder.path == src.path}) {
                    var duplicate = install
                    if mine[first].origin != .mine {duplicate.personalRoot = nil}
                    mine[first].installations.append(duplicate)
                    seen.insert(key)
                    continue
                }
                let originKey = "mine:" + (seen.contains(key) ? provider + "/" : "") + key
                // Keep the old ID for favorites, notes and dates. The link remains
                // where the tool installed it; plugin files are never synced or trashed.
                if let plugin = linkedGrokPlugin(src), var item = entry(src,origin:.plugin,provider:plugin,
                    key:originKey,state:"插件技能 · 只读") {
                    item.pluginDisplayName = "Grok Voice"
                    item.installations = [.init(sourceID:install.sourceID,title:install.title,file:install.file)]
                    seenPaths.insert(src.path)
                    seen.insert(key)
                    mine.append(item)
                    continue
                }
                guard var item = entry(src,origin:.mine,provider:provider,key:originKey,state:"仅在本机") else {continue}
                item.installations = [install]
                seenPaths.insert(src.path)
                seen.insert(key)
                if src.path == target.path && report.hasFolder {
                    item.state = "已关联技能库"; item.inLibrary = true
                } else if report.hasFolder && !src.path.hasPrefix(archive.path+"/") {
                    do {
                        let link = try? fm.destinationOfSymbolicLink(atPath:target.path)
                        guard link == nil else { throw CopyIssue.link }
                        let exists = fm.fileExists(atPath:target.path)
                        if exists {
                            let a = try snapshot(src)
                            let b = try snapshot(target)
                            let pair = src.path + "|" + target.path
                            let check = a + "|" + b
                            if sameFiles[pair] == check || fm.contentsEqual(atPath:src.path,andPath:target.path) {
                                sameFiles[pair] = check; item.state = "已复制到技能库"; item.inLibrary = true
                            } else {
                                item.state = "同名不同内容"
                                report.messages.append("\(key) 存在不同版本，保留两边，未覆盖。")
                            }
                        } else if copyNew {
                            guard locations.personal.contains(where:{src.deletingLastPathComponent().path == $0.resolvingSymlinksInPath().path}) && !src.lastPathComponent.hasPrefix(".") else {throw CopyIssue.link}
                            let signature = try snapshot(src)
                            let track = src.path + "|" + target.path
                            active.insert(track)
                            if let old = previous[track],old.0 == signature,now.timeIntervalSince(old.1) >= 3 {
                                try publish(src,to:target,signature:signature)
                                item.state = "已复制到技能库"; item.inLibrary = true
                                report.copied.append(key)
                                active.remove(track)
                            } else {
                                if previous[track]?.0 != signature { previous[track]=(signature,now) }
                                item.state = "等待安装完成";report.pending = true
                            }
                        }
                    } catch {
                        item.state = "未同步"
                        report.messages.append("\(key) · \(error.localizedDescription)")
                    }
                } else if src.path.hasPrefix(archive.path+"/") && report.hasFolder {
                    item.state = "已关联技能库"; item.inLibrary = true
                }
                if item.inLibrary {
                    item.installations[0].libraryCopy = src.path.hasPrefix(archive.path + "/") ? src : target
                }
                mine.append(item)
            }
        }
        previous = previous.filter { active.contains($0.key) }
        if report.hasFolder {
            for path in dirs(archive) where !seen.contains(path.lastPathComponent) && !seenPaths.contains(path.resolvingSymlinksInPath().path) {
                if var item = entry(path,origin:.mine,provider:"技能库",key:"mine:"+path.lastPathComponent,state:"仅在技能库",archived:true) {
                    item.installations = [SkillInstallation(sourceID:"archive",title:item.provider,file:item.file,personalRoot:archive)]
                    mine.append(item)
                }
            }
        }
        var candidates = mine
        if codexEnabled {candidates += codexPackages()}
        for source in sources where source.agent != .codex {
            guard let status = report.statuses[source.id], status.state == .found else {continue}
            candidates += readOnlySkills(in:source,folders:status.folders)
        }
        merge(candidates,previousAliases:aliases,knownDates:knownDates,into:&report)
        for skill in report.skills {
            for id in Set(skill.installations.map(\.sourceID)) {
                report.statuses[id]?.count += 1
            }
        }
        let personal = report.skills.filter { $0.origin == .mine }.sorted { a,b in
            let i = a.guide.number == 0 ? Int.max : a.guide.number, j = b.guide.number == 0 ? Int.max : b.guide.number
            return i == j ? a.name.localizedStandardCompare(b.name) == .orderedAscending : i < j
        }
        report.skills = personal + report.skills.filter { $0.origin != .mine }
        // Seed existing skills once from their folders. Subsequent scans use
        // the stable skill ID so edits and plugin upgrades keep the original date.
        for index in report.skills.indices {
            let skill = report.skills[index]
            if let known = knownDates?[skill.id] {
                report.skills[index].addedAt = known
            } else if knownDates != nil && !skill.isImported(from:importingSources) {
                report.skills[index].addedAt = now
            } else {
                let info = try? skill.displayPath.resourceValues(forKeys:[.addedToDirectoryDateKey,.creationDateKey])
                report.skills[index].addedAt = min(info?.addedToDirectoryDate ?? info?.creationDate ?? now, now)
            }
        }
        if cached.count > report.skills.count * 2 + 100 { cached.removeAll() }
        return report
    }

    private struct PluginManifest: Decodable {
        struct Interface: Decodable { let displayName: String? }
        let interface: Interface?
        let name: String?
    }

    private func linkedGrokPlugin(_ folder:URL) -> String? {
        let skills = folder.deletingLastPathComponent()
        let bundle = skills.deletingLastPathComponent()
        guard skills.lastPathComponent == "skills", bundle.lastPathComponent == "grok-voice" else {return nil}
        for manifest in [".cursor-plugin/plugin.json",".codex-plugin/plugin.json",".claude-plugin/plugin.json"] {
            guard let data = metadataBytes(bundle.appending(path:manifest)),
                  let info = try? JSONDecoder().decode(PluginManifest.self,from:data),
                  info.name == "grok-voice" else {continue}
            return info.name
        }
        return nil
    }

    private func pluginTitle(in version:URL, fallback:String) -> String {
        let file = version.appending(path:".codex-plugin/plugin.json")
        guard let info = try? file.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey]),
              info.isRegularFile == true, let size = info.fileSize, size <= 1024 * 1024,
              let data = try? Data(contentsOf:file),
              let manifest = try? JSONDecoder().decode(PluginManifest.self,from:data) else {return fallback}
        for value in [manifest.interface?.displayName,manifest.name] {
            if let name = value?.trimmingCharacters(in:.whitespacesAndNewlines), !name.isEmpty {
                return name
            }
        }
        return fallback
    }

    private func codexPackages() -> [Skill] {
        var result = [Skill]()
        for path in dirs(locations.system) {
            if let item = entry(path,origin:.system,provider:"Codex",key:"system:"+path.lastPathComponent,state:"系统自带 · 只读") { result.append(item) }
        }
        // Prefer the current remote package to older local copies of the same plug-in.
        var plugins = [String:Skill]()
        let priority = ["openai-curated-remote","openai-primary-runtime","openai-bundled","openai-curated"]
        let stores = dirs(locations.plugins).sorted { (priority.firstIndex(of:$0.lastPathComponent) ?? 99) < (priority.firstIndex(of:$1.lastPathComponent) ?? 99) }
        var titles = [String:String]()
        for store in stores {
            for plugin in dirs(store) {
                let latest = plugin.appendingPathComponent("latest").resolvingSymlinksInPath()
                guard let version = directory(latest.appendingPathComponent("skills")) ? latest : dirs(plugin).last(where:{directory($0.appendingPathComponent("skills"))}) else {continue}
                let id = plugin.lastPathComponent
                let provider = id + " · " + version.lastPathComponent
                if titles[id] == nil {titles[id] = pluginTitle(in:version,fallback:id)}
                for path in dirs(version.appendingPathComponent("skills")) {
                    let k = "plugin:"+plugin.lastPathComponent+"/"+path.lastPathComponent
                    guard plugins[k] == nil, var item = entry(path,origin:.plugin,provider:provider,key:k,state:"插件缓存 · 只读") else {continue}
                    item.pluginDisplayName = titles[id]
                    plugins[k] = item
                }
            }
        }
        result += plugins.values.sorted { $0.id < $1.id }
        for index in result.indices {
            result[index].installations = [SkillInstallation(sourceID:AgentSource.codex.rawValue,
                                                            title:"Codex",file:result[index].file)]
        }
        return result
    }

    private func status(for source:ScanSource, enabled:Bool) -> ScanStatus {
        guard enabled else {return ScanStatus(state:.disabled)}
        let present = source.roots.map(\.url).filter(directory)
        if !present.isEmpty {
            let readable = present.filter {fm.isReadableFile(atPath:$0.path)}
            return ScanStatus(state:readable.isEmpty ? .inaccessible : .found,folders:readable)
        }
        return ScanStatus(state:source.agent?.installationDetected(in:locations) == true ? .installed : .missing)
    }

    private struct SkillPackage {
        let folder: URL
        let key: String
        var plugin: String? = nil
        var builtins = Set<String>()
        var worker = false
    }

    private func metadataBytes(_ file:URL) -> Data? {
        guard let info = try? file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]),
              info.isRegularFile == true, info.isSymbolicLink == false, let size = info.fileSize,
              size <= 256 * 1024 else {return nil}
        return try? Data(contentsOf:file)
    }

    private func agentHubTitle(in folder:URL) -> String? {
        struct StoreEntry: Decodable {let skillName:String}
        guard let data = metadataBytes(folder.appending(path:".version.json")),
              let entry = try? JSONDecoder().decode(StoreEntry.self,from:data) else {return nil}
        let title = entry.skillName.trimmingCharacters(in:.whitespacesAndNewlines)
        return title.isEmpty || title.count > 256 ? nil : title
    }

    private func realDirectory(_ url:URL) -> Bool {
        guard let info = try? url.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey]) else {return false}
        return info.isDirectory == true && info.isSymbolicLink == false
    }

    // Only inspect the immediate packages of a known store. Don't crawl sessions,
    // plugin code, dependency trees or the contents of untrusted directory links.
    private func pluginPackages(_ root:ScanRoot, source:ScanSource) -> [SkillPackage] {
        var packages = [SkillPackage]()
        func children(_ url:URL) -> [URL] {
            dirs(url).filter { child in
                child.lastPathComponent != "node_modules" &&
                (try? child.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink) == false
            }
        }
        func collect(_ package:URL, _ name:String, key:String) {
            let folder = package.appending(path:"skills")
            guard directory(folder) else {return}
            packages.append(.init(folder:folder,key:"package:\(source.id)/\(key)",plugin:name))
        }
        switch root.layout {
        case .skills: break
        case .agentHub:
            guard realDirectory(root.url) else {return []}
            for account in children(root.url) {
                let key = "package:\(source.id)/\(account.lastPathComponent)"
                let folder = account.appending(path:"skills")
                if realDirectory(folder) {
                    let stamp = metadataBytes(folder.appending(path:".builtin-skills-sync-stamp")) ?? Data()
                    let names = String(decoding:stamp,as:UTF8.self).split(whereSeparator:\.isNewline).map(String.init)
                    packages.append(.init(folder:folder,key:key + "/skills",plugin:source.title,builtins:Set(names)))
                }
                let workers = account.appending(path:"digital-workers")
                guard realDirectory(workers) else {continue}
                for worker in children(workers) {
                    let skills = worker.appending(path:"skills")
                    guard realDirectory(skills) else {continue}
                    packages.append(.init(folder:skills,key:key + "/workers/" + worker.lastPathComponent,
                                          plugin:source.title,worker:true))
                }
            }
        case .extensions:
            for plugin in children(root.url) {
                let name = plugin.lastPathComponent
                collect(plugin,name,key:"local/\(name)")
            }
        case .cache:
            for store in children(root.url) {
                for plugin in children(store) {
                    let name = plugin.lastPathComponent
                    // Prefer a direct install or an explicit latest link. Otherwise
                    // choose the most recent version that actually contains skills.
                    let latest = plugin.appending(path:"latest").resolvingSymlinksInPath()
                    let version:URL
                    if directory(plugin.appending(path:"skills")) {version = plugin}
                    else if latest.deletingLastPathComponent().path == plugin.resolvingSymlinksInPath().path,
                            directory(latest.appending(path:"skills")) {version = latest}
                    else if let newest = children(plugin).last(where:{directory($0.appending(path:"skills"))}) {
                        version = newest
                    } else {continue}
                    collect(version,name,key:"cache/\(store.lastPathComponent)/\(name)")
                }
            }
        case .cowork:
            // Cowork isolates accounts and workspaces beneath skills-plugin.
            for account in children(root.url) {
                for workspace in children(account) {
                    collect(workspace,source.title,key:"\(account.lastPathComponent)/\(workspace.lastPathComponent)")
                }
            }
        case .profiles:
            // DeepSeek Harness installs plugins per profile. Ignore the shared
            // profiles/node_modules fallback and nested/transitive dependencies.
            for profile in children(root.url) {
                let modules = profile.appending(path:"node_modules")
                guard (try? modules.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink) == false else {continue}
                for candidate in children(modules) {
                    let scoped = candidate.lastPathComponent.hasPrefix("@")
                    for package in scoped ? children(candidate) : [candidate] {
                        let name = (scoped ? candidate.lastPathComponent + "/" : "") + package.lastPathComponent
                        collect(package,name,key:"profile/\(profile.lastPathComponent)/\(name)")
                    }
                }
            }
        }
        return packages
    }

    private func readOnlySkills(in source:ScanSource, folders:[URL]) -> [Skill] {
        var found = [Skill]()
        for root in source.roots where folders.contains(root.url) {
            if root.layout != .skills {
                for package in pluginPackages(root,source:source) {
                    found += skills(in:package,source:source)
                }
                continue
            }
            let primary = root.url == source.folder
            let key = primary ? source.id : "\(source.id):\(root.url.deletingLastPathComponent().lastPathComponent)"
            let package = SkillPackage(folder:root.url,key:"external:" + key)
            // Personal .agents/skills bundles already went through the original
            // copy pipeline. Standalone files and all new roots are scan-only here.
            if source.agent != .shared || !primary {
                found += skills(in:package,source:source)
            }
            let project = source.agent == nil && root.url.lastPathComponent == "skills"
                && [".dsh",".agents"].contains(root.url.deletingLastPathComponent().lastPathComponent)
            if source.agent == .deepseek || source.agent == .shared || source.agent == .opencode || project {
                found += standaloneSkills(in:root.url,source:source,key:key)
            }
        }
        return found
    }

    private func skills(in package:SkillPackage, source:ScanSource) -> [Skill] {
        var found = [Skill]()
        let root = package.folder
        let agentHub = source.agent == .agentHub
        let maxDepth = agentHub || source.agent == .deepseek || source.agent == .claude || source.agent == .gemini ? 1 : 6
        // A child URL may be canonicalized by FileManager (e.g. /var becomes
        // /private/var). Derive IDs from traversed names, never absolute depth.
        func visit(_ folder:URL, relative:[String]) {
            let manifest = folder.appendingPathComponent("SKILL.md")
            if agentHub && !relative.isEmpty && !realDirectory(folder) {return}
            if (!agentHub || !relative.isEmpty) && fm.fileExists(atPath:manifest.path) {
                if agentHub && (try? manifest.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink) != false {return}
                let plugin = package.plugin
                if source.agent == .deepseek && !validSkill(folder) {return}
                let builtin = package.builtins.contains(folder.lastPathComponent)
                let origin:Origin = builtin ? .system : (plugin == nil ? .mine : .plugin)
                let state = builtin ? "系统自带 · 只读" : (plugin == nil ? "仅在本机" : "插件技能 · 只读")
                if var item = entry(folder,origin:origin,
                                    provider:plugin ?? source.provider,key:package.key + "/" + relative.joined(separator:"/"),
                                    state:state,agentHub:agentHub) {
                    item.pluginDisplayName = package.worker ? "数字员工" : plugin
                    item.installations = [.init(sourceID:source.id,title:source.provider,file:manifest,
                                                personalRoot:plugin == nil ? root : nil)]
                    found.append(item)
                }
                return
            }
            guard relative.count < maxDepth else {return}
            if !relative.isEmpty, (try? folder.resourceValues(forKeys:[.isSymbolicLinkKey]))?.isSymbolicLink != false {return}
            for child in dirs(folder) where !["node_modules","vendor","DerivedData"].contains(child.lastPathComponent) {
                visit(child,relative:relative + [child.lastPathComponent])
            }
        }
        visit(root,relative:[])
        return found
    }

    private func validSkill(_ root:URL, file:URL? = nil) -> Bool {
        guard let header = read(root,singleFile:file), header.closedFrontmatter,
              let name = header.get("name"), header.get("description") != nil else {return false}
        return name.wholeMatch(of:/[a-z0-9]+(?:-[a-z0-9]+)*/) != nil
    }

    private func standaloneSkills(in root:URL, source:ScanSource, key:String) -> [Skill] {
        guard let files = try? fm.contentsOfDirectory(at:root,includingPropertiesForKeys:[.isRegularFileKey],
                                                      options:.skipsHiddenFiles) else {return []}
        var found = [Skill]()
        for file in files.sorted(by:{$0.path < $1.path}) where file.pathExtension == "md" && file.lastPathComponent != "SKILL.md" {
            guard source.agent == .opencode || validSkill(root,file:file) else {continue}
            if var item = entry(root,origin:.mine,provider:source.provider,key:"markdown:\(key)/\(file.lastPathComponent)",
                                state:"仅在本机",singleFile:file) {
                item.installations = [.init(sourceID:source.id,title:source.provider,file:file,personalRoot:root)]
                found.append(item)
            }
        }
        return found
    }

    // Store timestamps and Finder metadata can differ between worker copies.
    // Still compare every script and supporting file, not just the manifest.
    private func equalAgentHubPackages(_ left:URL, _ right:URL) -> Bool {
        guard let a = try? fm.contentsOfDirectory(atPath:left.path),
              let b = try? fm.contentsOfDirectory(atPath:right.path) else {return false}
        let ignored = [".version.json",".DS_Store"]
        let names = Set(a).subtracting(ignored)
        return names == Set(b).subtracting(ignored) && names.allSatisfy {
            fm.contentsEqual(atPath:left.appending(path:$0).path,andPath:right.appending(path:$0).path)
        }
    }

    // Match links by their targets. For separate copies compare the whole package,
    // so different scripts or supporting files cannot disappear behind one name.
    private func merge(_ items:[Skill], previousAliases:[String:String], knownDates:[String:Date]?, into report:inout Report) {
        var byFile = [String:Int]()
        var byName = [String:[Int]]()
        var groupedIDs = [[String]]()
        for item in items {
            let path = item.file.resolvingSymlinksInPath().standardizedFileURL.path
            let matched = byFile[path] ?? byName[item.name]?.first { index in
                let existing = report.skills[index]
                guard existing.original == item.original, (existing.singleFile == nil) == (item.singleFile == nil),
                      existing.installations.first?.sourceID != item.installations.first?.sourceID ||
                        (existing.origin == item.origin && existing.provider == item.provider) else {return false}
                if existing.installations.first?.sourceID == AgentSource.agentHub.rawValue,
                   item.installations.first?.sourceID == AgentSource.agentHub.rawValue {
                    return equalAgentHubPackages(existing.folder,item.folder)
                }
                return fm.contentsEqual(atPath:existing.displayPath.resolvingSymlinksInPath().path,
                                        andPath:item.displayPath.resolvingSymlinksInPath().path)
            }
            if let index = matched {
                report.skills[index].installations.append(contentsOf:item.installations)
                groupedIDs[index].append(item.id)
                byFile[path] = index
            } else {
                byFile[path] = report.skills.count
                byName[item.name,default:[]].append(report.skills.count)
                groupedIDs.append([item.id])
                report.skills.append(item)
            }
        }
        // Keep the same favorites, notes and first-seen date if one copy disappears.
        let current = Set(items.map(\.id))
        var used = Set<String>()
        for (i,ids) in groupedIDs.enumerated() {
            // An auto-detected root may already have been a custom folder.
            var key = ids.first {knownDates?[$0] != nil} ?? ids[0]
            if let previous = ids.compactMap({previousAliases[$0]}).first(where:{
                !used.contains($0) && (!current.contains($0) || ids.contains($0))
            }) {
                key = previous
            }
            used.insert(key)
            report.skills[i].id = key
            if ids.count > 1 || key != ids[0] {
                for id in ids {report.aliases[id] = key}
            }
        }
    }
}
