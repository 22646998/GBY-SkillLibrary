import SwiftUI
import AppKit

extension Color {
    // The project uses #091D34 for black, including primary text and active controls.
    static let libraryBlack = Color(.sRGB,red:9/255,green:29/255,blue:52/255)
    static let libraryPane = Color(white:0.97)
    static let toolbarFill = Color(.sRGB,red:241/255,green:243/255,blue:246/255)
}

extension View {
    func libraryAppearance() -> some View {
        foregroundStyle(Color.libraryBlack).tint(Color.libraryBlack)
    }
}

@main
struct GBYApp: App {
    @State private var library = Library()
    @State private var searchRequest = 0

    init() {
        NSApplication.shared.appearance = NSAppearance(named:.aqua)
    }

    var body: some Scene {
        Window("GBY技能库",id:"library") {
            LibraryWindow(library:library,searchRequest:searchRequest)
                .disabled(library.updates.phase == .restarting)
                .frame(minWidth:LibraryWindow.minimumWidth,minHeight:530)
                .background(LibraryLaunchPosition())
                .onAppear { library.start(showPrompts:CommandLine.arguments.contains("--show-prompts")) }
        }
        .defaultSize(width:1180,height:756)
        .windowResizability(.contentMinSize)
        .commands {
            SidebarCommands()
            CommandGroup(after:.appInfo) {
                UpdateSettingsButton(library:library,check:true)
            }
            CommandGroup(after:.newItem) {
                Button("新建提示词") {library.beginPrompt()}
                    .keyboardShortcut("n").disabled(!library.canBeginPrompt)
                Button("新建提示词分类…") {library.panel = .editCategory(nil)}
                    .disabled(library.panel != nil || library.needsSetup)
            }
            CommandMenu("技能") {
                let showingPrompt = library.isPromptMode || library.newPromptDraft != nil
                Button("搜索") { searchRequest += 1 }.keyboardShortcut("f").disabled(library.panel != nil)
                Button("重新扫描技能"){library.refreshSkills()}.keyboardShortcut("r")
                    .disabled(library.refreshingSkills)
                SyncSettingsButton(library:library) {Text("同步详情")}
                    .keyboardShortcut("r",modifiers:[.shift,.command])
                Divider()
                Button(showingPrompt ? "复制提示词" : "复制用法") {
                    if let item=library.currentPrompt {library.copy(item.text,message:"提示词已复制")}
                    else if let item=library.active {library.copy(item.exampleToCopy,message:"用法已复制")}
                }.keyboardShortcut("c",modifiers:[.shift,.command]).disabled(library.active==nil && library.currentPrompt==nil)
                Button("新增用法…") {
                    if let item=library.active {library.panel = .prompt(item, nil)}
                }.keyboardShortcut("n",modifiers:[.shift,.command]).disabled(library.active==nil || library.panel != nil)
                Button("收藏或取消收藏") {
                    if let item=library.active {library.toggle(item)}
                }.keyboardShortcut("d").disabled(library.active==nil)
                Button(showingPrompt ? "编辑提示词" : "编辑中文资料…") {
                    if let item=library.currentPrompt {library.beginPrompt(item)}
                    else if let item=library.active {library.panel = .edit(item)}
                }.keyboardShortcut("e").disabled(!library.canBeginPrompt || (library.active==nil && library.currentPrompt==nil))
                Button("在访达中显示"){library.active?.reveal()}.keyboardShortcut("f",modifiers:[.shift,.command]).disabled(library.active==nil)
            }
        }
        Settings { Preferences(library:library).disabled(library.needsSetup) }
            .windowStyle(.hiddenTitleBar)
        MenuBarExtra {
            StatusMenu(library:library).disabled(library.needsSetup || library.updates.phase == .restarting)
        } label: {
            if let mark = LibraryBrand.menuMark {
                Image(nsImage:mark).renderingMode(.original).accessibilityLabel("GBY技能库")
            } else {
                Text("G").foregroundStyle(.white).accessibilityLabel("GBY技能库")
            }
        }.menuBarExtraStyle(.window)
    }
}

struct LibraryBrand: View {
    // Render the menu bar glyph in white independently of the blue in-app logo.
    static let menuMark: NSImage? = { @MainActor in
        guard let url = Bundle.main.url(forResource:"G",withExtension:"png"),
              let mark = NSImage(contentsOf:url) else {return nil}
        let renderer = ImageRenderer(content:Image(nsImage:mark)
            .renderingMode(.template).resizable().frame(width:16,height:16).foregroundStyle(.white))
        renderer.scale = 2
        return renderer.nsImage
    }()

    private static let image = Bundle.main.url(forResource:"LibraryBrand",withExtension:"svg")
        .flatMap { NSImage(contentsOf:$0) }
    var body: some View {
        if let image = Self.image {
            Image(nsImage:image).renderingMode(.original).accessibilityLabel("GBY技能库")
        } else {
            Text("GBY技能库").font(.headline)
        }
    }
}

// Resolve the window and button bounds at click time, including in popovers and sheets.
struct MenuWindowAnchor: NSViewRepresentable {
    @MainActor final class Reference {
        weak var view:NSView?
        var window:NSWindow? {view?.window}
    }
    let reference: Reference
    func makeNSView(context:Context) -> NSView {
        let view = NSView()
        reference.view = view
        return view
    }
    func updateNSView(_ view:NSView,context:Context) {reference.view = view}
}

private struct UpdateSettingsButton: View {
    let library: Library
    let check: Bool
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button(check ? "检查更新…" : "有新版本") {
            library.preferencePage = .general
            openSettings()
            if check {Task {await library.updates.check()}}
        }
        .disabled(library.needsSetup || library.editingModelSettings || library.updates.installing)
    }
}

private struct SyncSettingsButton<Label:View>: View {
    let library: Library
    var beforeOpen: () -> Void = {}
    @ViewBuilder let label: () -> Label
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button {
            beforeOpen()
            library.preferencePage = .sync
            openSettings()
        } label: {
            label()
        }
        .disabled(library.needsSetup)
    }
}

struct StatusMenu: View {
    let library: Library
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @State private var host = MenuWindowAnchor.Reference()
    @State private var hovered: Scope?

    private func open(_ scope: Scope? = nil) {
        host.window?.orderOut(nil)
        if let scope {library.openOverviewScope(scope)}
        openWindow(id:"library")
        NSApp.activate(ignoringOtherApps:true)
    }

    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            Button { open() } label: {
                HStack(spacing:7) {
                    LibraryBrand()
                    Image(systemName:"arrow.up.right").font(.caption.weight(.medium)).foregroundStyle(Color.secondary)
                }
                .frame(height:30).contentShape(Rectangle())
            }
            .accessibilityLabel("打开 GBY技能库").help("打开 GBY技能库")
            .padding(.leading,10).padding(.top,6).padding(.bottom,11)
            let shortcuts = library.quickScopes
            ForEach(shortcuts,id:\.self) { scope in
                let selected = library.scope == scope
                let count = library.count(in:scope)
                if scope == shortcuts.dropFirst(3).first {
                    Text("来源").font(.caption.weight(.semibold)).foregroundStyle(Color.secondary)
                        .padding(.leading,11).padding(.top,12).padding(.bottom,6)
                        .accessibilityAddTraits(.isHeader)
                }
                Button {open(scope)} label: {
                    HStack {
                        SidebarRowLabel(title:library.displayName(for:scope),icon:library.sidebarIcon(for:scope),selected:selected)
                        Spacer(minLength:6)
                        Text("\(count)").font(.caption.weight(.semibold)).monospacedDigit()
                            .foregroundStyle(selected ? Color.libraryBlack.opacity(0.73) : Color.secondary)
                    }
                    .padding(.horizontal,13).frame(height:37)
                    .background { SidebarRowBackground(selected:selected,hovered:hovered == scope) }
                    .contentShape(Rectangle())
                }
                .environment(\.interfaceIconHover, hovered == scope)
                .padding(.vertical,1)
                .accessibilityLabel(Text(verbatim:library.displayName(for:scope)))
                .accessibilityValue("\(count)")
                .accessibilityAddTraits(selected ? .isSelected : [])
                .disabled(library.writingPrompt || library.panel != nil)
                .onHover { inside in
                    if inside {hovered = scope} else if hovered == scope {hovered = nil}
                }
            }
            Divider().padding(.horizontal,9).padding(.vertical,10)
            SyncSettingsButton(library:library,beforeOpen:{
                host.window?.orderOut(nil)
                NSApp.activate(ignoringOtherApps:true)
            }) {
                HStack(spacing:10) {
                    InterfaceIcon(name:"sync",size:21)
                    VStack(alignment:.leading,spacing:2) {
                        Text(library.lastStatus).font(.system(size:12,weight:.medium))
                        if let date = library.lastScan {
                            Text("上次检查 \(date.formatted(date:.omitted,time:.standard))")
                                .font(.caption.monospacedDigit()).foregroundStyle(Color.secondary)
                        }
                    }
                    Spacer()
                    Image(systemName:"chevron.right").font(.caption.weight(.medium)).foregroundStyle(Color.secondary)
                }
                .padding(.horizontal,10).frame(height:41).contentShape(Rectangle())
            }.iconHoverRegion().disabled(library.panel != nil).help("同步详情").accessibilityLabel("同步详情")
            HStack(spacing:10) {
                Button {
                    host.window?.orderOut(nil)
                    NSApp.activate(ignoringOtherApps:true)
                    openSettings()
                } label: {
                    HStack(spacing:6) {
                        ToolbarLineIcon(symbol:.settings,size:18,color:.libraryBlack)
                        Text("设置")
                    }
                        .frame(maxWidth:.infinity).contentShape(Rectangle())
                }
                Button { NSApp.terminate(nil) } label: {
                    HStack(spacing:6) {InterfaceIcon(name:"power",size:18);Text("退出")}
                        .frame(maxWidth:.infinity).contentShape(Rectangle())
                }
                .keyboardShortcut("q").help("退出 GBY技能库  ⌘Q")
            }
            .buttonStyle(SettingsButtonStyle()).padding(.horizontal,6).padding(.top,12).padding(.bottom,5)
        }
        .buttonStyle(.plain)
        .padding(11).frame(width:280)
        .background(Color.libraryPane.ignoresSafeArea())
        .background(MenuWindowAnchor(reference:host))
        .libraryAppearance()
        .onDisappear {hovered=nil}
    }
}
enum DetailLayout {
    static let margin: CGFloat = 26
    static let maxWidth: CGFloat = 780
    static let minPaneWidth: CGFloat = 390
}

private struct DetailScrollEdge: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        // Straddle the toolbar edge without moving the scroll view or its first row.
        let overlap: CGFloat = 18
        let height = overlap + 22
        let fade = LinearGradient(colors:[.clear, .black.opacity(0.1), .black.opacity(0.5),
                                          .black.opacity(0.9), .black], startPoint:.top, endPoint:.bottom)
        content
            .padding(.top,overlap)
            .overlay(alignment:.top) {
                if !reduceTransparency {
                    Rectangle().fill(.ultraThinMaterial)
                        .frame(height:height)
                        .mask(fade.scaleEffect(y:-1))
                        .padding(.trailing,CompactScroller.width)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .mask {
                HStack(spacing:0) {
                    VStack(spacing:0) {
                        fade.frame(height:height)
                        Color.black
                    }
                    // Preserve the native scroller at the right edge.
                    Color.black.frame(width:CompactScroller.width)
                }
            }
            .padding(.top,-overlap)
    }
}

private struct RefreshNotice: View {
    let library: Library
    static let width: CGFloat = 100

    var body: some View {
        Group {
            if let notice = library.refreshNotice {
                HStack(spacing:5) {
                    Image(systemName:notice.symbol)
                        .foregroundStyle(notice.symbol == "checkmark.circle.fill" ? Color.green :
                            (notice.symbol == "exclamationmark.triangle.fill" ? Color.orange : .secondary))
                    Text(verbatim:notice.message)
                }
                .font(.system(size:12))
                .foregroundStyle(Color.libraryBlack.opacity(0.7))
                .lineLimit(1)
                .minimumScaleFactor(0.86)
                .accessibilityElement(children:.combine)
                .help(notice.message)
            } else {
                Color.clear.frame(height:1).accessibilityHidden(true)
            }
        }
        .frame(width:Self.width,alignment:.leading)
        .allowsHitTesting(false)
    }
}

private struct DetailActions: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let library: Library
    var body: some View {
        HStack(spacing:0) {
            if let item = library.active {
                LibraryMenuButton(actions:{library.skillActions(item)}) {
                    Label("更多",kubai:"circle-ellipsis",size:20)
                }
                    .frame(width:36,height:36).iconHoverRegion()
            }
            Button {library.refreshSkills()} label: {
                InterfaceIcon(name:"rotate-cw",size:20)
                    .rotationEffect(.degrees(Double(library.refreshSequence) * 360))
                    .animation(reduceMotion ? nil : .easeOut(duration:0.5),value:library.refreshSequence)
                    .frame(width:36,height:36).contentShape(Rectangle())
            }
            .iconHoverRegion()
            .accessibilityLabel(library.refreshingSkills ? "正在刷新技能" : "刷新技能")
            .help("刷新技能  ⌘R").disabled(library.refreshingSkills)
        }
        .buttonStyle(.plain)
        .labelStyle(ToolLabel())
        .font(.system(size:16,weight:.medium))
        .foregroundStyle(Color.libraryBlack)
        .controlSize(.large)
        .fixedSize()
        .padding(.horizontal,1)
        .frame(height:36)
        .background(Color.toolbarFill,in:Capsule())
    }

    private struct ToolLabel: LabelStyle {
        func makeBody(configuration:Configuration) -> some View {
            configuration.icon.frame(width:36,height:36).contentShape(Circle())
        }
    }
}

private struct DetailSearch: View {
    let library: Library
    let searchRequest: Int
    @State private var focusRequest = 0
    @State private var editing = false

    var body: some View {
        HStack(spacing:5) {
            InterfaceIcon(name:"search",size:18).allowsHitTesting(false)
            SearchInput(library:library,searchRequest:searchRequest + focusRequest,editing:$editing)
                .frame(maxWidth:.infinity)
            if !library.query.isEmpty {
                Button {
                    library.query = ""
                    focusRequest += 1
                } label: {
                    Image(systemName:"xmark.circle.fill")
                        .font(.system(size:14)).foregroundStyle(.secondary)
                        .frame(width:20,height:24).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("清除搜索")
            }
        }
        .padding(.horizontal,11)
        .frame(height:36)
        .background {
            Capsule().fill(Color.toolbarFill).onTapGesture { focusRequest += 1 }
        }
        .overlay {
            Capsule().strokeBorder(editing ? Color.teal.opacity(0.52) : Color.libraryBlack.opacity(0.11),lineWidth:1)
                .allowsHitTesting(false)
        }
        .iconHoverRegion()
    }
}

// The capsule owns the magnifier and clear button. A plain, intrinsic-height editor
// keeps both placeholder and marked text centred without AppKit's search decorations.
private struct SearchInput: NSViewRepresentable {
    let library: Library
    let searchRequest: Int
    @Binding var editing: Bool

    final class Coordinator: NSObject, NSTextFieldDelegate {
        let library: Library
        var request: Int
        var clickMonitor: Any?

        init(_ search: SearchInput) {
            library = search.library
            request = search.searchRequest
        }

        func controlTextDidChange(_ notification: Notification) {
            if let field = notification.object as? NSTextField { library.query = field.stringValue }
        }

        func control(_ control:NSControl,textView:NSTextView,doCommandBy command:Selector) -> Bool {
            guard command == #selector(NSResponder.cancelOperation(_:)), !textView.hasMarkedText() else {return false}
            if library.query.isEmpty {control.window?.makeFirstResponder(nil)}
            else {library.query = ""}
            return true
        }
    }

    // AppKit shares the field editor between controls in a window.
    private final class SearchCell: NSTextFieldCell {
        private var savedColors: (NSColor, [NSAttributedString.Key:Any])?

        override func setUpFieldEditorAttributes(_ textObj:NSText) -> NSText {
            let text = super.setUpFieldEditorAttributes(textObj)
            if let editor = text as? NSTextView {
                if savedColors == nil { savedColors = (editor.insertionPointColor, editor.selectedTextAttributes) }
                let ink = NSColor(Color.libraryBlack)
                editor.insertionPointColor = ink
                editor.selectedTextAttributes[.backgroundColor] = ink.withAlphaComponent(0.15)
            }
            return text
        }

        override func endEditing(_ textObj:NSText) {
            if let editor = textObj as? NSTextView, let savedColors {
                (editor.insertionPointColor, editor.selectedTextAttributes) = savedColors
            }
            savedColors = nil
            super.endEditing(textObj)
        }
    }

    private final class Field: NSTextField {
        var focusChanged: ((Bool) -> Void)?

        override class var cellClass: AnyClass? {
            get { SearchCell.self }
            set { super.cellClass = newValue }
        }

        override func becomeFirstResponder() -> Bool {
            let accepted = super.becomeFirstResponder()
            if accepted {focusChanged?(true)}
            return accepted
        }

        override func textDidEndEditing(_ notification:Notification) {
            super.textDidEndEditing(notification)
            focusChanged?(false)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context:Context) -> NSTextField {
        let field = Field()
        field.focusChanged = { [binding = $editing] active in
            DispatchQueue.main.async { binding.wrappedValue = active }
        }
        field.setAccessibilitySubrole(.searchField)
        field.usesSingleLineMode = true
        field.isEditable = true
        field.isSelectable = true
        field.isBezeled = false
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize:13)
        field.textColor = NSColor(Color.libraryBlack)
        field.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        field.delegate = context.coordinator
        // Blank areas in SwiftUI don't claim first responder. Pass the click
        // through so buttons and other fields still work on the first click.
        context.coordinator.clickMonitor = NSEvent.addLocalMonitorForEvents(matching:.leftMouseDown) { [weak field] event in
            guard let field, let window = field.window, event.window === window,
                  let editor = field.currentEditor(), window.firstResponder === editor,
                  !field.bounds.contains(field.convert(event.locationInWindow,from:nil)) else { return event }
            window.makeFirstResponder(nil)
            return event
        }
        return field
    }

    func sizeThatFits(_ proposal:ProposedViewSize,nsView:NSTextField,context:Context) -> CGSize? {
        proposal.width.map { CGSize(width:$0,height:nsView.intrinsicContentSize.height) }
    }

    static func dismantleNSView(_ field:NSTextField,coordinator:Coordinator) {
        if let monitor = coordinator.clickMonitor { NSEvent.removeMonitor(monitor) }
    }

    func updateNSView(_ field:NSTextField,context:Context) {
        let prompt = library.isPromptMode ? "搜索标题、描述、正文或分类" : "搜索全部技能"
        if field.placeholderString != prompt {
            field.placeholderString = prompt
            field.setAccessibilityLabel(prompt)
        }
        if field.stringValue != library.query { field.stringValue = library.query }
        if context.coordinator.request != searchRequest {
            context.coordinator.request = searchRequest
            if field.currentEditor() == nil { field.window?.makeFirstResponder(field) }
            field.selectText(nil)
        }
    }
}

struct LibraryWindow: View {
    // Reserve both dividers as well as the three columns when resizing.
    static let minimumWidth = Directory.paneWidth + LibraryColumn.paneWidth + DetailLayout.minPaneWidth + 2

    @State private var detailWidth = DetailLayout.minPaneWidth
    @State private var columns = NavigationSplitViewVisibility.automatic
    @State private var skillDrag = SkillDrag()
    @Bindable var library: Library
    let searchRequest: Int
    var body: some View {
        NavigationSplitView(columnVisibility:$columns) {
            Directory(library:library)
                .frame(width:Directory.paneWidth)
                .navigationSplitViewColumnWidth(Directory.paneWidth)
                .background { Color.libraryPane.ignoresSafeArea() }
                .toolbar(removing:.sidebarToggle)
                .toolbar {
                    if columns != .doubleColumn {
                        sidebarItem
                    }
                }
        } content: {
            ZStack {
                // Preserve the card list's scroll position when cancelling a draft.
                LibraryColumn(library:library)
                    .opacity(library.visibleDraft == nil ? 1 : 0)
                    .disabled(library.visibleDraft != nil)
                    .accessibilityHidden(library.visibleDraft != nil)
                    .allowsHitTesting(library.visibleDraft == nil)
                if let draft = library.visibleDraft {
                    LibraryPromptEditor(library:library,draft:draft)
                        .id(draft.item.id)
                }
            }
            .frame(width:LibraryColumn.paneWidth)
            .navigationSplitViewColumnWidth(LibraryColumn.paneWidth)
            .toolbar {
                if columns == .doubleColumn {
                    sidebarItem
                }
                if #available(macOS 26, *) {
                    brandItem.sharedBackgroundVisibility(.hidden)
                    ToolbarSpacer(.flexible,placement:.primaryAction)
                } else {
                    brandItem
                }
                if library.visibleDraft == nil {
                    if #available(macOS 26, *) {
                        newPromptItem.sharedBackgroundVisibility(.hidden)
                    } else {
                        newPromptItem
                    }
                }
            }
        } detail: {
            ZStack {
                if let draft = library.newPromptDraft {
                    NewPromptPreview(draft:draft,library:library)
                        .id(draft.initial.id)
                } else if let entry = library.currentPrompt {
                    PromptContent(item:entry,library:library).id(entry.id)
                } else if let skill = library.active {
                    Usage(skill:skill,library:library).id(skill.id)
                } else {
                    LibraryOverview(library:library)
                }
            }
            .frame(minWidth:DetailLayout.minPaneWidth,maxWidth:.infinity,maxHeight:.infinity)
            .modifier(DetailScrollEdge())
            .background { Color.white.ignoresSafeArea() }
            .onGeometryChange(for:CGFloat.self) { $0.size.width } action: { detailWidth = $0 }
            .navigationTitle("GBY技能库")
            .toolbar {
                if #available(macOS 26,*) {
                    // Give AppKit fresh items when switching from a centered layout to
                    // compact margins so the old widths can't keep search in overflow.
                    if detailWidth > DetailLayout.maxWidth + 2 * DetailLayout.margin {
                        alignedControls(margin:(detailWidth - DetailLayout.maxWidth) / 2)
                    } else {
                        alignedControls(margin:DetailLayout.margin)
                    }
                } else {
                    ToolbarItem(placement:.primaryAction) {
                        HStack(spacing:12) {
                            DetailActions(library:library)
                            RefreshNotice(library:library)
                        }
                    }
                    ToolbarItem {
                        DetailSearch(library:library,searchRequest:searchRequest)
                            .frame(width:searchWidth,height:36)
                    }
                }
            }
        }
        .toolbar(removing:.title)
        .toolbarBackgroundVisibility(.hidden,for:.windowToolbar)
        .overlay { FixedDividers() }
        .overlay { SkillDragLayer(drag:skillDrag).allowsHitTesting(false).accessibilityHidden(true) }
        .environment(skillDrag)
        .overlay(alignment:.bottom) {
            if let review = library.recognition.review, review.running {
                HStack(spacing:10) {
                    ProgressView().controlSize(.small)
                    Text(verbatim:review.summary).monospacedDigit()
                    Button("停止识别") {library.cancelReview()}
                }
                .font(.callout.weight(.medium)).padding(.horizontal,16).padding(.vertical,9)
                .background(.regularMaterial,in:Capsule()).padding(.bottom,22)
            } else if let feedback=library.feedback {
                Label(feedback.message,systemImage:feedback.symbol)
                    .font(.callout.weight(.medium)).padding(.horizontal,16).padding(.vertical,9)
                    .background(.regularMaterial,in:Capsule()).shadow(color:.black.opacity(0.08),radius:8)
                    .padding(.bottom,22).allowsHitTesting(false)
            }
        }
        .sheet(isPresented:$library.needsSetup) {
            WelcomeView(library:library)
                .libraryAppearance().interactiveDismissDisabled()
        }
        .sheet(item:$library.panel) { panel in
            Group {
                switch panel {
                case .edit(let row): AnnotationEditor(item:row,library:library)
                case .original(let row): OriginalText(skill:row)
                case .deleteSkill(let row): SkillRemovalSheet(skill:row,library:library)
                case .prompt(let row,let existing): PromptEditor(skill:row,existing:existing,library:library)
                case .editCategory(let value): PromptCategoryEditor(library:library,existing:value)
                case .rename(let scope): SidebarRenameEditor(library:library,scope:scope)
                case .newSkillCategory(let origin):
                    SidebarRenameEditor(library:library,scope:.source(origin),creating:true)
                }
            }
            .libraryAppearance()
        }
        .modifier(PromptAlerts(library:library))
        .alert("删除分类？",isPresented:Binding(get:{library.deletingSkillCategory != nil},
                set:{if !$0 {library.deletingSkillCategory = nil}}),presenting:library.deletingSkillCategory) { target in
            Button("取消",role:.cancel) {}
            Button("删除分类",role:.destructive) {library.removeSkillCategory(target)}
        } message: { target in
            let total = library.count(in:target)
            let name = library.displayName(for:target)
            if total > 0, case .category(let origin,_) = target {
                Text("「\(name)」中的 \(total) 个技能将移到「\(library.displayName(for:.source(origin)))」下的「未分类」。技能文件会保留在原处。")
            } else {
                Text("「\(name)」是空分类，删除后不会影响任何技能。")
            }
        }
        .modifier(ReviewConfirmation(library:library,plan:$library.pendingReview))
        .libraryAppearance()
    }

    private var searchWidth: CGFloat {
        // Reserve the same space for actions while a search temporarily has no matches.
        let actionsWidth: CGFloat = library.isPromptMode ? 38 : 74
        let reserved = actionsWidth + 12 + RefreshNotice.width + 18
        return min(325,max(120,detailWidth - 2 * DetailLayout.margin - reserved))
    }

    @ToolbarContentBuilder private var sidebarItem: some ToolbarContent {
        if #available(macOS 26,*) {
            sidebarControl.sharedBackgroundVisibility(.hidden)
        } else {
            sidebarControl
        }
    }

    private var sidebarControl: some ToolbarContent {
        ToolbarItem(placement:columns == .doubleColumn ? .navigation : .primaryAction) {
            Button {
                columns = columns == .doubleColumn ? .all : .doubleColumn
            } label: {
                ToolbarLineIcon(symbol:.sidebar,size:21,color:.libraryBlack)
                    .frame(width:36,height:36)
                    .background(Color.toolbarFill,in:Circle()).contentShape(Circle())
            }
            .buttonStyle(.plain).iconHoverRegion()
            .accessibilityLabel("切换侧边栏").help("切换侧边栏  ⌃⌘S")
        }
    }

    @available(macOS 26,*)
    @ToolbarContentBuilder private func alignedControls(margin:CGFloat) -> some ToolbarContent {
        // The native toolbar supplies the outermost 4 pt on either side.
        let toolbarInset = margin - 4
        ToolbarItem(placement:.primaryAction) {
            HStack(spacing:12) {
                DetailActions(library:library)
                RefreshNotice(library:library)
            }
            .padding(.leading,toolbarInset)
        }.sharedBackgroundVisibility(.hidden)
        ToolbarSpacer(.flexible,placement:.primaryAction)
        ToolbarItem(placement:.primaryAction) {
            DetailSearch(library:library,searchRequest:searchRequest)
                .frame(width:searchWidth,height:36)
                .padding(.trailing,toolbarInset)
        }.sharedBackgroundVisibility(.hidden)
    }

    private var brandItem: some ToolbarContent {
        ToolbarItem(placement:.navigation) {
            LibraryBrand()
                .fixedSize()
                .padding(.leading,14)
                .padding(.top,5)
                .allowsHitTesting(false)
        }
    }

    private var newPromptItem: some ToolbarContent {
        ToolbarItem(placement:.primaryAction) {
            let paused = library.promptDraft?.isPaused == true
            Button {
                if paused {library.promptDraft?.isPaused = false}
                else {library.beginPrompt()}
            } label: {
                Label {
                    Text(paused ? "继续编辑" : "新建提示词")
                } icon: {
                    ToolbarLineIcon(symbol:paused ? .pencil : .filePlus,size:17,color:.white)
                }
            }
                .labelStyle(.titleAndIcon)
                .buttonStyle(PrimaryButton.smallLabel)
                .controlSize(.large)
                .fixedSize()
                .padding(.trailing,16)
                .disabled(library.panel != nil)
                .help(paused ? "继续编辑提示词" : "新建提示词  ⌘N")
        }
    }
}

// Keep the native sidebar and window resizing. Only
// intercept the two divider grips; other controls receive normal hit tests.
private struct FixedDividers: NSViewRepresentable {
    final class Shield: NSView {
        private weak var split: NSSplitView?

        private func findSplit(_ view:NSView) -> NSSplitView? {
            if let s = view as? NSSplitView, s.isVertical, s.arrangedSubviews.count == 3 { return s }
            for child in view.subviews {
                if let s = findSplit(child) {return s}
            }
            return nil
        }

        private var grips: [NSRect] {
            if split?.window == nil, let content = window?.contentView {split = findSplit(content)}
            guard let split else {return []}
            return split.arrangedSubviews.dropLast().compactMap { pane in
                guard !split.isSubviewCollapsed(pane),pane.frame.width > 0 else {return nil}
                let edge = convert(pane.bounds,from:pane).maxX
                return NSRect(x:edge-4,y:0,width:8+split.dividerThickness,height:bounds.height)
            }
        }

        override func hitTest(_ point:NSPoint) -> NSView? {
            let local = convert(point,from:superview)
            return grips.contains { $0.contains(local) } ? self : nil
        }
        override func resetCursorRects() {
            for grip in grips {addCursorRect(grip,cursor:.arrow)}
        }
        override var mouseDownCanMoveWindow: Bool {false}
        override func mouseDown(with event:NSEvent) {}
        override func mouseDragged(with event:NSEvent) {}
        override func mouseUp(with event:NSEvent) {}
    }
    func makeNSView(context:Context) -> Shield {Shield()}
    func updateNSView(_ view:Shield,context:Context) {}
}

struct SidebarRowBackground: View {
    let selected: Bool
    var hovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius:10)
        Group {
            if selected {
                shape.fill(.white)
                    .shadow(color:.black.opacity(0.04),radius:1,y:1)
                    .overlay(shape.strokeBorder(.black.opacity(0.08)))
            } else if hovered {
                shape.fill(Color.libraryBlack.opacity(0.04))
            }
        }
        .frame(height:37)
        .allowsHitTesting(false)
    }
}

struct Directory:View {
    static let paneWidth: CGFloat = 260
    @Bindable var library:Library
    var body:some View {
        VStack(spacing:0) {
            SidebarTree(library:library)
            Divider().padding(.horizontal,14)
            HStack {
                SyncSettingsButton(library:library) {
                    HStack(spacing:7) {
                        InterfaceIcon(name:library.messages.isEmpty ? (library.autoCopy ? "circle-check":"pause") : "triangle-alert",
                                      size:17,color:library.messages.isEmpty ? (library.autoCopy ? .green : .gray) : .orange)
                        Text(library.lastStatus).font(.callout).lineLimit(1)
                    }
                }.buttonStyle(.plain).iconHoverRegion().help("查看同步详情")
                Spacer()
                if library.updates.availableVersion != nil {
                    UpdateSettingsButton(library:library,check:false)
                        .buttonStyle(.plain).font(.callout).foregroundStyle(.blue)
                }
                SettingsLink {ToolbarLineIcon(symbol:.settings,size:19,color:.libraryBlack)}
                    .buttonStyle(.plain).iconHoverRegion().accessibilityLabel("设置").help("设置")
            }.padding(.horizontal,16).padding(.vertical,16)
        }
    }
}
// A split view can host the two scroll views in different AppKit view trees.
// Convert the actual grab point instead of assuming sidebar or toolbar widths.
private struct DragSpace: NSViewRepresentable {
    let attach: (NSView) -> Void
    final class Anchor:NSView {
        override var isFlipped:Bool {true}
        override func hitTest(_ point:NSPoint) -> NSView? {nil}
    }
    func makeNSView(context:Context) -> Anchor {Anchor()}
    func updateNSView(_ view:Anchor,context:Context) {attach(view)}
}

@MainActor @Observable private final class SkillDrag {
    struct Preview {
        let skill:Skill
        let grab:CGPoint
        let size:CGSize
        var point:CGPoint
    }
    @ObservationIgnored weak var grid:NSView?
    @ObservationIgnored weak var sidebar:NSView?
    @ObservationIgnored weak var layer:NSView?
    var frames:[Scope:CGRect] = [:]
    var viewport = CGRect.zero
    var preview:Preview?
    private(set) var sidebarPoint:CGPoint?

    private func convert(_ point:CGPoint,to view:NSView?) -> CGPoint? {
        guard let grid, let view, let window = grid.window, window == view.window,
              !view.isHiddenOrHasHiddenAncestor else {return nil}
        return view.convert(point,from:grid)
    }

    func move(to point:CGPoint) {
        guard let position = convert(point,to:layer) else {return}
        preview?.point = position
        let local = convert(point,to:sidebar).flatMap { p in
            sidebar?.visibleRect.contains(p) == true ? p : nil
        }
        if sidebarPoint != local {sidebarPoint = local}
    }

    var hoveredRow:Scope? {
        guard let point = sidebarPoint else {return nil}
        let content = CGPoint(x:point.x,y:point.y + viewport.minY)
        return frames.first(where:{$0.value.contains(content)})?.key
    }

    var target:Scope? {
        guard let scope = hoveredRow, let preview, scope.accepts(preview.skill) else {return nil}
        return scope
    }

    func clear() {
        preview = nil
        sidebarPoint = nil
    }
}

private struct SkillDragLayer:View {
    let drag:SkillDrag
    var body:some View {
        ZStack(alignment:.topLeading) {
            DragSpace {drag.layer = $0}
            if let preview = drag.preview {
                if drag.sidebarPoint != nil {
                    // Leave the destination label and count visible under the pointer.
                    HStack(spacing:6) {
                        SkillIcon(skill:preview.skill,size:24)
                        Text(verbatim:preview.skill.guide.title).lineLimit(1).font(.callout.weight(.medium))
                    }
                    .padding(.horizontal,10).frame(height:34)
                    .background(.white,in:RoundedRectangle(cornerRadius:10))
                    .shadow(color:Color.libraryBlack.opacity(0.14),radius:7,y:2)
                    .offset(x:preview.point.x + 10,y:preview.point.y + 12)
                } else {
                    SkillCard(skill:preview.skill).frame(width:preview.size.width,height:preview.size.height)
                        .background(.white,in:RoundedRectangle(cornerRadius:15,style:.continuous))
                        .shadow(color:Color.libraryBlack.opacity(0.16),radius:8,y:3)
                        .opacity(0.9)
                        .offset(x:preview.point.x - preview.grab.x,y:preview.point.y - preview.grab.y)
                }
            }
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
        .transaction {$0.animation = nil}
    }
}

// Keep all visible rows in one stack. A nested outline can leave a detached
// highlight behind when an earlier disclosure shifts the selected source row.
struct SidebarTree: View {
    let library: Library
    @Environment(SkillDrag.self) private var skillDrag
    @State private var expanded: Set<Scope> = [.source(.mine)]
    @State private var hovered: Scope?
    private var frames:[Scope:CGRect] {skillDrag.frames}
    private var viewport:CGRect {skillDrag.viewport}
    @State private var cancelled = false
    @GestureState private var drag: Drag?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pixelLength) private var pixel
    @FocusState private var focused: Bool
    private let rowHeight: CGFloat = 40
    private var leadingInset: CGFloat { 10 * pixel }

    private struct Drag {
        let scope: Scope
        let point: CGPoint
    }

    private struct Insertion {
        let target: Scope
        let after: Bool
        let y: CGFloat
    }

    private var rows: [Scope] {
        Scope.sidebarRows(expanded:expanded,personal:library.subcategories[.mine] ?? [],
                          sources:library.sourceScopes,shelf:library.shelf,
                          order:library.sidebarOrder)
    }

    var body: some View {
        let visible = rows
        let firstSource = library.sourceScopes.first
        let insertion = drag.flatMap { destination(for:$0,in:visible) }
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment:.leading,spacing:0) {
                    ForEach(visible,id:\.self) { scope in
                        if scope == firstSource {
                            Text("来源").font(.caption.weight(.semibold)).foregroundStyle(Color.secondary)
                                .padding(.leading,4 + leadingInset).padding(.top,14).padding(.bottom,5)
                                .accessibilityAddTraits(.isHeader)
                        }
                        row(scope)
                            .opacity(!cancelled && drag?.scope == scope ? 0.4 : 1)
                            .onGeometryChange(for:CGRect.self) { $0.frame(in:.named("directoryRows")) }
                                action: { skillDrag.frames[scope] = $0 }
                            .highPriorityGesture(reorder(scope),isEnabled:scope.canReorder)
                            .id(scope)
                    }
                }
                .padding(.horizontal,12).padding(.vertical,6)
                .coordinateSpace(name:"directoryRows")
                .overlay(alignment:.topLeading) {
                    if let insertion {
                        Capsule().fill(Color.libraryBlack).frame(height:2)
                            .padding(.leading,insertion.target.parent == nil ? 12 : 40 + leadingInset)
                            .padding(.trailing,12).offset(y:insertion.y - 1)
                            .allowsHitTesting(false)
                    }
                }
            }
            .coordinateSpace(name:"directoryViewport")
            .background {DragSpace {skillDrag.sidebar = $0}}
            .onScrollGeometryChange(for:CGRect.self) { geometry in
                // Drag locations start below the title bar. AppKit also counts its inset in the scroll view.
                CGRect(origin:CGPoint(x:0,y:geometry.contentOffset.y + geometry.contentInsets.top),
                       size:geometry.containerSize)
            } action: { _,rect in skillDrag.viewport = rect }
            .overlay(alignment:.topLeading) {
                if let drag, !cancelled {
                    SidebarRowLabel(title:library.displayName(for:drag.scope),
                                    icon:library.sidebarIcon(for:drag.scope),selected:true)
                    .padding(.horizontal,12).frame(height:32)
                    .background(.regularMaterial,in:RoundedRectangle(cornerRadius:9))
                    .shadow(color:.black.opacity(0.15),radius:5,y:2)
                    .offset(x:(drag.scope.parent == nil ? 30 : 42) + leadingInset,y:drag.point.y - 16)
                    .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .clipped()
            .task(id:scrollDirection) { await scrollWhileDragging(proxy) }
            .task(id:expandTarget) {
                guard let source = expandTarget else {return}
                do {try await Task.sleep(for:.milliseconds(430))} catch {return}
                guard expandTarget == source else {return}
                expand(source)
            }
            .onChange(of:library.revealCategory) { _,target in
                guard let target, let parent = target.parent else {return}
                expand(parent)
                library.revealCategory = nil
                Task { @MainActor in
                    await Task.yield()
                    proxy.scrollTo(target)
                }
            }
            .onChange(of:drag?.scope) { _,scope in
                if scope != nil { focused = true } else { cancelled = false }
            }
            .focusable().focusEffectDisabled().focused($focused)
            .onExitCommand {
                if drag != nil {cancelled = true}
            }
            .onMoveCommand { move($0) }
            .onChange(of:library.scope,initial:true) { old, new in
                guard let new else {return}
                if let parent = new.parent {expand(parent)}
                if new.isBranch && old?.parent != new {expand(new)}
                proxy.scrollTo(new)
            }
        }
    }

    private func reorder(_ scope:Scope) -> some Gesture {
        DragGesture(minimumDistance:5,coordinateSpace:.named("directoryViewport"))
            .updating($drag) { value,state,_ in
                state = Drag(scope:scope,point:value.location)
            }
            .onEnded { value in
                let visible = rows
                let end = Drag(scope:scope,point:value.location)
                guard let insertion = destination(for:end,in:visible) else {return}
                withAnimation(reduceMotion ? nil : .easeInOut(duration:0.16)) {
                    library.reorderSidebar(scope,relativeTo:insertion.target,after:insertion.after,in:visible)
                }
            }
    }

    // An expanded source and all of its children form a single drop target.
    private func destination(for drag:Drag,in visible:[Scope]) -> Insertion? {
        guard !cancelled, CGRect(origin:.zero,size:viewport.size).contains(drag.point),
              let start = frames[drag.scope] else {return nil}
        let y = drag.point.y + viewport.minY
        let siblings = visible.filter { $0.canReorder && $0.parent == drag.scope.parent }
        for target in siblings where target != drag.scope {
            guard let head = frames[target] else {continue}
            let last = visible.last { $0.parent == target } ?? target
            let bottom = frames[last]?.maxY ?? head.maxY
            guard y >= head.minY - 5, y <= bottom + 5 else {continue}
            let after = abs(y - head.midY) < 6 ? head.midY > start.midY : y > head.midY
            return Insertion(target:target,after:after,y:after ? bottom : head.minY)
        }
        return nil
    }

    private var expandTarget:Scope? {
        guard let row = skillDrag.hoveredRow, case .source(let origin) = row,
              !expanded.contains(row), origin == skillDrag.preview?.skill.origin else {return nil}
        return row
    }

    private var scrollDirection: Int {
        guard let point = drag?.point ?? skillDrag.sidebarPoint, !cancelled,
              CGRect(origin:.zero,size:viewport.size).contains(point) else {return 0}
        if point.y < 26 {return -1}
        if point.y > viewport.height - 26 {return 1}
        return 0
    }

    private func scrollWhileDragging(_ proxy:ScrollViewProxy) async {
        let direction = scrollDirection
        guard direction != 0 else {return}
        while !Task.isCancelled {
            do {try await Task.sleep(for:.milliseconds(180))} catch {return}
            let next = direction > 0
                ? rows.first { (frames[$0]?.maxY ?? 0) > viewport.maxY + 1 }
                : rows.last { (frames[$0]?.minY ?? 0) < viewport.minY - 1 }
            guard let next else {return}
            proxy.scrollTo(next,anchor:direction > 0 ? .bottom : .top)
        }
    }

    private func expand(_ scope: Scope) {
        // The prompt shelf is independent of the mutually exclusive skill sources.
        if scope.isBranch && scope != .promptShelf {
            expanded = expanded.contains(.promptShelf) ? [scope, .promptShelf] : [scope]
        } else {
            expanded.insert(scope)
        }
    }

    private func toggle(_ scope: Scope) {
        focused = true
        if expanded.remove(scope) != nil {
            if library.scope?.parent == scope {library.browse(scope)}
        } else {
            expand(scope)
            // An arrow may close the source containing the selected category.
            if let parent = library.scope?.parent, !expanded.contains(parent) {
                library.browse(parent)
            }
        }
    }

    private func select(_ scope: Scope) {
        focused = true
        if scope.isBranch {
            if library.scope == scope {toggle(scope)}
            else {expand(scope)}
        }
        library.browse(scope)
    }

    private func move(_ direction: MoveCommandDirection) {
        let visible = rows
        guard let scope = library.scope, let i = visible.firstIndex(of:scope) else {
            if let first = visible.first {library.browse(first)}
            return
        }
        switch direction {
        case .up where i > 0: library.browse(visible[i-1])
        case .down where i+1 < visible.count: library.browse(visible[i+1])
        case .left:
            if expanded.contains(scope) {toggle(scope)}
            else if let parent = scope.parent {library.browse(parent)}
        case .right where scope.isBranch:
            if !expanded.contains(scope) {toggle(scope)}
            else if i+1 < visible.count && visible[i+1].parent == scope {library.browse(visible[i+1])}
        default: break
        }
    }

    private func row(_ scope: Scope) -> some View {
        let selected = library.scope == scope
        let targeted = skillDrag.target == scope || expandTarget == scope
        let isHovered = hovered == scope && skillDrag.sidebarPoint == nil
        let opened = expanded.contains(scope)
        let label = library.displayName(for:scope)
        let total = library.count(in:scope)
        let showCount = if case .softwareSection = scope { true } else { total > 0 }
        let muted: Color = selected ? .libraryBlack.opacity(0.73) : .secondary
        return HStack(spacing:0) {
            if scope.isBranch {
                Button {toggle(scope)} label: {
                    Image(systemName:"chevron.right").font(.system(size:10,weight:.bold))
                        .rotationEffect(.degrees(opened ? 90 : 0))
                        .animation(.easeOut(duration:0.13),value:opened)
                        .frame(width:18,height:rowHeight)
                        .padding(.leading,leadingInset).contentShape(Rectangle())
                }.foregroundStyle(muted)
                    .accessibilityLabel((opened ? "收起" : "展开") + label)
            }
            Button {select(scope)} label: {
                HStack(spacing:0) {
                    SidebarRowLabel(title:label,icon:library.sidebarIcon(for:scope),selected:selected || targeted,hovered:isHovered)
                    Spacer(minLength:0)
                }
                .padding(.leading,scope.isBranch ? 0 : (scope.parent == nil ? 18 : 30) + leadingInset)
                .frame(minHeight:rowHeight).contentShape(Rectangle())
            }
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityValue("\(total)")
            .help(label)
            if showCount {
                Button {select(scope)} label: {
                    Text("\(total)").font(.caption.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(muted).padding(.leading,5)
                        .padding(.trailing,12).frame(height:rowHeight).contentShape(Rectangle())
                }
                .focusable(false).accessibilityHidden(true)
            }
        }
        .buttonStyle(.plain)
        .padding(.trailing,showCount ? 0 : 12)
        .contentShape(Rectangle())
        .environment(\.interfaceIconHover, targeted || isHovered)
        .background { SidebarRowBackground(selected:selected || targeted,hovered:isHovered) }
        .overlay {
            if targeted {
                RoundedRectangle(cornerRadius:10,style:.continuous)
                    .strokeBorder(Color.libraryBlack,lineWidth:2 * pixel)
                    .frame(height:37).allowsHitTesting(false)
            }
        }
        .onHover { inside in
            if inside { hovered = scope }
            else if hovered == scope { hovered = nil }
        }
        .onDisappear {
            if hovered == scope { hovered = nil }
            skillDrag.frames[scope] = nil
        }
        .libraryContextMenu { library.directoryActions(scope) }

    }
}

extension View {
    // Attach to the content so the anchor finds this pane's enclosing scroll view.
    func compactVerticalScroller() -> some View {
        background { CompactScroller().frame(width:0,height:0).allowsHitTesting(false) }
    }
}

// SwiftUI's controlSize affects the content's controls but not the enclosing NSScroller.
private struct CompactScroller: NSViewRepresentable {
    static let width = NSScroller.scrollerWidth(for:.small,scrollerStyle:.legacy)

    @Environment(\.colorSchemeContrast) private var contrast

    final class Anchor: NSView {
        var opacity: CGFloat = 1

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil { configureScroller() }
        }

        func configureScroller() {
            guard let scroll = enclosingScrollView, let scroller = scroll.verticalScroller else {return}
            if scroller.controlSize != .small {
                scroller.controlSize = .small
                scroll.tile()
            }
            if scroller.alphaValue != opacity { scroller.alphaValue = opacity }
        }
    }

    func makeNSView(context:Context) -> Anchor { Anchor() }
    func updateNSView(_ view:Anchor,context:Context) {
        view.opacity = contrast == .increased ? 1 : 0.48
        view.configureScroller()
    }
}

struct LibraryColumn: View {
    static let paneWidth: CGFloat = 470 + CompactScroller.width
    static let inset: CGFloat = 20

    @Bindable var library: Library
    @AppStorage("promptWaterfall") private var promptWaterfall = false
    @State private var promptNavigation = WaterfallNavigation<UUID>()
    @FocusState private var focused: Bool
    @State private var needsScroller = false
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let prompts = library.isPromptMode
        let loadFailed = prompts && library.shelf.loadFailed
        let emptySearch = !loadFailed && library.isSearching &&
            (prompts ? library.promptResults.isEmpty : library.filtered.isEmpty)
        let muted = Color(white:contrast == .increased ? 0.38 : 0.59)
        let title = library.displayName(for:library.scope ?? .all)
        let resultsTitle = prompts ? "搜索结果" : "全部技能 · 搜索结果"
        let contentWidth = Self.paneWidth - (needsScroller && !emptySearch ? CompactScroller.width : 0)
        VStack(alignment:.leading,spacing:0) {
            HStack(alignment:.firstTextBaseline) {
                Text(library.isSearching ? resultsTitle : title)
                    .font(.title3.weight(emptySearch ? .regular : .semibold)).lineLimit(1)
                    .foregroundStyle(emptySearch ? muted : Color.libraryBlack)
                Spacer(minLength:6)
                Text(prompts ? "\(library.promptResults.count) 条" : "\(library.filtered.count) 项")
                    .font(.callout).foregroundStyle(emptySearch ? muted : Color.secondary).monospacedDigit()
                if prompts {
                    Picker("提示词视图",selection:$promptWaterfall) {
                        Image(systemName:"list.bullet").tag(false).accessibilityLabel("列表").help("列表")
                        Image(systemName:"square.grid.2x2").tag(true).accessibilityLabel("双列瀑布流").help("双列瀑布流")
                    }
                    .labelsHidden().pickerStyle(.segmented).fixedSize()
                }
            }
            .padding(.horizontal,Self.inset).frame(width:contentWidth)
            .padding(.top,14).padding(.bottom,4)

            if loadFailed {
                ContentUnavailableView {
                    Label("无法读取提示词",systemImage:"exclamationmark.triangle")
                } description: {Text("请检查本机提示词目录。为保护原有内容，已暂停写入。")}
                actions: {Button("在访达中显示"){NSWorkspace.shared.open(library.shelf.folder)}}
            } else if emptySearch {
                EmptySearchView { library.query = "" }
                    .foregroundStyle(muted)
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            } else if prompts {
                PromptList(library:library,focus:$focused,contentWidth:contentWidth,
                           waterfall:promptWaterfall ? promptNavigation : nil)
                    .id(promptWaterfall)
                    .id(library.scope)
            } else if library.filtered.isEmpty {
                EmptySkillsView(library:library)
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            } else {
                let reorder: ((String,String,Bool) -> Void)? = library.canReorderSkills ? { id,target,after in
                    library.reorderSkill(id,relativeTo:target,after:after)
                } : nil
                LibraryCards(items:library.filtered,selection:$library.selection,columns:2,focus:$focused,
                             contentWidth:contentWidth,reorder:reorder,dragSkill:{$0},moveToCategory:library.moveSkill) { item in
                    SkillCard(skill:item)
                        .help(item.guide.title+" · "+item.name)
                } accessory: { item in
                    FavoriteStar(skill:item,starred:library.favorites.contains(item.id)) {
                        library.toggle(item)
                    }
                } menu: { item in
                    library.skillActions(item)
                }
                .id(library.scope)
            }
        }
        .frame(width:Self.paneWidth,alignment:.leading)
        .frame(maxHeight:.infinity,alignment:.top)
        .background { (emptySearch ? Color.white : Color.libraryPane).ignoresSafeArea() }
        // The pane stays fixed. Only a scrollable list needs room for a track.
        .onScrollGeometryChange(for:Bool.self) { geometry in
            geometry.contentSize.height + geometry.contentInsets.top + geometry.contentInsets.bottom
                > geometry.containerSize.height
        } action: { _, scrollable in
            needsScroller = scrollable
        }
        // Keep one focus target when switching between the two card layouts.
        .focusable().focusEffectDisabled().focused($focused)
        .onMoveCommand { direction in
            if library.isPromptMode && promptWaterfall {
                library.selectedPrompt = promptNavigation.next(direction,from:library.selectedPrompt,
                                                               first:library.promptResults.first?.id)
            } else if library.isPromptMode {
                move(direction,items:library.promptResults,selection:$library.selectedPrompt,columns:1)
            } else {
                move(direction,items:library.filtered,selection:$library.selection,columns:2)
            }
        }
    }

    private func move<Item: Identifiable>(_ direction: MoveCommandDirection,items:[Item],
                                          selection:Binding<Item.ID?>,columns:Int) {
        guard let index = items.firstIndex(where:{$0.id == selection.wrappedValue}) else {
            selection.wrappedValue = items.first?.id
            return
        }
        let next: Int
        switch direction {
        case .up: next = index - columns
        case .down: next = index + columns
        case .left where index % columns > 0: next = index - 1
        case .right where index % columns < columns - 1: next = index + 1
        default: return
        }
        if items.indices.contains(next) {selection.wrappedValue = items[next].id}
    }
}

private struct EmptySearchView: View {
    let clear: () -> Void
    @State private var hovering = false

    var body: some View {
        VStack(spacing:14) {
            LayeredIcon(name:CardArtwork.cards.isEmpty ? "bot" : "robot",size:112,
                        folder:CardArtwork.cards.isEmpty ? "Kubai" : "Thiings")
                .grayscale(1).opacity(0.38)
            Text("没有匹配的结果").font(.system(size:15,weight:.regular))
            Button(action:clear) {
                Text("清除搜索").font(.system(size:13,weight:.regular))
                    .padding(.horizontal,16).frame(height:30)
                    .overlay(Capsule().strokeBorder(.foreground.opacity(hovering ? 0.75 : 0.32)))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
        }
        .padding(.bottom,44)
    }
}

struct LibraryCards<Item: Identifiable, Card: View, Accessory: View>: View {
    let items: [Item]
    @Binding var selection: Item.ID?
    let columns: Int
    let focus: FocusState<Bool>.Binding
    let contentWidth: CGFloat
    var waterfall: WaterfallNavigation<Item.ID>? = nil
    var reorder: ((Item.ID,Item.ID,Bool) -> Void)? = nil
    var dragSkill: ((Item) -> Skill)? = nil
    var moveToCategory: ((Item.ID,Scope) -> Void)? = nil
    @Environment(SkillDrag.self) private var skillDrag
    @ViewBuilder let card: (Item) -> Card
    @ViewBuilder let accessory: (Item) -> Accessory
    let menu: @MainActor (Item) -> [LibraryAction]
    @State private var hovered: Item.ID?
    @State private var presented = false
    @Namespace private var hoverRing
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var frames: [Item.ID:CGRect] = [:]
    @State private var viewport = CGRect.zero
    @GestureState private var tracking = false
    @State private var scrolling = ScrollPosition()
    @State private var drag: CardDrag?
    @State private var cancelled = false

    private struct CardDrag {
        let id: Item.ID
        var point: CGPoint
    }

    private var sortable: Bool {reorder != nil && items.count > 1}

    @ViewBuilder private func grid<Content:View>(@ViewBuilder content:() -> Content) -> some View {
        if waterfall != nil {
            TwoColumnWaterfall(width:contentWidth - 2 * LibraryColumn.inset) {content()}
        } else {
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:10),count:columns),spacing:10) {content()}
        }
    }

    var body: some View {
        let enabled = dragSkill != nil
        let measureCards = enabled || waterfall != nil
        let width = contentWidth
        ScrollViewReader { reader in
            ScrollView {
                grid {
                    ForEach(Array(items.enumerated()),id:\.element.id) { index,item in
                        let selected = selection == item.id
                        let highlighted = drag == nil && hovered == item.id
                        Button {
                            focus.wrappedValue = true
                            selection = selected ? nil : item.id
                        } label: {
                            card(item).modifier(LibraryCardSurface(selected:selected,highlighted:highlighted,
                                                                   hoverRing:hoverRing))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .overlay(alignment:.topTrailing) { accessory(item) }
                        .libraryContextMenu { menu(item) }
                        .opacity(!cancelled && drag?.id == item.id ? 0.32 : 1)
                        .modifier(CardPop(index:index,presented:presented,threshold:waterfall == nil ? 0.5 : 0.12))
                        .onGeometryChange(for:CGRect.self) { geometry in
                            measureCards ? geometry.frame(in:.named("cardContent")) : .zero
                        } action: { rect in
                            if let waterfall {waterfall.frames[item.id] = rect.isEmpty ? nil : rect}
                            else {frames[item.id] = rect.isEmpty ? nil : rect}
                        }
                        .onDisappear {
                            waterfall?.frames[item.id] = nil
                            frames[item.id] = nil
                        }
                        .zIndex(highlighted ? 1 : 0)
                        .onHover { inside in
                            guard inside, hovered != item.id else {return}
                            let glide = Animation.spring(response:0.21,dampingFraction:0.78)
                            withAnimation(reduceMotion || hovered == nil ? nil : glide) { hovered = item.id }
                        }
                        .id(item.id)
                    }
                }
                .highPriorityGesture(cardGesture,isEnabled:enabled)
                // Keep the ring in motion across the gaps between neighbouring cards.
                .onHover { if !$0 { hovered = nil } }
                .onChange(of:items.isEmpty,initial:true) { _,empty in presented = !empty }
                // Let the viewport supply the trailing inset. SwiftUI still
                // proposes a regular scroller's width before AppKit tiles.
                .frame(width:contentWidth - 2 * LibraryColumn.inset)
                .padding(.leading,LibraryColumn.inset)
                .frame(maxWidth:.infinity,alignment:.leading)
                .padding(.vertical,12)
                .coordinateSpace(name:"cardContent")
                .compactVerticalScroller()
            }
            .modifier(CardScrollEdge(contentWidth:contentWidth))
            .scrollPosition($scrolling)
            .coordinateSpace(name:"cardViewport")
            .background {
                if enabled {DragSpace {skillDrag.grid = $0}}
            }
            .onScrollGeometryChange(for:CGRect.self) { scroll in
                guard enabled else {return .zero}
                return CGRect(x:0,y:scroll.contentOffset.y + scroll.contentInsets.top,
                              width:width,height:scroll.containerSize.height)
            } action: { _,rect in viewport=rect }
            .overlay(alignment:.topLeading) {
                if let drag, let drop = destination(drag,at:drag.point) {
                    Capsule().fill(Color.libraryBlack)
                        .frame(width:3,height:drop.frame.height - 12)
                        .position(x:drop.after ? drop.frame.maxX + 5 : drop.frame.minX - 5,
                                  y:drop.frame.midY - viewport.minY)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .clipped()
            .onChange(of:tracking) { _,active in
                if !active {endDrag()}
            }
            .onDisappear {if drag != nil {endDrag()}}
            .onExitCommand { if drag != nil { cancelled=true; skillDrag.clear() } }
            .task(id:scrollDirection) { await scrollDuringDrag() }
            .onChange(of:selection,initial:true) { _,id in
                if let id {reader.scrollTo(id)}
            }
        }
    }

    // Keep the gesture on the grid. The original cell may scroll out of the lazy grid.
    private func endDrag() {
        if drag != nil {skillDrag.clear()}
        drag = nil
        cancelled = false
    }

    private var cardGesture: some Gesture {
        DragGesture(minimumDistance:6,coordinateSpace:.named("cardViewport"))
            .updating($tracking) { _,active,_ in active=true }
            .onChanged { value in
                guard !cancelled else {return}
                if drag != nil {
                    drag?.point = value.location
                    skillDrag.move(to:value.location)
                    return
                }
                let start = CGPoint(x:value.startLocation.x,y:value.startLocation.y+viewport.minY)
                guard let (id,rect) = frames.first(where:{$0.value.contains(start)}),
                      let item = items.first(where:{$0.id == id}), let skill = dragSkill?(item) else {return}
                let grab = CGPoint(x:start.x-rect.minX,y:start.y-rect.minY)
                guard grab.x < rect.width-33 || grab.y > 33 else {return}
                focus.wrappedValue=true
                hovered=nil
                drag = CardDrag(id:id,point:value.location)
                skillDrag.preview = .init(skill:skill,grab:grab,size:rect.size,point:.zero)
                skillDrag.move(to:value.location)
            }
            .onEnded { value in
                defer {endDrag()}
                guard let drag, !cancelled else {return}
                skillDrag.move(to:value.location)
                if let target = skillDrag.target {
                    moveToCategory?(drag.id,target)
                    return
                }
                guard let drop = destination(drag,at:value.location) else {return}
                withAnimation(reduceMotion ? nil : .easeInOut(duration:0.18)) {
                    reorder?(drag.id,drop.id,drop.after)
                }
            }
    }

    private func destination(_ drag:CardDrag,at point:CGPoint) -> (id:Item.ID,after:Bool,frame:CGRect)? {
        guard !cancelled, sortable, CGRect(origin:.zero,size:viewport.size).contains(point),
              let from = items.firstIndex(where:{$0.id == drag.id}) else {return nil}
        let y = point.y + viewport.minY
        let last = items.count-1
        for (i,item) in items.enumerated() {
            guard let rect=frames[item.id], rect.intersects(viewport) else {continue}
            let after: Bool
            if i == 0 && y < rect.minY {after=false}
            else if i == last && (y > rect.maxY+5 || (y >= rect.minY-5 && point.x > rect.maxX)) {after=true}
            else {
                guard rect.insetBy(dx:-5,dy:-5).contains(CGPoint(x:point.x,y:y)) else {continue}
                // Dropping on the centre takes the target's slot. The edges place it before or after.
                after = abs(point.x-rect.midX) < rect.width*0.23 ? i > from : point.x > rect.midX
            }
            guard i != from, from != (after ? i+1 : i-1) else {return nil}
            return (item.id,after,rect)
        }
        return nil
    }

    private var scrollDirection: Int {
        guard let drag, !cancelled, sortable, CGRect(origin:.zero,size:viewport.size).contains(drag.point) else {return 0}
        if drag.point.y < 28 {return -1}
        return drag.point.y > viewport.height-28 ? 1 : 0
    }

    private func scrollDuringDrag() async {
        let direction=scrollDirection
        guard direction != 0 else {return}
        while !Task.isCancelled {
            do {try await Task.sleep(for:.milliseconds(40))} catch {return}
            scrolling.scrollTo(y:max(0,viewport.minY + CGFloat(direction)*16))
        }
    }
}

private struct RoundedStar: Shape {
    func path(in rect: CGRect) -> Path {
        let side = min(rect.width,rect.height)
        let points = (0..<10).map { index -> CGPoint in
            let angle = CGFloat(index) * .pi / 5
            let radius = side * (index.isMultiple(of:2) ? 0.54 : 0.28)
            return CGPoint(x:rect.midX + sin(angle) * radius,
                           y:rect.midY + side * 0.05 - cos(angle) * radius)
        }
        var path = Path()
        path.move(to:CGPoint(x:(points[9].x + points[0].x) / 2,y:(points[9].y + points[0].y) / 2))
        for index in points.indices {
            path.addArc(tangent1End:points[index],tangent2End:points[(index + 1) % points.count],
                        radius:side * (index.isMultiple(of:2) ? 0.095 : 0.055))
        }
        path.closeSubpath()
        return path
    }
}

private struct FavoriteStar: View {
    let skill: Skill
    let starred: Bool
    let toggle: () -> Void
    @State private var hovering = false
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let action = starred ? "取消收藏" : "收藏"
        let gray = Color(white:hovering || contrast == .increased ? 0.45 : 0.84)
        Button(action:toggle) {
            RoundedStar()
                .fill(starred ? Color(red:1,green:0.68,blue:0.05) : gray)
                .frame(width:17,height:17)
                .frame(width:30,height:30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(action)
        .accessibilityLabel("\(action)「\(skill.guide.title)」")
        .accessibilityIdentifier("favorite.\(skill.id)")
        .padding(3)
    }
}

struct SkillCard: View {
    let skill: Skill
    var body: some View {
        VStack(spacing:8) {
            SkillIcon(skill:skill,size:56)
            VStack(spacing:4) {
                Text(verbatim:skill.guide.title).font(.system(size:13.5,weight:.semibold)).lineLimit(1)
                Text(verbatim:skill.name).font(.callout).foregroundStyle(Color.secondary)
                    .lineLimit(1).truncationMode(.middle)
            }
        }
        .padding(.horizontal,12)
        .frame(maxWidth:.infinity,minHeight:126)
    }
}

struct IconMark:View {
    let skill:Skill
    let large:Bool
    var body:some View {
        SkillIcon(skill:skill,size:large ? 76 : 41)
            .frame(width:large ? 64 : 35, height:large ? 64 : 35)
    }
}
