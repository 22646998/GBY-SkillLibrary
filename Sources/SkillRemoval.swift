import Foundation

enum SkillRemovalError: LocalizedError {
    case protectedPath, changed, failed(String), incomplete

    var errorDescription: String? {
        switch self {
        case .protectedPath: "无法安全删除这个位置。请在访达中检查技能目录。"
        case .changed: "技能文件或来源已变更。请刷新后重新确认要删除的位置。"
        case .failed(let path): "未能移到废纸篓，请检查文件权限和同步状态。\n\(path)"
        case .incomplete: "部分文件未能还原。请检查废纸篓和原目录，再刷新技能库。"
        }
    }
}

struct SkillRemoval: Equatable, Sendable {
    enum Kind: String, Sendable {
        case folder = "文件夹", file = "文件", link = "链接"
    }

    struct Item: Equatable, Identifiable, Sendable {
        let url: URL
        let source: String
        let inLibrary: Bool
        var id: String {url.path}
        var kind: Kind {stamp.kind}
        var isLink: Bool {kind == .link}
        fileprivate let stamp: Stamp
        fileprivate let manifest: Stamp?
    }

    // lstat identifies the directory entry itself, including a link whose
    // destination is shared with other tools. Never follow that link to trash it.
    fileprivate struct Stamp: Equatable, Sendable {
        let device: dev_t
        let inode: ino_t
        let seconds: Int
        let nanos: Int
        let kind: Kind

        init(_ url:URL) throws {
            var info = stat()
            guard lstat(url.path,&info) == 0 else {throw SkillRemovalError.changed}
            device = info.st_dev
            inode = info.st_ino
            seconds = info.st_mtimespec.tv_sec
            nanos = info.st_mtimespec.tv_nsec
            switch info.st_mode & S_IFMT {
            case S_IFDIR: kind = .folder
            case S_IFREG: kind = .file
            case S_IFLNK: kind = .link
            default: throw SkillRemovalError.protectedPath
            }
        }
    }

    let items: [Item]
    let synced: Bool

    fileprivate init(skill:Skill, locations:Locations, archive:URL?, sources:[ScanSource]) throws {
        let roots = sources.flatMap(\.roots)
        let protected = ([locations.system,locations.home.appending(path:".codex/plugins")] +
                         roots.filter { $0.layout != .skills }.map(\.url)).map { $0.resolvingSymlinksInPath() }
        let boundaries = (roots.map(\.url) + [archive].compactMap {$0}).map { $0.resolvingSymlinksInPath() }
        var targets = [Item]()

        func include(_ url:URL, under root:URL, source:String, library:Bool) throws {
            // Resolve ancestors but preserve the last component, without a trailing slash.
            let parent = url.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
            let path = parent.appendingPathComponent(url.lastPathComponent,isDirectory:false)
            let base = root.resolvingSymlinksInPath().standardizedFileURL.pathComponents
            let parts = path.pathComponents
            guard parts.starts(with:base), parts.count > base.count,
                  !parts.dropFirst(base.count).contains(where:{$0.hasPrefix(".")}),
                  !protected.contains(where:{parts.starts(with:$0.pathComponents)}),
                  !boundaries.contains(where:{$0.pathComponents.starts(with:parts)})
            else {throw SkillRemovalError.protectedPath}
            if targets.contains(where:{$0.id == path.path}) {return}
            let stamp = try Stamp(path)
            let manifest = stamp.kind == .folder ? try Stamp(path.appendingPathComponent("SKILL.md")) : nil
            targets.append(Item(url:path,source:source,inLibrary:library,stamp:stamp,manifest:manifest))
        }

        for installation in skill.installations {
            guard let root = installation.personalRoot else {continue}
            // A manually scanned project root may itself contain SKILL.md.
            // In that case only the manifest belongs to us, never the whole project.
            let path = installation.path.path == root.path ? installation.file : installation.path
            try include(path,under:root,source:installation.title,library:installation.sourceID == "archive")
            guard let archive else {continue}
            // The scanner verifies identical copies. A same-named but different
            // archive folder must not be inferred from the skill's name.
            if let copy = installation.libraryCopy {
                try include(copy,under:archive,source:"技能库",library:true)
            } else if installation.sourceID != "archive",
                      (try? FileManager.default.destinationOfSymbolicLink(atPath:path.path)) != nil {
                let original = path.resolvingSymlinksInPath().standardizedFileURL
                if original.pathComponents.starts(with:archive.pathComponents) {
                    try include(original,under:archive,source:"技能库",library:true)
                }
            }
        }
        guard !targets.isEmpty else {throw SkillRemovalError.protectedPath}
        guard !targets.contains(where: { item in
            targets.contains { $0.id != item.id && $0.url.pathComponents.starts(with:item.url.pathComponents) }
        }) else {throw SkillRemovalError.protectedPath}
        // Remove links first so that we never send a broken link to Finder.
        items = targets.filter(\.isLink) + targets.filter { !$0.isLink }
        synced = targets.contains(where:\.inLibrary) && archive?.path != locations.defaultLibrary.resolvingSymlinksInPath().path
    }

    private static func trash(_ url:URL) throws -> URL {
        var moved: NSURL?
        try FileManager.default.trashItem(at:url,resultingItemURL:&moved)
        guard let moved else {throw SkillRemovalError.incomplete}
        return moved as URL
    }

    func moveToTrash(using move:(URL) throws -> URL = SkillRemoval.trash) throws {
        var moved = [(original:URL,trash:URL)]()
        for item in items {
            do {
                guard try Stamp(item.url) == item.stamp else {throw SkillRemovalError.changed}
                if let manifest = item.manifest {
                    guard try Stamp(item.url.appendingPathComponent("SKILL.md")) == manifest else {
                        throw SkillRemovalError.changed
                    }
                }
                moved.append((item.url,try move(item.url)))
            } catch {
                var failed = false
                for pair in moved.reversed() {
                    do {try FileManager.default.moveItem(at:pair.trash,to:pair.original)}
                    catch {failed = true}
                }
                if failed {throw SkillRemovalError.incomplete}
                throw error as? SkillRemovalError ?? .failed(item.url.path)
            }
        }
    }
}

extension LibraryScanner {
    // Use the scanner actor for both confirmation and execution. Automatic
    // copying cannot publish a new copy halfway through the operation.
    func removalPlan(for skill:Skill, destination:URL, preferences:ScanPreferences) throws -> SkillRemoval {
        guard skill.origin == .mine else {throw SkillRemovalError.protectedPath}
        let result = scan(destination:destination,copyNew:false,preferences:preferences,forceReload:true)
        guard let current = result.skills.first(where:{
            $0.origin == .mine && $0.name == skill.name && $0.installations == skill.installations &&
            $0.original == skill.original && $0.skillBody == skill.skillBody
        }) else {throw SkillRemovalError.changed}
        return try SkillRemoval(skill:current,locations:locations,
            archive:result.hasFolder ? destination.resolvingSymlinksInPath().standardizedFileURL : nil,
            sources:preferences.sources(in:locations))
    }

    func trashSkill(_ skill:Skill, confirmed:SkillRemoval, destination:URL, preferences:ScanPreferences) throws {
        let current = try removalPlan(for:skill,destination:destination,preferences:preferences)
        guard current == confirmed else {throw SkillRemovalError.changed}
        try current.moveToTrash()
    }
}
