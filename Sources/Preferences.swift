import SwiftUI
import Translation

enum PreferencePage: String, CaseIterable, Identifiable {
    case general = "通用"
    case sync = "同步详情"
    case sources = "技能来源"
    case recognition = "AI 智能识别"
    case resources = "图标与语言"
    case data = "本地数据"

    var id: Self {self}
    var icon: String {
        switch self {
        case .general: "sliders"
        case .sync: "sync"
        case .sources: "layers"
        case .recognition: "brain"
        case .resources: "globe"
        case .data: "hard-drive"
        }
    }
    var subtitle: String {
        switch self {
        case .general: "设置复制格式、后台同步和软件更新"
        case .sync: "管理个人技能的自动复制，查看同步目录和最近记录"
        case .sources: "选择要扫描的 Agent 和目录。相同技能只展示一次。"
        case .recognition: "为新技能和已有技能生成中文名称、用途、分类和三条用法"
        case .resources: "管理图标来源和中英离线翻译"
        case .data: "备份或恢复个人设置，查看提示词、配图和技能文件"
        }
    }
}

struct Preferences: View {
    @Bindable var library: Library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelLength) private var pixel
    private var page: PreferencePage {library.preferencePage}
    @State private var config: TranslationSession.Configuration?
    @State private var preparing = false

    var body: some View {
        HStack(spacing:0) {
            sidebar.disabled(library.updates.installing)
            VStack(alignment:.leading,spacing:0) {
                HStack(alignment:.top) {
                    VStack(alignment:.leading,spacing:7) {
                        Text(verbatim:page.rawValue).font(.system(size:17,weight:.semibold))
                        Text(verbatim:page.subtitle).font(.system(size:12)).foregroundStyle(Color.secondary)
                    }
                    Spacer()
                    Button {dismiss()} label: {
                        ToolbarLineIcon(symbol:.x,size:18,color:.secondary).frame(width:26,height:26)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).iconHoverRegion().keyboardShortcut(.cancelAction)
                        .accessibilityLabel("关闭设置").help("关闭设置")
                        .offset(x:9,y:-9)
                }
                .padding(.horizontal,32).padding(.top,27).padding(.bottom,24)
                ScrollView {
                    VStack(alignment:.leading,spacing:24) {
                        switch page {
                        case .general: general
                        case .sync: syncDetails
                        case .sources: SourceSettings(library:library)
                        case .recognition: AISettings(library:library)
                        case .resources: resources
                        case .data: data
                        }
                    }
                    .frame(maxWidth:.infinity,alignment:.leading)
                    .padding(.horizontal,32).padding(.bottom,26)
                }
                .id(page)
            }
            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
            .background(Color.white)
        }
        .ignoresSafeArea()
        .frame(width:820,height:580)
        .toolbarVisibility(.hidden,for:.windowToolbar)
        .toolbarBackgroundVisibility(.hidden,for:.windowToolbar)
        .libraryAppearance()
        .background(PreferencesWindowStyle())
        .onAppear {library.checkTranslation(force:true)}
        .translationTask(config) { @Sendable session in
            do {try await session.prepareTranslation();await MainActor.run {library.checkTranslation(force:true)}}
            catch {await MainActor.run {library.transError = "未能准备离线翻译。可稍后重试，或到系统设置中下载英语和简体中文。"}}
            await MainActor.run {preparing=false; config=nil}
        }
    }

    private var sidebar: some View {
        VStack(alignment:.leading,spacing:3) {
            Text("设置").font(.system(size:15,weight:.semibold))
                .padding(.leading,9).padding(.bottom,14).padding(.top,24)
            ForEach(PreferencePage.allCases) { destination in
                let selected = page == destination
                Button {library.preferencePage = destination} label: {
                    HStack(spacing:0) {
                        SidebarRowLabel(title:destination.rawValue,icon:destination.icon,selected:selected)
                        Spacer()
                    }
                    .padding(.horizontal,12).frame(height:37)
                    .background { SidebarRowBackground(selected:selected) }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).iconHoverRegion()
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Spacer()
            if let version = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String {
                Text("版本 \(version)")
                    .font(.system(size:12))
                    .foregroundStyle(Color.secondary)
                    .textSelection(.enabled)
                    .padding(.leading,9).padding(.bottom,20)
            }
        }
        .padding(.horizontal,12).frame(width:208)
        .background(Color.libraryPane)
        .overlay(alignment:.trailing) {
            // Match the main window's single-pixel split view separator.
            Color(white:222.0 / 255).frame(width:pixel)
        }
    }

    @ViewBuilder private var general: some View {
        SettingsSection("复制用法") {
            SettingsRow("复制格式",icon:"copy",detail:"同一技能有多个来源时，可在这里指定目标格式。") {
                Picker("复制格式",selection:$library.invocationFormat) {
                    ForEach(InvocationFormat.allCases,id:\.self) { mode in
                        Text(mode.label).tag(mode)
                    }
                }.labelsHidden().frame(width:185)
            }
        }
        SettingsSection("后台同步") {
            SettingsRow(library.lastStatus,icon:"sync",
                        detail:"关闭主窗口后继续检查新技能，退出应用后暂停。") {
                Button("同步详情") {library.preferencePage = .sync}
                    .buttonStyle(SettingsButtonStyle())
            }
        }
        SoftwareUpdates(library:library,updates:library.updates)
    }

    @ViewBuilder private var syncDetails: some View {
        if !library.messages.isEmpty {
            SettingsSection("需要注意") {
                let messages = Array(Set(library.messages)).sorted()
                ForEach(messages,id:\.self) { message in
                    if message != messages.first {Divider()}
                    SettingsRow(message,icon:"triangle-alert") {EmptyView()}
                        .textSelection(.enabled)
                }
            }
        }
        SettingsSection("个人技能") {
            SettingsRow("自动复制新技能",icon:"sync",
                        detail:"仅复制 Codex 和 Agents 共享目录中的个人技能，不覆盖同名文件。") {
                Toggle("自动复制新技能",isOn:$library.autoCopy).labelsHidden().toggleStyle(SettingsSwitchStyle())
            }
            Divider()
            SettingsRow("已在技能库",icon:"layers",detail:"包含已复制和已关联的个人技能。") {
                let total = library.counts[.source(.mine)] ?? 0
                let saved = library.skills.filter { $0.origin == .mine && $0.inLibrary }.count
                HStack(spacing:12) {
                    ProgressView(value:Double(saved),total:Double(max(total,1)))
                        .progressViewStyle(.linear).tint(Color.libraryBlack)
                        .frame(width:106).accessibilityHidden(true)
                    Text("\(saved) / \(total)").monospacedDigit().fontWeight(.medium)
                        .accessibilityLabel("共 \(total) 个个人技能，已入库 \(saved) 个")
                }
            }
            Divider()
            SettingsRow("检查新技能",icon:"clock",
                        detail:library.lastScan.map {"上次检查 " + $0.formatted(date:.abbreviated,time:.standard)} ?? "正在读取本机技能…") {
                Button(library.busy ? "检查中…" : "立即检查"){library.requestScan()}
                    .buttonStyle(SettingsButtonStyle())
                    .disabled(library.busy)
            }
        }
        VStack(alignment:.leading,spacing:10) {
            let standard = library.locations.defaultLibrary
            let custom = library.destination.path != standard.path
            Text("同步目录").font(.system(size:12,weight:.medium)).foregroundStyle(Color.secondary)
                .padding(.leading,2)
            HStack(spacing:10) {
                FolderOption("本机目录",icon:"hard-drive",detail:"存放在本机应用支持目录",selected:!custom) {
                    if custom {library.setFolder(standard)}
                }
                .help(shortPath(standard))
                FolderOption("自定义目录",icon:"folder",detail:"可选群晖等同步文件夹",selected:custom) {
                    library.selectFolder()
                }
            }
            SettingsRow("当前位置",icon:"folder-open",detail:shortPath(library.destination)) {
                folderButton(library.destination,available:library.folderOK)
            }
            .help(library.destination.path)
            .overlay(RoundedRectangle(cornerRadius:13).strokeBorder(.black.opacity(0.09)))
        }
        SettingsSection("最近复制") {
            if library.history.isEmpty {
                SettingsRow("暂无复制记录",icon:"history",detail:"已关联的技能无需重复复制。") {EmptyView()}
            } else {
                ForEach(Array(library.history.prefix(10).enumerated()),id:\.offset) { index,entry in
                    if index > 0 {Divider()}
                    let fields = entry.components(separatedBy:"  ·  ")
                    let split = fields.count == 2
                    SettingsRow(split ? fields[1] : entry,icon:"copy") {
                        if split {
                            Text(verbatim:fields[0]).font(.callout.monospacedDigit()).foregroundStyle(Color.secondary)
                        }
                    }.textSelection(.enabled)
                }
            }
        }
        readOnlyDirectories
    }

    @ViewBuilder private var resources: some View {
        SettingsSection("技能图标") {
            if !CardArtwork.cards.isEmpty {
                SettingsRow("联网匹配 Thiings 图标",icon:"images",
                            detail:"在本机匹配名称和说明，仅下载图标目录和匹配到的图片。离线时使用内置或已缓存的图标。") {
                    Toggle("联网匹配 Thiings 图标",isOn:$library.onlineIcons).labelsHidden().toggleStyle(SettingsSwitchStyle())
                }
                Divider()
                SettingsRow("3D 图标来源",icon:"cube",detail:"Thiings") {
                    Link("访问网站 ↗",destination:URL(string:"https://www.thiings.co/things")!)
                        .buttonStyle(SettingsButtonStyle())
                        .accessibilityLabel("访问 Thiings 网站")
                }
                Divider()
            }
            SettingsRow("界面图标来源",icon:"layers",detail:"Kubai Icons · 双色动效与分层图标，离线可用") {
                Link("访问网站 ↗",destination:URL(string:"https://icons.kubai.design/")!)
                    .buttonStyle(SettingsButtonStyle())
                    .accessibilityLabel("访问 Kubai Icons 网站")
            }
        }
        SettingsSection("新技能的中文资料") {
            SettingsRow("中英离线翻译",icon:"languages",
                        detail:"新技能会按主要用途自动命名和归类。macOS 26 及以上可用离线语言包翻译英文说明。") {
                if library.installedTranslation {
                    Label("已安装",systemImage:"checkmark.circle.fill").foregroundStyle(.green)
                } else {
                    Button(preparing ? "正在准备…" : "准备语言包…") {
                        preparing=true
                        library.transError=""
                        config = .init(source:Translator.from,target:Translator.to)
                    }
                    .buttonStyle(SettingsButtonStyle())
                    .disabled(preparing)
                }
            }
        }
        if !library.transError.isEmpty {
            Text(verbatim:library.transError).foregroundStyle(.orange)
        }
    }

    @ViewBuilder private var data: some View {
        SettingsBackupSection(library:library)
        SettingsSection("提示词与配图") {
            SettingsRow("本机提示词",icon:"message-square",detail:"共 \(library.shelf.prompts.count) 条。备份时请复制整个 Prompts 文件夹。") {
                folderButton(library.shelf.folder)
            }
        }
        let folders = Set(library.scanSources.flatMap { source in
            (library.sourceStatus[source.id]?.folders ?? []).filter { $0.path != library.locations.plugins.path }
        }).sorted { $0.path < $1.path }
        if !folders.isEmpty {
            SettingsSection("技能来源目录") {
                ForEach(folders,id:\.path) { folder in
                    if folder != folders.first {Divider()}
                    directory(folder,icon:"folder")
                }
            }
        }
        readOnlyDirectories
    }

    private var readOnlyDirectories: some View {
        SettingsSection("只读目录") {
            SettingsRow("系统技能",icon:"settings",detail:shortPath(library.locations.system)) {
                folderButton(library.locations.system)
            }
            Divider()
            SettingsRow("插件技能",icon:"puzzle",detail:shortPath(library.locations.plugins)) {
                folderButton(library.locations.plugins)
            }
        }
    }

    private func directory(_ url:URL,icon:String) -> some View {
        SettingsRow(shortPath(url),icon:icon) {folderButton(url)}
    }

    private func folderButton(_ url:URL,available:Bool = true) -> some View {
        let exists = available && FileManager.default.fileExists(atPath:url.path)
        return Button("在访达中显示") {NSWorkspace.shared.open(url)}
            .buttonStyle(SettingsButtonStyle())
            .disabled(!exists).help(exists ? url.path : "此目录暂不可用")
    }

    private func shortPath(_ url:URL) -> String {
        (url.path as NSString).abbreviatingWithTildeInPath
    }
}

struct SourceSettings: View {
    let library: Library
    var compact = false
    @State private var showMore = false
    @State private var message: String?

    var body: some View {
        let all = library.scanSources
        let standard = all.filter { $0.agent != nil }
        let visible = standard.filter { library.sourceStatus[$0.id]?.state != .missing }
        let others = standard.filter { library.sourceStatus[$0.id]?.state == .missing }
        let custom = all.filter { $0.agent == nil }
        VStack(alignment:.leading,spacing:20) {
            VStack(alignment:.leading,spacing:9) {
                HStack {
                    Text("自动检测").font(.system(size:12,weight:.medium)).foregroundStyle(Color.secondary)
                    Spacer()
                    if compact {addDirectory}
                    Button {library.requestScan()} label: {
                        Label(library.busy ? "扫描中…" : "重新扫描",kubai:"rotate-cw")
                    }.buttonStyle(SettingsButtonStyle()).disabled(library.busy)
                }
                if !visible.isEmpty {SourceList(library:library,sources:visible,compact:compact)}
                if !others.isEmpty {
                    DisclosureGroup("更多工具（\(others.count)）",isExpanded:$showMore) {
                        if showMore {
                            SourceList(library:library,sources:others,compact:compact).padding(.top,7)
                        }
                    }.font(.system(size:12,weight:.medium)).foregroundStyle(Color.secondary)
                }
            }
            VStack(alignment:.leading,spacing:9) {
                if !compact {
                    HStack {
                        Text("自定义目录").font(.system(size:12,weight:.medium)).foregroundStyle(Color.secondary)
                        Spacer()
                        addDirectory
                    }
                }
                if !custom.isEmpty {SourceList(library:library,sources:custom)}
                if let message {Text(verbatim:message).foregroundStyle(.orange).font(.callout)}
                if !compact {
                    Text("可添加项目中的 .agents/skills 等目录。移除目录会停止扫描，原文件会保留。")
                        .font(.callout).foregroundStyle(Color.secondary)
                    Text("各工具共用的技能在 Agents 共享目录单独统计。扫描只读取技能文件，不运行插件。")
                        .font(.callout).foregroundStyle(Color.secondary)
                }
            }
        }
    }

    private var addDirectory: some View {
        Button {message = library.chooseSource()} label: {
            Label("添加目录",kubai:"folder-plus")
        }.buttonStyle(SettingsButtonStyle())
    }
}

private struct SourceList: View {
    let library: Library
    let sources: [ScanSource]
    var compact = false
    var body: some View {
        VStack(spacing:0) {
            ForEach(sources) { source in
                if source.id != sources.first?.id {Divider().padding(.leading,56)}
                ScanSourceRow(library:library,source:source,compact:compact)
            }
        }.overlay(RoundedRectangle(cornerRadius:13).strokeBorder(.black.opacity(0.09)))
    }
}

private struct ScanSourceRow: View {
    let library: Library
    let source: ScanSource
    let compact: Bool
    private var status: String {
        guard library.scanPreferences.enabled(source) else {return "已关闭"}
        guard let result = library.sourceStatus[source.id] else {return "检测中…"}
        switch result.state {
        case .disabled: return "检测中…"
        case .missing: return source.agent == nil || source.agent == .shared ? "目录不存在" : "未检测到"
        case .found: return "\(result.count) 项"
        case .installed: return "已检测到 · 0 项"
        case .inaccessible: return "无法读取"
        }
    }
    var body: some View {
        HStack(spacing:12) {
            InterfaceIcon(name:source.icon,size:24)
            VStack(alignment:.leading,spacing:3) {
                Text(verbatim:source.title).font(.system(size:13,weight:.medium)).lineLimit(1)
                if !compact {
                    Text(verbatim:source.pathLabel).font(.system(size:11.5)).foregroundStyle(Color.secondary)
                        .lineLimit(1).truncationMode(.middle)
                }
            }.frame(maxWidth:.infinity,alignment:.leading).help(source.roots.map { $0.url.path }.joined(separator:"\n"))
            Text(verbatim:status).font(.system(size:12).monospacedDigit()).foregroundStyle(Color.secondary)
                .fixedSize()
            Toggle(source.title,isOn:Binding(get:{library.scanPreferences.enabled(source)},
                                             set:{library.setSource(source,enabled:$0)}))
                .labelsHidden().toggleStyle(SettingsSwitchStyle())
            if source.agent == nil {
                Button {library.removeSource(source)} label: {
                    InterfaceIcon(name:"circle-minus",size:17,color:.red).iconHoverRegion()
                }.buttonStyle(.plain).help("移除目录，保留原文件").accessibilityLabel("移除目录 \(source.title)")
            }
        }.padding(.horizontal,16).frame(height:compact ? 40 : 53)
            .contentShape(Rectangle()).iconHoverRegion()
    }
}

private struct SettingsSwitchStyle: ToggleStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var drag: CGFloat = 0

    func makeBody(configuration:Configuration) -> some View {
        // Keep the track opaque. The system switch lightens its tint on macOS.
        let travel: CGFloat = 18
        let offset = min(travel,max(0,(configuration.isOn ? travel : 0) + drag))
        Button { configuration.isOn.toggle() } label: {
            Capsule()
                .fill(configuration.isOn ? Color.libraryBlack : Color(white:0.85))
                .frame(width:54,height:24)
                .overlay(alignment:.leading) {
                    Capsule().fill(.white).frame(width:32,height:20)
                        .shadow(color:.black.opacity(0.12),radius:2,y:1)
                        .offset(x:2 + offset)
                }
                .contentShape(Capsule())
                .animation(reduceMotion ? nil : .easeOut(duration:0.15),value:configuration.isOn)
        }
        .buttonStyle(.plain)
        .highPriorityGesture(
            DragGesture(minimumDistance:3)
                .updating($drag) { value,state,_ in state = value.translation.width }
                .onEnded { value in
                    if abs(value.translation.width) >= travel / 2 {
                        configuration.isOn = value.translation.width > 0
                    }
                }
        )
        .accessibilityRepresentation {
            Toggle(configuration).toggleStyle(.switch)
        }
    }
}

struct SettingsButtonStyle: ButtonStyle {
    var iconOnly = false
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false

    func makeBody(configuration:Configuration) -> some View {
        let pressed = configuration.isPressed
        let shape = RoundedRectangle(cornerRadius:10,style:.circular)
        let tone: Double = pressed ? 230 : (enabled && hovering ? 239 : 245)
        configuration.label
            .environment(\.interfaceIconHover,hovering)
            .font(.system(size:13,weight:.medium))
            .foregroundStyle(Color(red:96/255,green:96/255,blue:98/255))
            .padding(.horizontal,iconOnly ? 0 : 14)
            .frame(minWidth:iconOnly ? 40 : 88,minHeight:32)
            .background {
                shape.fill(Color(white:tone/255))
                    .shadow(color:.black.opacity(pressed ? 0 : 0.04),radius:1,y:1)
            }
            .overlay {
                shape.strokeBorder(LinearGradient(colors:[.black.opacity(0.037),.black.opacity(0.065)],
                                                  startPoint:.top,endPoint:.bottom),lineWidth:1)
            }
            .contentShape(shape)
            .opacity(enabled ? 1 : 0.46)
            .onHover {hovering = $0}
    }
}

private struct FolderOption: View {
    let title: String
    let icon: String
    let detail: String
    let selected: Bool
    let action: () -> Void

    init(_ title:String,icon:String,detail:String,selected:Bool,action:@escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.detail = detail
        self.selected = selected
        self.action = action
    }

    var body: some View {
        let border = RoundedRectangle(cornerRadius:13)
        Button(action:action) {
            HStack(alignment:.top,spacing:9) {
                InterfaceIcon(name:icon,size:19)
                    .frame(width:16,height:18)
                VStack(alignment:.leading,spacing:7) {
                    Text(verbatim:title).font(.system(size:13,weight:.medium))
                    Text(verbatim:detail).font(.system(size:12)).foregroundStyle(Color.secondary)
                }
                Spacer(minLength:0)
                Image(systemName:selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size:16)).foregroundStyle(selected ? Color.libraryBlack : Color.gray.opacity(0.42))
            }
            .padding(.horizontal,15).frame(maxWidth:.infinity,minHeight:72)
            .background(selected ? Color.libraryBlack.opacity(0.035) : Color.white,in:border)
            .overlay(border.strokeBorder(Color.libraryBlack.opacity(selected ? 1 : 0.09)))
            .contentShape(border)
        }
        .buttonStyle(.plain).iconHoverRegion()
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct SettingsBackupSection: View {
    let library: Library
    @State private var chosen: SettingsBackup?

    var body: some View {
        let folder = library.settingsArchive.folder
        let path = (folder.path as NSString).abbreviatingWithTildeInPath
        SettingsSection("设置备份与恢复") {
            SettingsRow("备份文件夹",icon:"folder-open",detail:path) {
                if folder.path != library.locations.localStorage.appending(path:"Settings").path {
                    Button("改回本机") {library.useBackupFolder(library.locations.localStorage)}
                        .buttonStyle(SettingsButtonStyle())
                }
                Button("选择文件夹…") {library.chooseBackupFolder()}
                    .buttonStyle(SettingsButtonStyle())
            }
            .help(folder.path)
            Divider()
            SettingsRow("自动备份",icon:"cloud-upload",detail:"按设备保存收藏、排序、自定义名称和用法。备份为明文，不含独立提示词和图片。") {
                Button("立即备份") {library.backupSettings(manual:true)}
                    .buttonStyle(SettingsButtonStyle())
            }
            HStack {
                Text("可用备份").fontWeight(.medium)
                Spacer()
                Button {library.refreshBackups()} label: {Label("刷新列表",kubai:"rotate-cw")}
                    .buttonStyle(.plain).foregroundStyle(Color.libraryBlack)
            }
            .font(.system(size:12)).foregroundStyle(.secondary)
            .padding(.horizontal,16).padding(.vertical,10)
            .background(Color.libraryPane)
            if library.settingsBackups.isEmpty {
                Text("尚无备份。可立即备份，或选择已有的 Settings 文件夹。")
                    .font(.callout).foregroundStyle(.secondary).padding(16)
            }
            ForEach(library.settingsBackups) { backup in
                let local = backup.id == library.settingsArchive.deviceID
                let same = backup.settings == library.portableSettings
                let title = (local ? "本机 · " : "") + backup.device
                let date = backup.date.formatted(date:.numeric,time:.shortened)
                Divider()
                SettingsRow(title,icon:"archive",detail:date + "\n" + summary(backup.settings)) {
                    Button(same ? "已一致" : "恢复…") {chosen=backup}
                        .buttonStyle(SettingsButtonStyle()).disabled(same)
                        .accessibilityLabel(same ? "设置已一致" : "恢复 \(backup.device) 的设置")
                }
            }
            if let notice = library.backupProblem ?? library.backupNotice {
                Divider()
                Text(verbatim:notice).font(.callout)
                    .foregroundStyle(library.backupProblem == nil ? Color.secondary : Color.orange)
                    .frame(maxWidth:.infinity,alignment:.leading).padding(14)
            }
        }
        .onAppear {library.refreshBackups()}
        .alert("恢复这份设置？",isPresented:Binding(get:{chosen != nil},set:{if !$0 {chosen=nil}}),presenting:chosen) { backup in
            Button("取消",role:.cancel) {}
            Button("恢复",role:.destructive) {library.restoreSettings(backup)}
        } message: { backup in
            Text("\(backup.device) · \(backup.date.formatted(date:.abbreviated,time:.standard))\n\(summary(backup.settings))\n\n将替换本机的收藏、侧栏名称与图标、目录和卡片排序、技能资料及我的用法。保留本机扫描路径、提示词和配图。")
        }
    }

    private func summary(_ settings:PortableSettings) -> String {
        "\(settings.favorites.count) 个收藏 · \(settings.cardOrder.count) 个排序列表 · \(settings.prompts.count) 条用法 · \(settings.annotations.count) 项资料"
    }
}

private struct SettingsSection<Content:View>: View {
    let title: String
    let content: Content
    init(_ title:String,@ViewBuilder content:() -> Content) {
        self.title = title
        self.content = content()
    }
    var body: some View {
        VStack(alignment:.leading,spacing:9) {
            Text(verbatim:title).font(.system(size:12,weight:.medium))
                .foregroundStyle(Color.secondary).padding(.leading,2)
            VStack(spacing:0) {content}
                .overlay(RoundedRectangle(cornerRadius:13).strokeBorder(.black.opacity(0.09)))
        }
    }
}

private struct SoftwareUpdates: View {
    let library: Library
    @Bindable var updates: AppUpdates
    private var title:String {
        if let version = updates.availableVersion {return "发现新版本 \(version)"}
        return "当前版本 \(updates.current)"
    }

    var body: some View {
        SettingsSection("软件更新") {
            SettingsRow("自动检查更新",icon:"download",detail:"每天检查一次 GitHub 正式版，点击「立即更新」后才会下载。") {
                Toggle("自动检查更新",isOn:$updates.automatic)
                    .labelsHidden().toggleStyle(SettingsSwitchStyle())
                    .disabled(updates.installing)
                    .onChange(of:updates.automatic) {Task {await updates.checkIfDue()}}
            }
            Divider()
            SettingsRow(title,icon:"package",detail:updates.status) {
                if updates.phase != .idle {
                    ProgressView().controlSize(.small).accessibilityLabel(updates.status)
                } else {
                    HStack(spacing:12) {
                        if updates.availableVersion != nil || updates.issue != nil {
                            Link("发行页 ↗",destination:AppRelease.releases).font(.callout)
                        }
                        if updates.availableVersion != nil {
                            Button("立即更新") {
                                Task {await updates.install {library.updateBlocker}}
                            }.buttonStyle(SettingsButtonStyle())
                        } else {
                            Button("检查更新") {Task {await updates.check()}}
                                .buttonStyle(SettingsButtonStyle())
                        }
                    }
                }
            }
        }
    }
}

private struct SettingsRow<Control:View>: View {
    let title: String
    let icon: String
    let detail: String?
    let control: Control
    init(_ title:String,icon:String,detail:String? = nil,@ViewBuilder control:() -> Control) {
        self.title = title
        self.icon = icon
        self.detail = detail
        self.control = control()
    }
    var body: some View {
        HStack(spacing:12) {
            InterfaceIcon(name:icon,size:28)
            VStack(alignment:.leading,spacing:4) {
                Text(verbatim:title).font(.system(size:13,weight:.medium))
                if let detail {
                    Text(verbatim:detail).font(.system(size:12)).foregroundStyle(Color.secondary)
                        .lineLimit(2).truncationMode(.middle).fixedSize(horizontal:false,vertical:true)
                }
            }
            .frame(maxWidth:.infinity,alignment:.leading)
            control.fixedSize().controlSize(.regular)
        }
        .padding(.vertical,13.5).padding(.horizontal,16)
        .frame(minHeight:65).contentShape(Rectangle()).iconHoverRegion()
    }
}

// Use the close button in the page header, confined to the Settings window.
private struct PreferencesWindowStyle: NSViewRepresentable {
    final class Anchor:NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else {return}
            Task { @MainActor [weak window] in
                guard let window else {return}
                window.titleVisibility = .hidden
                window.titlebarAppearsTransparent = true
                window.titlebarSeparatorStyle = .none
                window.styleMask.insert(.fullSizeContentView)
            }
            window.isMovableByWindowBackground = true
            for button in [NSWindow.ButtonType.closeButton,.miniaturizeButton,.zoomButton] {
                window.standardWindowButton(button)?.isHidden = true
            }
        }
    }
    func makeNSView(context:Context) -> Anchor {Anchor()}
    func updateNSView(_ view:Anchor,context:Context) {}
}

struct ReviewConfirmation: ViewModifier {
    let library:Library
    @Binding var plan:AIReviewPlan?
    @Environment(\.openSettings) private var openSettings

    func body(content:Content) -> some View {
        let ai = library.recognition
        let configured = ai.hasKey(ai.options)
        content.alert(Text(verbatim:configured ? plan?.title ?? "重新识别" : "请先设置 AI 智能识别"),
                      isPresented:Binding(get:{plan != nil},set:{if !$0 {plan = nil}}),
                      presenting:plan) { snapshot in
            Button("取消",role:.cancel) {}
            if configured {
                Button("开始识别") {library.runReview(snapshot)}
                    .disabled(ai.processing || snapshot.options != ai.options || snapshot.items.isEmpty)
            } else {
                Button("前往设置") {
                    library.preferencePage = .recognition
                    openSettings()
                }
            }
        } message: { snapshot in
            Text(verbatim:configured ? snapshot.message : "选择服务商和模型并保存 API Key，即可重新识别已有技能。")
        }
    }
}

private struct ReviewControls: View {
    let library:Library
    let changed:Bool
    @State private var plan:AIReviewPlan?
    private var ai:AIRecognition {library.recognition}
    private var detail:String {
        if ai.reviewing {return ai.review?.summary ?? ""}
        if changed || !ai.hasKey(ai.options) {return "请先保存模型服务设置。"}
        if let review = ai.review {return review.summary}
        return "包含已安装和已识别的技能，保留手动编辑的内容。"
    }

    var body:some View {
        SettingsRow("已有技能 · \(library.skills.count) 项",icon:"layers",detail:detail) {
            if ai.reviewing {
                Button("停止识别") {library.cancelReview()}
            } else {
                Button("全部重新识别") {plan = library.reviewPlan()}
                    .disabled(changed || !ai.hasKey(ai.options) || library.skills.isEmpty || ai.processing)
            }
        }
        .buttonStyle(SettingsButtonStyle())
        .modifier(ReviewConfirmation(library:library,plan:$plan))
    }
}

private struct AISettings: View {
    let library: Library
    @State private var draft: AIOptions
    @State private var enable: Bool
    @State private var key = ""
    @State private var fetchedModels: [String]?
    @State private var operation: Task<Void,Never>?
    @State private var notice = ""
    @State private var problem = false
    @State private var confirmingRemoval = false
    private var ai:AIRecognition {library.recognition}

    init(library:Library) {
        self.library = library
        _draft = State(initialValue:library.recognition.options)
        _enable = State(initialValue:library.recognition.enabled)
    }

    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            SettingsSection("识别范围") {
                SettingsRow("自动识别新技能",icon:"brain",detail:scopeDescription) {
                    Toggle("自动识别新技能",isOn:Binding(get:{enable},set:{ value in
                        enable = value
                        if !value && ai.enabled {
                            ai.disable()
                            library.updateRecognition()
                        }
                        resetNotice()
                    })).labelsHidden().toggleStyle(SettingsSwitchStyle())
                }.disabled(ai.reviewing)
                Divider()
                SettingsRow("附带技能正文",icon:"file-text",
                            detail:"默认仅向服务商发送名称和说明。开启后会附带 SKILL.md 正文，最多读取 64 KB。") {
                    Toggle("附带技能正文",isOn:$draft.includeBody).labelsHidden().toggleStyle(SettingsSwitchStyle())
                }.disabled(ai.reviewing)
                Divider()
                ReviewControls(library:library,changed:changed)
            }
            SettingsSection("模型服务") {
                field("服务商",icon:"globe") {
                    Picker("服务商",selection:Binding(get:{draft.provider},set:{ provider in
                        guard provider != draft.provider else {return}
                        key = ""
                        if provider == ai.options.provider {
                            draft = ai.options
                        } else {
                            draft = AIOptions(provider:provider,model:provider.models.first ?? "",includeBody:draft.includeBody)
                        }
                    })) {
                        ForEach(AIProvider.allCases,id:\.self) {provider in
                            Text(verbatim:provider.title).tag(provider)
                        }
                    }.labelsHidden().frame(width:224,alignment:.trailing)
                }
                if draft.provider == .compatible {
                    Divider()
                    field("接口地址",icon:"network") {
                        TextField("https://example.com/v1",text:$draft.address)
                            .textFieldStyle(.roundedBorder).padding(.trailing,1).frame(width:324)
                            .accessibilityLabel("兼容接口地址")
                            .onChange(of:draft.address) {key = ""}
                    }
                }
                Divider()
                field("模型",icon:"cpu") {
                    if draft.provider == .compatible {
                        TextField("模型 ID",text:$draft.model)
                            .textFieldStyle(.roundedBorder).padding(.trailing,1).frame(width:324)
                    } else {
                        if draft.provider == .openAI {
                            Button("获取模型") {run(.models)}
                                .buttonStyle(.plain).foregroundStyle(.secondary).font(.callout)
                                .disabled(!canSubmit)
                                .help("使用当前密钥查询 OpenAI 模型列表，不会发送技能资料或更改所选模型。")
                        }
                        Picker("模型",selection:$draft.model) {
                            ForEach(modelChoices,id:\.self) {model in
                                Text(verbatim:fetchedModels?.contains(model) == false ? model + "（未列出）" : model)
                                    .tag(model)
                            }
                        }.labelsHidden().frame(width:224,alignment:.trailing)
                    }
                }
                Divider()
                field("API Key",icon:"key-round") {
                    if ai.hasKey(draft) {
                        Button("移除密钥") {confirmingRemoval = true}
                            .buttonStyle(.plain).foregroundStyle(.secondary).font(.callout)
                    }
                    SecureField(ai.hasKey(draft) ? "已存入钥匙串，留空沿用" : "粘贴 API Key",text:Binding(
                        get:{key},set:{key = $0;fetchedModels = nil;resetNotice()}
                    ))
                        // The macOS rounded text field draws one point beyond its alignment edge.
                        .textFieldStyle(.roundedBorder).padding(.trailing,1).frame(width:224)
                        .accessibilityLabel("API Key")
                }
            }.disabled(ai.reviewing)
            HStack(spacing:10) {
                if operation != nil || ai.processing {ProgressView().controlSize(.small)}
                Text(verbatim:status)
                    .font(.system(size:12))
                    .lineSpacing(3).foregroundStyle(problem || ai.issue != nil ? Color.orange : Color.secondary)
                    .fixedSize(horizontal:false,vertical:true)
                    .frame(maxWidth:.infinity,alignment:.leading)
                if ai.issue != nil && !changed {
                    Button("重试") {resetNotice();library.updateRecognition(retry:true)}
                        .disabled(ai.processing)
                }
                Button("测试连接") {run(.test)}
                    .disabled(!canSubmit)
                    .help("发送一份虚构的会议纪要技能，检查模型能否返回完整中文资料。测试可能产生少量费用。")
                Button(enable && !ai.enabled ? "保存并开启" : "保存设置") {run(.save)}
                    .disabled(!canSubmit || !changed)
            }
            .buttonStyle(SettingsButtonStyle())
            .disabled(ai.reviewing)
        }
        .disabled(operation != nil)
        .onChange(of:changed || operation != nil,initial:true) {
            library.editingModelSettings = changed || operation != nil
        }
        .onChange(of:draft) {resetNotice()}
        .onChange(of:draft.provider) {fetchedModels = nil}
        .alert("从钥匙串移除密钥？",isPresented:$confirmingRemoval) {
            Button("取消",role:.cancel){}
            Button("移除",role:.destructive){run(.remove)}
        } message: {
            Text("将移除当前服务的密钥。如果该服务正在使用，自动识别会同时关闭。")
        }
        .onDisappear {
            library.editingModelSettings = false
            operation?.cancel()
            key = ""
        }
    }

    private var changed:Bool {draft != ai.options || enable != ai.enabled || !key.isEmpty}
    private var modelChoices:[String] {
        let models = draft.provider == .openAI ? fetchedModels ?? draft.provider.models : draft.provider.models
        return models.contains(draft.model) ? models : [draft.model] + models
    }
    private var canSubmit:Bool {
        (try? draft.validate()) != nil && (ai.hasKey(draft) || !key.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
    }
    private var scopeDescription:String {
        if enable && !ai.enabled {return "保存后，仅识别新发现且没有内置中文资料的技能。"}
        if ai.enabled {return "已启用 \(ai.options.provider.title)，仅识别新增且未收录的技能。"}
        return "自动识别已关闭，仍可手动识别已有技能。"
    }
    private var status:String {
        if !notice.isEmpty && (problem || operation != nil) {return notice}
        if ai.reviewing {return "关闭设置后将继续识别。"}
        if ai.processing {return "正在识别新技能…"}
        if let issue = ai.issue,!changed {return issue.message + "已使用本地结果。"}
        if !notice.isEmpty {return notice}
        if draft.provider == .compatible && !draft.address.isEmpty && draft.account == nil {
            return AIProblem.address.message
        }
        if ai.enabled && changed {return "保存前仍使用原配置。调用可能产生费用。"}
        return "密钥仅存于本机钥匙串。测试和识别可能产生费用。"
    }

    private func field<Control:View>(_ title:String,icon:String,@ViewBuilder control:()->Control) -> some View {
        HStack(spacing:12) {
            InterfaceIcon(name:icon,size:24)
            Text(verbatim:title).font(.system(size:13,weight:.medium))
            Spacer(minLength:4)
            control()
        }.padding(.horizontal,16).frame(height:48)
            .contentShape(Rectangle()).iconHoverRegion()
    }

    private func resetNotice() {notice = ""; problem = false}
    private enum Action {case test,models,save,remove}
    private func run(_ action:Action) {
        guard operation == nil else {return}
        resetNotice()
        notice = switch action {
        case .test: "正在测试连接…"
        case .models: "正在获取模型…"
        default: "正在更新设置…"
        }
        operation = Task {
            defer {operation = nil}
            do {
                switch action {
                case .test:
                    let name = try await ai.test(draft,entered:key)
                    notice = "连接成功，样例识别为「\(name)」。"
                case .models:
                    let models = try await ai.models(draft,entered:key)
                    fetchedModels = models
                    problem = !models.contains(draft.model)
                    notice = problem ? "当前模型未在列表中，请从下拉菜单另选。"
                        : "已获取 \(models.count) 个文本模型，可选择后测试连接。"
                case .save:
                    try await ai.save(draft,entered:key,enable:enable)
                    key = ""
                    library.updateRecognition()
                    notice = enable ? "已保存，自动识别已开启。" : "已保存，可手动识别已有技能。"
                case .remove:
                    try await ai.forget(draft)
                    fetchedModels = nil
                    key = ""
                    enable = ai.enabled
                    library.updateRecognition()
                    notice = "密钥已移除。"
                }
            } catch {
                problem = true
                notice = (error as? AIProblem ?? .network).message
                if action == .remove {enable = ai.enabled;library.updateRecognition()}
            }
        }
    }
}
