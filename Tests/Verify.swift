import Foundation
import ImageIO

@main struct Verify {
    static func checkArtwork(_ guide: [String:Guide]) async throws {
        let base = URL(fileURLWithPath:"Resources",isDirectory:true)
        let assets = base.appendingPathComponent("Kubai",isDirectory:true)
        let index = try JSONDecoder().decode([String:[String:String]].self,
            from:Data(contentsOf:assets.appendingPathComponent("index.json")))
        let skills = index["skills"]!, sidebar = index["sidebar"]!
        precondition(Set(skills.keys) == Set(guide.keys))
        for source in Origin.allCases {
            precondition(sidebar[source.rawValue] != nil)
            precondition(source.categoryOrder.allSatisfy {sidebar[$0] != nil})
        }
        let names = Set(sidebar.values).union(skills.values)
        for name in names {
            let png = assets.appendingPathComponent(name+".png")
            let svg = base.appendingPathComponent("KubaiSVG/"+name+".svg")
            let xml = try String(contentsOf:svg,encoding:.utf8)
            precondition(xml.hasPrefix("<svg ") && !xml.contains("<script"))
            let bitmap = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(png as CFURL,nil)!,0,nil)!
            precondition(bitmap.width == 192 && bitmap.height == 192)
        }
        let options = try JSONDecoder().decode([IconOption].self,
            from:Data(contentsOf:assets.appendingPathComponent("catalog.json")))
        let catalog = IconCatalog(options)
        let all = Set(options.map(\.id))
        precondition(all.count == options.count && all.count >= 1003 && names.isSubset(of:all))
        precondition(catalog.categories.count >= 33)
        for name in all {
            let url = assets.appendingPathComponent(name + ".png")
            precondition(CGImageSourceCreateWithURL(url as CFURL,nil) != nil)
        }
        for query in ["相机","CAMERA","摄影"] {
            precondition(catalog.matches(query,category:"").contains { $0.id=="camera" })
        }
        precondition(catalog.matches("AI",category:"").contains { $0.id=="bot" })
        precondition(catalog.matches("AI",category:"").allSatisfy { $0.keywords.split(separator:" ").contains("ai") })
        precondition(catalog.matches("相机",category:"动物").isEmpty)
        precondition(catalog.matches("  ",category:"").count==all.count)
        print("PASS \(all.count) Kubai options, \(catalog.categories.count) categories, search and filters")

        precondition(KubaiMixed.rgb("star") == 0xF97316 && KubaiMixed.rgb("copy") == 0x22C55E)
        let sample = ["abacus","accessibility","action-camera","activity","adult-content","air-conditioner",
                      "air-fryer","air-purifier","air-quality-monitor","airplay","alarm-clock","alarm-clock-off"]
        precondition(KubaiMixed.grid(sample,columns:9) == [
            0x22C55E,0x5393FF,0x8B5CF6,0x22C55E,0xEC4899,0xF97316,0x5393FF,0x8B5CF6,0xF97316,
            0xF97316,0x8B5CF6,0xEC4899
        ])
        let swatches = KubaiMixed.grid(options.map(\.id),columns:8)
        for i in swatches.indices {
            if i >= 8 {precondition(swatches[i] != swatches[i-8])}
            if i % 8 != 0 {precondition(swatches[i] != swatches[i-1])}
        }
        print("PASS Kubai Mixed standalone colors and grid adjacency")

        let examples = [
            "attack-the-premise", "boundary-discipline", "build-the-lever", "encode-lessons-in-structure",
            "exhaust-the-design-space", "experience-first", "explain-the-number", "fix-root-causes",
            "foundational-thinking", "guard-the-context-window", "laziness-protocol", "make-operations-idempotent",
            "migrate-callers-then-delete-legacy-apis", "minimize-reader-load", "model-the-domain", "never-block-on-the-human",
            "outcome-oriented-execution", "prove-it-works", "redesign-from-first-principles", "separate-before-serializing-shared-state",
            "sequence-verifiable-units", "subtract-before-you-add", "test-behavior-not-implementation", "the-algorithm", "type-system-discipline"
        ].map { "principle-" + $0 }
        func choices(_ name:String, _ title:String = "", _ summary:String = "") -> ThiingsMatcher.Choices {
            let row = Skill(id:name,name:name,origin:.mine,provider:"test",folder:base,original:"",
                          guide:Guide(title:title,summary:summary),state:"",inLibrary:false)
            return ThiingsMatcher.Subject(row).choices
        }
        let series = Dictionary(uniqueKeysWithValues:examples.map { ($0,choices($0)) })
        let kubai = ThiingsMatcher.assign(series,available:all.contains)
        precondition(Set(kubai.values).count == series.count)
        let tasks = [
            "a":choices("suite-alpha","排查编译错误"), "b":choices("suite-beta","", "验证数据库迁移"),
            "c":choices("suite-live","录制语音"), "d":choices("suite-guitar"),
            "e":choices("suite-hero","语音转文字")
        ]
        let pool:Set<String> = ["suite","cpu","sync-icon","retro-microphone","guitar","suite-hero"]
        let matched = ThiingsMatcher.assign(tasks,available:pool.contains)
        precondition(matched == ["a":"cpu","b":"sync-icon","c":"retro-microphone","d":"guitar","e":"suite-hero"])
        let similar = Dictionary(uniqueKeysWithValues:(0..<7).map { ("id-\($0)",choices("suite-review-\($0)")) })
        let reviewImages:Set<String> = ["file-with-checkmark","magnifying-glass","clipboard","video"]
        let result = ThiingsMatcher.assign(similar,available:reviewImages.contains)
        let counts = Dictionary(grouping:result.values,by:{$0}).mapValues(\.count)
        precondition(counts["video"] == nil && counts.values.sorted() == [2,2,3])
        let reversed = Dictionary(uniqueKeysWithValues:similar.reversed().map { ($0.key,$0.value) })
        precondition(result == ThiingsMatcher.assign(reversed,available:reviewImages.contains))
        let arrows = ThiingsMatcher.assign([
            "retry":.init(series:"suite",groups:[["refresh-icon"]]),
            "backup":.init(series:"suite",groups:[["sync-icon","hard-drive"]])
        ]) { _ in true }
        precondition(arrows["backup"] == "hard-drive")
        print("PASS related icons distributed by task, translated title, series and stable ID")

        let cache = FileManager.default.temporaryDirectory.appending(path:UUID().uuidString)
        try FileManager.default.createDirectory(at:cache,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:cache)}
        let xmlCache = ["missing","present"].map { name in
            "<loc>https://www.thiings.co/things/\(name)</loc><image:image><image:loc>https://thiings-assets.com/i/\(name)/original.png</image:loc></image:image>"
        }.joined()
        try xmlCache.write(to:cache.appending(path:"index.xml"),atomically:true,encoding:.utf8)
        try FileManager.default.copyItem(at:assets.appending(path:"camera.png"),to:cache.appending(path:"present.png"))
        let lookup = ThiingsLookup(folder:cache)
        let cached = await lookup.resolve(["s":.init(series:nil,groups:[["missing"],["present"]])],online:false)
        precondition(cached["s"]?.file == "present" && cached["s"]?.cachedURL?.lastPathComponent == "present.png")
        print("PASS missing online asset falls back to usable cached image offline")

        let folder = base.appendingPathComponent("Thiings",isDirectory:true)
        guard FileManager.default.fileExists(atPath:folder.appending(path:"cards.json").path) else {
            precondition(["bot","puzzle","hard-drive","cloud","copy"].allSatisfy(all.contains))
            print("PASS Offline Kubai card fallback")
            return
        }
        let art = try JSONDecoder().decode([String:CardArtwork].self,
            from:Data(contentsOf:folder.appendingPathComponent("cards.json")))
        let files = Set(art.values.map(\.file))
        precondition(guide.allSatisfy { key,g in art[key] != nil || files.contains(g.artworkFile ?? "") })
        precondition(Set(art.values.map(\.file)).count == art.count)
        for icon in art.values {
            let url = folder.appendingPathComponent(icon.file+".png")
            let bitmap = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(url as CFURL,nil)!,0,nil)!
            precondition(bitmap.width == 224 && bitmap.height == 224 && icon.size <= 74)
        }
        let xml = """
        <url><loc>https://www.thiings.co/things/guitar</loc>
        <image:image><image:loc>https://thiings-assets.com/i/public123/original.png</image:loc></image:image></url>
        <url><loc>https://www.thiings.co/things/fake</loc>
        <image:image><image:loc>https://invalid.example/i/other/original.png</image:loc></image:image></url>
        """
        precondition(ThiingsLookup.parseIndex(xml) == ["guitar":"public123"])
        let available = Set(art.values.map(\.file))
        for (slug,topic,expected) in [("my-pdf-reader","","pdf-icon"), ("daily-天气","","sun"),
                                      ("custom-xyz","帮我整理电子表格","spreadsheet-file"),("guitar-practice","","guitar")] {
            let icons = ThiingsMatcher.assign([slug:choices(slug,slug,topic)]) {available.contains($0) || $0 == "guitar"}
            precondition(icons[slug] == expected,slug)
        }
        for pool in [available,available.union(["principle","window","experience","model"])] {
            let icons = ThiingsMatcher.assign(series,available:pool.contains)
            precondition(Set(icons.values).count == series.count && !icons.values.contains("principle"))
            precondition(!Set(["refresh-icon","sync-icon"]).isSubset(of:icons.values))
            precondition(icons["principle-fix-root-causes"] == "bug" && icons["principle-explain-the-number"] == "gauge")
        }
        print("PASS 25 distinct 3D icons with and without the shared online prefix")
        print("PASS \(art.count) Thiings icons and local keyword matching")
    }
    static func checkDirectory(_ items: [Skill]) {
        for origin in Origin.allCases {
            let parent = items.filter { Scope.source(origin).includes($0, favorites: []) }
            let children = origin.categories(in: items)
            let rows = children.flatMap { name in
                let result = items.filter { Scope.category(origin, name).includes($0, favorites: []) }
                precondition(!result.isEmpty && result.allSatisfy { $0.origin == origin })
                return result
            }
            precondition(rows.count == parent.count && Set(rows.map(\.id)) == Set(parent.map(\.id)))
            print(origin.rawValue, children.map { name in "\(name) \(rows.filter { $0.category == name }.count)" })
        }
    }
    static func checkPrompts(_ items: [Skill]) {
        let suite = "GBY.test." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = items[0], second = items[1]
        let original = first.exampleToCopy
        let oldPreferences = Data("original annotations".utf8)
        defaults.set(oldPreferences, forKey: "custom")
        var book = PromptBook(defaults: defaults)
        book.save(PersonalPrompt(text: " \n\t"), for: first.id, in: defaults)
        precondition(book[first.id].isEmpty)
        var p = PersonalPrompt(title: "  滚动排查  ", text: "查连续滚动的掉帧。\n提供火焰图。")
        let q = PersonalPrompt(text: "$xctrace 检查主线程")
        let other = PersonalPrompt(text: "做一张海报", includeSkill: false)
        book.save(p, for: first.id, in: defaults)
        book.save(q, for: first.id, in: defaults)
        book.save(other, for: second.id, in: defaults)
        var reload = PromptBook(defaults: defaults)
        precondition(reload[first.id].map(\.id) == [q.id,p.id])
        precondition(reload[first.id][1].title == "滚动排查" && reload[first.id][1].text == p.text)
        precondition(reload[second.id] == [other])
        precondition(first.copyText(for:p) == "$xctrace " + p.text)
        precondition(first.copyText(for:q) == q.text)
        precondition(second.copyText(for:other) == other.text)
        precondition(Search.matching("火焰图", in:items, prompts:reload).first?.id == first.id)
        precondition(Search.matching("滚动排查", in:items, prompts:reload).first?.id == first.id)
        p = reload[first.id][1]
        p.text = "改为检测拖动耗时"
        reload.save(p, for:first.id, in:defaults)
        precondition(reload[first.id] == [q,p])
        reload.remove(q.id,for:first.id,in:defaults)
        let final = PromptBook(defaults: defaults)
        precondition(final[first.id] == [p] && final[second.id] == [other])
        precondition(defaults.data(forKey:"custom") == oldPreferences && first.exampleToCopy == original)
        print("PASS prompt add, edit, delete, reload, copy, blank validation, independent skills, custom search, existing data")
    }

    static func checkOrder(_ shelf: PromptStore) {
        let suite = "GBY.sidebar." + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        let mine = Scope.source(.mine), codex = Scope.software(.tool(.codex)), grok = Scope.software(.grok)
        let game = Scope.category(.mine,"游戏制作"), custom = Scope.category(.mine,"其他")
        let first = Scope.promptCategory(shelf.categories[0].id)
        let second = Scope.promptCategory(shelf.categories[1].id)
        let sources = [mine,codex,grok]
        let expanded: Set<Scope> = [.promptShelf,mine,codex,grok]
        var order = SidebarOrder(defaults:defaults)
        func rows() -> [Scope] {
            Scope.sidebarRows(expanded:expanded,personal:["游戏制作","其他"],sources:sources,shelf:shelf,order:order)
        }
        order.move(custom,relativeTo:game,after:true,in:rows())
        order.move(.all,relativeTo:mine,after:false,in:rows())
        order.move(custom,relativeTo:.category(.system,"其他"),after:true,in:rows())
        precondition(order == SidebarOrder())
        order.move(custom,relativeTo:game,after:false,in:rows())
        order.move(first,relativeTo:second,after:true,in:rows())
        order.move(mine,relativeTo:grok,after:true,in:rows())
        order.move(.softwareSection(.grok,.system),relativeTo:.softwareSection(.grok,.plugin),after:false,in:rows())
        order.save(to:defaults)
        order = SidebarOrder(defaults:defaults)
        precondition(rows() == [.all,.favorites,.promptShelf,second,first,.promptCategory(nil),
                                codex,.softwareSection(.tool(.codex),.plugin),.softwareSection(.tool(.codex),.system),
                                grok,.softwareSection(.grok,.system),.softwareSection(.grok,.plugin),mine,custom,game])
        let added = Scope.category(.mine,"新增")
        precondition(order.arrange([game,added]) == [game,added])
        precondition(order.arrange([added,game,custom]) == [custom,game,added])
        let collapsed = Scope.sidebarRows(expanded:[],personal:[],sources:sources,shelf:shelf,order:order)
        precondition(collapsed == [.all,.favorites,.promptShelf,codex,grok,mine])
        print("PASS sidebar moves, independent groups, persistence, collapsed and new rows")
    }

    static func checkDistribution(_ root:URL) throws {
        let key = "GBY-tests-" + UUID().uuidString
        let d = UserDefaults(suiteName:key)!
        defer {d.removePersistentDomain(forName:key)}
        let fm = FileManager.default
        let paths = Locations(home:root)
        let first = LibraryStorage(defaults:d,locations:paths)
        precondition(first.needsSetup && !first.copyNew && first.destination == paths.defaultLibrary)
        precondition(!fm.fileExists(atPath:paths.synologyLibrary.path))
        let archive = SettingsArchive(defaults:d,defaultRoot:first.backupRoot)
        precondition(LibraryStorage(defaults:d,locations:paths).needsSetup)
        let profile = PortableSettings(favorites:["a"],sidebar:[:],sidebarOrder:SidebarOrder(),
            cardOrder:SkillCardOrder(defaults:d),annotations:[:],prompts:PromptBook(defaults:d))
        let saved = try archive.write(profile,device:"Local")
        let local = try archive.list()
        precondition(local.items == [saved] && archive.folder.deletingLastPathComponent().path == paths.localStorage.path)
        let external = archive.preview(in:root.appending(path:"Offline"))
        precondition(external.deviceID == archive.deviceID && d.string(forKey:"backupSettingsFolder") == nil)
        do { _ = try external.write(profile,device:"Offline"); preconditionFailure("missing volume") } catch {}
        precondition(!fm.fileExists(atPath:external.folder.path))
        d.set(true,forKey:LibraryStorage.setupKey)
        let next = LibraryStorage(defaults:d,locations:paths)
        precondition(!next.needsSetup && !next.copyNew && next.destination == first.destination)
        try fm.createDirectory(at:paths.synologyLibrary,withIntermediateDirectories:true)
        d.removePersistentDomain(forName:key)
        let unrelated = LibraryStorage(defaults:d,locations:paths)
        precondition(unrelated.needsSetup && !unrelated.copyNew && unrelated.destination == first.destination)
        d.removePersistentDomain(forName:key)
        d.set(UUID().uuidString,forKey:"backupDeviceID")
        d.set(["a","b"],forKey:"favorites")
        let upgrade = LibraryStorage(defaults:d,locations:paths)
        precondition(!upgrade.needsSetup && upgrade.copyNew && upgrade.destination.path == paths.synologyLibrary.path)
        precondition(d.stringArray(forKey:"favorites") == ["a","b"])
        let old = SettingsArchive(defaults:d,defaultRoot:upgrade.backupRoot)
        precondition(old.folder.deletingLastPathComponent().path == paths.synologyLibrary.deletingLastPathComponent().path)
        d.removePersistentDomain(forName:key)
        d.set(false,forKey:"autoCopy")
        d.set(root.path,forKey:"syncFolder")
        d.set(archive.folder.path,forKey:"backupSettingsFolder")
        let custom = LibraryStorage(defaults:d,locations:paths)
        precondition(custom.destination.path == root.path && !custom.copyNew && !custom.needsSetup)
        precondition(d.string(forKey:"backupSettingsFolder") == archive.folder.path)
        print("PASS clean install, interrupted setup, local backup, offline storage, Synology and custom migrations")

        var skill = Skill(id:"x",name:"demo",origin:.mine,provider:"Agent",folder:root,original:"",
            guide:Guide(title:"示例",summary:""),state:"",inLibrary:false)
        for (source,prefix) in [(AgentSource.codex,"$demo "),(.claude,"/demo "),(.cursor,"/demo "),
                                (.gemini,"请使用「demo」技能，"),(.opencode,"请使用「demo」技能，"),(.shared,"$demo ")] {
            skill.installations = [SkillInstallation(sourceID:source.rawValue,title:source.title,file:skill.file)]
            precondition(skill.copyText(for:"测试") == prefix + "测试")
            precondition(skill.copyText(for:prefix + "测试") == prefix + "测试")
            precondition(skill.copyText(for:PersonalPrompt(text:"$demo 测试")) == prefix + "测试")
            precondition(skill.copyText(for:PersonalPrompt(text:"原文",includeSkill:false)) == "原文")
        }
        skill.installations.append(SkillInstallation(sourceID:"claude",title:"Claude Code",file:skill.file))
        precondition(skill.copyText(for:"测试") == "/demo 测试")
        skill.invocationFormat = .codex
        precondition(skill.copyText(for:"测试") == "$demo 测试")
        skill.invocationFormat = .plain
        precondition(skill.copyText(for:"测试") == "测试")
        print("PASS per-agent and manual invocation formats, multiple sources and personal prompts")
    }

    static func checkCategoryDeletion(_ root:URL) throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer {defaults.removePersistentDomain(forName:suite)}
        let blank = PortableSettings(favorites:["a"],sidebar:[:],sidebarOrder:SidebarOrder(),
            cardOrder:SkillCardOrder(defaults:defaults),annotations:[:],prompts:PromptBook(defaults:defaults))
        func item(_ id:String,_ origin:Origin,_ group:String) -> Skill {
            Skill(id:id,name:id,origin:origin,provider:"Agent",folder:root,original:"",
                  guide:Guide(title:id,summary:"",category:group),state:"",inLibrary:false)
        }
        let photo = Scope.category(.mine,"摄影")
        let empty = Scope.category(.mine,"空分类")
        let bucket = Scope.category(.mine,"未分类")
        let custom = Scope.category(.mine,"拍摄参考")
        let source = [item("a",.mine,"摄影"),item("b",.mine,"摄影"),item("c",.mine,"摄影"),
                      item("d",.plugin,"摄影"),item("e",.system,"摄影")]
        func displayed(_ profile:PortableSettings) -> [Skill] {
            source.map {$0.applying(profile.annotations[$0.id],sidebar:profile.sidebar)}
        }
        var profile = blank
        profile.sidebar[empty] = SidebarPreference(createdCategory:true)
        profile.sidebar[photo] = SidebarPreference(name:"拍照")
        profile.sidebar[custom] = SidebarPreference(icon:"camera",createdCategory:true)
        profile.annotations["a"] = Annotation(title:"标题",note:"备注",example:"用法")
        profile.annotations["c"] = Annotation(category:"拍摄参考")
        for unsupported in [Scope.all,.favorites,.source(.mine),.promptCategory(nil),.promptShelf] {
            precondition(profile.removeSkillCategory(unsupported,skills:source) == nil)
        }
        precondition(profile.removeSkillCategory(empty,skills:source) == 0)
        precondition(profile.sidebar[bucket] == nil)
        let initial = displayed(profile)
        precondition(profile.cardOrder.move("b",relativeTo:"a",after:false,in:photo,visible:initial))
        precondition(profile.cardOrder.move("b",relativeTo:"a",after:false,in:.favorites,visible:initial))
        precondition(profile.removeSkillCategory(photo,skills:initial) == 2)
        let moved = displayed(profile)
        precondition(moved.map(\.category) == ["未分类","未分类","拍摄参考","摄影","摄影"])
        precondition(moved[0].note == "备注" && moved[0].guide.title == "标题" && moved[0].guide.example == "用法")
        precondition(profile.favorites == blank.favorites && moved.map(\.file) == source.map(\.file))
        precondition(profile.cardOrder.count == 1 && profile.cardOrder.arrange(moved,in:.favorites).first?.id == "b")
        precondition(profile.removeSkillCategory(bucket,skills:moved) == nil)
        precondition(profile.removeSkillCategory(custom,skills:moved) == 1)
        precondition(Origin.mine.categories(in:displayed(profile),sidebar:profile.sidebar) == ["未分类"])
        print("PASS empty, renamed, automatic and custom category deletion, reuse, metadata and source isolation")
        for origin in [Origin.plugin,.system] {
            precondition(profile.removeSkillCategory(.category(origin,"摄影"),skills:displayed(profile)) == 1)
        }
        try profile.saveCategories(to:defaults)
        let restored = try JSONDecoder().decode([Scope:SidebarPreference].self,from:defaults.data(forKey:"sidebarPreferences")!)
        let restoredEdits = try JSONDecoder().decode([String:Annotation].self,from:defaults.data(forKey:"custom")!)
        precondition(restoredEdits == profile.annotations && restored == profile.sidebar)
        for origin in Origin.allCases {
            let incoming = item("new",origin,"摄影").applying(nil,sidebar:restored)
            let names = origin.categories(in:[incoming],sidebar:restored)
            precondition(incoming.category == "未分类" && names == ["未分类"])
            precondition(!origin.categoryChoices(current:names,sidebar:restored).contains("摄影"))
        }
        profile.sidebar[photo] = SidebarPreference(createdCategory:true)
        precondition(item("new",.mine,"摄影").applying(nil,sidebar:profile.sidebar).category == "摄影")
        precondition(displayed(profile)[0].category == "未分类")
        profile = blank
        profile.sidebar[custom] = SidebarPreference(name:"未分类",createdCategory:true)
        precondition(profile.removeSkillCategory(photo,skills:source) == 3)
        precondition(Origin.mine.categories(in:displayed(profile),sidebar:profile.sidebar) == ["拍摄参考"])
        print("PASS deleted categories stay removed on rescan and settings reload, aliases and deliberate recreation")
    }

    static func checkDust() {
        func bitmap(_ w:Int,_ h:Int) -> CGContext {
            CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w * 4,
                      space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        }
        let src = bitmap(400,80)
        src.setFillColor(red:0,green:0,blue:1,alpha:1)
        src.fill(CGRect(x:0,y:0,width:400,height:80))
        src.setFillColor(red:1,green:0,blue:0,alpha:1)
        src.fill(CGRect(x:0,y:40,width:400,height:40))
        let image = src.makeImage()!
        precondition(UsageDust(snapshot:image,size:.zero) == nil)
        let dust = UsageDust(snapshot:image,size:CGSize(width:400,height:80))!
        func frame(_ time:Double) -> [UInt8] {
            let output = bitmap(400,180)
            output.translateBy(x:0,y:80)
            output.scaleBy(x:1,y:-1)
            dust.draw(in:output,elapsed:time)
            return withExtendedLifetime(output) {
                Array(UnsafeBufferPointer(start:output.data!.assumingMemoryBound(to:UInt8.self),count:400 * 180 * 4))
            }
        }
        let before = frame(0)
        let mid = frame(0.32)
        let above = 4 * 400 * 100
        precondition(before.prefix(above).allSatisfy {$0 == 0} && before[above+100] == 255)
        let original = withExtendedLifetime(src) {
            Array(UnsafeBufferPointer(start:src.data!.assumingMemoryBound(to:UInt8.self),count:400 * 80 * 4))
        }
        precondition(before.dropFirst(above).elementsEqual(original))
        precondition(mid.prefix(above).contains {$0 != 0} && mid[above+2+400*75*4] == 255)
        precondition(frame(UsageDust.restoreAfter + 0.3).allSatisfy {$0 == 0})
        print("PASS sampled card retains orientation, disperses upwards from top to bottom and clears before restoration completes")
    }

    static func checkSettings(_ root:URL) throws {
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        let a = UUID().uuidString, b = UUID().uuidString
        let one = UserDefaults(suiteName:a)!, two = UserDefaults(suiteName:b)!
        defer {one.removePersistentDomain(forName:a); two.removePersistentDomain(forName:b)}
        let source = Scope.source(.mine), category = Scope.category(.mine,"游戏制作")
        let skills = ["a","b","c","d"].map {
            Skill(id:$0,name:$0,origin:.mine,provider:"Codex",folder:root,original:"",
                  guide:Guide(title:$0,summary:""),state:"",inLibrary:false)
        }
        let visible = Array(skills.prefix(3))
        let other = Scope.category(.plugin,"游戏制作")
        let customCategory = Scope.category(.mine,"拍摄参考")
        let emptyCategory = Scope.category(.mine,"空分类")
        let oldPreference = try JSONDecoder().decode(SidebarPreference.self,from:Data(#"{"name":"游戏"}"#.utf8))
        precondition(oldPreference.createdCategory == nil)
        for (origin,provider,name,original) in [(Origin.mine,"Codex","demo","其他"),
                                                (.plugin,"documents","documents","办公文档"),
                                                (.system,"Codex","imagegen","图片生成")] {
            let raw = Skill(id:name,name:name,origin:origin,provider:provider,folder:root,original:"",
                            guide:Guide(title:name,summary:""),state:"",inLibrary:false)
            let target = Scope.category(origin,"拍摄参考")
            precondition(raw.category == original && target.accepts(raw))
            for invalid in [Scope.all,.favorites,.promptShelf,.promptCategory(nil),.source(origin),.category(origin,original)] {
                precondition(!invalid.accepts(raw))
            }
            for outside in Origin.allCases where outside != origin {
                precondition(!Scope.category(outside,"拍摄参考").accepts(raw))
            }
            let moved = raw.applying(Annotation(title:"名称",note:"备注",example:"例子",category:"拍摄参考"))
            precondition(!target.accepts(moved) && target.includes(moved,favorites:[]))
            precondition(moved.id == raw.id && moved.file == raw.file && moved.origin == origin)
            precondition(moved.guide.title == "名称" && moved.note == "备注" && moved.examples.first == "例子")
            precondition(Set(origin.categories(in:[moved])) == [original,"拍摄参考"])
            precondition(moved.applying(Annotation()).category == original)
        }
        print("PASS same-source drag targets, manual category priority, automatic fallback and original metadata")
        // A 1.6.0 profile can contain orders for top-level lists.
        struct LegacyOrder: Encodable { let saved: [Scope:[String]] }
        let legacy = try JSONEncoder().encode(LegacyOrder(saved:[source:["c","a","b"],category:["b","a","c"]]))
        let decoded = try JSONDecoder().decode(SkillCardOrder.self,from:legacy)
        precondition(decoded.count == 1 && decoded.arrange(skills,in:source) == skills)
        precondition(decoded.arrange(skills,in:category).map(\.id) == ["b","a","c","d"])
        var order = SkillCardOrder(defaults:one)
        for scope in [Scope.all,source,.source(.plugin),.source(.system),.promptShelf,.promptCategory(nil)] {
            precondition(!scope.canReorderSkills)
            precondition(!order.move("a",relativeTo:"c",after:true,in:scope,visible:visible))
            precondition(order.arrange(skills,in:scope) == skills)
        }
        precondition(order.count == 0)
        precondition(!order.move("a",relativeTo:"b",after:false,in:category,visible:visible))
        precondition(!order.move("c",relativeTo:"x",after:true,in:category,visible:visible))
        precondition(order.move("a",relativeTo:"c",after:true,in:category,visible:visible))
        precondition(order.move("b",relativeTo:"a",after:false,in:other,visible:visible))
        precondition(order.move("c",relativeTo:"a",after:false,in:.favorites,visible:visible))
        precondition(order.arrange(visible.filter{$0.id != "a"},in:.favorites).map(\.id) == ["c","b"])
        precondition(order.arrange(skills,in:.favorites).map(\.id) == ["c","a","b","d"])
        precondition(order.arrange(skills,in:category).map(\.id) == ["b","c","a","d"])
        precondition(order.arrange(skills,in:other).map(\.id) == ["b","a","c","d"])
        precondition(order.arrange(skills,in:source) == skills && order.count == 3)
        var dated = skills
        dated[0].addedAt = Date(timeIntervalSince1970:10)
        dated[2].addedAt = Date(timeIntervalSince1970:20)
        dated[3].addedAt = Date(timeIntervalSince1970:30)
        for scope in [Scope.all] + Origin.allCases.map(Scope.source) {
            precondition(order.arrange(dated,in:scope).map(\.id) == ["d","c","a","b"])
            precondition(decoded.arrange(dated,in:scope).map(\.id) == ["d","c","a","b"])
        }
        precondition(order.arrange(dated,in:.favorites).map(\.id) == ["c","a","b","d"])
        precondition(order.arrange(dated,in:category).map(\.id) == ["b","c","a","d"])
        print("PASS newest first in All and every source, missing dates last, manual orders preserved")
        let partial = order.arrange(skills.filter{$0.id != "c"},in:category)
        precondition(order.move("d",relativeTo:"b",after:false,in:category,visible:partial))
        order.save(to:one)
        precondition(SkillCardOrder(defaults:one).arrange(skills,in:category).map(\.id) == ["d","b","c","a"])
        precondition(SkillCardOrder(defaults:one).arrange(visible,in:.favorites).map(\.id) == ["c","a","b"])
        var prompts = PromptBook(defaults:one)
        prompts.save(PersonalPrompt(text:"自定义用法"),for:"b",in:one)
        var sidebar = SidebarOrder()
        sidebar.move(.source(.plugin),relativeTo:source,after:false,in:[source,.source(.plugin)])
        var profile = PortableSettings(favorites:["a"],sidebar:[category:SidebarPreference(name:"游戏",icon:"star")],
            sidebarOrder:sidebar,cardOrder:order,annotations:["a":Annotation(note:"备注")],prompts:prompts)
        profile.sidebar[customCategory] = SidebarPreference(name:"参考照片",icon:"camera",createdCategory:true)
        profile.sidebar[emptyCategory] = SidebarPreference(icon:"folder",createdCategory:true)
        profile.annotations["a"]?.category = "拍摄参考"
        let first = SettingsArchive(defaults:one,defaultRoot:root)
        let second = SettingsArchive.select(first.folder,in:two)
        two.set("/local/mac2",forKey:"syncFolder")
        two.set(["/local/only"],forKey:"customSkillSources")
        let backup = try first.write(profile,device:"A")
        let unchanged = try first.write(profile,device:"A")
        precondition(backup == unchanged && first.deviceID != second.deviceID)
        let listed = try second.list()
        precondition(listed.items == [backup])
        try second.restore(backup,to:two)
        let folders = try JSONDecoder().decode([Scope:SidebarPreference].self,from:two.data(forKey:"sidebarPreferences")!)
        let edits = try JSONDecoder().decode([String:Annotation].self,from:two.data(forKey:"custom")!)
        let restoredSkill = skills[0].applying(edits["a"])
        precondition(customCategory.includes(restoredSkill,favorites:[]) && restoredSkill.note == "备注")
        precondition(folders[customCategory]?.name == "参考照片")
        precondition(Set(Origin.mine.categories(in:[],sidebar:folders)) == ["空分类","拍摄参考"])
        precondition(Origin.plugin.categories(in:[],sidebar:folders).isEmpty)
        print("PASS empty and renamed folders and skill assignments survive settings transfer")
        precondition(SkillCardOrder(defaults:two) == order && SidebarOrder(defaults:two) == sidebar)
        precondition(PromptBook(defaults:two) == prompts && two.stringArray(forKey:"favorites") == ["a"])
        precondition(two.string(forKey:"syncFolder") == "/local/mac2" && two.stringArray(forKey:"customSkillSources") == ["/local/only"])
        profile.favorites=["b"]
        _ = try second.write(profile,device:"B")
        let both = try first.list()
        precondition(both.items.count == 2 && both.items.contains(backup))
        _ = try first.write(profile,device:"A")
        do {try second.restore(backup,to:two); preconditionFailure("stale restore")} catch {}
        let damaged = first.folder.appendingPathComponent("GBY-\(first.deviceID.uuidString).json")
        try Data("broken".utf8).write(to:damaged)
        let scan = try second.list()
        precondition(scan.invalid == 1 && scan.items.count == 1)
        do {try first.restore(backup,to:two); preconditionFailure("damaged restore")} catch {}
        precondition(two.stringArray(forKey:"favorites") == ["a"])
        print("PASS independent skill orders, rescans, two-device settings backup, restore, stale and damaged files")
    }

    @MainActor static func checkPromptWaterfall() {
        let layout = TwoColumnWaterfall(width:430)
        precondition(layout.frames(for:[]).isEmpty)
        let cards = layout.frames(for:[320,100,80,160,120])
        precondition(cards.map(\.width) == Array(repeating:210,count:5))
        precondition(cards.map(\.origin) == [CGPoint(x:0,y:0),CGPoint(x:220,y:0),
            CGPoint(x:220,y:110),CGPoint(x:220,y:200),CGPoint(x:0,y:330)])
        let navigation = WaterfallNavigation<Int>()
        navigation.frames = Dictionary(uniqueKeysWithValues:cards.enumerated().map {($0.offset,$0.element)})
        precondition(navigation.next(.down,from:nil,first:0) == 0)
        precondition(navigation.next(.right,from:0,first:0) == 2)
        precondition(navigation.next(.down,from:0,first:0) == 4)
        precondition(navigation.next(.up,from:3,first:0) == 2)
        precondition(navigation.next(.left,from:0,first:0) == 0)
        let file = URL(fileURLWithPath:"docs/screenshots/prompts.png")
        let image = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(file as CFURL,nil)!,0,nil)!
        precondition(PromptImage.coverRatio(at:file) == CGFloat(image.width) / CGFloat(image.height))
        print("PASS prompt waterfall geometry, uneven columns, keyboard navigation and cover proportions")
    }

    static func checkPromptPreview() throws {
        var item = LibraryPrompt(categoryID:UUID())
        precondition(!item.hasPreviewContent)
        item.title = "标题"
        precondition(item.hasPreviewContent && !item.canSave)
        item.title = " "
        item.summary = "一句话"
        precondition(item.hasPreviewContent)
        item.summary = "   "
        item.text = "正在输入"
        precondition(item.hasPreviewContent && item.canSave)
        item.text = "\n"
        precondition(!item.hasPreviewContent)

        let file = URL(fileURLWithPath:"docs/screenshots/prompts.png")
        let bytes = try Data(contentsOf:file)
        let image = try PromptImage.importing(bytes)
        item.images = [image]
        precondition(item.hasPreviewContent && !item.canSave)
        let pending = file.deletingLastPathComponent().appendingPathComponent(image.filename)
        let pixels = PromptImage.pixelSize(at:pending,bytes:bytes)
        precondition(pixels != nil && pixels == PromptImage.pixelSize(at:file))
        item.images.removeAll()
        precondition(!item.hasPreviewContent)
        let portrait = CGSize(width:1358,height:2208)
        precondition(PromptImage.detailSize(pixels:portrait,displayScale:2,maxWidth:780) == CGSize(width:679,height:1104))
        precondition(PromptImage.detailSize(pixels:portrait,displayScale:1,maxWidth:679) == CGSize(width:679,height:1104))
        let small = CGSize(width:240,height:160)
        precondition(PromptImage.detailSize(pixels:small,displayScale:1,maxWidth:780) == small)
        precondition(PromptImage.detailSize(pixels:small,displayScale:2,maxWidth:780) == CGSize(width:120,height:80))
        let wide = CGSize(width:3840,height:2160)
        precondition(PromptImage.detailSize(pixels:wide,displayScale:2,maxWidth:400) == CGSize(width:400,height:225))
        print("PASS blank and live prompt previews, in-memory images, native pixels and proportional fitting")
    }

    static func checkShelf(_ folder: URL) throws {
        var store = PromptStore(folder:folder)
        precondition(store.prompts.isEmpty && store.categories.isEmpty)
        var drawing = PromptCategory(name:"画图")
        let writing = PromptCategory(name:"文案")
        try store.saveCategory(drawing)
        try store.saveCategory(writing)
        do {
            try store.saveCategory(PromptCategory(name:" 文案 "))
            preconditionFailure("duplicate category")
        } catch PromptIssue.duplicateCategory {}
        do {
            try store.save(LibraryPrompt(title:"标题",text:"  \n"))
            preconditionFailure("blank prompt")
        } catch PromptIssue.incomplete {}
        var draft = LibraryPrompt(text:"你是专业设计师。请帮我设计一枚蓝色应用图标，背景简洁。")
        precondition(draft.canSave && draft.needsTitle)
        let longTitle = PromptTitle.extract("为我生成一张低饱和度蓝色系水彩风格的海边日落插画，适合手机壁纸。")
        precondition(longTitle == "低饱和度蓝色水彩海边日落插画")
        try store.save(draft)
        var saved = PromptStore(folder:folder).prompts[0]
        precondition(saved.automatic && saved.displayTitle == "设计蓝色应用图标")
        precondition(store.matching("设计蓝色",scope:.promptShelf) == [saved])
        let beforeBreak = saved
        saved.text = saved.text.replacingOccurrences(of:"蓝色",with:"蓝色\n")
        precondition(!saved.needsTitle && saved.displayTitle == beforeBreak.displayTitle)
        try store.save(saved)
        precondition(PromptStore(folder:folder).prompts.first == saved)
        saved.text = beforeBreak.text
        precondition(saved == beforeBreak)
        saved.text = "请帮我写一篇小红书文案。"
        precondition(saved.needsTitle)
        try store.save(saved)
        precondition(store.prompts[0].displayTitle == "写小红书文案")
        draft.title = "指定标题"
        draft.text = "先分析这些数据。"
        try store.save(draft)
        let manual = PromptStore(folder:folder).prompts[0]
        precondition(!manual.automatic && manual.displayTitle == "指定标题" && manual.generatedTitle == nil)
        draft.title = "    "
        try store.save(draft)
        precondition(store.prompts[0].displayTitle == "先分析这些数据")
        try store.remove(draft.id)
        let legacy = try JSONDecoder().decode(LibraryPrompt.self, from:Data(#"{"id":"DD2F342D-474F-48D7-AB14-667C8E290C79","title":"原来的标题","text":"提示词原文","images":[]}"#.utf8))
        precondition(legacy.displayTitle == "原来的标题" && !legacy.automatic && legacy.summary == nil)
        var annotated = legacy
        annotated.summary = "  给插画师的参考  "
        annotated.text = "保留 **符号** 和换行\n# 原文"
        try store.save(annotated)
        let reread = PromptStore(folder:folder)
        precondition(reread.prompts[0].text == annotated.text && reread.prompts[0].summary == "给插画师的参考")
        precondition(reread.matching("插画师 符号",scope:.promptShelf).map(\.id) == [legacy.id])
        annotated.summary = "   "
        try store.save(annotated)
        precondition(store.prompts.count == 1 && store.prompts[0].summary == nil)
        try store.remove(legacy.id)
        print("PASS optional description, plain-text round trip, search and clearing")
        print("PASS optional title, automatic title search and refresh, manual override, restore automatic and old records")
        do {
            _ = try PromptImage.importing(Data("invalid".utf8))
            preconditionFailure("bad image")
        } catch PromptIssue.invalidImage {}
        let bytes = Data(base64Encoded:"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")!
        let a = try PromptImage.importing(bytes)
        let b = try PromptImage.importing(bytes)
        var prompt = LibraryPrompt(title:"新年卡片",text:"白色背景\n使用蓝色。",categoryID:drawing.id,images:[a,b])
        let loose = LibraryPrompt(title:"新年贺词",text:"用一句话写下祝福。")
        try store.save(loose)
        precondition(store.matching("待归类",scope:.promptShelf,uncategorized:"待归类") == [loose])
        let aliases: [Scope:String] = [.category(.mine,"其他"):"图层工具",.category(.plugin,"其他"):"其他插件",
                                       .promptCategory(nil):"待归类",.promptCategory(drawing.id):"图片设计"]
        let restored = try JSONDecoder().decode([Scope:String].self,from:JSONEncoder().encode(aliases))
        precondition(restored == aliases)
        let sources: [Scope] = [.source(.mine),.software(.tool(.codex)),.software(.tool(.agentHub))]
        let stages: [Scope] = sources + [.promptShelf]
        for flags in 0..<16 {
            let expanded = Set(stages.enumerated().compactMap { flags & (1 << $0.offset) == 0 ? nil : $0.element })
            let rows = Scope.sidebarRows(expanded:expanded,personal:["苹果开发"],sources:sources,shelf:store)
            precondition(rows.count == Set(rows).count)
            precondition(rows.filter(\.isBranch) == [.promptShelf] + sources)
            precondition(rows.filter { $0.parent == .promptShelf }.count == (expanded.contains(.promptShelf) ? 3 : 0))
            for parent in sources {
                let count = parent == .source(.mine) ? 1 : 2
                precondition(rows.filter { $0.parent == parent }.count == (expanded.contains(parent) ? count : 0))
            }
        }
        print("PASS unique sidebar rows under all 16 disclosure combinations")
        checkOrder(store)
        do {
            try store.save(prompt,mediaData:[a.id:bytes])
            preconditionFailure("missing image")
        } catch PromptIssue.invalidImage {}
        precondition(!FileManager.default.fileExists(atPath:store.url(a).path) && store.prompts == [loose])
        try store.save(prompt,mediaData:[a.id:bytes,b.id:bytes])
        drawing.name = "海报"
        try store.saveCategory(drawing)
        var reload = PromptStore(folder:folder)
        precondition(reload.categories == [drawing,writing] && reload.prompts == [prompt,loose])
        precondition(reload.matching("新年 蓝色 海报",scope:.promptShelf) == [prompt])
        precondition(reload.matching("新年",scope:.promptCategory(nil)) == [loose])
        precondition(reload.matching("",scope:.promptCategory(writing.id)).isEmpty)
        try reload.removeCategory(drawing.id)
        prompt.categoryID = nil
        let fresh = PromptStore(folder:folder)
        let kept = try Data(contentsOf:fresh.url(b))
        precondition(fresh.prompts == [prompt,loose] && fresh.count(in:nil) == 2 && kept == bytes)
        do {
            try store.remove(loose.id)
            preconditionFailure("stale index")
        } catch PromptIssue.changed {}
        prompt.categoryID = writing.id
        prompt.text = "换个配色"
        prompt.images.removeFirst()
        try reload.save(prompt)
        precondition(!FileManager.default.fileExists(atPath:reload.url(a).path))
        precondition(reload.matching("",scope:.promptCategory(writing.id)) == [prompt])
        try reload.remove(prompt.id)
        precondition(!FileManager.default.fileExists(atPath:reload.url(b).path))
        precondition(PromptStore(folder:folder).prompts == [loose])
        print("PASS personal prompt shelf, categories, rename, validation, image copies, rollback, restart, search, reassignment and deletion")
    }

    static func checkGlobalSearch(_ items: [Skill]) {
        let saved: Set<String> = [items[0].id]
        let scopes: [Scope] = [.all, .favorites] + Origin.allCases.map(Scope.source)
            + items.map { .category($0.origin, $0.category) }
        for scope in scopes {
            let visible = items.filter { scope.includes($0, favorites:saved) }
            for query in ["", "   ", " - "] {
                precondition(Search.matching(query,in:items,browsing:scope,favorites:saved) == visible)
            }
            for item in items {
                let results = Search.matching(item.name,in:items,browsing:scope,favorites:saved)
                precondition(results.first?.id == item.id)
                precondition(results == Search.matching(item.name,in:items))
            }
            precondition(Search.matching("不存在的搜索xyz987",in:items,browsing:scope).isEmpty)
        }
        precondition(Search.matching("imagegen",in:items,browsing:.favorites).first?.origin == .system)
        precondition(Search.matching("xctrace",in:items,browsing:.promptShelf).isEmpty)
        print("PASS global skill search, empty favorites, scoped browsing and prompt isolation")
    }

    static func checkUnderstanding(_ guide:[String:Guide]) async throws {
        let folder = FileManager.default.temporaryDirectory
        func skill(_ text:String, _ name:String = "opaque") -> Skill {
            Skill(id:"new",name:name,origin:.mine,provider:"Codex",folder:folder,original:text,
                  guide:Guide(title:name,summary:text),state:"",inLibrary:false)
        }
        let cases = [
            ("校对用户界面上的文字，去掉翻译腔。","润色中文文案","图标与排版"),
            ("Analyze meeting notes, don't translate anything.","整理会议纪要","办公文档"),
            ("Turn mobile app screenshots into editable Sketch artboards.","截图转 Sketch 设计稿","Sketch"),
            ("Use this skill when the user wants to generate subtitles from a video.","生成字幕","音频与视频"),
            ("去掉商品照片的纯色背景。","去除图片背景","图片生成"),
            ("复查这个页面的排版和层级，必要时生成配图。","界面设计优化","图标与排版"),
            ("Polish an AI-looking UI. Can also generate images and edit video.","界面设计优化","图标与排版"),
            ("Extract tables from PDF documents with embedded images.","提取 PDF 内容","办公文档"),
            ("帮我整理会议纪要，也可以翻译成英文。","整理会议纪要","办公文档"),
            ("给这个网页设计图标，不需要生成背景图片。","设计图标","图标与排版"),
            ("把产品文案改写成自然的中文，不要翻译代码。","润色中文文案","图标与排版"),
            ("检查 SwiftUI 列表滚动时的卡顿。","优化 SwiftUI 性能","苹果开发"),
            ("审查代码改动，另外附上界面截图。","审查代码","开发辅助"),
            ("批量压缩照片，保留原始数据。","图片压缩","图片生成"),
            ("清洗 CSV 表格，识别重复数据。","整理表格数据","办公文档")]
        for (text,title,category) in cases {
            let g = Chinese.draft(skill(text))
            precondition(g.title == title && g.category == category,"\(text) → \(g.title) / \(g.category)")
            precondition(g.exampleTitles?.count == 3 && g.suggestions?.count == 2)
        }
        let item = skill("检查页面布局和字号，无需改动图片。","校对详情页")
        let translator = Translator()
        let result = await translator.analyze(item,languagePack:false)
        precondition(result.guide.title == "校对详情页" && result.guide.summary == item.original)
        precondition(result.matches(item) && !result.matches(skill("内容改变")) && !result.matches(skill(item.original,"更改标题")))
        let encoded = try JSONEncoder().encode(result)
        let decoded = try JSONDecoder().decode(LocalTranslation.self,from:encoded)
        precondition(decoded == result)
        let new = await translator.analyze(skill("把开会时大家说的话变成决议和下一步事项"),languagePack:false)
        let unrelated = await translator.analyze(skill("做个周末旅游攻略，查一下天气"),languagePack:false)
        precondition(unrelated.guide.title != "修复 CI 检查" && unrelated.guide.title != "整理会议纪要")
        print("PASS local semantic recognition and metadata cache, meeting paraphrase → \(new.guide.title)")
        precondition(guide["unslop"]?.title == "界面设计优化" && guide["unslop"]?.category == "图标与排版")
        var row = item
        row.guide = guide["unslop"]!
        let personal = row.applying(Annotation(title:"手动标题",note:"私人备注",example:"我的用法",category:"摄影"))
        precondition(personal.guide.title == "手动标题" && personal.category == "摄影" && personal.note == "私人备注")
        precondition(personal.examples.first == "我的用法" && personal.exampleToCopy == "$校对详情页 我的用法")
        precondition(Search.matching("突出产品特色",in:[row]) == [row])
        let old = skill("改动前")
        var second = row
        second.id = "second"
        precondition(SkillChanges(before:[row],after:[row]).message == "已刷新，无变化")
        precondition(SkillChanges(before:[row],after:[row,second]).message == "新增 1 个技能")
        precondition(SkillChanges(before:[row,second],after:[row]).message == "移除 1 个技能")
        precondition(SkillChanges(before:[old],after:[row,second]).message == "更新 2 个技能")
        print("PASS bilingual task recognition, incidental capabilities, author text, overrides and refresh changes")
    }

    static func checkExamples(_ guide:[String:Guide]) {
        let folder = FileManager.default.temporaryDirectory
        for (key,value) in guide {
            let item = Skill(id:key,name:key,origin:.plugin,provider:"provider · 1.0",folder:folder,
                             original:"",guide:value,state:"",inLibrary:false)
            let expected = [value.example] + (value.suggestions ?? [])
            precondition(value.exampleTitles?.count == 3 && Set(value.exampleTitles ?? []).count == 3, key)
            precondition(item.exampleRows.map(\.title) == value.exampleTitles)
            precondition(expected.count == 3 && item.examples == expected && Set(expected).count == 3)
            for text in expected {
                precondition(item.copyText(for:text) == "$provider:\(key) \(text)")
            }
            precondition(item.exampleToCopy == "$provider:\(key) \(value.example)")
            let edited = item.applying(Annotation(example:"$\(key) 自定义用法"))
            precondition(edited.exampleRows.first?.title == "自定义用法")
            precondition(edited.examples == ["自定义用法"] + Array(expected.dropFirst()))
            precondition(edited.exampleToCopy == "$provider:\(key) 自定义用法")
            let repeated = item.applying(Annotation(example:expected[1]))
            precondition(Set(repeated.examples).count == 3 && repeated.examples.first == expected[1])
        }
        var unknown = Skill(id:"local",name:"custom",origin:.mine,provider:"Cursor",folder:folder,original:"",
                            guide:Guide(title:"新技能",summary:""),state:"",inLibrary:false)
        precondition(Set(unknown.examples).count == 3)
        unknown.guide = Chinese.draft(unknown)
        precondition(unknown.examples.count == 3 && unknown.examples.first == unknown.guide.example)
        let sound = Skill(id:"sound",name:"game-audio-design",origin:.mine,provider:"Codex",folder:folder,original:"",
                          guide:guide["game-audio-design"]!,state:"",inLibrary:false)
        precondition(Search.matching("木板和石阶",in:[sound]).first == sound)
        precondition(Search.matching("雨声无缝循环",in:[sound]).first == sound)
        print("PASS \(guide.count) sets of 3 examples, per-row copy, overrides, fallback and search")
    }

    static func checkSources(_ guide:[String:Guide]) async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appending(path:UUID().uuidString,directoryHint:.isDirectory)
        defer {try? fm.removeItem(at:root)}
        let places = Locations(home:root)
        let scanner = LibraryScanner(locations:places,guide:guide)
        let archive = places.defaultLibrary
        let custom = root.appending(path:"project/.agents/skills",directoryHint:.isDirectory)
        var prefs = ScanPreferences()
        func add(_ dir:URL, _ name:String, _ description:String = "Generate an image.") throws {
            try fm.createDirectory(at:dir,withIntermediateDirectories:true)
            try "---\nname: \(name)\ndescription: \(description)\n---\n".write(
                to:dir.appendingPathComponent("SKILL.md"),atomically:true,encoding:.utf8)
        }
        let claude = AgentSource.claude.folder(in:places).appending(path:"image-creator")
        let cursor = AgentSource.cursor.folder(in:places).appending(path:"media/image-creator")
        let gemini = AgentSource.gemini.folder(in:places).appending(path:"image-creator")
        let code = AgentSource.opencode.folder(in:places)
        try add(claude,"image-creator")
        try add(cursor,"image-creator")
        try add(gemini,"image-creator","Different implementation")
        try add(code.appending(path:"tools/review"),"code-audit","Review source code.")
        try "---\nname: standalone\n---\nConvert files.".write(to:code.appending(path:"standalone.md"),atomically:true,encoding:.utf8)
        try add(custom.appending(path:"test"),"my-helper","自定义技能")
        try fm.createSymbolicLink(at:custom.appending(path:"mirror"),withDestinationURL:claude)
        try fm.createSymbolicLink(at:custom.appending(path:"loop"),withDestinationURL:custom)
        try fm.createDirectory(at:archive,withIntermediateDirectories:true)
        precondition(prefs.add(claude,locations:places,destination:archive) != nil)
        precondition(prefs.add(archive,locations:places,destination:archive) != nil)
        precondition(prefs.add(custom,locations:places,destination:archive) == nil)
        precondition(prefs.add(custom,locations:places,destination:archive) != nil)
        let first = await scanner.scan(destination:archive,copyNew:true,preferences:prefs)
        precondition(first.skills.count == 5 && !first.pending && first.messages.isEmpty)
        let merged = first.skills.first { $0.installations.count == 3 }!
        precondition(merged.name=="image-creator" && first.skills.filter { $0.name == merged.name }.count == 2)
        precondition(first.statuses["cursor"]?.count==1 && first.statuses["opencode"]?.count==2)
        precondition(Chinese.draft(merged).category=="图片生成")
        precondition(Search.matching("Cursor",in:first.skills).first?.id == merged.id)
        precondition(first.skills.first { $0.name=="standalone" }?.file.lastPathComponent=="standalone.md")
        let sources = prefs.sources(in:places)
        prefs.setEnabled(false,for:sources.first{$0.agent == .claude}!)
        let key = UUID().uuidString, d = UserDefaults(suiteName:key)!
        defer { d.removePersistentDomain(forName:key) }
        prefs.save(to:d)
        precondition(ScanPreferences(defaults:d)==prefs)
        let second = await scanner.scan(destination:archive,copyNew:true,preferences:prefs,aliases:first.aliases)
        precondition(second.skills.first { $0.id == merged.id }?.installations.count == 2)
        precondition(second.statuses["claude"]?.state == .disabled)
        prefs.remove(sources.last!)
        let third = await scanner.scan(destination:archive,copyNew:true,preferences:prefs,aliases:second.aliases)
        precondition(third.skills.count == 4 && third.skills.allSatisfy{ $0.name != "my-helper" })
        precondition(fm.fileExists(atPath:custom.appending(path:"test/SKILL.md").path))
        precondition((try? fm.contentsOfDirectory(atPath:archive.path)) == [])
        try "new".write(to:cursor.appending(path:"extra.txt"),atomically:true,encoding:.utf8)
        prefs.setEnabled(true,for:sources.first{$0.agent == .claude}!)
        try add(places.system.appending(path:"system-one"),"system-one")
        try add(places.plugins.appending(path:"vendor/test/1/skills/my-plugin"),"my-plugin")
        try add(places.codex.appending(path:"personal"),"personal")
        let split = await scanner.scan(destination:archive,copyNew:false,preferences:prefs,aliases:third.aliases)
        precondition(Set(split.skills.map(\.id)).count == 8 && split.skills.count == 8)
        precondition(Search.matching("test:my-plugin",in:split.skills).first?.name=="my-plugin")
        prefs.setEnabled(false,for:sources.first{$0.agent == .codex}!)
        let off = await scanner.scan(destination:archive,copyNew:true,preferences:prefs)
        precondition(off.skills.count == 5 && off.skills.allSatisfy { $0.origin == .mine } && !off.pending)
        let overlap = await scanner.scan(destination:code,copyNew:true)
        precondition(!overlap.hasFolder && !overlap.pending)
        print("PASS agent discovery, nested and single files, duplicate links and copies, divergent packages, source toggles, saved preferences, read-only custom folders")
    }

    @MainActor static func checkToolSources() async throws {
        let fm = FileManager.default
        let home = fm.temporaryDirectory.appending(path:UUID().uuidString,directoryHint:.isDirectory)
        let places = Locations(home:home)
        let scanner = LibraryScanner(locations:places,guide:[:])
        let archive = places.defaultLibrary
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer {try? fm.removeItem(at:home); defaults.removePersistentDomain(forName:suite)}
        func check(_ ok:Bool, _ label:String) {
            guard ok else {print("FAIL tool sources: \(label)"); exit(1)}
        }
        func make(_ file:String, _ name:String, _ detail:String = "Summarize reports.") throws {
            let dst = home.appending(path:file)
            try fm.createDirectory(at:dst.deletingLastPathComponent(),withIntermediateDirectories:true)
            try "---\nname: \(name)\ndescription: \(detail)\n---\nTest.".write(to:dst,atomically:true,encoding:.utf8)
        }
        try fm.createDirectory(at:archive,withIntermediateDirectories:true)
        try fm.createDirectory(at:home.appending(path:"Applications/DeepSeek Harness.app"),withIntermediateDirectories:true)
        var prefs = ScanPreferences()
        let dsh = AgentSource.deepseek.source(in:places)
        let initial = await scanner.scan(destination:archive,copyNew:false)
        check(initial.statuses[dsh.id]?.state == .installed && initial.skills.isEmpty,"installed with no skills")
        let agents = AgentSource.allCases.filter { ![.codex,.shared,.cowork,.claude,.gemini,.agentHub].contains($0) }
        for agent in agents {
            let path = agent.folder(in:places).pathComponents.dropFirst(home.pathComponents.count).joined(separator:"/")
            try make(path + "/example/SKILL.md","test-" + agent.rawValue.lowercased())
        }
        try make(".dsh/skills/report.md","report")
        try make(".dsh/skills/docs/deep/SKILL.md","nested")
        try make(".agents/skills/shared.md","shared")
        try make(".config/agents/skills/portable/SKILL.md","portable")
        try make(".kimi/skills/report/SKILL.md","test-kimi")
        try make(".openclaw/workspace/skills/extra/SKILL.md","claw-workspace")
        try make(".hermes/skills/media/photos/SKILL.md","photos")
        for (file,content) in [("README.md","# Welcome"),("open.md","---\nname: broken\ndescription: missing end"),
                               ("bad.md","---\nname: Bad Name\ndescription: invalid\n---")] {
            try content.write(to:dsh.folder.appending(path:file),atomically:true,encoding:.utf8)
        }
        try make(".dsh/plugins/weather/skills/forecast/SKILL.md","forecast")
        try make(".dsh/profiles/desktop/node_modules/@test/dsh/skills/brief/SKILL.md","brief")
        try make(".dsh/profiles/node_modules/dependency/skills/other/SKILL.md","unrelated")
        try make(".dsh/profiles/desktop/node_modules/@test/dsh/node_modules/dependency/skills/x/SKILL.md","unrelated")
        try make(".claude/plugins/cache/vendor/tools/1.2/skills/inspect/SKILL.md","inspect","Old")
        try make(".claude/plugins/cache/vendor/tools/1.10/skills/inspect/SKILL.md","inspect","New")
        try make(".cursor/plugins/cache/shop/ui/skills/components/SKILL.md","components")
        try make(".cursor/plugins/local/tools/skills/measure/SKILL.md","measure")
        try make(".copilot/installed-plugins/_direct/my-plugin/skills/collect/SKILL.md","collect")
        try make(".gemini/extensions/calendar/skills/schedule/SKILL.md","schedule")
        let sessions = "Library/Application Support/Claude/local-agent-mode-sessions"
        try make(sessions + "/skills-plugin/account/workspace/skills/sheets/SKILL.md","sheets")
        try make(sessions + "/account/workspace/skills/private/SKILL.md","unrelated")
        try make(".gemini/extensions/calendar/docs/SKILL.md","unrelated")
        let first = await scanner.scan(destination:archive,copyNew:true,knownDates:[:],preferences:prefs)
        for agent in agents {
            check(first.skills.contains { $0.name == "test-" + agent.rawValue.lowercased() &&
                $0.installations.first?.sourceID == agent.rawValue },agent.title)
        }
        let names = Set(first.skills.map(\.name))
        check(names.isSuperset(of:["report","shared","portable","claw-workspace","photos"]),"secondary roots")
        check(first.skills.count == agents.count + 5 + 8 && names.count == first.skills.count,"unique skills \(names.sorted())")
        check(first.statuses[dsh.id]?.count == 4 && first.statuses["kimi"]?.count == 1,"unique counts")
        check(first.skills.first(where:{$0.name == "report"})?.copyPrefix == "请使用「report」技能，","natural prefix")
        check(!first.pending && first.messages.isEmpty,"no sync")
        let later = Date().addingTimeInterval(172800)
        let imported = await scanner.scan(destination:archive,copyNew:false,now:later,knownDates:[:],importingSources:[.deepseek])
        check(imported.skills.first(where:{$0.name == "report"})?.addedAt ?? later < later,"import installation date")
        let custom = dsh.folder.standardizedFileURL
        defaults.set([custom.path],forKey:"customSkillSources")
        let oldID = "external:folder:\(custom.path)/example"
        let preserved = await scanner.scan(destination:archive,copyNew:false,knownDates:[oldID:.distantPast],
                                           preferences:ScanPreferences(defaults:defaults),importingSources:[.deepseek])
        let carried = preserved.skills.filter {$0.name == "test-deepseek"}.map(\.id)
        check(carried == [oldID],"legacy custom ID \(carried) expected \(oldID) aliases \(preserved.aliases)")
        print("PASS multi-agent discovery, shared roots, standalone validation, nested skills and duplicate installations")

        let plugins = first.skills.filter {$0.origin == .plugin}
        check(Set(plugins.map(\.name)) == ["inspect","components","measure","schedule","forecast","brief","collect","sheets"],"plugin boundaries")
        let inspect = plugins.first {$0.name == "inspect"}
        check(inspect?.original == "New" && inspect?.copyPrefix == "/tools:inspect","newest cache and namespace")
        check(first.statuses["cowork"]?.count == 1 && first.statuses["claude"]?.count == 1,"plugin-only sources")
        check(Search.matching("DeepSeek",in:first.skills).count == 4,"search by tool")
        try make(".claude/plugins/cache/vendor/tools/2.0/skills/inspect/SKILL.md","inspect","Updated")
        let enabledRoots = prefs.watchRoots(in:places)
        check(dsh.roots.allSatisfy {enabledRoots.contains($0.url)},"watch plugin roots")
        check(prefs.add(home.appending(path:".dsh/plugins/weather/skills"),locations:places,destination:archive) != nil,"overlapping source")
        prefs.setEnabled(false,for:dsh)
        let disabledRoots = prefs.watchRoots(in:places)
        check(!dsh.roots.contains {disabledRoots.contains($0.url)},"stop watching")
        let off = await scanner.scan(destination:archive,copyNew:true,knownDates:[:],preferences:prefs)
        check(off.statuses[dsh.id]?.state == .disabled && off.skills.count == first.skills.count - 4,"toggle whole tool")
        check(off.skills.first(where:{$0.name == "inspect"})?.id == inspect?.id,"stable plugin ID")
        check((try fm.contentsOfDirectory(atPath:archive.path)).isEmpty,"no copies")
        let overlap = await scanner.scan(destination:home.appending(path:".dsh/plugins/weather/skills"),copyNew:true)
        check(!overlap.hasFolder && !overlap.pending,"sync protection")
        print("PASS plugin roots, cache versions, source isolation, search, watches and sync protection")

        let keys = MemoryKeys(), client = StubModel()
        let ai = AIRecognition(defaults:defaults,keys:keys,client:client)
        try await ai.save(AIOptions(includeBody:true),entered:"test-credential",enable:true)
        let installed = first.skills.filter { $0.installations.first?.sourceID == "deepseek" || $0.origin == .plugin }
        ai.recordSourceUpgrade(installed,knownDates:[:])
        let next = AIRecognition(defaults:defaults,keys:keys,client:client)
        try make(".dsh/skills/new-task/SKILL.md","new-task")
        let refresh = await scanner.scan(destination:archive,copyNew:false,knownDates:[:])
        let current = refresh.skills.filter { $0.installations.first?.sourceID == "deepseek" || $0.origin == .plugin }
        next.recordSourceUpgrade(current,knownDates:[:])
        next.sync(current) {}
        while next.processing {await Task.yield()}
        let count = await client.count
        let last = await client.last
        check(count == 1 && last?.name == "new-task","existing skills must not be sent on upgrade")
        print("PASS AI baseline on source upgrade, persisted exclusion and later automatic recognition")
    }

    @MainActor static func checkSoftwareSources() async throws {
        let fm = FileManager.default
        let home = fm.temporaryDirectory.appending(path:UUID().uuidString,directoryHint:.isDirectory)
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer {try? fm.removeItem(at:home); defaults.removePersistentDomain(forName:suite)}
        let places = Locations(home:home)
        let scanner = LibraryScanner(locations:places,guide:[:])
        func check(_ ok:Bool,_ label:String) {
            guard ok else {print("FAIL software source: \(label)");exit(1)}
        }
        func write(_ name:String,_ text:String) throws {
            let file = home.appending(path:name)
            try fm.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
            try text.write(to:file,atomically:true,encoding:.utf8)
        }
        func add(_ path:String,_ name:String) throws {
            try write(path + "/SKILL.md","---\nname: \(name)\ndescription: test\nalias: 测试技能\n---\nTest")
        }
        let user = ".agent-hub/users/one"
        let worker = user + "/digital-workers/123/skills"
        try add(user + "/skills/base","base")
        try write(user + "/skills/.builtin-skills-sync-stamp","1.0:build\nbase\n")
        try add(user + "/skills/list","list")
        try write(user + "/skills/list/.version.json",#"{"skillName":"商品清单","installedAt":1}"#)
        try add(worker + "/list","list")
        try write(worker + "/list/.version.json",#"{"skillName":"商品清单","installedAt":2}"#)
        try add(worker + "/media","media")
        try add(".agent-hub/users/two/skills/media","media")
        try write(".agent-hub/users/two/skills/media/tool.py","different")
        try add(user + "/skill-packages/prod/19/v1/extra","cache")
        try add(user + "/workspace/skills/private","workspace")
        try add(user + "/skills/doc/nested","nested")
        try fm.createSymbolicLink(at:home.appending(path:worker+"/outside"),
                                  withDestinationURL:home.appending(path:user+"/workspace/skills/private"))
        try add(".codex/skills/.system/creator","creator")
        try add(".codex/plugins/cache/vendor/pdf/1/skills/read","read")
        try add(".codex/skills/grok-fan","grok-voice")
        let plugin = "plugins/grok-voice"
        try write(plugin+"/.cursor-plugin/plugin.json",#"{"name":"grok-voice"}"#)
        try add(plugin+"/skills/voice","voice")
        try fm.createSymbolicLink(at:places.codex.appending(path:"voice"),withDestinationURL:home.appending(path:plugin+"/skills/voice"))
        try fm.createDirectory(at:places.defaultLibrary,withIntermediateDirectories:true)
        let keys = MemoryKeys(), client = StubModel()
        defaults.set(["legacy"],forKey:"ai.importedSources.v1")
        let ai = AIRecognition(defaults:defaults,keys:keys,client:client)
        try await ai.save(AIOptions(),entered:"test-credential",enable:true)
        let known = ["mine:voice":Date.distantPast]
        let first = await scanner.scan(destination:places.defaultLibrary,copyNew:false,knownDates:known,
                                       importingSources:ai.sourcesToImport)
        let app = SkillSoftware.tool(.agentHub)
        let members = first.skills.filter {Scope.software(app).includes($0,favorites:[])}
        check(first.skills.count == 8 && members.count == 4 && first.statuses["agentHub"]?.count == 4,"installed roots only")
        check(members.allSatisfy { $0.installations.allSatisfy { $0.personalRoot == nil } },"read only")
        check(members.allSatisfy { $0.identifier == $0.name },"no store prefix on skill identifiers")
        check(members.filter { $0.navigationScope == .softwareSection(app,.system) }.map(\.name) == ["base"],"builtin")
        check(members.filter { $0.name == "media" && $0.sourceTitle == "测试技能" }.count == 2,"different scripts")
        check(Search.matching("商品清单",in:members).first?.installations.count == 2,"store title and shared copies")
        check(first.skills.filter { $0.software == .tool(.codex) }.count == 2,"Codex")
        let voice = first.skills.first { $0.navigationScope == .softwareSection(.grok,.plugin) }
        check(voice?.id == "mine:voice" && voice?.addedAt == .distantPast && voice?.installations.first?.personalRoot == nil,
              "linked Grok plugin retains ID and date")
        check(first.skills.filter { $0.origin == .mine }.map(\.name) == ["grok-voice"],"no name-only reassignment")
        ai.recordSourceUpgrade(members,knownDates:known)
        let next = AIRecognition(defaults:defaults,keys:keys,client:client)
        next.sync(members) {}
        while next.processing {await Task.yield()}
        let initialCalls = await client.count
        check(initialCalls == 0 && next.sourcesToImport.isEmpty &&
              defaults.stringArray(forKey:"ai.importedSources.v1")?.contains("legacy") == true,"no paid backfill")
        try add(worker+"/later","later")
        let refreshed = await scanner.scan(destination:places.defaultLibrary,copyNew:false,knownDates:known,
                                           aliases:first.aliases,importingSources:next.sourcesToImport)
        next.sync(refreshed.skills.filter {$0.software == app}) {}
        while next.processing {await Task.yield()}
        let calls = await client.count
        check(calls == 1 && refreshed.skills.count == 9,"later install")
        var prefs = ScanPreferences()
        prefs.setEnabled(false,for:AgentSource.agentHub.source(in:places))
        let off = await scanner.scan(destination:places.defaultLibrary,copyNew:false,preferences:prefs)
        check(off.statuses["agentHub"]?.state == .disabled && off.skills.count == 4,"source toggle")
        print("PASS Agent Hub built-ins, worker boundaries, deduplication, upgrade and Grok software grouping")
    }

    static func checkPluginGroups() async throws {
        let fm = FileManager.default
        let home = fm.temporaryDirectory.appending(path:UUID().uuidString)
        let key = UUID().uuidString
        let d = UserDefaults(suiteName:key)!
        defer {try? fm.removeItem(at:home); d.removePersistentDomain(forName:key)}
        let paths = Locations(home:home)
        let scanner = LibraryScanner(locations:paths,guide:[:])
        func install(_ id:String, _ title:String?, _ names:[String], version:String = "1") throws {
            let versionRoot = paths.plugins.appending(path:"vendor/\(id)/\(version)")
            if let title {
                let manifest = versionRoot.appending(path:".codex-plugin")
                try fm.createDirectory(at:manifest,withIntermediateDirectories:true)
                let json = try JSONEncoder().encode(["interface":["displayName":title]])
                try json.write(to:manifest.appending(path:"plugin.json"))
            }
            for name in names {
                let path = versionRoot.appending(path:"skills/" + name)
                try fm.createDirectory(at:path,withIntermediateDirectories:true)
                try "---\nname: \(name)\ndescription: test\n---\n".write(
                    to:path.appending(path:"SKILL.md"),atomically:true,encoding:.utf8)
            }
        }
        try install("documents","Documents",["one","two"])
        try install("pdf","PDF",["one"])
        try install("build-ios-apps","Build iOS Apps",["ui","debug"])
        try install("google-drive","Google Drive",["first","second"])
        try install("audiogen","Sound",["synth"])
        try install("new-plugin",nil,["new"])
        try install("other-provider","Sound",["other"])
        let rows = await scanner.scan(destination:paths.defaultLibrary,copyNew:false).skills
        let categories = Origin.plugin.categories(in:rows)
        precondition(categories == ["苹果开发","办公文档","Google 办公","音频与视频","new-plugin","other-provider"])
        precondition(rows.count == 10 && rows.allSatisfy { $0.origin == .plugin })
        let office = Scope.category(.plugin,"办公文档")
        let docs = rows.filter {office.includes($0,favorites:[])}
        precondition(docs.count == 3 && Set(docs.map(\.pluginName)) == ["documents","pdf"])
        precondition(rows.filter { $0.category == "苹果开发" }.count == 2)
        precondition(Set(Search.matching("Sound",in:rows).map(\.category)) == ["音频与视频","other-provider"])
        let drive = Scope.category(.plugin,"Google 办公")
        let driveItems = rows.filter {drive.includes($0,favorites:[])}
        var order = SkillCardOrder(defaults:d)
        precondition(order.move(driveItems[1].id,relativeTo:driveItems[0].id,after:false,in:drive,visible:driveItems))
        order.save(to:d)
        try install("google-drive","Drive Renamed",["first","second"],version:"2")
        let updated = await scanner.scan(destination:paths.defaultLibrary,copyNew:false).skills
        let matches = Search.matching("Drive Renamed",in:updated)
        precondition(matches.count == 2 && matches.allSatisfy { drive.includes($0,favorites:[]) })
        precondition(SkillCardOrder(defaults:d).arrange(matches,in:drive).map(\.name) == ["second","first"])
        print("PASS plugin categories, shared groups, unknown providers, display name search and saved order")
    }

    static func checkManualRefresh(_ home: URL) async throws {
        let paths = Locations(home:home)
        let folder = paths.codex.appendingPathComponent("demo")
        let file = folder.appendingPathComponent("SKILL.md")
        let fm = FileManager.default
        try fm.createDirectory(at:folder,withIntermediateDirectories:true)
        let stamp = Date(timeIntervalSince1970:1_700_000_000)
        func write(_ description:String) throws {
            try "---\nname: demo\ndescription: \(description)\n---".write(to:file,atomically:true,encoding:.utf8)
            try fm.setAttributes([.modificationDate:stamp],ofItemAtPath:file.path)
        }
        let scanner = LibraryScanner(locations:paths,guide:[:])
        try write("first")
        let first = await scanner.scan(destination:paths.defaultLibrary,copyNew:false)
        try write("other")
        let fresh = await scanner.scan(destination:paths.defaultLibrary,copyNew:false,forceReload:true)
        let next = await scanner.scan(destination:paths.defaultLibrary,copyNew:false)
        precondition(first.skills.first?.original == "first")
        precondition(fresh.skills.first?.original == "other" && next.skills.first?.original == "other")
        try write("Polish an AI-looking UI. Can also generate images.")
        let installed = await scanner.scan(destination:paths.defaultLibrary,copyNew:false,forceReload:true)
        let translator = Translator()
        let original = installed.skills[0]
        let polished = await translator.analyze(original,languagePack:false)
        precondition(polished.guide.title == "界面设计优化" && polished.guide.category == "图标与排版")
        try write("将项目里的文件按日期整理到不同目录。")
        let changed = await scanner.scan(destination:paths.defaultLibrary,copyNew:false,forceReload:true)
        let updated = changed.skills[0]
        let revised = await translator.analyze(updated,languagePack:false)
        precondition(!polished.matches(updated) && revised.guide.title != polished.guide.title)
        precondition(revised.guide.exampleTitles?.first == "预览目录")
        precondition(SkillChanges(before:installed.skills,after:changed.skills).updated == 1)
        precondition(updated.applying(Annotation(title:"我的名称")).guide.title == "我的名称")
        print("PASS rescan and reinterpret unknown skills without relying on skill IDs")
        print("PASS manual refresh rereads same-size edits with unchanged timestamps and updates the cache")
    }

    static func checkSkillRemoval() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appending(path:"GBY-removal-\(UUID().uuidString)",directoryHint:.isDirectory)
            .resolvingSymlinksInPath()
        let places = Locations(home:root)
        let archive = places.synologyLibrary
        let scanner = LibraryScanner(locations:places,guide:[:])
        let bin = root.appending(path:"TestTrash")
        defer {try? fm.removeItem(at:root)}
        for dir in [places.codex,places.agents,archive,bin] {
            try fm.createDirectory(at:dir,withIntermediateDirectories:true)
        }
        func check(_ condition:Bool, line:Int = #line) throws {
            if !condition {throw NSError(domain:"SkillRemoval line \(line)",code:1)}
        }
        func add(_ dir:URL, _ name:String) throws {
            try fm.createDirectory(at:dir,withIntermediateDirectories:true)
            try "---\nname: \(name)\ndescription: fixture\n---\n".write(to:dir.appendingPathComponent("SKILL.md"),
                atomically:true,encoding:.utf8)
        }
        func find(_ name:String, prefs:ScanPreferences = .init()) async throws -> Skill {
            let report = await scanner.scan(destination:archive,copyNew:false,preferences:prefs,forceReload:true)
            guard let match = report.skills.first(where:{$0.name == name}) else {throw SkillRemovalError.changed}
            return match
        }
        func recycle(_ url:URL) throws -> URL {
            let dest = bin.appendingPathComponent(UUID().uuidString)
            try fm.moveItem(at:url,to:dest)
            return dest
        }
        let link = places.codex.appending(path:"linked")
        let shared = places.agents.appending(path:"linked")
        let original = archive.appending(path:"linked")
        try add(original,"linked")
        try fm.createSymbolicLink(at:link,withDestinationURL:original)
        try fm.createSymbolicLink(at:shared,withDestinationURL:original)
        let skill = try await find("linked")
        let plan = try await scanner.removalPlan(for:skill,destination:archive,preferences:.init())
        try check(plan.synced && plan.items.count == 3 && plan.items.filter(\.isLink).count == 2)
        try check(Set(plan.items.map(\.id)) == Set([link.path,shared.path,original.path]))
        try check(fm.fileExists(atPath:link.path) && fm.fileExists(atPath:shared.path))
        do {
            try plan.moveToTrash { url in
                if url.path == original.path {throw CocoaError(.fileWriteNoPermission)}
                return try recycle(url)
            }
            try check(false)
        } catch SkillRemovalError.failed {}
        try check(fm.fileExists(atPath:link.path) && fm.fileExists(atPath:shared.path))
        try check(fm.contentsOfDirectory(atPath:bin.path).isEmpty)
        let updated = try await scanner.removalPlan(for:skill,destination:archive,preferences:.init())
        try updated.moveToTrash(using:recycle)
        let after = await scanner.scan(destination:archive,copyNew:true)
        try check(after.skills.isEmpty && !after.pending && !fm.fileExists(atPath:original.path))
        try check((try? fm.destinationOfSymbolicLink(atPath:link.path)) == nil)
        print("PASS personal skill removal, linked installs, synced original, rollback and rescan")

        let local = places.codex.appending(path:"duplicate")
        let copy = archive.appending(path:"duplicate")
        try add(local,"duplicate")
        try fm.copyItem(at:local,to:copy)
        let duplicate = try await find("duplicate")
        let both = try await scanner.removalPlan(for:duplicate,destination:archive,preferences:.init())
        try check(Set(both.items.map(\.id)) == Set([local.path,copy.path]))
        try "different".write(to:copy.appending(path:"keep"),atomically:true,encoding:.utf8)
        do {
            try await scanner.trashSkill(duplicate,confirmed:both,destination:archive,preferences:.init())
            try check(false)
        } catch SkillRemovalError.changed {}
        try check(fm.fileExists(atPath:local.path) && fm.fileExists(atPath:copy.path))
        let conflict = try await find("duplicate")
        let one = try await scanner.removalPlan(for:conflict,destination:archive,preferences:.init())
        try check(one.items.map(\.id) == [local.path])
        try one.moveToTrash(using:recycle)
        try check(fm.fileExists(atPath:copy.appending(path:"keep").path))
        let archiveOnly = try await find("duplicate")
        let last = try await scanner.removalPlan(for:archiveOnly,destination:archive,preferences:.init())
        try check(last.items.map(\.id) == [copy.path] && last.synced)
        try last.moveToTrash(using:recycle)
        print("PASS verified copies, stale confirmation, same-name conflict and archive-only skill")

        let outside = root.appending(path:"unrelated")
        try add(outside,"external")
        try fm.createSymbolicLink(at:link,withDestinationURL:outside)
        let external = try await find("external")
        let onlyLink = try await scanner.removalPlan(for:external,destination:archive,preferences:.init())
        try check(onlyLink.items.map(\.id) == [link.path] && !onlyLink.synced)
        try onlyLink.moveToTrash(using:recycle)
        try check(fm.fileExists(atPath:outside.appending(path:"SKILL.md").path))
        let deepseek = AgentSource.deepseek.folder(in:places)
        try fm.createDirectory(at:deepseek,withIntermediateDirectories:true)
        let file = deepseek.appending(path:"single.md")
        try "---\nname: single\ndescription: fixture\n---\n".write(to:file,atomically:true,encoding:.utf8)
        let single = try await find("single")
        let oneFile = try await scanner.removalPlan(for:single,destination:archive,preferences:.init())
        try check(oneFile.items.map(\.id) == [file.path])
        try oneFile.moveToTrash(using:recycle)
        try check(fm.fileExists(atPath:deepseek.path))
        var preferences = ScanPreferences()
        try check(preferences.add(outside,locations:places,destination:archive) == nil)
        let project = try await find("external",prefs:preferences)
        let manifest = try await scanner.removalPlan(for:project,destination:archive,preferences:preferences)
        try check(manifest.items.map(\.id) == [outside.appending(path:"SKILL.md").path])
        try manifest.moveToTrash(using:recycle)
        try check(fm.fileExists(atPath:outside.path))
        try add(places.system.appending(path:"system"),"system")
        try add(places.plugins.appending(path:"vendor/test/1/skills/plugin"),"plugin")
        for name in ["system","plugin"] {
            let fixed = try await find(name)
            do {
                _ = try await scanner.removalPlan(for:fixed,destination:archive,preferences:.init())
                try check(false)
            } catch SkillRemovalError.protectedPath {}
            try check(fm.fileExists(atPath:fixed.file.path))
        }
        print("PASS standalone Markdown, scan-root protection, external links and read-only system and plugin skills")
    }

    static func checkLaunchPosition() {
        let primary = CGRect(x:0,y:60,width:2560,height:1350)
        let left = CGRect(x:-2560,y:65,width:2560,height:1410)
        let right = primary.offsetBy(dx:2560,dy:0)
        let above = primary.offsetBy(dx:0,dy:1500)
        let screens = [primary,left,right,above]
        let saved = CGRect(x:582,y:199,width:1368,height:1055)
        let shifted = CGRect(x:852,y:60,width:1708,height:1350)
        let suite = "WindowTest-" + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer {defaults.removePersistentDomain(forName:suite)}
        precondition(LibraryLaunchPosition.savedFrame(in:defaults) == nil)
        for restored in [saved, saved.offsetBy(dx:-2560,dy:0), saved.offsetBy(dx:2560,dy:0),
                         saved.offsetBy(dx:0,dy:1500), saved.offsetBy(dx:-900,dy:0),
                         CGRect(x:-1707,y:65,width:1708,height:1410)] {
            defaults.set(NSStringFromRect(restored),forKey:LibraryLaunchPosition.frameKey)
            let previous = LibraryLaunchPosition.savedFrame(in:defaults)
            precondition(previous == restored)
            precondition(LibraryLaunchPosition.frame(for:previous,restored:shifted,in:screens,fallback:primary) == restored)
            precondition(LibraryLaunchPosition.frame(for:nil,restored:restored,in:screens,fallback:primary) == restored)
        }
        // Removing one monitor should only move windows that are no longer reachable.
        let disconnected = saved.offsetBy(dx:-2560,dy:0)
        precondition(LibraryLaunchPosition.frame(for:disconnected,restored:saved,in:[primary],fallback:primary) == saved)
        let rescued = LibraryLaunchPosition.frame(for:nil,restored:disconnected,in:[primary,right],fallback:right)
        precondition(right.contains(rescued) && rescued.size == saved.size)
        let hiddenTitle = saved.offsetBy(dx:0,dy:400)
        precondition(primary.contains(LibraryLaunchPosition.frame(for:nil,restored:hiddenTitle,in:[primary],fallback:primary)))
        let smaller = CGRect(x:72,y:0,width:1200,height:780)
        precondition(LibraryLaunchPosition.frame(for:nil,restored:saved,in:[smaller],fallback:smaller) == smaller)
        print("PASS restored window position across displays, straddling, disconnection and smaller screens")
    }

    static func main() async throws {
        checkLaunchPosition()
        do {try await checkSkillRemoval()} catch {print("FAIL personal skill removal",error); exit(1)}
        checkPromptWaterfall()
        try checkPromptPreview()
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("GBY-test-"+UUID().uuidString)
        let config = Locations(home:root)
        let dest = config.defaultLibrary
        let guide = try JSONDecoder().decode([String:Guide].self,from:Data(contentsOf:URL(fileURLWithPath:"Resources/Guide.json")))
        try await checkArtwork(guide)
        checkExamples(guide)
        try await checkUnderstanding(guide)
        try await checkAI()
        try await checkManualAI()
        try await checkSources(guide)
        try await checkToolSources()
        try await checkSoftwareSources()
        try await checkPluginGroups()
        let app = LibraryScanner(locations:config,guide:guide)
        func add(_ dir:URL, _ name:String, desc:String="一项测试技能") throws {
            try fm.createDirectory(at:dir,withIntermediateDirectories:true)
            try "---\nname: \(name)\ndescription: >\n  \(desc)\n  附加说明\n---\n# Title".write(to:dir.appendingPathComponent("SKILL.md"),atomically:true,encoding:.utf8)
        }
        try fm.createDirectory(at:dest,withIntermediateDirectories:true)
        defer { try? fm.removeItem(at:root) }
        try await checkUpdates(root)
        try await checkManualRefresh(root.appendingPathComponent("ManualRefresh"))
        try checkDistribution(root.appendingPathComponent("Isolated"))
        try checkSettings(root.appendingPathComponent("Profiles"))
        try checkCategoryDeletion(root)
        checkDust()
        try checkShelf(root.appendingPathComponent("Prompts"))
        let one = dest.appendingPathComponent("xctrace")
        try add(one,"xctrace")
        try add(config.system.appendingPathComponent("imagegen"),"imagegen")
        try fm.createSymbolicLink(at:config.codex.appendingPathComponent("xctrace"),withDestinationURL:one)
        for v in ["1.2","1.10"] { try add(config.plugins.appendingPathComponent("test/package/"+v+"/skills/p1"),"p1") }
        let now=Date()
        func scan(_ n:TimeInterval, enabled:Bool = true) async -> Report {await app.scan(destination:dest,copyNew:enabled,now:now.addingTimeInterval(n))}
        let first = await scan(0)
        precondition(first.skills.count==3 && first.skills.last?.provider.contains("1.10")==true && first.messages.isEmpty)
        let knownInput = AIInput(skill:first.skills[0],includeBody:true)
        precondition(knownInput.displayName == "xctrace" && knownInput.body?.contains("# Title") == true)
        precondition(AIInput(skill:first.skills[0],includeBody:false).body == nil)
        precondition(first.skills.allSatisfy { ($0.addedAt ?? .distantFuture) <= now })
        precondition(Skill.recent(in:[]).isEmpty)
        let initialDates = Dictionary(uniqueKeysWithValues:first.skills.map { ($0.id,$0.addedAt!) })
        checkPrompts(first.skills)
        checkGlobalSearch(first.skills)
        checkDirectory(first.skills)
        precondition(first.skills.last?.category == "package")
        precondition(first.skills[1].category == "图片生成")
        let renamed = first.skills[0].applying(Annotation(category:"图标与排版"))
        precondition(renamed.addedAt == first.skills[0].addedAt)
        let viaAlias = Search.matching("自定义分类",in:first.skills) { $0.origin == .mine ? ["自定义分类"] : [] }
        precondition(viaAlias.map(\.id) == [first.skills[0].id])
        precondition(Scope.category(.mine,"图标与排版").includes(renamed,favorites:[]))
        precondition(!Scope.category(.plugin,"图标与排版").includes(renamed,favorites:[]))
        precondition(first.skills.first?.inLibrary == true && first.skills.first?.original=="一项测试技能 附加说明")
        let new = config.agents.appendingPathComponent("my-test")
        try add(new,"my-test")
        let item = new.appendingPathComponent("references/sub")
        try fm.createDirectory(at:item,withIntermediateDirectories:true)
        let a = await scan(1)
        precondition(a.pending && a.copied.isEmpty)
        try "abc".write(to:item.appendingPathComponent("example"),atomically:true,encoding:.utf8)
        let b = await scan(6)
        precondition(b.pending && b.copied.isEmpty)
        let c = await scan(10)
        precondition(c.copied==["my-test"] && !c.pending)
        precondition(fm.contentsEqual(atPath:new.path,andPath:dest.appendingPathComponent("my-test").path))
        let d = await scan(14)
        precondition(d.copied.isEmpty && d.messages.isEmpty && d.skills.count==4)
        try add(new,"my-test",desc:"已经更改")
        let e = await scan(22)
        precondition(e.messages.count==1 && e.copied.isEmpty)
        let copy = try String(contentsOf:dest.appendingPathComponent("my-test/SKILL.md"),encoding:.utf8)
        precondition(!copy.contains("已经更改"))
        try fm.removeItem(at:new)
        let f = await scan(30)
        precondition(f.skills.contains(where:{$0.name=="my-test" && $0.state=="仅在技能库"}))
        let local = config.codex.appendingPathComponent("codex-test")
        try add(local,"codex-test")
        let off = await scan(35,enabled:false)
        precondition(!off.pending && !fm.fileExists(atPath:dest.appendingPathComponent("codex-test").path))
        _ = await scan(40)
        let g = await scan(45)
        precondition(g.copied==["codex-test"])
        let bad = config.codex.appendingPathComponent("unsafe")
        try add(bad,"unsafe")
        try fm.createSymbolicLink(at:bad.appendingPathComponent("escape"),withDestinationURL:root)
        _ = await scan(50)
        let h = await scan(55)
        precondition(!h.messages.isEmpty && !fm.fileExists(atPath:dest.appendingPathComponent("unsafe").path))
        let miss = await app.scan(destination:root.appendingPathComponent("missing"),copyNew:true)
        precondition(!miss.hasFolder && !miss.messages.isEmpty)
        let nested = await app.scan(destination:config.system,copyNew:true)
        precondition(!nested.hasFolder)
        let fresh = config.codex.appendingPathComponent("image-compressor")
        try add(fresh,"image-compressor",desc:"Compress a batch of images.")
        let added = await scan(75,enabled:false)
        // A stable plug-in ID should keep its date across a version change.
        try add(config.plugins.appendingPathComponent("test/package/2.0/skills/p1"),"p1")
        let arrival = now.addingTimeInterval(100)
        let next = await app.scan(destination:dest,copyNew:false,now:arrival,knownDates:initialDates)
        precondition(next.skills.last?.provider.contains("2.0") == true)
        for skill in next.skills {
            precondition(skill.addedAt == (initialDates[skill.id] ?? arrival))
        }
        let recent = Skill.recent(in:next.skills)
        precondition(recent.count == 5 && recent.first?.addedAt == arrival)
        precondition(recent == Skill.recent(in:Array(next.skills.reversed())))
        let all = next.skills.sorted(by:Skill.newestFirst)
        precondition(all.starts(with:recent) && all == next.skills.reversed().sorted(by:Skill.newestFirst))
        let restored = Dictionary(uniqueKeysWithValues:next.skills.map { ($0.id,$0.addedAt!) })
        let rescan = await app.scan(destination:dest,copyNew:false,now:arrival.addingTimeInterval(20),knownDates:restored)
        precondition(recent == Skill.recent(in:rescan.skills))
        precondition(all.map(\.id) == rescan.skills.sorted(by:Skill.newestFirst).map(\.id))
        print("PASS recent skills, new IDs, order, limit, edits, version changes and rescans")
        let auto = Chinese.draft(added.skills.first{$0.name=="image-compressor"}!)
        precondition(auto.title == "图片压缩" && auto.example.contains("压缩"))
        let known = Header("---\nname: foo\nmetadata:\n  display_name_zh: 新技能\n  description_zh: 中文用途\n---\n")
        precondition(known.get("display_name_zh")=="新技能" && known.get("description_zh")=="中文用途")
        precondition(guide.count==126 && guide.values.allSatisfy{!$0.example.isEmpty && Chinese.containsHan($0.title)})
        print("PASS Chinese labels, scenarios and instructions for all 126 entries")
        print("PASS links, staging, delayed changes, nested files, copy, conflicts, removal, pause, Codex, Agents, excluded system/plugins, missing path, escaping link.")
        if CommandLine.arguments.contains("--local-read-only") {
            let actual = LibraryScanner(locations:.local,guide:guide)
            let r = await actual.scan(destination:Locations.local.defaultLibrary,copyNew:false)
            checkDirectory(r.skills)
            precondition(r.skills.allSatisfy { Set($0.examples).count == 3 })
            for kind in Origin.allCases { print(kind.rawValue,r.skills.filter{$0.origin==kind}.count) }
            print("Linked",r.skills.filter(\.inLibrary).count,"warnings",r.messages)
            print("Unmapped",r.skills.filter{guide[$0.name]==nil && guide[$0.folder.lastPathComponent]==nil}.map(\.name))
            precondition(Set(r.skills.map(\.id)).count==r.skills.count)
            for (q,expected) in [("卡顿","xctrace"),("做图标","icon-design"),("上架","stringers"),("截图转设计稿","sketch-design-from-reference"),("微信小程序不存在测试12345",""),("安装新技能","skill-installer"),("19","xctrace")] {
                let results = Search.matching(q,in:r.skills)
                print(q,results.prefix(3).map(\.name))
                if !expected.isEmpty {precondition(results.first?.name==expected)}
            }
        }
    }
}

// Local fixtures only. No API key or remote service is needed to run the suite.
private actor MemoryKeys: AIKeyStore {
    private var store = [String:String]()
    func put(_ value:String,account:String) {store[account] = value}
    func remove(_ account:String) {store[account] = nil}
    func fetch(_ account:String) throws -> String {
        guard let value = store[account] else {throw AIProblem.missingKey}
        return value
    }
}

private let testReply = """
{"title":"整理会议纪要","summary":"从会议记录提取待办和决议。","category":"办公文档","examples":[
{"title":"整理决议","text":"按议题整理本周例会的决定。"},
{"title":"跟进待办","text":"按负责人整理未完成的事项。"},
{"title":"记录分歧","text":"列出讨论中尚未解决的分歧。"}]}
"""

private actor ReleaseProbe {
    let release: AppRelease
    var calls = 0
    init(_ release:AppRelease) {self.release = release}
    func fetch(_ current:String) -> AppRelease? {calls += 1; return release}
}

extension Verify {
    @MainActor static func checkUpdates(_ root:URL) async throws {
        let digest = "sha256:ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        let name = "GBY-SkillLibrary-1.10.1-macOS-universal.dmg"
        let json = """
        {"tag_name":"v1.10.1","draft":false,"prerelease":false,"assets":[
            {"name":"\(name)","size":3,"digest":"\(digest)",
             "browser_download_url":"https://github.com/22646998/GBY-SkillLibrary/releases/download/v1.10.1/\(name)"}]}
        """
        func parse(_ value:String, _ current:String = "1.9.9") throws -> AppRelease? {
            try AppRelease.available(in:Data(value.utf8),current:current)
        }
        guard let release = try parse(json), release.version == "1.10.1",
              try parse(json,"1.10.1") == nil, try parse(json,"2.0.0") == nil else {
            throw UpdateError.invalidRelease
        }
        for (key,bad) in [("1.10.1","1.10.1-beta"),("1.10.1","1.10.01"),("1.10.1","../app"),
                          ("\"draft\":false","\"draft\":true"),("\"prerelease\":false","\"prerelease\":true"),
                          ("github.com/","github.com.example/"),("22646998","other"),("https:","http:"),
                          ("universal.dmg","universal.zip"),(digest,""),("\"size\":3","\"size\":0")] {
            do { _ = try parse(json.replacingOccurrences(of:key,with:bad)); throw UpdateError.invalidPackage }
            catch UpdateError.invalidRelease {}
        }
        let image = root.appending(path:"test.dmg")
        try Data("abc".utf8).write(to:image)
        try release.verify(image:image)
        for wrong in ["xyz","ab"] {
            try Data(wrong.utf8).write(to:image)
            do {try release.verify(image:image);throw UpdateError.install}
            catch UpdateError.invalidPackage {}
        }
        print("PASS update version ordering, stable release, repository, DMG size and checksum")

        let page = AppRelease.releases.appending(path:"tag/v1.10.1")
        let link = "<a href=\"\(release.url.path)\">DMG</a>"
        let sha = "<span>\(digest)</span>"
        let row = "<li>\(link)\(sha)</li>"
        guard try AppRelease.pageVersion(page,current:"1.9.9") == release.version,
              try AppRelease.pageVersion(page,current:"1.11.0") == nil,
              try AppRelease.fromAssets(Data(row.utf8),version:release.version,bytes:3) == release else {
            throw UpdateError.invalidRelease
        }
        for bad in ["https://example.com/tag/v1.10.1",page.absoluteString + "-preview"] {
            do {_ = try AppRelease.pageVersion(URL(string:bad),current:"1.9.9");throw UpdateError.install}
            catch UpdateError.invalidRelease {}
        }
        for bad in ["<li>\(link)</li><li>\(sha)</li>",row.replacingOccurrences(of:name,with:"other.dmg")] {
            do {_ = try AppRelease.fromAssets(Data(bad.utf8),version:release.version,bytes:3);throw UpdateError.install}
            catch UpdateError.invalidRelease {}
        }
        print("PASS rate-limit fallback rejects foreign tags and unrelated asset digests")

        let suite = "GBY-Update-Tests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer {defaults.removePersistentDomain(forName:suite)}
        let probe = ReleaseProbe(release)
        let updates = AppUpdates(defaults:defaults,current:"1.9.9",fetch:{await probe.fetch($0)})
        precondition(updates.automatic)
        await updates.checkIfDue()
        await updates.checkIfDue()
        precondition(updates.availableVersion == release.version && updates.phase == .idle)
        await updates.install {"编辑中"}
        precondition(updates.issue == "编辑中")
        let cached = AppUpdates(defaults:defaults,current:"1.9.9",fetch:{await probe.fetch($0)})
        await cached.checkIfDue()
        let count = await probe.calls
        precondition(count == 1 && cached.availableVersion == release.version)
        cached.automatic = false
        let newer = AppUpdates(defaults:defaults,current:"1.11.0",fetch:{_ in throw UpdateError.unavailable})
        await newer.checkIfDue()
        precondition(!newer.automatic && newer.availableVersion == nil && newer.issue == nil)
        await newer.check()
        precondition(newer.issue != nil && newer.lastCheck == nil && newer.phase == .idle)
        print("PASS daily update cache, manual checks, offline errors and editing protection")

        let old = root.appending(path:"old.app")
        let new = root.appending(path:"new.app")
        let fm = FileManager.default
        for folder in [old,new] {try fm.createDirectory(at:folder,withIntermediateDirectories:false)}
        precondition(!UpdateInstaller.canReplace(old,current:"1.9.9"))
        let marker = old.appending(path:"original")
        try Data().write(to:marker)
        do {
            try await UpdateInstaller.replace(old,with:new) { app in
                precondition(app == old && !fm.fileExists(atPath:marker.path))
                throw UpdateError.unavailable
            }
            throw UpdateError.install
        } catch UpdateError.restart {}
        precondition(fm.fileExists(atPath:marker.path))
        try await UpdateInstaller.replace(old,with:new) { app in precondition(app == old) }
        precondition(!fm.fileExists(atPath:marker.path))
        print("PASS atomic application replacement and rollback on launch failure")
    }
}

private final class ModelProtocol:URLProtocol,@unchecked Sendable {
    override class func canInit(with request:URLRequest) -> Bool {true}
    override class func canonicalRequest(for request:URLRequest) -> URLRequest {request}
    override func startLoading() {
        let url = request.url!
        precondition(request.value(forHTTPHeaderField:"Authorization") == "Bearer simulated-key")
        let body:[String:Any]
        if url.path == "/v1/models" {
            precondition(url.absoluteString == "https://api.openai.com/v1/models")
            precondition(request.httpMethod == "GET" && request.httpBody == nil && request.httpBodyStream == nil)
            body = ["data":["gpt-6.3-astra","gpt-6.1-terra","gpt-6.3-astra","gpt-4.1-mini",
                            "gpt-4o-realtime-preview","gpt-image-2","gpt-4.1-2025-04-14","unexpected"].map {["id":$0]}]
        } else if url.path.hasSuffix("/responses") {
            precondition(request.httpMethod == "POST")
            body = ["status":"completed","output":[["type":"reasoning"],["type":"message","content":[["type":"output_text","text":testReply]]]]]
        } else {
            precondition(request.httpMethod == "POST")
            body = ["choices":[["message":["content":testReply],"finish_reason":"stop"]]]
        }
        let header = HTTPURLResponse(url:url,statusCode:200,httpVersion:nil,headerFields:["Content-Type":"application/json"])!
        client?.urlProtocol(self,didReceive:header,cacheStoragePolicy:.notAllowed)
        client?.urlProtocol(self,didLoad:try! JSONSerialization.data(withJSONObject:body))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

private actor StubModel: AIRequesting {
    private var requests = [AIInput]()
    private var failure:AIProblem?
    private var pauseAt:Int?
    private var pending:CheckedContinuation<Void,Never>?
    var count:Int {requests.count}
    var last:AIInput? {requests.last}
    var waiting:Bool {pending != nil}
    func pause(at count:Int) {pauseAt = count}
    func resume() {pending?.resume(); pending = nil}
    func setFailure(_ error:AIProblem?) {failure = error}
    func openAIModels(key:String) async throws -> [String] {preconditionFailure()}
    func recognize(_ input:AIInput,options:AIOptions,key:String) async throws -> Guide {
        requests.append(input)
        if requests.count == pauseAt {await withCheckedContinuation {pending = $0}}
        if let failure {throw failure}
        let data = try JSONSerialization.data(withJSONObject:["choices":[["message":["content":testReply]]]])
        return try AIClient.decode(data,provider:.deepSeek,status:200)
    }
}

extension Verify {
    @MainActor static func checkManualAI() async throws {
        let suite = "GBY-review-" + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer {defaults.removePersistentDomain(forName:suite)}
        let keys = MemoryKeys(), client = StubModel()
        let ai = AIRecognition(defaults:defaults,keys:keys,client:client)
        let options = AIOptions(includeBody:true)
        var old = Skill(id:"known",name:"minutes",origin:.mine,provider:"Codex",
                        folder:FileManager.default.temporaryDirectory,original:"Summarize a meeting",
                        guide:Guide(title:"内置资料",summary:"原用途",keywords:"meeting",tip:"提示",related:["other"]),
                        state:"",inLibrary:true,addedAt:.distantPast,skillBody:"Agenda.",sourceTitle:"Minutes")
        old.note = "private"
        var other = old
        other.id = "duplicate"
        var sensitive = old
        sensitive.id = "sensitive"
        sensitive.skillBody = "api_key=sk-000000000000000000000000"
        let all = [old,other,sensitive]
        let batch = AIReviewPlan(rows:all,options:options)
        let one = AIReviewPlan(rows:[old],options:options,singleTitle:"内置资料")
        precondition(batch.message.contains("3 次") && one.message.contains("正文") && one.title.contains("内置资料"))
        precondition(!ai.startReview(one,onChange:{preconditionFailure()}))
        try await ai.save(options,entered:"test-credential",enable:true)
        var freshKnown = old
        freshKnown.id = "new-known"
        freshKnown.addedAt = .distantFuture
        ai.sync(all + [freshKnown],automatic:{$0.id != freshKnown.id}) {preconditionFailure()}
        precondition(!ai.processing)
        var changes = 0
        precondition(ai.startReview(one,onChange:{changes += 1}))
        precondition(!ai.startReview(batch,onChange:{preconditionFailure()}))
        while ai.processing {await Task.yield()}
        let sent = await client.last
        precondition(sent?.body == "Agenda." && sent?.displayName == "Minutes")
        precondition(changes == 1 && ai.guide(for:other) == nil)
        var result = old
        result.guide = ai.guide(for:old)!
        precondition(result.guide.title == "整理会议纪要" && result.guide.tip == "提示" && result.guide.related == ["other"])
        let custom = result.applying(Annotation(title:"手写",note:"备注",example:"自定义",category:"摄影"))
        precondition(custom.guide.title == "手写" && custom.note == "备注" && custom.examples[0] == "自定义" && custom.category == "摄影")
        ai.startReview(batch,onChange:{changes += 1})
        while ai.processing {await Task.yield()}
        let count = await client.count
        precondition(count == 3 && changes == 3 && ai.review?.succeeded == 2 && ai.review?.skipped == 1)
        precondition(ai.review?.problem == .sensitive && ai.guide(for:sensitive) == nil)
        let restored = AIRecognition(defaults:defaults,keys:keys,client:client)
        restored.sync(all) {preconditionFailure()}
        precondition(!restored.processing && restored.guide(for:other)?.title == "整理会议纪要")
        await client.setFailure(.http(429,.balance))
        restored.startReview(batch,onChange:{preconditionFailure()})
        while restored.processing {await Task.yield()}
        let afterLimit = await client.count
        precondition(afterLimit == 4 && restored.review?.failed == 1 && restored.review?.problem == .http(429,.balance))
        precondition(restored.guide(for:old) == result.guide)
        await client.setFailure(nil)
        print("PASS explicit full and single review, curated metadata, per-card cache, sensitive input, overrides and quota stop")

        restored.disable()
        restored.sync(all) {preconditionFailure()}
        precondition(!restored.enabled && restored.guide(for:old) == result.guide)
        await client.pause(at:6)
        restored.startReview(batch,onChange:{changes += 1})
        while !(await client.waiting) {await Task.yield()}
        restored.cancelReview {preconditionFailure()}
        precondition(!restored.processing && restored.review?.cancelled == true && restored.review?.succeeded == 1)
        await client.resume()
        var changed = old
        changed.skillBody = "Different body"
        await client.pause(at:7)
        restored.startReview(batch,onChange:{preconditionFailure()})
        while !(await client.waiting) {await Task.yield()}
        restored.sync([changed,freshKnown]) {preconditionFailure()}
        await client.resume()
        while restored.processing {await Task.yield()}
        let afterScan = await client.count
        precondition(afterScan == 7 && restored.review?.skipped == 3 && changes == 4)
        precondition(restored.guide(for:changed) == nil && restored.guide(for:freshKnown) == nil)
        try await restored.save(AIOptions(),entered:"",enable:false)
        precondition(!restored.startReview(batch,onChange:{preconditionFailure()}))
        print("PASS cancellation, late responses, changed or removed inputs and stale confirmation without enabling automatic uploads")
    }

    @MainActor static func checkAI() async throws {
        let options = AIOptions()
        let open = AIOptions(provider:.openAI,model:"gpt-6.1-terra")
        let custom = AIOptions(provider:.compatible,model:"local-model",address:"http://127.0.0.1:11434/v1/")
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ModelProtocol.self]
        let mockAPI = AIClient(configuration:config)
        let astra = AIOptions(provider:.openAI,model:"gpt-6.3-astra")
        for profile in [options,open,astra,custom] {
            let request = try AIClient.request(.example,options:profile,key:"simulated-key")
            let json = try JSONSerialization.jsonObject(with:request.httpBody!) as! [String:Any]
            precondition(json["model"] as? String == profile.model)
            precondition(!String(decoding:request.httpBody!,as:UTF8.self).contains("simulated-key"))
            if profile.provider == .openAI {
                precondition(json["store"] as? Bool == false && request.url?.path == "/v1/responses")
                precondition(json["input"] != nil && json["messages"] == nil)
                let text = json["text"] as! [String:Any]
                let format = text["format"] as! [String:Any]
                precondition(format["type"] as? String == "json_schema" && format["strict"] as? Bool == true)
                let schema = format["schema"] as! [String:Any]
                let fields = schema["properties"] as! [String:[String:Any]]
                precondition(Set(schema["required"] as! [String]) == Set(fields.keys))
                precondition(schema["additionalProperties"] as? Bool == false)
                precondition((fields["category"]!["enum"] as! [String]).contains("办公文档"))
                let examples = fields["examples"]!
                precondition(examples["minItems"] as? Int == 3 && examples["maxItems"] as? Int == 3)
                let item = examples["items"] as! [String:Any]
                precondition(item["additionalProperties"] as? Bool == false && item["required"] as? [String] == ["title","text"])
            } else {
                precondition(request.url?.path.hasSuffix("/chat/completions") == true && json["messages"] != nil)
            }
            let response = try await mockAPI.recognize(.example,options:profile,key:"simulated-key")
            precondition(response.title == "整理会议纪要" && response.suggestions?.count == 2)
        }
        for address in ["http://example.com/v1","https://foo:pass@example.org","https://example.org?k=key","file:///tmp/local","http://127.0.0.1.example.org"] {
            var bad = custom
            bad.address = address
            precondition(bad.account == nil)
        }
        for (status,error) in [(401,AIProblem.http(401,.credentials)),(429,.http(429,.limit)),(503,.http(503,.server)),(200,.invalid)] {
            do { _ = try AIClient.decode(Data("bad".utf8),provider:.deepSeek,status:status);preconditionFailure() }
            catch let problem as AIProblem {precondition(problem == error)}
        }
        let malformed = testReply.replacingOccurrences(of:"记录分歧",with:"跟进待办")
        let data = try JSONSerialization.data(withJSONObject:["choices":[["message":["content":malformed]]]])
        do {_ = try AIClient.decode(data,provider:.compatible,status:200);preconditionFailure()}
        catch AIProblem.invalid {}
        print("PASS three simulated model endpoints, request bodies, response validation and error handling")

        let failures:[(Int,String,String,AIServiceIssue)] = [
            (400,"invalid_request_error","input",.parameters),(404,"model_not_found","",.model),
            (422,"unsupported_value","text.format.type",.format),(401,"invalid_api_key","",.credentials),
            (403,"insufficient_permissions","",.permission),(429,"insufficient_quota","",.balance),
            (429,"rate_limit_exceeded","",.limit),(400,"context_length_exceeded","",.length),
            (400,"invalid_json_schema","",.format),(400,"private-diagnostic","private-field",.parameters)
        ]
        for (status,code,param,issue) in failures {
            let error = ["code":code,"param":param,"message":"private-diagnostic sk-never-print-this"]
            let failure = try JSONSerialization.data(withJSONObject:["error":error])
            do {_ = try AIClient.decode(failure,provider:.openAI,status:status);preconditionFailure()}
            catch let problem as AIProblem {
                precondition(problem == .http(status,issue) && problem.message.contains("HTTP \(status)"))
                precondition(!problem.message.contains("private") && !problem.message.contains("sk-"))
            }
        }
        print("PASS OpenAI strict output contract and private HTTP diagnostics for rejected requests")

        let suite = "GBY-ai-test-" + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer {defaults.removePersistentDomain(forName:suite)}
        let keys = MemoryKeys(), client = StubModel()
        let catalog = AIRecognition(defaults:defaults,keys:keys,client:mockAPI)
        let names = try await catalog.models(astra,entered:"simulated-key")
        precondition(names == ["gpt-6.3-astra","gpt-6.1-terra","gpt-4.1-mini"])
        precondition(!catalog.enabled && !catalog.hasKey(astra) && catalog.options == options)
        for other in [custom,options] {
            do {_ = try await catalog.models(other,entered:"simulated-key");preconditionFailure()}
            catch AIProblem.address {}
        }
        print("PASS explicit OpenAI-only model lookup without a POST, profile change or credential storage")
        let ai = AIRecognition(defaults:defaults,keys:keys,client:client)
        let folder = FileManager.default.temporaryDirectory.appending(path:"isolated-directory")
        var row = Skill(id:"one",name:"brief",origin:.mine,provider:"Codex",folder:folder,original:"Meeting summary",
                        guide:Guide(title:"Brief",summary:"Local"),state:"",inLibrary:false)
        row.note = "personal annotation"
        row.skillBody = "Body not shared by default"
        let minimal = AIInput(skill:row,includeBody:false)
        let input = try minimal.payload()
        precondition(!input.contains("personal") && !input.contains("directory") && !input.contains("Body"))
        let withBody = try AIInput(skill:row,includeBody:true).payload()
        precondition(withBody.contains("Body") && !withBody.contains("personal"))
        row.skillBody = "api_key=sk-000000000000000000000000"
        do {_ = try AIInput(skill:row,includeBody:true).payload();preconditionFailure()}
        catch AIProblem.sensitive {}
        precondition(!ai.enabled && !ai.hasKey(options))
        ai.sync([row]) {preconditionFailure()}
        precondition(!ai.processing)
        _ = try await ai.test(options,entered:"test-credential")
        precondition(!ai.enabled && !ai.hasKey(options))
        try await ai.save(options,entered:"test-credential",enable:true)
        let dumped = try PropertyListSerialization.data(fromPropertyList:defaults.persistentDomain(forName:suite)!,format:.xml,options:0)
        precondition(!String(decoding:dumped,as:UTF8.self).contains("test-credential"))
        for alternative in [custom,open] {
            do { _ = try await ai.test(alternative,entered:"");preconditionFailure() }
            catch AIProblem.missingKey {}
        }
        precondition(ai.enabled && ai.hasKey(options))
        row.addedAt = .distantPast
        ai.sync([row]) {preconditionFailure()}
        precondition(!ai.processing && ai.guide(for:row) == nil)
        row.addedAt = Date()
        var duplicate = row
        duplicate.id = "second"
        var changes = 0
        ai.sync([row,duplicate]) {changes += 1}
        ai.sync([row,duplicate]) {changes += 1}
        while ai.processing {await Task.yield()}
        let count = await client.count
        precondition(changes == 1 && count == 2 && ai.guide(for:duplicate)?.title == "整理会议纪要")
        var displayed = row
        displayed.guide = ai.guide(for:row)!
        precondition(displayed.copyText(for:displayed.examples[0]) == "$brief 按议题整理本周例会的决定。")
        precondition(displayed.applying(Annotation(title:"用户命名",example:"用户用法",category:"摄影")).category == "摄影")
        let restored = AIRecognition(defaults:defaults,keys:keys,client:client)
        restored.sync([row]) {preconditionFailure()}
        precondition(!restored.processing && restored.guide(for:row)?.title == "整理会议纪要")
        row.guide.title = "作者中文名"
        await client.setFailure(.http(429,.balance))
        restored.sync([row]) {preconditionFailure()}
        while restored.processing {await Task.yield()}
        precondition(restored.issue == .http(429,.balance) && restored.guide(for:row) == nil)
        restored.sync([row]) {preconditionFailure()}
        precondition(!restored.processing)
        await client.setFailure(nil)
        restored.sync([row],retry:true) {changes += 1}
        while restored.processing {await Task.yield()}
        precondition(restored.guide(for:row)?.title == "作者中文名" && changes == 2)
        try await restored.forget(options)
        precondition(!restored.enabled && !restored.hasKey(options) && restored.guide(for:row) == nil)
        print("PASS opt-in, provider key isolation, sensitive input, deduplication, persistence, manual overrides, offline fallback and retry")

        if CommandLine.arguments.contains("--verify-test-keychain") {
            let vault = AIKeychain(service:suite)
            let account = "synthetic-" + UUID().uuidString
            try await vault.put("test-one",account:account)
            do {
                let first = try await vault.fetch(account)
                try await vault.put("test-two",account:account)
                let second = try await vault.fetch(account)
                try await vault.remove(account)
                precondition(first == "test-one" && second == "test-two")
                do { _ = try await vault.fetch(account);preconditionFailure() } catch AIProblem.missingKey {}
            } catch {try? await vault.remove(account);throw error}
            print("PASS disposable macOS Keychain credential creation, retrieval, update and removal")
        }
    }
}
