import Foundation

// These are search locations, not commands. A plug-in container is only inspected
// at its known package boundaries, never walked like a folder of loose skills.
enum SourceLayout: Equatable, Sendable {
    case skills, cache, extensions, profiles, cowork, agentHub
}

struct ScanRoot: Equatable, Sendable {
    let url: URL
    let layout: SourceLayout
}

private struct AgentSpec {
    let title: String
    let path: String
    let icon: String
    let app: String?
    let command: String?
    let extra: [(String,SourceLayout)]

    init(_ title:String, _ path:String, icon:String = "terminal", app:String? = nil,
         command:String? = nil, extra:[(String,SourceLayout)] = []) {
        self.title = title
        self.path = path
        self.icon = icon
        self.app = app
        self.command = command
        self.extra = extra
    }
}

enum AgentSource: String, CaseIterable, Codable, Sendable {
    case codex, claude, cursor, gemini, opencode, shared
    case deepseek, cowork, copilot, kimi, qwen, trae, traeCN, codebuddy, lingma, qoder, codearts
    case antigravity, windsurf, devin, cline, roo, kilo, kiro, continueDev, pi, openclaw, hermes, astrbot, agentHub

    private var spec: AgentSpec {
        switch self {
        case .codex: .init("Codex",".codex/skills",icon:"command",app:"Codex",command:"codex",
                           extra:[(".codex/plugins/cache",.cache)])
        case .claude: .init("Claude Code",".claude/skills",icon:"bot",command:"claude",
                            extra:[(".claude/plugins/cache",.cache)])
        case .cursor: .init("Cursor",".cursor/skills",icon:"cursor",app:"Cursor",command:"cursor",
                            extra:[(".cursor/plugins/cache",.cache),(".cursor/plugins/local",.extensions)])
        case .gemini: .init("Gemini CLI",".gemini/skills",icon:"sparkles",command:"gemini",
                            extra:[(".gemini/extensions",.extensions)])
        case .opencode: .init("OpenCode",".config/opencode/skills",app:"OpenCode",command:"opencode")
        case .shared: .init("Agents 共享目录",".agents/skills",icon:"network",extra:[(".config/agents/skills",.skills)])
        case .deepseek: .init("DeepSeek Harness",".dsh/skills",icon:"bot",app:"DeepSeek Harness",command:"dsh",
                              extra:[(".dsh/plugins",.extensions),(".dsh/profiles",.profiles)])
        case .cowork: .init("Claude Cowork","Library/Application Support/Claude/local-agent-mode-sessions/skills-plugin",
                            icon:"bot",app:"Claude")
        case .copilot: .init("GitHub Copilot",".copilot/skills",icon:"bot",command:"copilot",
                             extra:[(".copilot/installed-plugins",.cache)])
        case .kimi: .init("Kimi Code",".kimi-code/skills",command:"kimi",extra:[(".kimi/skills",.skills)])
        case .qwen: .init("Qwen Code",".qwen/skills",command:"qwen",extra:[(".qwen/extensions",.extensions)])
        case .trae: .init("TRAE",".trae/skills",app:"Trae",command:"trae")
        case .traeCN: .init("TRAE 国内版",".trae-cn/skills",app:"Trae CN",command:"trae-cn")
        case .codebuddy: .init("CodeBuddy",".codebuddy/skills",app:"CodeBuddy",command:"codebuddy")
        case .lingma: .init("通义灵码",".lingma/skills",app:"Lingma")
        case .qoder: .init("Qoder",".qoder/skills",app:"Qoder",command:"qodercli",extra:[(".qoderwork/skills",.skills)])
        case .codearts: .init("CodeArts Agent",".codeartsdoer/skills")
        case .antigravity: .init("Antigravity",".gemini/config/skills",icon:"sparkles",app:"Antigravity",command:"agy",
                                  extra:[(".gemini/antigravity/skills",.skills),(".gemini/antigravity-cli/skills",.skills),
                                         (".gemini/config/plugins",.extensions)])
        case .windsurf: .init("Windsurf",".codeium/windsurf/skills",app:"Windsurf",command:"windsurf")
        case .devin: .init("Devin CLI",".config/devin/skills",command:"devin")
        case .cline: .init("Cline",".cline/skills",command:"cline")
        case .roo: .init("Roo Code",".roo/skills")
        case .kilo: .init("Kilo Code",".kilo/skills",command:"kilo",extra:[(".kilocode/skills",.skills)])
        case .kiro: .init("Kiro",".kiro/skills",app:"Kiro",command:"kiro-cli")
        case .continueDev: .init("Continue",".continue/skills",command:"cn")
        case .pi: .init("Pi",".pi/agent/skills",command:"pi")
        case .openclaw: .init("OpenClaw",".openclaw/skills",icon:"bot",app:"OpenClaw",command:"openclaw",
                              extra:[(".openclaw/workspace/skills",.skills),(".openclaw/extensions",.extensions)])
        case .hermes: .init("Hermes Agent",".hermes/skills",icon:"bot",command:"hermes")
        case .astrbot: .init("AstrBot",".astrbot/data/skills",icon:"bot")
        case .agentHub: .init("生意管家",".agent-hub/users",icon:"store",app:"生意管家")
        }
    }

    var title: String { spec.title }
    var icon: String { spec.icon }

    private func resolve(_ path:String, in locations:Locations) -> URL {
        if self == .deepseek, locations.home == Locations.local.home,
           let home = ProcessInfo.processInfo.environment["DSH_HOME"], home.hasPrefix("/") {
            return URL(fileURLWithPath:home,isDirectory:true).appending(path:String(path.dropFirst(".dsh/".count)))
        }
        return locations.home.appending(path:path)
    }

    func folder(in locations: Locations) -> URL { resolve(spec.path,in:locations) }

    func source(in locations: Locations) -> ScanSource {
        var roots = spec.extra.map { ScanRoot(url:resolve($0.0,in:locations),layout:$0.1) }
        if self == .deepseek, locations.home == Locations.local.home,
           let override = ProcessInfo.processInfo.environment["DSH_AGENTS_HOME"], override.hasPrefix("/") {
            let url = URL(fileURLWithPath:override,isDirectory:true).appending(path:"skills")
            if !AgentSource.shared.source(in:locations).roots.contains(where:{$0.url.path == url.path}),
               folder(in:locations).path != url.path {
                roots.append(.init(url:url,layout:.skills))
            }
        }
        return ScanSource(agent:self,folder:folder(in:locations),additional:roots)
    }

    // Check common installation locations without starting tools or reading shell profiles.
    func installationDetected(in locations: Locations) -> Bool {
        let fm = FileManager.default
        let home = locations.home
        let local = home.standardizedFileURL.path == Locations.local.home.standardizedFileURL.path
        if let app = spec.app {
            let path = "Applications/\(app).app"
            if (local && fm.fileExists(atPath:"/"+path)) || fm.fileExists(atPath:home.appending(path:path).path) {return true}
        }
        guard let command = spec.command else {return false}
        var paths = [home.appending(path:".local/bin").path, home.appending(path:".npm-global/bin").path]
        if self == .opencode { paths.append(home.appending(path:".opencode/bin").path) }
        if local {
            paths += ["/usr/local/bin","/opt/homebrew/bin"]
            paths += (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator:":")
                .filter { $0.hasPrefix("/") }.map(String.init)
        }
        return Set(paths).contains {fm.isExecutableFile(atPath:$0 + "/" + command)}
    }
}

struct ScanSource: Identifiable, Equatable, Sendable {
    let agent: AgentSource?
    let folder: URL
    var additional: [ScanRoot] = []

    var roots: [ScanRoot] {
        let layout: SourceLayout = switch agent {
        case .cowork: .cowork
        case .agentHub: .agentHub
        default: .skills
        }
        return [ScanRoot(url:folder,layout:layout)] + additional
    }
    var id: String { agent?.rawValue ?? "folder:" + folder.path }
    var title: String { agent?.title ?? folder.lastPathComponent }
    var icon: String { agent?.icon ?? "folder" }
    var pathLabel: String {
        if agent == .cowork {return "Claude 桌面版 · Cowork 插件技能"}
        if agent == .agentHub {return "账号和数字员工的已安装技能 · 只读"}
        let path = (folder.path as NSString).abbreviatingWithTildeInPath
        if additional.contains(where:{$0.layout != .skills}) {return path + " · 含插件技能"}
        return additional.isEmpty ? path : path + " 等 \(roots.count) 个目录"
    }
    var provider: String { agent == .shared ? "Agents" : agent?.title ?? "自定义 · " + title }
}

struct ScanPreferences: Equatable, Sendable {
    private(set) var disabled = Set<String>()
    private(set) var folders = [URL]()

    init() {}
    init(defaults:UserDefaults) {
        disabled = Set(defaults.stringArray(forKey:"disabledSkillSources") ?? [])
        for path in defaults.stringArray(forKey:"customSkillSources") ?? [] where path.hasPrefix("/") {
            let folder = URL(fileURLWithPath:path,isDirectory:true).standardizedFileURL
            if !folders.contains(folder) { folders.append(folder) }
        }
    }

    func save(to defaults:UserDefaults) {
        defaults.set(disabled.sorted(),forKey:"disabledSkillSources")
        defaults.set(folders.map(\.path),forKey:"customSkillSources")
    }

    func sources(in locations:Locations) -> [ScanSource] {
        AgentSource.allCases.map {$0.source(in:locations)}
        + folders.map {ScanSource(agent:nil,folder:$0)}
    }

    func enabled(_ source:ScanSource) -> Bool { !disabled.contains(source.id) }

    mutating func setEnabled(_ value:Bool, for source:ScanSource) {
        if value {disabled.remove(source.id)} else {disabled.insert(source.id)}
    }

    mutating func remove(_ source:ScanSource) {
        guard source.agent == nil else {return}
        folders.removeAll { $0 == source.folder }
        disabled.remove(source.id)
    }

    mutating func add(_ folder:URL, locations:Locations, destination:URL) -> String? {
        let url = canonicalFolder(folder)
        let fm = FileManager.default
        var directory: ObjCBool = false
        guard fm.fileExists(atPath:url.path,isDirectory:&directory),directory.boolValue,
              fm.isReadableFile(atPath:url.path) else {return "无法读取所选目录。"}
        guard !foldersOverlap(url,locations.home) || url.path.hasPrefix(canonicalFolder(locations.home).path + "/") else {
            return "请选择具体的技能文件夹。"
        }
        if foldersOverlap(url,destination) {return "请选择与同步目录分开的技能文件夹。"}
        if sources(in:locations).flatMap(\.roots).map(\.url).contains(where:{foldersOverlap(url,$0)}) {
            return "该目录或其上级、子目录已在扫描范围内。"
        }
        folders.append(url)
        return nil
    }

    func watchRoots(in locations:Locations) -> [URL] {
        var paths = sources(in:locations).filter(enabled).flatMap(\.roots).map(\.url)
        if !disabled.contains(AgentSource.codex.rawValue) {paths.append(locations.system)}
        return paths
    }
}

private func canonicalFolder(_ folder:URL) -> URL {
    URL(fileURLWithPath:folder.resolvingSymlinksInPath().standardizedFileURL.path,isDirectory:true)
}

func foldersOverlap(_ first:URL, _ second:URL) -> Bool {
    let a = canonicalFolder(first).pathComponents
    let b = canonicalFolder(second).pathComponents
    return a.starts(with:b) || b.starts(with:a)
}

struct ScanStatus: Equatable, Sendable {
    enum State: Sendable { case found, installed, missing, inaccessible, disabled }
    var state: State
    var count = 0
    var folders = [URL]()
}

struct SkillInstallation: Equatable, Sendable, Identifiable {
    let sourceID: String
    let title: String
    let file: URL
    // Only personal installations get a deletion boundary. A merged card can
    // also contain a system or plug-in installation, which must stay read-only.
    var personalRoot: URL?
    var libraryCopy: URL?
    var id: String { sourceID + "|" + file.path }
    var path: URL { file.lastPathComponent == "SKILL.md" ? file.deletingLastPathComponent() : file }
}
