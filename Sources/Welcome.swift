import SwiftUI
import AppKit

struct WelcomeView: View {
    let library: Library
    @State private var step = 0
    @State private var external: SettingsArchive?
    @State private var backups = [SettingsBackup]()
    @State private var selected: UUID?
    @State private var message: String?
    @State private var confirming = false

    private var action: String {
        if step == 0 {return "查看检测结果"}
        if step == 1 {return "下一步"}
        return selected == nil ? "进入技能库" : "恢复并进入"
    }

    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            HStack {
                LibraryBrand()
                Spacer()
                HStack(spacing:5) {
                    ForEach(0..<3,id:\.self) { index in
                        Capsule().fill(Color.libraryBlack.opacity(index == step ? 1 : 0.12))
                            .frame(width:index == step ? 20 : 7,height:7)
                    }
                }.accessibilityElement(children:.ignore).accessibilityLabel("第 \(step+1) 步，共 3 步")
            }
            Text(["欢迎使用 GBY 技能库","选择技能来源","选择设置备份位置"][step])
                .font(.system(size:24,weight:.bold))
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    switch step {
                    case 0:
                        feature("layers","集中查看本机技能","自动检测常见 Agent 的技能目录，合并相同技能。")
                        feature("globe","用中文查找和使用","查看中文名称、用途与示例，点击整条用法即可复制。")
                        feature("hard-drive","默认保存在本机","默认只读取技能目录，不复制技能文件。可在设置中更改。")
                    case 1:
                        SourceSettings(library:library,compact:true)
                    default:
                        backupOptions
                    }
                }.frame(maxWidth:.infinity,alignment:.leading).padding(2)
            }.id(step)
            if let message {Text(verbatim:message).font(.callout).foregroundStyle(.red)}
            HStack {
                if step > 0 {
                    Button("上一步") {step -= 1; message = nil}.buttonStyle(SettingsButtonStyle())
                } else {
                    Button("使用本机默认设置") {finish()}.buttonStyle(SettingsButtonStyle())
                }
                Spacer()
                if step == 1 {
                    Text(library.busy ? "正在检测…" : "已发现 \(library.skills.count) 个技能")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Button(action) {
                    if step < 2 { step += 1; message = nil }
                    else if selected != nil { confirming = true }
                    else { finish() }
                }.keyboardShortcut(.defaultAction).buttonStyle(PrimaryButton()).controlSize(.large)
            }
        }
        .padding(26).frame(width:566,height:480).background(Color.white)
        .alert("恢复所选设备的设置？",isPresented:$confirming) {
            Button("取消",role:.cancel) {}
            Button("恢复并进入") { finish() }
        } message: {
            Text("将读取收藏、排序、分类外观和自定义用法。技能文件和独立提示词保持原样。")
        }
    }

    private func feature(_ icon:String,_ title:String,_ detail:String) -> some View {
        HStack(spacing:16) {
            InterfaceIcon(name:icon,size:32)
            VStack(alignment:.leading,spacing:5) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary).font(.callout).fixedSize(horizontal:false,vertical:true)
            }
            Spacer(minLength:0)
        }.padding(16).background(Color.libraryPane,in:RoundedRectangle(cornerRadius:14)).iconHoverRegion()
    }

    @ViewBuilder private var backupOptions: some View {
        Text("收藏、排序、分类外观和自定义用法按设备保存为明文。技能文件、独立提示词和图片另行存放。")
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        Button {
            external = nil
            selected = nil
            backups = []
            message = nil
        } label: {
            feature("hard-drive","仅本机","保存在本机应用支持目录，可随时在设置中更改。")
                .overlay(choiceBorder(external == nil))
        }.buttonStyle(.plain)
        Button { chooseDirectory() } label: {
            feature("cloud","选择文件夹或恢复已有设置…",external.map {
                ($0.folder.path as NSString).abbreviatingWithTildeInPath
            } ?? "可选择自己的同步目录，或已有的 Settings 文件夹。")
                .overlay(choiceBorder(external != nil))
        }.buttonStyle(.plain)
        if external != nil {
            if backups.isEmpty {
                Text("未找到可恢复的备份，将为本机单独保存。").font(.callout).foregroundStyle(.secondary)
            } else {
                Picker("恢复设置",selection:$selected) {
                    Text("暂不恢复").tag(nil as UUID?)
                    ForEach(backups) { backup in
                        Text(verbatim:backup.device + " · " + backup.date.formatted(date:.numeric,time:.shortened))
                            .tag(Optional(backup.id))
                    }
                }
            }
        }
    }

    private func choiceBorder(_ selected:Bool) -> some View {
        RoundedRectangle(cornerRadius:14).strokeBorder(selected ? Color.libraryBlack : .clear,lineWidth:1)
    }

    private func chooseDirectory() {
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.canChooseFiles = false
        picker.allowsMultipleSelection = false
        picker.canCreateDirectories = true
        picker.prompt = "选择备份文件夹"
        guard picker.runModal() == .OK,let url = picker.url else {return}
        let archive = library.settingsArchive.preview(in:url)
        do {
            let scan = try archive.list()
            external = archive
            backups = scan.items
            selected = nil
            message = scan.invalid > 0 ? "已跳过 \(scan.invalid) 份无法读取的备份。" : nil
        } catch {message = "无法读取备份目录，请重新选择。"}
    }

    private func finish() {
        do {
            let useExternal = step == 2
            let archive = useExternal ? external ?? library.settingsArchive : library.settingsArchive
            let chosen = useExternal ? backups.first { $0.id == selected } : nil
            try library.finishSetup(archive:archive,restoring:chosen)
        } catch {
            message = "备份目录不可写或备份已变化，请重新选择，或使用本机默认设置。"
        }
    }
}

struct EmptySkillsView: View {
    let library: Library
    @State private var message: String?

    var body: some View {
        let favorites = library.scope == .favorites
        VStack(spacing:14) {
            if library.lastScan == nil && library.busy {
                ProgressView("正在检测技能…")
            } else if let scope = library.scope, case .softwareSection(let app,_) = scope {
                InterfaceIcon(name:app.icon,size:48)
                Text("\(library.displayName(for:.software(app))) 暂无\(library.displayName(for:scope))")
                    .font(.headline)
                Button("查看该软件的全部技能") {library.browse(.software(app))}
                    .buttonStyle(SettingsButtonStyle())
            } else if case .category(let origin,_) = library.scope {
                InterfaceIcon(name:"folder-open",size:48)
                Text("分类里还没有技能").font(.headline)
                Text("从「\(library.displayName(for:.source(origin)))」列表把卡片拖到左侧这个分类。")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("查看\(library.displayName(for:.source(origin)))") {library.browse(.source(origin))}
                    .buttonStyle(SettingsButtonStyle())
            } else {
                InterfaceIcon(name:favorites ? "star" : "folder-open",size:48)
                Text(favorites ? "还没有收藏" : "这里还没有技能").font(.headline)
                Text(favorites ? "点击技能卡片右上角的星星即可收藏。" :
                     "添加包含 SKILL.md 的目录，或安装技能后重新扫描。")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center)
                HStack {
                    if library.scope != .all {Button("全部技能") {library.scope = .all}}
                    if !favorites {
                        Button("添加目录…") {message = library.chooseSource()}
                        Button("重新扫描") {message = nil; library.requestScan()}.disabled(library.busy)
                    }
                }.buttonStyle(SettingsButtonStyle())
                if let detail = message ?? library.messages.first {
                    Text(verbatim:detail).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
            }
        }.padding(24)
    }
}
