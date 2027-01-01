import SwiftUI

struct Usage: View {
    let skill: Skill
    let library: Library

    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:23) {
                let path = "GBY技能库  ›  " + library.skillLocation(skill) + "  ›  " + skill.guide.title
                Text(verbatim:path)
                    .font(.callout).foregroundStyle(Color.secondary)
                    .lineSpacing(3).fixedSize(horizontal:false,vertical:true)
                    .textSelection(.enabled).accessibilityLabel("库内路径")
                    .accessibilityValue(path)
                    .frame(maxWidth:.infinity,alignment:.leading)
                    .overlay(alignment:.bottom) {
                        Divider().opacity(0.6).offset(y:11)
                    }
                ViewThatFits(in:.horizontal) {
                    HStack(spacing:15) {
                        IconMark(skill:skill,large:true)
                        VStack(alignment:.leading,spacing:7) {
                            skillTitle()
                            skillIdentifier()
                        }
                        Spacer(minLength:0)
                        addUsage
                    }
                    VStack(alignment:.leading,spacing:10) {
                        HStack(spacing:9) {
                            IconMark(skill:skill,large:true)
                            skillTitle(size:21).frame(maxWidth:.infinity,alignment:.leading)
                            addUsage
                        }
                        skillIdentifier(size:11)
                    }
                }
                VStack(alignment:.leading,spacing:9) {
                    Text("适合什么时候用").font(.system(size:15,weight:.semibold))
                    Text(skill.guide.summary).font(.system(size:14)).foregroundStyle(Color.secondary).lineSpacing(5)
                        .fixedSize(horizontal:false,vertical:true).textSelection(.enabled)
                    if !skill.guide.tip.isEmpty {
                        Label(skill.guide.tip,kubai:"lightbulb").iconHoverRegion()
                            .font(.callout).foregroundStyle(Color.secondary).lineSpacing(4)
                            .fixedSize(horizontal:false,vertical:true)
                    }
                }
                ExampleBox(skill:skill,library:library)
                PersonalPrompts(skill:skill,library:library)
                if !skill.note.isEmpty {
                    VStack(alignment:.leading,spacing:8) {
                        Text("我的备注").font(.system(size:15,weight:.semibold))
                        Text(skill.note).lineSpacing(4).textSelection(.enabled)
                    }
                }
                RelatedList(skill:skill,library:library)
                FileInfo(skill:skill,library:library)
            }
            .frame(maxWidth:DetailLayout.maxWidth,alignment:.leading)
            // Align the first breadcrumb baseline with the count in LibraryColumn.
            .padding(.horizontal,DetailLayout.margin).padding(.top,17).padding(.bottom,32)
            .frame(maxWidth:.infinity)
            .compactVerticalScroller()
        }
    }

    private func skillTitle(size:CGFloat = 23) -> some View {
        Text(verbatim:skill.guide.title).font(.system(size:size,weight:.semibold))
            .fixedSize(horizontal:false,vertical:true).textSelection(.enabled)
    }

    private func skillIdentifier(size:CGFloat = 12) -> some View {
        HStack(spacing:3) {
            Text(verbatim:skill.identifier).font(.system(size:size,design:.monospaced))
                .textSelection(.enabled)
                .fixedSize(horizontal:false,vertical:true)
            Button {
                library.copy(skill.identifier,message:"名称已复制")
            } label: {
                ToolbarLineIcon(symbol:.copy,size:16,color:.secondary)
                    .frame(width:24,height:22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain).iconHoverRegion()
            .help("复制技能标识").accessibilityLabel("复制技能标识")
        }
        .foregroundStyle(Color.secondary)
    }

    private var addUsage: some View {
        Button {library.panel = .prompt(skill,nil)} label: {
            Label {
                Text("新增用法")
            } icon: {
                ToolbarLineIcon(symbol:.plus,size:17,color:.libraryBlack)
            }
        }
        .buttonStyle(AddUsageButton()).fixedSize()
        .help("为当前技能新增用法  ⇧⌘N").accessibilityIdentifier("addPersonalPrompt")
    }
}

struct DetailCardButton: ButtonStyle {
    @State private var hovering = false
    func makeBody(configuration:Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius:13,style:.continuous)
        configuration.label
            .environment(\.interfaceIconHover,hovering)
            .foregroundStyle(Color.libraryBlack)
            .padding(.horizontal,12).padding(.vertical,10)
            .background(Color.primary.opacity(configuration.isPressed ? 0.12 : hovering ? 0.075 : 0.022),in:shape)
            .overlay(shape.strokeBorder(Color.primary.opacity(hovering ? 0.22 : 0.13)))
            .contentShape(shape)
            .onHover { hovering = $0 }
    }
}

struct PersonalPrompts: View {
    let skill: Skill
    let library: Library

    var body: some View {
        let prompts = library.prompts[skill.id]
        if !prompts.isEmpty {
            VStack(alignment:.leading,spacing:10) {
                HStack {
                    Text("我的用法").font(.system(size:15,weight:.semibold))
                    Text("\(prompts.count)").font(.callout.monospacedDigit()).foregroundStyle(Color.secondary)
                }
                UsageCardGroup {
                    ForEach(prompts) { prompt in
                        PromptRow(skill:skill,prompt:prompt,library:library)
                    }
                }
            }
        }
    }
}

struct PromptRow: View {
    let skill: Skill
    let prompt: PersonalPrompt
    let library: Library
    @State private var deleting = false

    var body: some View {
        UsageCard(title:prompt.title,text:prompt.text) {
            library.copy(skill.copyText(for:prompt),message:"用法已复制")
        }
        .accessibilityLabel("复制我的用法")
        .help(prompt.includeSkill && !skill.copyPrefix.isEmpty
              ? "复制用法，包含技能标识。右键查看更多操作" : "复制正文。右键查看更多操作")
        .libraryContextMenu {
            [
                LibraryAction("编辑用法…","pencil") { library.panel = .prompt(skill,prompt) },
                LibraryAction("只复制正文","copy") { library.copy(prompt.text,message:"正文已复制") },
                LibraryAction("删除用法…","trash",divider:true) { deleting = true }
            ]
        }
        .alert("删除这条用法？",isPresented:$deleting) {
            Button("取消",role:.cancel) {}
            Button("删除",role:.destructive) {library.removePrompt(prompt,for:skill.id)}
        } message: {
            Text(verbatim:String((prompt.title.isEmpty ? prompt.text : prompt.title).prefix(100)))
        }
    }
}

struct PromptEditor: View {
    let skill: Skill
    let existing: PersonalPrompt?
    let library: Library
    @State private var draft: PersonalPrompt
    @Environment(\.dismiss) private var dismiss
    @FocusState private var editingText: Bool

    init(skill: Skill, existing: PersonalPrompt?, library: Library) {
        self.skill=skill
        self.existing=existing
        self.library=library
        _draft=State(initialValue:existing ?? PersonalPrompt())
    }

    var body: some View {
        VStack(alignment:.leading, spacing:17) {
            HStack(spacing:12) {
                IconMark(skill:skill,large:false)
                VStack(alignment:.leading,spacing:2) {
                    Text(existing == nil ? "新增用法" : "编辑用法").font(.title2.bold())
                    Text(skill.guide.title).foregroundStyle(Color.secondary).lineLimit(2)
                }
            }
            TextField("标题（选填）",text:$draft.title)
                .textFieldStyle(.roundedBorder).controlSize(.large)
                .accessibilityIdentifier("personalPromptTitle")
            VStack(alignment:.leading,spacing:7) {
                Text("用法提示").font(.headline)
                TextEditor(text:$draft.text)
                    .foregroundStyle(Color.libraryBlack)
                    .font(.body).lineSpacing(3).scrollContentBackground(.hidden)
                    .padding(6).frame(height:150)
                    .background(Color(nsColor:.textBackgroundColor),in:RoundedRectangle(cornerRadius:8))
                    .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(editingText ? Color.libraryBlack : Color.secondary.opacity(0.35),lineWidth:editingText ? 1.5 : 1))
                    .focused($editingText)
                    .accessibilityLabel("用法提示")
                    .accessibilityIdentifier("personalPromptBody")
            }
            if !skill.copyPrefix.isEmpty {
                Toggle("复制时带上 \(skill.copyPrefix)",isOn:$draft.includeSkill)
                    .lineLimit(2)
            }
            HStack {
                Text("保存在本机，并随设置备份").font(.callout).foregroundStyle(Color.secondary)
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("保存") {
                    library.savePrompt(draft,for:skill.id)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction).buttonStyle(PrimaryButton())
                .disabled(draft.isBlank)
                .accessibilityIdentifier("savePersonalPrompt")
            }
        }
        .padding(24).frame(width:512)
        .onAppear { editingText = true }
    }
}

struct PrimaryButton: ButtonStyle {
    var labelFont: Font = .body
    static var smallLabel: Self { Self(labelFont:.system(size:12)) }

    @Environment(\.isEnabled) private var enabled
    @Environment(\.controlSize) private var size
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    func makeBody(configuration:Configuration) -> some View {
        let large = size == .large
        let raised = enabled && hovering && !configuration.isPressed
        let highlight = configuration.isPressed ? 0.24 : raised ? 0.13 : 0
        let base = Color.libraryBlack
        configuration.label
            .environment(\.interfaceIconHover,hovering)
            .font(labelFont.weight(.medium))
            .foregroundStyle(.white)
            .padding(.horizontal,large ? 15 : 12)
            .frame(minWidth:large ? 0 : 68,minHeight:large ? 30 : 24)
            .background {
                Capsule()
                    .fill(base)
                    .overlay(Capsule().fill(.white).opacity(highlight))
                    .shadow(color:base.opacity(raised ? 0.24 : 0),radius:raised ? 8 : 2,y:raised ? 3 : 1)
                    .shadow(color:base.opacity(raised ? 0.10 : 0),radius:2,y:1)
                    .animation(reduceMotion ? nil : .easeOut(duration:0.16),value:raised)
            }
            .overlay(Capsule().strokeBorder(.white.opacity(0.16),lineWidth:0.5))
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Capsule())
            .onHover { hovering = $0 }
    }
}

private struct AddUsageButton: ButtonStyle {
    @Environment(\.pixelLength) private var pixel
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        let ink = Color.libraryBlack
        configuration.label
            .environment(\.interfaceIconHover,hovering)
            .font(.system(size:13,weight:.medium))
            .foregroundStyle(ink)
            .padding(.horizontal,15)
            .frame(height:32)
            .background(ink.opacity(configuration.isPressed ? 0.12 : hovering ? 0.055 : 0),in:Capsule())
            .overlay(Capsule().strokeBorder(ink,lineWidth:2 * pixel))
            .contentShape(Capsule())
            .onHover { hovering = $0 }
    }
}

struct ExampleBox: View {
    let skill: Skill
    let library: Library

    var body: some View {
        let rows = skill.exampleRows
        VStack(alignment:.leading,spacing:10) {
            Text("用法示例").font(.system(size:15,weight:.semibold)).fixedSize()
            if !rows.isEmpty {
                UsageCardGroup {
                    ForEach(rows,id:\.text) { row in
                        UsageCard(title:row.title,text:row.text) {
                            library.copy(skill.copyText(for:row.text),message:"用法已复制")
                        }
                        .accessibilityLabel(Text(verbatim:"复制用法 " + row.title))
                        .help(row.text == rows.first?.text ? "复制用法  ⇧⌘C" : "复制用法")
                    }
                }
            }
        }
    }
}

struct UsageCardGroup<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing:13) { content() }
            .padding(EdgeInsets(top:13,leading:11,bottom:13,trailing:12))
            // Round only the plate so particles can travel past its top edge.
            .background(Color.libraryBlack,in:RoundedRectangle(cornerRadius:22))
    }
}

// The macOS plain button style dims its label on mouse-down. The card already
// provides hover and copy feedback, so keep the pressed frame unchanged.
private struct UsageCopyStyle: ButtonStyle {
    func makeBody(configuration:Configuration) -> some View {
        configuration.label
    }
}

struct UsageCard: View {
    var title: String = ""
    let text: String
    var copyIconInHeader = false
    let copy: () -> Bool
    @State private var hovering = false
    @State private var cardSize = CGSize.zero
    @State private var dust:UsageDust?
    @State private var restoring = false
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let shape = RoundedRectangle(cornerRadius:11)
    private static let fill = Color(.sRGB,red:26/255,green:49/255,blue:76/255)
    private static let hoverFill = Color(.sRGB,red:31/255,green:73/255,blue:121/255)
    private static let border = Color(.sRGB,red:71/255,green:98/255,blue:130/255)
    private static let hoverBorder = Color(.sRGB,red:95/255,green:142/255,blue:196/255)
    private static let hoverGlow = Color(.sRGB,red:35/255,green:129/255,blue:236/255)
    private static let heading = Color(.sRGB,red:246/255,green:242/255,blue:195/255)
    private static let ink = Color(.sRGB,red:198/255,green:216/255,blue:237/255)

    var body: some View {
        Button(action:copyUsage) {
            face.opacity(dust == nil || restoring ? 1 : 0)
                .contentShape(Self.shape)
        }
        .buttonStyle(UsageCopyStyle())
        .onGeometryChange(for:CGSize.self) { $0.size } action: { size in
            cardSize = size
            if dust != nil {resetEffect()}
        }
        .overlay {
            if let dust {
                DustLayer(dust:dust)
                    .padding(-UsageDust.margin)
                    .transition(.identity)
                    .allowsHitTesting(false).accessibilityHidden(true)
                    .task {
                        do {
                            try await Task.sleep(for:.seconds(UsageDust.restoreAfter))
                            withAnimation(.easeOut(duration:0.3)) {restoring = true}
                            try await Task.sleep(for:.milliseconds(320))
                            resetEffect()
                        } catch {return}
                    }
            }
        }
        .zIndex(dust == nil ? 0 : 1)
        .onHover { hovering = $0 }
        .animation(reduceMotion || dust != nil ? nil : .easeOut(duration:0.13),value:hovering)
        .onChange(of:reduceMotion) { _,reduced in if reduced {resetEffect()} }
        .onDisappear {resetEffect()}
        .accessibilityValue(Text(verbatim:text))
    }

    private func copyUsage() {
        // Always copy immediately. Repeated presses never start overlapping animations.
        guard copy(), !reduceMotion, dust == nil, cardSize.width > 0, cardSize.height > 0 else {return}
        let renderer = ImageRenderer(content:face.frame(width:cardSize.width,height:cardSize.height))
        renderer.scale = min(displayScale,2048 / max(cardSize.width,cardSize.height))
        guard let snapshot = renderer.cgImage else {return}
        // Swap from the live label to the identical full-colour first frame
        // without inheriting a button or hover opacity transition.
        var transaction = Transaction(animation:nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            dust = UsageDust(snapshot:snapshot,size:cardSize)
        }
    }

    private func resetEffect() {
        dust = nil
        restoring = false
    }

    private var copyGlyph: some View {
        ToolbarLineIcon(symbol:.copy,size:17,color:hovering ? .white : Self.ink)
            .environment(\.interfaceIconHover,hovering)
            .frame(width:16,height:18)
    }

    private var content: some View {
        VStack(alignment:.leading,spacing:copyIconInHeader ? 10 : 3) {
            if !title.isEmpty || copyIconInHeader {
                HStack {
                    Text(verbatim:title)
                        .font(.custom("PingFangSC-Semibold",fixedSize:14))
                        .foregroundStyle(Self.heading)
                        .fixedSize(horizontal:false,vertical:true)
                    if copyIconInHeader {
                        Spacer(minLength:8)
                        copyGlyph
                    }
                }
            }
            Text(verbatim:text)
                .font(.custom("PingFangSC-Regular",fixedSize:13))
                .foregroundStyle(hovering ? Color.white : Self.ink)
                .fixedSize(horizontal:false,vertical:true)
        }
        .frame(maxWidth:.infinity,alignment:.leading)
    }

    private var face:some View {
        let fill = hovering ? Self.hoverFill : Self.fill
        let glow = hovering ? Self.hoverGlow : Color.white.opacity(62/255)
        return HStack(spacing:7.5) {
            content
            if !copyIconInHeader {copyGlyph}
        }
        .padding(EdgeInsets(top:15,leading:20.5,bottom:15,trailing:18))
        .frame(minHeight:74)
        .background {
            Self.shape.fill(fill.shadow(.inner(color:glow,radius:5)))
                .overlay(Self.shape.strokeBorder(hovering ? Self.hoverBorder : Self.border,lineWidth:1))
        }
    }
}

private struct DustLayer:View {
    let dust:UsageDust
    @State private var start = Date()

    var body:some View {
        TimelineView(.animation(minimumInterval:1.0 / 60)) { timeline in
            let elapsed = max(0,timeline.date.timeIntervalSince(start))
            Canvas { context,_ in
                context.withCGContext { cg in
                    cg.translateBy(x:UsageDust.margin,y:UsageDust.margin)
                    dust.draw(in:cg,elapsed:elapsed)
                }
            }
        }
    }
}

struct RelatedList: View {
    let skill: Skill
    let library: Library

    var body: some View {
        let related = skill.guide.related.compactMap { key in
            library.skills.first { $0.name == key && $0.origin == .mine }
        }
        if !related.isEmpty {
            VStack(alignment:.leading,spacing:10) {
                Text("相关技能").font(.system(size:15,weight:.semibold))
                LazyVGrid(columns:[GridItem(.adaptive(minimum:202),spacing:10)],spacing:10) {
                    ForEach(related) { item in
                        Button { library.show(item) } label: {
                            HStack(spacing:9) {
                                SkillIcon(skill:item,size:36)
                                VStack(alignment:.leading,spacing:4) {
                                    Text(item.guide.title).font(.body.weight(.medium)).lineLimit(1)
                                    Text(item.name).font(.callout).foregroundStyle(Color.secondary)
                                        .lineLimit(1).truncationMode(.middle)
                                }
                                Spacer(minLength:0)
                                Image(systemName:"chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Color.secondary)
                            }
                            .frame(maxWidth:.infinity,minHeight:38,alignment:.leading)
                        }
                        .buttonStyle(DetailCardButton())
                        .help("查看"+item.guide.title+" · "+item.name)
                    }
                }
            }
        }
    }
}

struct FileInfo: View {
    let skill: Skill
    let library: Library
    @State private var expanded = false

    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text("技能信息").font(.system(size:15,weight:.semibold))
                Spacer()
                HStack(spacing:5) {
                    Image(systemName:skill.inLibrary ? "checkmark.circle.fill" : (skill.origin == .mine ? "folder":"lock"))
                        .foregroundStyle(skill.inLibrary ? Color.green : .secondary)
                    Text(skill.state).foregroundStyle(Color.secondary)
                }.font(.callout)
            }
            Grid(alignment:.leading,horizontalSpacing:18,verticalSpacing:8) {
                GridRow {
                    Text("来源").foregroundStyle(Color.secondary)
                    Text(library.skillSource(skill)).textSelection(.enabled)
                }
                GridRow {
                    Text("分类").foregroundStyle(Color.secondary)
                    Text(library.displayName(for:.category(skill.origin,skill.category)))
                }
            }
            if skill.origin != .mine {
                Text("已在本机找到技能文件。能否在当前会话中调用，取决于对应工具的启用状态。")
                    .font(.callout).foregroundStyle(Color.secondary)
            }
            if skill.installations.count > 1 {
                ForEach(skill.installations) { location in
                    HStack(spacing:6) {
                        Button {NSWorkspace.shared.activateFileViewerSelecting([location.file])} label: {
                            HStack(spacing:10) {
                                InterfaceIcon(name:"folder",size:18)
                                VStack(alignment:.leading,spacing:4) {
                                    Text(verbatim:location.title).fontWeight(.medium)
                                    Text(verbatim:(location.path.path as NSString).abbreviatingWithTildeInPath)
                                        .font(.callout).foregroundStyle(Color.secondary)
                                        .multilineTextAlignment(.leading).fixedSize(horizontal:false,vertical:true)
                                }.frame(maxWidth:.infinity,alignment:.leading)
                            }
                        }.buttonStyle(DetailCardButton()).help(location.path.path)
                        Button {library.copy(location.path.path,message:"路径已复制")} label: {
                            InterfaceIcon(name:"copy",size:17)
                        }.buttonStyle(SettingsButtonStyle(iconOnly:true)).help("复制路径").accessibilityLabel("复制 \(location.title) 路径")
                    }
                }
            } else {
                primaryFolder
            }
            ViewThatFits(in:.horizontal) {
                HStack(spacing:9) { fileActions }
                VStack(alignment:.leading,spacing:9) { fileActions }
            }
            .buttonStyle(SettingsButtonStyle())
            if expanded && !skill.original.isEmpty {
                Text(verbatim:skill.original)
                    .frame(maxWidth:.infinity,alignment:.leading).font(.callout)
                    .lineSpacing(4).textSelection(.enabled).padding(.top,4)
            }
        }
    }

    private var primaryFolder: some View {
        Button {skill.reveal()} label: {
            HStack(spacing:11) {
                InterfaceIcon(name:"folder-open",size:22)
                VStack(alignment:.leading,spacing:4) {
                    Text("在访达中显示").font(.body.weight(.medium))
                    Text(verbatim:(skill.displayPath.path as NSString).abbreviatingWithTildeInPath)
                        .lineLimit(2).truncationMode(.middle).font(.callout).foregroundStyle(Color.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength:0)
                Image(systemName:"arrow.up.right").font(.caption.weight(.semibold)).foregroundStyle(Color.secondary)
            }
            .frame(maxWidth:.infinity,alignment:.leading)
        }
        .buttonStyle(DetailCardButton()).help(skill.displayPath.path)
    }

    @ViewBuilder private var fileActions: some View {
        Button {library.panel = .original(skill)} label: {
            Label(skill.singleFile == nil ? "查看 SKILL.md" : "查看原文",kubai:"file-text")
        }
        if skill.installations.count < 2 {
            Button {library.copy(skill.displayPath.path,message:"路径已复制")} label: {
                Label("复制路径",kubai:"copy")
            }
        }
        if !skill.original.isEmpty {
            Button(expanded ? "收起说明" : "原始说明",systemImage:expanded ? "chevron.up" : "chevron.down") {
                expanded.toggle()
            }
        }
    }
}

struct OriginalText:View {
    let skill:Skill
    @Environment(\.dismiss) private var dismiss
    @State private var bodyText="正在读取…"
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Label(skill.name,kubai:"file-text").font(.headline)
                Spacer()
                Text("\(skill.file.lastPathComponent) · 只读").foregroundStyle(Color.secondary)
            }
            ScrollView {
                Text(verbatim:bodyText).frame(maxWidth:.infinity,alignment:.leading).font(.system(.callout,design:.monospaced)).textSelection(.enabled).padding(14)
            }.background(.background,in:RoundedRectangle(cornerRadius:9))
            HStack {
                Button("在访达中显示"){skill.reveal()}
                Spacer()
                Button("完成"){dismiss()}.keyboardShortcut(.defaultAction).buttonStyle(PrimaryButton())
            }
        }.padding(22).frame(width:706,height:510)
        .task {
            let url=skill.file
            bodyText = await Task.detached {
                do {
                    let h=try FileHandle(forReadingFrom:url)
                    defer {try? h.close()}
                    let limit=200_000
                    let data=try h.read(upToCount:limit+1) ?? Data()
                    return String(decoding:data.prefix(limit),as:UTF8.self)+(data.count>limit ? "\n\n… 文件较大，仅显示前 200 KB。":"")
                } catch {return "无法读取文件。"+error.localizedDescription}
            }.value
        }
    }
}
struct AnnotationEditor:View {
    let item:Skill
    let library:Library
    @Environment(\.dismiss) private var dismiss
    @State private var edit:Annotation
    init(item:Skill,library:Library){
        self.item=item;self.library=library
        _edit=State(initialValue:library.annotations[item.id] ?? Annotation())
    }
    var body:some View {
        VStack(alignment:.leading,spacing:13) {
            Text("编辑中文资料").font(.title2.bold())
            Text(item.name).font(.callout.monospaced()).foregroundStyle(Color.secondary)
            Form {
                TextField("中文名称",text:$edit.title,prompt:Text(item.guide.title))
                Picker("技能分类",selection:$edit.category){
                    Text("自动").tag("")
                    ForEach(library.categoryChoices(for:item.origin),id:\.self) { name in
                        Text(verbatim:library.displayName(for:.category(item.origin,name))).tag(name)
                    }
                }
                TextField("第一条用法",text:$edit.example,prompt:Text(item.guide.example),axis:.vertical).lineLimit(3...6)
                    .foregroundStyle(Color.libraryBlack)
                TextField("我的备注",text:$edit.note,prompt:Text("例如常用场景、关键词或使用心得"),axis:.vertical).lineLimit(3...6)
                    .foregroundStyle(Color.libraryBlack)
            }
            Text("修改随设置备份。留空采用默认内容，不会更改技能目录。").font(.callout).foregroundStyle(Color.secondary)
            HStack {
                Button("恢复默认"){edit=Annotation()}
                Spacer()
                Button("取消"){dismiss()}.keyboardShortcut(.cancelAction)
                Button("保存"){
                    edit.title=edit.title.trimmingCharacters(in:.whitespacesAndNewlines)
                    library.change(item,edit:edit);dismiss()
                }.keyboardShortcut(.defaultAction).buttonStyle(PrimaryButton())
            }
        }.padding(24).frame(width:530)
    }
}
