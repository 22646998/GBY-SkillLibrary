import Foundation

struct SidebarPreference: Codable, Equatable {
    var name: String?
    var icon: String?
    // Older profiles have only name and icon. Keep user-created categories
    // visible even on a Mac where none of their skills are installed yet.
    var createdCategory: Bool?
    // Remember an explicit removal across scans, even for built-in categories.
    var deletedCategory: Bool?
}

// An explicit allowlist keeps paths, permissions, caches and sync history on this Mac.
struct PortableSettings: Codable, Equatable {
    var favorites: Set<String>
    var sidebar: [Scope:SidebarPreference]
    var sidebarOrder: SidebarOrder
    var cardOrder: SkillCardOrder
    var annotations: [String:Annotation]
    var prompts: PromptBook

    var isEmpty: Bool {
        favorites.isEmpty && sidebar.isEmpty && sidebarOrder.isEmpty && cardOrder.count == 0
            && annotations.isEmpty && prompts.count == 0
    }

    // Work on a snapshot so the folder and all its assignments are backed up together.
    mutating func removeSkillCategory(_ scope:Scope, skills:[Skill]) -> Int? {
        guard case .category(let origin,let key) = scope,
              origin.categories(in:skills,sidebar:sidebar).contains(key) else {return nil}
        let members = skills.filter { scope.includes($0,favorites:[]) }
        let destination = origin.uncategorizedKey(in:sidebar)
        guard members.isEmpty || key != destination else {return nil}

        sidebar[scope] = SidebarPreference(deletedCategory:true)
        sidebarOrder.remove(scope)
        cardOrder.remove(scope)
        if !members.isEmpty {
            let group = Scope.category(origin,destination)
            var folder = sidebar[group] ?? SidebarPreference()
            if destination != Origin.uncategorized {folder.name = Origin.uncategorized}
            folder.createdCategory = true
            folder.deletedCategory = nil
            sidebar[group] = folder
            for member in members {
                annotations[member.id,default:Annotation()].category = destination
            }
        }
        return members.count
    }

    func saveCategories(to defaults:UserDefaults) throws {
        let sidebarData = try JSONEncoder().encode(sidebar)
        let customData = try JSONEncoder().encode(annotations)
        defaults.set(sidebarData,forKey:"sidebarPreferences")
        defaults.set(customData,forKey:"custom")
        sidebarOrder.save(to:defaults)
        cardOrder.save(to:defaults)
    }

    func apply(to defaults:UserDefaults) throws {
        try saveCategories(to:defaults)
        defaults.set(Array(favorites),forKey:"favorites")
        prompts.save(to:defaults)
    }
}

struct SettingsBackup: Identifiable, Codable, Equatable {
    let version: Int
    let id: UUID
    let device: String
    let date: Date
    let settings: PortableSettings
}

// Decide before SettingsArchive creates a device ID. An interrupted first run stays a first run.
struct LibraryStorage {
    static let setupKey = "setupComplete.v1"
    let needsSetup: Bool
    let destination: URL
    let copyNew: Bool
    let backupRoot: URL

    init(defaults d:UserDefaults, locations:Locations) {
        let fm = FileManager.default
        let old = locations.synologyLibrary
        let root = old.deletingLastPathComponent()
        let local = locations.localStorage
        let previous = ["backupDeviceID","syncFolder","autoCopy","backupSettingsFolder","favorites",
                        "skillAddedDates.v1","custom","personalPrompts.v1","sidebarPreferences"]
            .contains {d.object(forKey:$0) != nil}
        if d.object(forKey:Self.setupKey) == nil {
            if previous {
                // Persist formerly implicit destinations before switching the defaults.
                let existing = fm.fileExists(atPath:old.path)
                let custom = d.string(forKey:"syncFolder") != nil
                if existing && !custom { d.set(old.path,forKey:"syncFolder") }
                if d.object(forKey:"autoCopy") == nil { d.set(existing || custom,forKey:"autoCopy") }
                if d.string(forKey:"backupSettingsFolder") == nil && (existing ||
                    fm.fileExists(atPath:root.appending(path:"Settings").path)) {
                    d.set(root.appending(path:"Settings").path,forKey:"backupSettingsFolder")
                }
            }
            d.set(previous,forKey:Self.setupKey)
        }
        needsSetup = !d.bool(forKey:Self.setupKey)
        destination = d.string(forKey:"syncFolder").map {URL(fileURLWithPath:$0,isDirectory:true)} ?? locations.defaultLibrary
        copyNew = d.bool(forKey:"autoCopy")
        backupRoot = local
        // Only create app-owned local directories. A missing drive must stay disconnected.
        try? fm.createDirectory(at:local,withIntermediateDirectories:true)
        if destination.path == locations.defaultLibrary.path {
            try? fm.createDirectory(at:destination,withIntermediateDirectories:true)
        }
    }
}

struct SettingsArchive {
    let deviceID: UUID
    private(set) var folder: URL
    private static let deviceKey = "backupDeviceID"
    private static let folderKey = "backupSettingsFolder"

    init(defaults:UserDefaults,defaultRoot:URL) {
        if let value=defaults.string(forKey:Self.deviceKey), let id=UUID(uuidString:value) {
            deviceID=id
        } else {
            deviceID=UUID()
            defaults.set(deviceID.uuidString,forKey:Self.deviceKey)
        }
        folder = defaults.string(forKey:Self.folderKey).map { URL(fileURLWithPath:$0,isDirectory:true) }
            ?? defaultRoot.appendingPathComponent("Settings",isDirectory:true)
    }

    // Previewing another device's backups must not change the current write destination.
    func preview(in root:URL) -> Self {
        var result = self
        result.folder = root.lastPathComponent == "Settings" ? root : root.appendingPathComponent("Settings",isDirectory:true)
        return result
    }

    static func select(_ url:URL,in defaults:UserDefaults) -> Self {
        let archive = Self(defaults:defaults,defaultRoot:url).preview(in:url)
        defaults.set(archive.folder.path,forKey:folderKey)
        return archive
    }

    private func file(_ id:UUID) -> URL {
        folder.appendingPathComponent("GBY-\(id.uuidString).json")
    }

    private func read(_ url:URL) throws -> SettingsBackup {
        let info = try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true,
              (info.fileSize ?? 0) <= 32*1024*1024 else {throw CocoaError(.fileReadCorruptFile)}
        let value = try JSONDecoder().decode(SettingsBackup.self,from:Data(contentsOf:url))
        guard value.version == 1, file(value.id).lastPathComponent == url.lastPathComponent else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return value
    }

    func list() throws -> (items:[SettingsBackup],invalid:Int) {
        let fm = FileManager.default
        guard fm.fileExists(atPath:folder.path) else {return ([],0)}
        let files = try fm.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)
        var values=[SettingsBackup](), invalid=0
        for url in files where url.lastPathComponent.hasPrefix("GBY-") && url.pathExtension == "json" {
            if let backup=try? read(url) {values.append(backup)}
            else {invalid += 1}
        }
        return (values.sorted {$0.date > $1.date},invalid)
    }

    func write(_ settings:PortableSettings,device:String) throws -> SettingsBackup {
        let fm=FileManager.default
        if !fm.fileExists(atPath:folder.path) {
            // Never create a missing sync root while the drive is disconnected.
            try fm.createDirectory(at:folder,withIntermediateDirectories:false)
        }
        let url=file(deviceID)
        if fm.fileExists(atPath:url.path) {
            let previous = try read(url)
            if previous.settings == settings {return previous}
        }
        let backup = SettingsBackup(version:1,id:deviceID,device:device,date:Date(),settings:settings)
        let data = try JSONEncoder().encode(backup)
        guard data.count <= 32*1024*1024 else {throw CocoaError(.fileWriteOutOfSpace)}
        try data.write(to:url,options:.atomic)
        return backup
    }

    func restore(_ chosen:SettingsBackup,to defaults:UserDefaults) throws {
        let fresh = try read(file(chosen.id))
        guard fresh == chosen else {throw CocoaError(.fileReadUnknown)}
        try fresh.settings.apply(to:defaults)
    }
}
