import AppKit
import Observation
import SwiftUI

extension Scope {
    var label: String {
        switch self {
        case .all: "全部技能"
        case .favorites: "我的收藏"
        case .promptShelf: "提示词"
        case .promptCategory: "提示词分类"
        case .source(let item): item.rawValue
        case .software(let app): app.name
        case .softwareSection(_,let kind): kind.rawValue
        case .category(_,let name): name
        }
    }
}

extension Skill {
    func reveal() { NSWorkspace.shared.activateFileViewerSelecting([file]) }
}

enum Panel: Identifiable {
    case edit(Skill), original(Skill), deleteSkill(Skill)
    case rename(Scope), newSkillCategory(Origin)
    case prompt(Skill, PersonalPrompt?)
    case editCategory(PromptCategory?)
    var id: String {
        switch self {
        case .rename: "renameSidebar"
        case .newSkillCategory(let origin): "newSkillCategory:" + origin.rawValue
        case .edit(let s): "edit" + s.id
        case .editCategory(let item): "category:" + (item?.id.uuidString ?? "new")
        case .original(let s): "original" + s.id
        case .deleteSkill(let s): "deleteSkill:" + s.id
        case .prompt(let skill,let item): "prompt:" + skill.id + ":" + (item?.id.uuidString ?? "new")
        }
    }
}

// Keep unsaved edits and pending image data together while the list is hidden.
@MainActor @Observable
final class PromptDraft {
    let isNew: Bool
    let initial: LibraryPrompt
    var item: LibraryPrompt
    var isPaused = false
    var media = [UUID:Data]()
    var loading = false
    var message = ""

    // Keep the previous title on screen during the debounce. Only item is saved,
    // so an immediate save still generates a title from the latest text.
    private var pendingTitle: String?
    var bodyText: String {
        get { item.text }
        set {
            if let title = item.generatedTitle {pendingTitle = title}
            item.text = newValue
            if !item.canSave {pendingTitle = nil}
        }
    }
    var titleText: String {
        get { item.title.isEmpty ? item.generatedTitle ?? pendingTitle ?? "" : item.title }
        set {
            pendingTitle = nil
            item.generatedTitle = nil
            item.title = newValue
        }
    }

    init(existing: LibraryPrompt?, categoryID: UUID?) {
        isNew = existing == nil
        initial = existing ?? LibraryPrompt(categoryID:categoryID)
        item = initial
    }
}

@MainActor @Observable
final class Library {
    var revealCategory:Scope?
    private(set) var subcategories: [Origin:[String]] = [:]
    private(set) var skills = [Skill]()
    private(set) var filtered = [Skill]()
    private(set) var recentSkills = [Skill]()
    private static let datesKey = "skillAddedDates.v1"
    @ObservationIgnored private var knownDates: [String:Date]?
    private(set) var counts = [Scope:Int]()
    var scope: Scope? = .source(.mine) {
        didSet {
            selection = nil
            selectedPrompt = nil
            if scope != oldValue {
                if !query.isEmpty { query = "" }
                updateList()
            }
        }
    }
    var selection: String?
    var query = "" {didSet{ if oldValue != query { updateList() } }}
    var panel: Panel?
    var pendingReview:AIReviewPlan?
    var preferencePage = PreferencePage.general
    let updates: AppUpdates
    var editingModelSettings = false
    var updateBlocker: String? {
        if promptDraft != nil || writingPrompt || panel != nil || pendingReview != nil || editingModelSettings {
            return "请先保存或结束当前编辑，再点「立即更新」。"
        }
        if busy || recognition.processing || preparingLanguages || needsSetup {
            return "正在处理任务，请完成后再更新。"
        }
        return nil
    }
    var active: Skill? {
        guard newPromptDraft == nil, !isPromptMode, let selection else {return nil}
        return filtered.first { $0.id == selection }
    }
    var isPromptMode: Bool {scope?.isPromptScope == true}
    var isSearching: Bool {
        isPromptMode ? !query.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty : !Search.normalize(query).isEmpty
    }
    var promptCategoryID: UUID? {
        if case .promptCategory(let id) = scope {return id}
        return nil
    }
    var promptHeading: String { displayName(for:isPromptMode ? scope ?? .promptShelf : .promptShelf) }
    private(set) var sidebarPreferences: [Scope:SidebarPreference]
    private(set) var sidebarOrder: SidebarOrder
    @ObservationIgnored private var cardOrder: SkillCardOrder
    private(set) var settingsArchive: SettingsArchive
    private(set) var settingsBackups = [SettingsBackup]()
    private(set) var backupProblem: String?
    private(set) var backupNotice: String?
    @ObservationIgnored private var retryBackup = false
    private(set) var shelf: PromptStore
    private(set) var promptResults = [LibraryPrompt]()
    var selectedPrompt: UUID?
    var currentPrompt: LibraryPrompt? {
        if let draft = newPromptDraft {return draft.item.canSave ? draft.item : nil}
        guard isPromptMode, let selectedPrompt else {return nil}
        return promptResults.first { $0.id == selectedPrompt }
    }
    var deletingPrompt: LibraryPrompt?
    var deletingCategory: PromptCategory?
    var deletingSkillCategory: Scope?
    var shelfError: String?
    private(set) var promptDraft: PromptDraft?
    var visibleDraft: PromptDraft? {promptDraft?.isPaused == true ? nil : promptDraft}
    var newPromptDraft: PromptDraft? {visibleDraft?.isNew == true ? visibleDraft : nil}
    private(set) var writingPrompt = false
    var canBeginPrompt: Bool { !needsSetup && panel == nil && promptDraft == nil && !writingPrompt }
    var favorites: Set<String>
    var annotations: [String:Annotation]
    private(set) var prompts: PromptBook
    var messages = [String]()
    var lastScan: Date?
    var folderOK = false
    var busy = false
    private(set) var refreshingSkills = false
    private(set) var refreshSequence = 0
    var pending = false
    var preparingLanguages = false
    var installedTranslation = false
    var transError = ""
    private(set) var refreshNotice: (message:String, symbol:String)?
    @ObservationIgnored private var noticeTask: Task<Void,Never>?
    @ObservationIgnored private var beforeRefresh = [Skill]()
    private(set) var feedback: (message:String, symbol:String)?
    var history: [String]
    var destination: URL
    var autoCopy: Bool {didSet{defaults.set(autoCopy,forKey:"autoCopy"); requestScan()}}
    var onlineIcons: Bool {
        didSet {
            defaults.set(onlineIcons,forKey:"onlineIcons")
            matchNewIcons()
        }
    }
    @ObservationIgnored private let iconLookup = ThiingsLookup()
    @ObservationIgnored private var iconSubjects = [String:ThiingsMatcher.Subject]()
    @ObservationIgnored private var iconChoices = [String:ThiingsMatcher.Choices]()
    @ObservationIgnored private var extraIcons = [String:CardArtwork]()
    @ObservationIgnored private var iconTask: Task<Void,Never>?
    @ObservationIgnored private var retryIcons = Date.distantFuture
    var lastStatus: String {
        if !messages.isEmpty {return "\(messages.count) 项提醒"}
        if pending {return "等待安装完成"}
        return autoCopy ? "自动同步已开启" : "仅更新列表"
    }

    private let defaults: UserDefaults
    let locations: Locations
    var needsSetup: Bool
    var invocationFormat: InvocationFormat {
        didSet {
            defaults.set(invocationFormat.rawValue,forKey:"invocationFormat")
            rebuild()
        }
    }
    private let scanner: LibraryScanner
    private(set) var scanPreferences: ScanPreferences
    private(set) var sourceStatus = [String:ScanStatus]()
    @ObservationIgnored private var sourceAliases: [String:String]
    var scanSources: [ScanSource] {scanPreferences.sources(in:locations)}
    private let dictionary: [String:Guide]
    let recognition: AIRecognition
    private let translator = Translator()
    private var cache: [String:LocalTranslation]
    @ObservationIgnored private var base = [Skill]()
    @ObservationIgnored private var started = false
    @ObservationIgnored private var needsScan = false
    @ObservationIgnored private var translationRunning = false
    @ObservationIgnored private var checkedLanguage = false
    @ObservationIgnored private var recheckLanguage = false
    @ObservationIgnored private var clearTask: Task<Void,Never>?
    @ObservationIgnored private var watchers = [DispatchSourceFileSystemObject]()
    @ObservationIgnored private var delayed: Task<Void,Never>?
    @ObservationIgnored private var settle: Task<Void,Never>?
    init(defaults d: UserDefaults = .standard, promptFolder: URL? = nil, locations: Locations = .local) {
        defaults = d
        self.locations = locations
        updates = AppUpdates(defaults:d)
        recognition = AIRecognition(defaults:d)
        let storage = LibraryStorage(defaults:d,locations:locations)
        needsSetup = storage.needsSetup
        invocationFormat = d.string(forKey:"invocationFormat").flatMap(InvocationFormat.init) ?? .automatic
        knownDates = d.dictionary(forKey:Self.datesKey) as? [String:Date]
        sidebarOrder = SidebarOrder(defaults:d)
        cardOrder = SkillCardOrder(defaults:d)
        settingsArchive = SettingsArchive(defaults:d,defaultRoot:storage.backupRoot)
        onlineIcons = !CardArtwork.cards.isEmpty && d.bool(forKey:"onlineIcons")
        sidebarPreferences = d.data(forKey:"sidebarPreferences").flatMap {
            try? JSONDecoder().decode([Scope:SidebarPreference].self,from:$0)
        } ?? [:]
        shelf = PromptStore(folder:promptFolder ?? locations.localStorage.appending(path:"Prompts",directoryHint:.isDirectory))
        prompts = PromptBook(defaults: d)
        let dictionary = Bundle.main.url(forResource:"Guide",withExtension:"json")
            .flatMap {try? Data(contentsOf:$0)}.flatMap {try? JSONDecoder().decode([String:Guide].self,from:$0)} ?? [:]
        self.dictionary = dictionary
        scanner = LibraryScanner(locations:locations,guide:dictionary)
        scanPreferences = ScanPreferences(defaults:d)
        sourceAliases = d.dictionary(forKey:"skillSourceAliases") as? [String:String] ?? [:]
        favorites = Set(d.stringArray(forKey:"favorites") ?? [])
        history = d.stringArray(forKey:"syncHistory") ?? []
        annotations = d.data(forKey:"custom").flatMap {try? JSONDecoder().decode([String:Annotation].self,from:$0)} ?? [:]
        cache = d.data(forKey:"translations").flatMap {try? JSONDecoder().decode([String:LocalTranslation].self,from:$0)} ?? [:]
        destination = storage.destination
        autoCopy = storage.copyNew
        if storage.needsSetup { scope = .all }
    }

    func finishSetup(archive:SettingsArchive, restoring chosen:SettingsBackup?) throws {
        guard needsSetup else {return}
        let fm = FileManager.default
        let folder = archive.folder
        let parent = folder.deletingLastPathComponent()
        guard fm.fileExists(atPath:parent.path),
              (try? fm.destinationOfSymbolicLink(atPath:folder.path)) == nil else {
            throw CocoaError(.fileWriteNoPermission)
        }
        if !fm.fileExists(atPath:folder.path) {
            try fm.createDirectory(at:folder,withIntermediateDirectories:false)
        }
        guard try folder.resourceValues(forKeys:[.isDirectoryKey]).isDirectory == true,
              fm.isWritableFile(atPath:folder.path) else {throw CocoaError(.fileWriteNoPermission)}
        if let chosen {try archive.restore(chosen,to:defaults)}
        settingsArchive = .select(folder,in:defaults)
        if let chosen { applyProfile(chosen) }
        scope = .all
        defaults.set(true,forKey:LibraryStorage.setupKey)
        needsSetup = false
        Task {await updates.checkIfDue()}
        if chosen != nil {backupSettings()}
    }

    func start(showPrompts: Bool = false) {
        guard !started else {return}
        started=true
        if !portableSettings.isEmpty {backupSettings()}
        if showPrompts { scope = .promptShelf }
        watch()
        Task { [weak self] in
            while let updates = self?.updates {
                if self?.needsSetup == false {await updates.checkIfDue()}
                do {try await Task.sleep(for:.seconds(900))} catch {return}
            }
        }
        Task { [weak self] in
            await self?.refresh()
            while !Task.isCancelled {
                try? await Task.sleep(for:.seconds(20),tolerance:.seconds(2))
                guard let self else {return}
                await self.refresh()
            }
        }
    }
    private func watch() {
        watchers.forEach { $0.cancel() }
        watchers.removeAll()
        let roots = locations
        for url in scanPreferences.watchRoots(in:roots) + [destination] {
            let fd = open(url.path,O_EVTONLY)
            guard fd >= 0 else {continue}
            let watcher = DispatchSource.makeFileSystemObjectSource(fileDescriptor:fd,eventMask:[.write,.rename,.delete],queue:.main)
            watcher.setEventHandler { [weak self] in
                Task { @MainActor in
                    self?.delayed?.cancel()
                    self?.delayed = Task { @MainActor [weak self] in
                        do { try await Task.sleep(for:.milliseconds(750)) } catch {return}
                        await self?.refresh()
                    }
                }
            }
            watcher.setCancelHandler{ close(fd) }
            watcher.resume()
            watchers.append(watcher)
        }
    }
    func refreshSkills() {
        guard !refreshingSkills else {return}
        refreshingSkills = true
        refreshSequence += 1
        beforeRefresh = base
        noticeTask?.cancel()
        refreshNotice = ("正在刷新…","arrow.clockwise")
        requestScan()
    }

    func requestScan(){ Task {await refresh()} }
    func refresh() async {
        guard updates.phase != .restarting else {return}
        if busy {needsScan=true;return}
        busy=true
        defer {busy=false; if needsScan {needsScan=false;requestScan()} }
        // A click during a background scan belongs to the next pass, not the one in flight.
        let manual = refreshingSkills
        let url = destination
        let options = scanPreferences
        let copying = autoCopy
        let result = await scanner.scan(destination:url,copyNew:copying,knownDates:knownDates,
                                        preferences:options,aliases:sourceAliases,forceReload:manual,
                                        importingSources:recognition.sourcesToImport)
        guard url == destination, options == scanPreferences, copying == autoCopy else {needsScan=true;return}
        recognition.recordSourceUpgrade(result.skills,knownDates:knownDates)
        if sourceStatus != result.statuses {sourceStatus = result.statuses}
        if sourceAliases != result.aliases {
            sourceAliases = result.aliases
            defaults.set(sourceAliases,forKey:"skillSourceAliases")
        }
        if base != result.skills {
            base = result.skills
            var dates = knownDates ?? [:]
            for item in base {dates[item.id] = item.addedAt}
            if dates != knownDates {
                knownDates = dates
                defaults.set(dates,forKey:Self.datesKey)
            }
            updateRecognition()
        } else if onlineIcons && Date() >= retryIcons {
            matchNewIcons()
        }
        if lastScan == nil, scope == .source(.mine), counts[.source(.mine)] == nil, !skills.isEmpty {
            scope = .all
        }
        if messages != result.messages {messages = result.messages}
        pending = result.pending
        if result.pending {
            settle?.cancel()
            settle = Task { [weak self] in
                do {try await Task.sleep(for:.seconds(3.3))} catch {return}
                await self?.refresh()
            }
        }
        folderOK = result.hasFolder
        lastScan = Date()
        if retryBackup {backupSettings()}
        if !result.copied.isEmpty {
            let stamp = Date().formatted(date:.abbreviated,time:.shortened)
            history = Array((result.copied.map{ stamp+"  ·  "+$0 } + history).prefix(40))
            defaults.set(history,forKey:"syncHistory")
        }
        checkTranslation()
        if manual {
            refreshingSkills = false
            let changes = SkillChanges(before:beforeRefresh,after:base)
            beforeRefresh = []
            if sourceStatus.values.contains(where: { $0.state == .inaccessible }) {
                refreshNotice = ("部分来源不可读","exclamationmark.triangle.fill")
            } else if !messages.isEmpty {
                refreshNotice = ("\(messages.count) 项同步提醒","exclamationmark.triangle.fill")
            } else if pending {
                refreshNotice = ("等待安装完成","clock")
            } else {
                refreshNotice = (changes.message,"checkmark.circle.fill")
            }
            noticeTask = Task { [weak self] in
                do {try await Task.sleep(for:.seconds(2.5))} catch {return}
                self?.refreshNotice = nil
            }
        }
    }
    private func unknown(_ item: Skill) -> Bool {
        dictionary[item.name] == nil && (item.singleFile != nil || dictionary[item.folder.lastPathComponent] == nil)
    }

    private func assignIcons(to rows: inout [Skill]) {
        var subjects = [String:ThiingsMatcher.Subject]()
        for i in rows.indices {
            let row = rows[i]
            if let fixed = CardArtwork.artwork(for:row) {
                rows[i].artwork = fixed
            } else if CardArtwork.cards.isEmpty,
                      let icon = IconDirectory.bundled.skills[row.name] ?? IconDirectory.bundled.skills[row.folder.lastPathComponent] {
                rows[i].artwork = CardArtwork(file:icon,size:56)
            } else {
                subjects[row.id] = ThiingsMatcher.Subject(row)
            }
        }
        if subjects != iconSubjects {
            iconChoices = iconChoices.filter { subjects[$0.key] != nil }
            for (id,subject) in subjects where iconSubjects[id] != subject {
                iconChoices[id] = subject.choices
            }
            iconSubjects = subjects
            extraIcons = CardArtwork.localMatches(iconChoices)
            matchNewIcons()
        }
        for i in rows.indices {
            if let art = extraIcons[rows[i].id] {rows[i].artwork = art}
        }
    }

    private func matchNewIcons() {
        guard !CardArtwork.cards.isEmpty else {return}
        iconTask?.cancel()
        retryIcons = .distantFuture
        guard !iconChoices.isEmpty else {return}
        iconTask = Task { [weak self,iconLookup,onlineIcons,iconChoices] in
            let found = await iconLookup.resolve(iconChoices,online:onlineIcons)
            guard !Task.isCancelled, let self else {return}
            retryIcons = Date().addingTimeInterval(found.count == iconChoices.count ? 86400 : 900)
            if extraIcons != found {
                extraIcons = found
                rebuild()
            }
        }
    }
    func checkTranslation(force: Bool = false) {
        if translationRunning {
            recheckLanguage = recheckLanguage || force
            return
        }
        guard force || !checkedLanguage || base.contains(where: { unknown($0) && cache[$0.id]?.matches($0) != true }) else {return}
        checkedLanguage = true
        translationRunning = true
        Task {
            repeat {
                recheckLanguage = false
                installedTranslation = await translator.installed()
                let queue = base.filter { row in
                    guard unknown(row) else {return false}
                    return cache[row.id]?.matches(row) != true || (installedTranslation && cache[row.id]?.languagePack != true)
                }
                if !queue.isEmpty {transError = ""}
                for row in queue {
                    let local = await translator.analyze(row,languagePack:installedTranslation)
                    guard let current = base.first(where: { $0.id == row.id }), local.matches(current) else {continue}
                    cache[row.id] = local
                }
                if !queue.isEmpty {
                    if let data = try? JSONEncoder().encode(cache) {defaults.set(data,forKey:"translations")}
                    rebuild()
                }
            } while recheckLanguage || base.contains(where: { unknown($0) && cache[$0.id]?.matches($0) != true })
            translationRunning = false
        }
    }
    func updateRecognition(retry:Bool = false) {
        recognition.sync(base,automatic:unknown,retry:retry) { [weak self] in self?.rebuild() }
        rebuild()
    }

    func reviewPlan(for skill:Skill? = nil) -> AIReviewPlan {
        // Never send the displayed guide or user annotations to the provider.
        let rows = skill.map { selected in base.filter {$0.id == selected.id} } ?? base
        return AIReviewPlan(rows:rows,options:recognition.options,singleTitle:skill?.guide.title)
    }

    func runReview(_ plan:AIReviewPlan) {
        let started = recognition.startReview(plan,onChange:{ [weak self] in self?.rebuild() }) { [weak self] progress in
            self?.showFeedback(progress.summary,symbol:progress.succeeded == progress.total
                               ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
        }
        if !started {
            showFeedback("识别任务或设置已变化，请重试。",symbol:"exclamationmark.triangle.fill")
        }
    }

    func cancelReview() {
        recognition.cancelReview { [weak self] in self?.rebuild() }
        if let review = recognition.review {showFeedback(review.summary,symbol:"stop.circle")}
    }

    func rebuild() {
        var rows = base.map { raw in
            var row = raw
            row.invocationFormat = invocationFormat
            if let recognized = recognition.guide(for:raw) {
                row.guide = recognized
            } else if unknown(raw) {
                if let local = cache[raw.id], local.matches(raw) {
                    row.guide = local.guide
                } else {
                    row.guide = Chinese.draft(raw)
                }
            }
            return row.applying(annotations[raw.id],sidebar:sidebarPreferences)
        }
        assignIcons(to:&rows)
        skills = rows
        var c: [Scope:Int] = [.all:skills.count]
        for row in skills {
            c[.source(row.origin),default:0]+=1
            c[.category(row.origin, row.category),default:0]+=1
            if let app = row.software {
                c[.software(app),default:0]+=1
                c[.softwareSection(app,row.origin),default:0]+=1
            }
            if favorites.contains(row.id) {c[.favorites,default:0]+=1}
        }
        counts=c
        recentSkills = Skill.recent(in:skills)
        subcategories = Dictionary(uniqueKeysWithValues: Origin.allCases.map {
            ($0, $0.categories(in:skills,sidebar:sidebarPreferences))
        })
        if case .category(let origin,let name) = scope, subcategories[origin]?.contains(name) != true {
            self.scope = .source(origin)
        }
        if let scope {
            let root = scope.parent ?? scope
            if case .software = root, c[root] == nil {self.scope = .all}
        }
        updateList()
    }
    func updateList() {
        let selected = scope ?? .all
        if selected.isPromptScope {
            let results = shelf.matching(query,scope:selected,uncategorized:sidebarPreferences[.promptCategory(nil)]?.name)
            if results != promptResults { promptResults = results }
            if let selectedPrompt, !results.contains(where:{$0.id == selectedPrompt}) {self.selectedPrompt = nil}
            return
        }
        let matches = Search.matching(query,in:skills,browsing:selected,favorites:favorites,prompts:prompts) { row in
            [self.sidebarPreferences[.category(row.origin,row.category)]?.name,
             self.displayName(for:row.navigationScope),row.navigationScope.parent.map { self.displayName(for:$0) }]
                .compactMap { $0 }
        }
        let results = isSearching ? matches : cardOrder.arrange(matches,in:selected)
        if filtered != results {filtered=results}
        if let selection, !results.contains(where:{$0.id == selection}) {self.selection = nil}
    }

    var canReorderSkills: Bool { scope?.canReorderSkills == true && !isSearching }

    func moveSkill(_ id:String,to target:Scope) {
        guard let skill = filtered.first(where:{$0.id == id}), target.accepts(skill),
              case .category(let origin,let name) = target,
              subcategories[origin]?.contains(name) == true else {return}
        var edit = annotations[id] ?? Annotation()
        edit.category = name
        change(skill,edit:edit)
        showFeedback("已移至「\(displayName(for:target))」",symbol:"folder.fill")
    }

    func reorderSkill(_ id:String,relativeTo target:String,after:Bool) {
        guard canReorderSkills, let scope,
              cardOrder.move(id,relativeTo:target,after:after,in:scope,visible:filtered) else {return}
        cardOrder.save(to:defaults)
        backupSettings()
        updateList()
    }
    func createOrRename(_ category: PromptCategory, select: Bool = true) throws {
        guard !writingPrompt else {throw PromptIssue.changed}
        let name = category.name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard ![displayName(for:.promptCategory(nil)),displayName(for:.promptShelf)].contains(where:{
            $0.localizedCaseInsensitiveCompare(name) == .orderedSame
        }) else {throw PromptIssue.duplicateCategory}
        try shelf.saveCategory(category)
        if select {scope = .promptCategory(category.id)}
        updateList()
    }
    func deleteCategory(_ category: PromptCategory) {
        do {
            guard !writingPrompt else {throw PromptIssue.changed}
            try shelf.removeCategory(category.id)
            setSidebarPreference(nil,for:.promptCategory(category.id))
            if promptCategoryID == category.id { scope = .promptShelf }
            updateList()
        } catch { shelfError = error.localizedDescription }
    }

    func reorderSidebar(_ item:Scope, relativeTo target:Scope, after:Bool, in rows:[Scope]) {
        var order = sidebarOrder
        order.move(item,relativeTo:target,after:after,in:rows)
        guard order != sidebarOrder else {return}
        sidebarOrder = order
        order.save(to:defaults)
        backupSettings()
    }

    func count(in scope:Scope) -> Int {
        switch scope {
        case .promptShelf: shelf.prompts.count
        case .promptCategory(let id): shelf.count(in:id)
        default: counts[scope] ?? 0
        }
    }

    // Keep the original scope as the key. A rename must not change scan results,
    // source membership, or another source's category with the same name.
    func defaultName(for scope:Scope) -> String {
        if case .promptCategory(let id) = scope {return shelf.name(for:id)}
        return scope.label
    }

    func displayName(for scope:Scope) -> String {
        sidebarPreferences[scope]?.name ?? defaultName(for:scope)
    }

    func sidebarIcon(for scope:Scope) -> String {
        sidebarPreferences[scope]?.icon ?? IconDirectory.bundled.icon(for:scope)
    }

    private func setSidebarPreference(_ preference:SidebarPreference?,for scope:Scope) {
        sidebarPreferences[scope] = preference
        defaults.set(try? JSONEncoder().encode(sidebarPreferences),forKey:"sidebarPreferences")
        backupSettings()
    }

    func categoryChoices(for origin:Origin) -> [String] {
        origin.categoryChoices(current:subcategories[origin] ?? [],sidebar:sidebarPreferences)
    }

    func createSkillCategory(in origin:Origin,name:String,icon:String) throws {
        let clean = name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !clean.isEmpty else {throw PromptIssue.emptyCategory}
        let target = Scope.category(origin,clean)
        let existing = categoryChoices(for:origin)
        guard !existing.contains(where:{
            $0.localizedCaseInsensitiveCompare(clean) == .orderedSame ||
            displayName(for:.category(origin,$0)).localizedCaseInsensitiveCompare(clean) == .orderedSame
        }), sidebarPreferences[target] == nil || sidebarPreferences[target]?.deletedCategory == true
        else {throw PromptIssue.duplicateCategory}
        setSidebarPreference(SidebarPreference(icon:icon,createdCategory:true),for:target)
        rebuild()
        // Keep the grid available so the first card can be dragged immediately.
        if isPromptMode || visibleDraft != nil || (!isSearching && scope != .all && scope != .favorites &&
            scope != .source(origin) && scope?.parent != .source(origin)) {
            browse(.source(origin))
        }
        revealCategory = target
        showFeedback("已新建「\(clean)」，可拖入技能卡片",symbol:"folder.badge.plus")
    }

    func canRemoveCategory(_ target:Scope) -> Bool {
        guard case .category(let origin,let name) = target, subcategories[origin]?.contains(name) == true else {return false}
        return count(in:target) == 0 || name != origin.uncategorizedKey(in:sidebarPreferences)
    }

    func removeSkillCategory(_ target:Scope) {
        guard case .category(let origin,_) = target, canRemoveCategory(target) else {return}
        var profile = portableSettings
        guard let moved = profile.removeSkillCategory(target,skills:skills) else {return}
        do {
            try profile.saveCategories(to:defaults)
        } catch {
            shelfError = "无法保存分类变更，请重试。"
            return
        }
        sidebarPreferences = profile.sidebar
        annotations = profile.annotations
        sidebarOrder = profile.sidebarOrder
        cardOrder = profile.cardOrder
        let destination = Scope.category(origin,origin.uncategorizedKey(in:sidebarPreferences))
        if scope == target {scope = moved > 0 ? destination : .source(origin)}
        rebuild()
        backupSettings()
        if moved > 0 {
            revealCategory = destination
            showFeedback("已将 \(moved) 个技能移至「\(displayName(for:destination))」",symbol:"folder.fill")
        } else {
            showFeedback("已删除空分类",symbol:"trash")
        }
    }

    func renameSidebar(_ target:Scope, name:String, icon:String) throws {
        let clean = name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !clean.isEmpty else {throw PromptIssue.emptyCategory}
        let peers: [Scope]
        switch target {
        case .category(let source,_):
            peers = categoryChoices(for:source).map { .category(source,$0) }
        case .promptCategory:
            peers = [.promptShelf,.promptCategory(nil)] + shelf.categories.map { .promptCategory($0.id) }
        case .softwareSection(let app,_): peers = app.sections
        case .all,.favorites,.source,.software,.promptShelf:
            var roots: [Scope] = [.all,.favorites,.promptShelf] + sourceScopes
            if target == .promptShelf {
                roots += [.promptCategory(nil)] + shelf.categories.map { .promptCategory($0.id) }
            }
            peers = roots
        }
        if clean != displayName(for:target), peers.contains(where:{
            $0 != target && displayName(for:$0).localizedCaseInsensitiveCompare(clean) == .orderedSame
        }) {throw PromptIssue.duplicateCategory}
        if case .promptCategory(let id?) = target {
            guard var category = shelf.categories.first(where:{$0.id == id}) else {throw PromptIssue.missingFolder}
            if category.name != clean {
                category.name = clean
                try createOrRename(category,select:false)
            }
        }
        let choice = SidebarPreference(name:clean == defaultName(for:target) ? nil : clean,
                                       icon:icon == IconDirectory.bundled.icon(for:target) ? nil : icon,
                                       createdCategory:sidebarPreferences[target]?.createdCategory)
        setSidebarPreference(choice == SidebarPreference() ? nil : choice,for:target)
        updateList()
    }
    func browse(_ newScope: Scope) {
        // Explicit navigation returns to the list without discarding work in progress.
        if let draft = visibleDraft, !writingPrompt {
            if draft.item == draft.initial && !draft.loading {promptDraft = nil}
            else {draft.isPaused = true}
        }
        scope = newScope
    }
    func beginPrompt(_ existing: LibraryPrompt? = nil) {
        guard canBeginPrompt else {return}
        promptDraft = PromptDraft(existing:existing,categoryID:promptCategoryID)
    }
    func cancelPrompt() {
        guard !writingPrompt else {return}
        promptDraft = nil
    }
    func savePromptDraft() async throws {
        guard let draft = visibleDraft, !draft.loading, !writingPrompt else {return}
        let item = draft.item
        let media = draft.media
        guard item.canSave else {throw PromptIssue.incomplete}
        writingPrompt = true
        defer {writingPrompt = false}
        let snapshot = shelf
        shelf = try await Task.detached(priority:.userInitiated) {
            var updated = snapshot
            var ready = item
            if ready.needsTitle { ready.generatedTitle = await PromptTitle.suggest(ready.text) }
            try updated.save(ready,mediaData:media)
            return updated
        }.value
        if case .promptCategory = scope {
            scope = .promptCategory(item.categoryID)
        } else {
            scope = .promptShelf
        }
        query = ""
        updateList()
        selectedPrompt = item.id
        promptDraft = nil
    }
    func deleteLibraryPrompt(_ item: LibraryPrompt) {
        do {
            guard !writingPrompt else {throw PromptIssue.changed}
            try shelf.remove(item.id)
            if scope == .promptCategory(nil) && shelf.count(in:nil) == 0 {scope = .promptShelf}
            updateList()
        } catch { shelfError = error.localizedDescription }
    }
    func removalPlan(for skill:Skill) async throws -> SkillRemoval {
        try await scanner.removalPlan(for:skill,destination:destination,preferences:scanPreferences)
    }

    func deleteSkill(_ skill:Skill, confirmed:SkillRemoval) async throws {
        guard case .deleteSkill(let target) = panel, target.id == skill.id,
              skill.origin == .mine, updates.phase != .restarting else {throw SkillRemovalError.changed}
        do {
            try await scanner.trashSkill(skill,confirmed:confirmed,destination:destination,preferences:scanPreferences)
        } catch {
            requestScan()
            throw error
        }
        // Only drop the card after every confirmed file was moved. Personal
        // notes and saved usage text are separate from the installation.
        favorites.remove(skill.id)
        defaults.set(Array(favorites),forKey:"favorites")
        cardOrder.removeSkill(skill.id)
        cardOrder.save(to:defaults)
        knownDates?[skill.id] = nil
        defaults.set(knownDates,forKey:Self.datesKey)
        base.removeAll { $0.id == skill.id }
        updateRecognition()
        backupSettings()
        panel = nil
        showFeedback("「\(skill.guide.title)」已移到废纸篓",symbol:"trash")
        requestScan()
    }

    func toggle(_ row:Skill) {
        if !favorites.insert(row.id).inserted {favorites.remove(row.id)}
        defaults.set(Array(favorites),forKey:"favorites")
        backupSettings()
        rebuild()
    }
    func change(_ row: Skill, edit: Annotation) {
        annotations[row.id] = edit == Annotation() ? nil : edit
        defaults.set(try? JSONEncoder().encode(annotations),forKey:"custom")
        backupSettings()
        rebuild()
    }
    func savePrompt(_ prompt: PersonalPrompt, for skillID: String) {
        prompts.save(prompt, for: skillID, in: defaults)
        backupSettings()
        if !query.isEmpty { updateList() }
    }
    func removePrompt(_ prompt: PersonalPrompt, for skillID: String) {
        prompts.remove(prompt.id, for: skillID, in: defaults)
        backupSettings()
        if !query.isEmpty { updateList() }
    }
    var portableSettings: PortableSettings {
        PortableSettings(favorites:favorites,sidebar:sidebarPreferences,sidebarOrder:sidebarOrder,
                         cardOrder:cardOrder,annotations:annotations,prompts:prompts)
    }

    func refreshBackups() {
        do {
            let scan = try settingsArchive.list()
            settingsBackups = scan.items
            if !retryBackup {
                backupProblem = scan.invalid > 0 ? "有 \(scan.invalid) 份备份无法读取，已跳过。请检查同步状态或版本。" : nil
            }
        } catch {
            settingsBackups = []
            backupProblem = "无法读取备份目录，请检查文件夹权限。"
        }
    }

    func chooseBackupFolder() {
        let picker = NSOpenPanel()
        picker.canChooseFiles = false
        picker.canChooseDirectories = true
        picker.allowsMultipleSelection = false
        picker.prompt = "选择文件夹"
        picker.message = "选择本地或同步目录，也可以直接选择 Settings 文件夹。每台 Mac 保存一份设置，恢复前需确认。"
        guard picker.runModal() == .OK, let folder = picker.url else {return}
        useBackupFolder(folder)
    }

    func useBackupFolder(_ folder:URL) {
        settingsArchive = .select(folder,in:defaults)
        retryBackup = false
        backupNotice = nil
        refreshBackups()
        if !portableSettings.isEmpty && !settingsBackups.contains(where:{$0.id == settingsArchive.deviceID}) {
            backupSettings()
        }
    }

    func backupSettings(manual:Bool = false) {
        backupNotice = nil
        do {
            let saved = try settingsArchive.write(portableSettings,device:Host.current().localizedName ?? "Mac")
            retryBackup = false
            backupProblem = nil
            settingsBackups.removeAll { $0.id == saved.id }
            settingsBackups.insert(saved,at:0)
            if manual {
                refreshBackups()
                backupNotice = "本机设置已备份"
            }
        } catch {
            retryBackup = true
            backupProblem = "本机设置已保留，备份未写入。请检查备份目录，稍后会自动重试。"
        }
    }

    func restoreSettings(_ chosen: SettingsBackup) {
        guard panel == nil && promptDraft == nil && !writingPrompt else {
            backupProblem = "请先完成当前编辑，再恢复设置。"
            return
        }
        do {
            try settingsArchive.restore(chosen,to:defaults)
        } catch {
            refreshBackups()
            backupProblem = "备份已变化或无法读取。未修改本机设置，请重新选择。"
            return
        }
        applyProfile(chosen)
        backupSettings()
        backupNotice = "已恢复「\(chosen.device)」的设置"
    }

    private func applyProfile(_ chosen: SettingsBackup) {
        let profile = chosen.settings
        favorites = profile.favorites
        annotations = profile.annotations
        sidebarPreferences = profile.sidebar
        sidebarOrder = profile.sidebarOrder
        cardOrder = profile.cardOrder
        prompts = profile.prompts
        rebuild()
    }

    func skillLocation(_ skill:Skill) -> String {
        let leaf = skill.navigationScope
        return [leaf.parent,leaf].compactMap { $0 }.map { displayName(for:$0) }.joined(separator:"  ›  ")
    }

    func skillSource(_ skill:Skill) -> String {
        guard let app = skill.software else {
            return displayName(for:.source(.mine)) + " · " + skill.sourceNames
        }
        let location = skillLocation(skill)
        return skill.provider == app.name ? location : location + " · " + skill.provider
    }

    var sourceScopes:[Scope] {
        let apps = AgentSource.allCases.map { Scope.software(.tool($0)) } + [.software(.grok)]
        return sidebarOrder.arrange([.source(.mine)] + apps.filter { counts[$0] != nil })
    }

    var quickScopes: [Scope] {
        [.all,.favorites,.promptShelf] + sourceScopes
    }

    func openOverviewScope(_ scope: Scope) {
        browse(scope)
        if !query.isEmpty {query = ""}
    }

    func show(_ row:Skill) {
        if isPromptMode || !filtered.contains(where:{$0.id==row.id}) {
            openOverviewScope(row.software == nil ? .source(.mine) : row.navigationScope)
        } else if visibleDraft != nil {
            browse(scope ?? .all)
        }
        selection=row.id
    }
    private func updateSources(_ value:ScanPreferences) {
        guard value != scanPreferences else {return}
        scanPreferences = value
        value.save(to:defaults)
        watch()
        requestScan()
    }

    func setSource(_ source:ScanSource, enabled:Bool) {
        var options = scanPreferences
        options.setEnabled(enabled,for:source)
        updateSources(options)
    }

    func removeSource(_ source:ScanSource) {
        var options = scanPreferences
        options.remove(source)
        updateSources(options)
    }

    func chooseSource() -> String? {
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.canChooseFiles = false
        picker.canCreateDirectories = false
        picker.showsHiddenFiles = true
        picker.prompt = "添加目录"
        picker.message = "选择技能目录或含有 SKILL.md 的文件夹。只读取技能，不复制文件。"
        guard picker.runModal() == .OK, let folder = picker.url else {return nil}
        var options = scanPreferences
        if let message = options.add(folder,locations:locations,destination:destination) {return message}
        updateSources(options)
        return nil
    }

    func setFolder(_ url: URL) {
        if url.path == locations.defaultLibrary.path {
            try? FileManager.default.createDirectory(at:url,withIntermediateDirectories:true)
        }
        destination=url
        defaults.set(url.path,forKey:"syncFolder")
        watch();requestScan()
    }
    func selectFolder() {
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.canChooseFiles = false
        picker.allowsMultipleSelection = false
        picker.canCreateDirectories = true
        picker.directoryURL = destination
        picker.prompt = "选择技能库"
        picker.message = "新安装的个人技能会复制到此文件夹，同名项目会保留原样。"
        if picker.runModal() == .OK, let url=picker.url {setFolder(url)}
    }
    private static let copySound: NSSound? = {
        let sound = NSSound(named:"Pop")
        sound?.volume = 0.35
        return sound
    }()

    @discardableResult
    func copy(_ value:String, message:String) -> Bool {
        let board = NSPasteboard.general
        board.clearContents()
        let succeeded = board.setString(value,forType:.string)
        reportCopy(succeeded,message:message)
        return succeeded
    }

    func copyImage(at url:URL) {
        guard let image = NSImage(contentsOf:url) else {
            reportCopy(false,message:"图片已复制")
            return
        }
        let board = NSPasteboard.general
        board.clearContents()
        reportCopy(board.writeObjects([image]),message:"图片已复制")
    }

    private func reportCopy(_ succeeded:Bool, message:String) {
        if succeeded, let sound = Self.copySound {
            if sound.isPlaying { sound.stop() }
            sound.play()
        }
        showFeedback(succeeded ? message : "复制失败，请重试",
                     symbol:succeeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
    }

    private func showFeedback(_ message:String, symbol:String = "checkmark.circle.fill") {
        feedback = (message,symbol)
        clearTask?.cancel()
        clearTask=Task{
            try? await Task.sleep(for:.seconds(1.8))
            if !Task.isCancelled {feedback=nil}
        }
    }
}
