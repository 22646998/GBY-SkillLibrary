import SwiftUI
import AppKit

struct LibraryAction: Identifiable {
    let id: String
    let title: String
    let icon: String
    let iconTint: Color?
    let divider: Bool
    let enabled: Bool
    let checked: Bool
    let run: @MainActor () -> Void

    init(_ title:String, _ icon:String, iconTint:Color? = nil, divider:Bool = false, enabled:Bool = true,
         checked:Bool = false, id:String? = nil,
         run:@escaping @MainActor () -> Void) {
        self.id = id ?? title
        self.checked = checked
        self.title = title
        self.icon = icon
        self.iconTint = iconTint ?? (icon == "trash" ? .red : nil)
        self.divider = divider
        self.enabled = enabled
        self.run = run
    }
}

/// Buttons and context clicks share the same panel and keyboard handling.
struct LibraryMenuButton<Content:View>: View {
    let actions: @MainActor () -> [LibraryAction]
    @ViewBuilder let label: () -> Content
    @State private var anchor = MenuWindowAnchor.Reference()

    var body: some View {
        Button {
            guard let view = anchor.view, let window = view.window else {return}
            let frame = window.convertToScreen(view.convert(view.bounds,to:nil))
            ActionPanel.present(actions(),in:window,at:NSPoint(x:frame.minX,y:frame.minY),anchor:frame,owner:anchor)
        } label: {label()}
        .background(MenuWindowAnchor(reference:anchor).allowsHitTesting(false))
        .onDisappear {ActionPanel.dismiss(for:anchor)}
    }
}

extension Library {
    func skillActions(_ skill:Skill) -> [LibraryAction] {
        var actions = [
            LibraryAction("复制用法","copy"){self.copy(skill.exampleToCopy,message:"用法已复制")},
            LibraryAction("新增用法…","circle-plus"){self.panel = .prompt(skill,nil)},
            LibraryAction("复制英文名","text-size"){self.copy(skill.name,message:"英文名已复制")},
            LibraryAction("复制路径","link"){self.copy(skill.displayPath.path,message:"路径已复制")},
            LibraryAction(favorites.contains(skill.id) ? "取消收藏":"收藏","star",divider:true){self.toggle(skill)},
            LibraryAction("编辑中文资料…","pencil"){self.panel = .edit(skill)},
            LibraryAction("重新识别…","brain",enabled:!recognition.processing) {
                self.pendingReview = self.reviewPlan(for:skill)
            },
            LibraryAction(skill.singleFile == nil ? "查看 SKILL.md":"查看原文","file-text",divider:true){self.panel = .original(skill)},
            LibraryAction("在访达中显示","folder-open"){skill.reveal()}
        ]
        if skill.origin == .mine {
            actions.append(LibraryAction("删除技能…","trash",iconTint:.red,divider:true) {
                guard self.panel == nil else {return}
                self.panel = .deleteSkill(skill)
            })
        }
        return actions
    }

    func directoryActions(_ scope:Scope) -> [LibraryAction] {
        var actions = [LibraryAction("改名…","pencil"){self.panel = .rename(scope)}]
        let create = LibraryAction("新建提示词","notebook-pen",divider:true,enabled:canBeginPrompt) {
            self.scope = scope
            self.beginPrompt()
        }
        if case .source(let origin) = scope {
            actions.insert(LibraryAction("新建分类…","folder") {
                self.panel = .newSkillCategory(origin)
            },at:0)
        } else if case .category = scope {
            actions.append(LibraryAction("删除分类…","trash",iconTint:.red,divider:true,enabled:canRemoveCategory(scope)) {
                self.deletingSkillCategory = scope
            })
        } else if scope == .promptShelf {
            actions.append(create)
            actions.append(LibraryAction("新建分类…","folder"){self.panel = .editCategory(nil)})
        } else if case .promptCategory(let id?) = scope,
                  let category = shelf.categories.first(where:{$0.id == id}) {
            actions.append(create)
            actions.append(LibraryAction("删除分类…","trash",iconTint:.red,divider:true,enabled:promptDraft == nil){
                self.deletingCategory = category
            })
        }
        return actions
    }
}

struct SkillRemovalSheet: View {
    let skill: Skill
    let library: Library
    @State private var plan: SkillRemoval?
    @State private var problem: String?
    @State private var removing = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            HStack(spacing:10) {
                InterfaceIcon(name:"trash",size:22,color:.red)
                Text("删除个人技能？")
            }.font(.title2.weight(.semibold))
            Text(verbatim:skill.guide.title).font(.headline).lineLimit(2)
            if let problem {
                Text(verbatim:problem).foregroundStyle(.red).textSelection(.enabled)
            } else if let plan {
                Text("技能将从库中移除。以下项目会移到废纸篓，文件夹内的所有内容也会一起移走。")
                ScrollView {
                    VStack(alignment:.leading,spacing:10) {
                        ForEach(plan.items) { item in
                            if item.id != plan.items.first?.id {Divider()}
                            VStack(alignment:.leading,spacing:4) {
                                Text("\(item.inLibrary && plan.synced ? "同步目录" : item.source) · \(item.kind.rawValue)")
                                    .font(.callout.weight(.medium))
                                Text(verbatim:(item.url.path as NSString).abbreviatingWithTildeInPath)
                                    .font(.callout).foregroundStyle(.secondary)
                                    .fixedSize(horizontal:false,vertical:true).textSelection(.enabled)
                            }
                        }
                    }.frame(maxWidth:.infinity,alignment:.leading).padding(12)
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight:190)
                .fixedSize(horizontal:false,vertical:true)
                .background(Color.libraryPane,in:RoundedRectangle(cornerRadius:12))
                if plan.synced {
                    Label("其他同步设备也会删除此技能。",systemImage:"exclamationmark.triangle.fill")
                        .foregroundStyle(.red).font(.callout.weight(.medium))
                }
                if skill.state == "同名不同内容" {
                    Text("同步目录里的同名版本内容不同，将保留并单独显示。").foregroundStyle(.secondary)
                }
            } else {
                ProgressView("正在检查文件位置…").controlSize(.small)
            }
            HStack {
                Spacer()
                Button(problem == nil ? "取消" : "关闭") {dismiss()}
                    .keyboardShortcut(.cancelAction).disabled(removing)
                if let plan, problem == nil {
                    Button(removing ? "正在移到废纸篓…" : "移到废纸篓",role:.destructive) {
                        removing = true
                        Task {
                            do {try await library.deleteSkill(skill,confirmed:plan)}
                            catch {problem = error.localizedDescription; removing = false}
                        }
                    }.buttonStyle(.borderedProminent).tint(.red).disabled(removing)
                }
            }.controlSize(.large)
        }
        .padding(24).frame(width:480)
        .interactiveDismissDisabled(removing)
        .task {
            do {plan = try await library.removalPlan(for:skill)}
            catch {problem = error.localizedDescription}
        }
    }
}

extension View {
    func libraryContextMenu(_ actions:@escaping @MainActor () -> [LibraryAction]) -> some View {
        overlay { ContextTarget(actions:actions) }
            .accessibilityActions {
                ForEach(actions()) { action in
                    Button(action.title) {action.run()}.disabled(!action.enabled)
                }
            }
    }
}

// Intercept only secondary clicks. Scrolling, drags, primary clicks and the
// favorite button continue to use the underlying SwiftUI hit targets.
private struct ContextTarget:NSViewRepresentable {
    let actions: @MainActor () -> [LibraryAction]
    final class Target:NSView {
        var actions: @MainActor () -> [LibraryAction] = {[]}
        override func hitTest(_ point:NSPoint) -> NSView? {
            guard let event = NSApp.currentEvent, event.type == .rightMouseDown ||
                    (event.type == .leftMouseDown && event.modifierFlags.contains(.control)) else {return nil}
            return super.hitTest(point)
        }
        override func rightMouseDown(with event:NSEvent) {
            guard let window else {return}
            ActionPanel.present(actions(),in:window,at:window.convertPoint(toScreen:event.locationInWindow))
        }
        override func mouseDown(with event:NSEvent) {rightMouseDown(with:event)}
        override func acceptsFirstMouse(for event:NSEvent?) -> Bool {true}
    }
    func makeNSView(context:Context) -> Target {Target()}
    func updateNSView(_ view:Target,context:Context) {view.actions = actions}
}

@MainActor @Observable private final class ActionSelection {
    var id:String?
    var scrollTarget:String?
}

private final class ActionPanel:NSPanel {
    // Allow the menu to draw a lighter shadow inside the transparent window.
    private static let shadowInset: CGFloat = 18
    private static weak var current:ActionPanel?
    private weak var owner:MenuWindowAnchor.Reference?
    private var outsideMonitor:Any?
    private let selection = ActionSelection()
    private var actions = [LibraryAction]()
    override var canBecomeKey: Bool {true}
    override var canBecomeMain: Bool {false}

    static func dismiss(for owner:MenuWindowAnchor.Reference) {
        if current?.owner === owner {current?.dismissMenu()}
    }

    static func present(_ actions:[LibraryAction],in window:NSWindow,at point:NSPoint,
                        anchor:NSRect? = nil,owner:MenuWindowAnchor.Reference? = nil) {
        current?.dismissMenu()
        guard !actions.isEmpty,
              let area = (NSScreen.screens.first { $0.frame.contains(point) } ?? window.screen)?.visibleFrame else {return}
        let panel = ActionPanel(contentRect:.zero,styleMask:.borderless,backing:.buffered,defer:false)
        current = panel
        panel.owner = owner
        panel.actions = actions
        panel.selection.id = actions.first(where: \.checked)?.id
        panel.selection.scrollTarget = panel.selection.id
        panel.title = "快捷操作"
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.acceptsMouseMovedEvents = true
        panel.animationBehavior = .none
        panel.appearance = window.effectiveAppearance
        let titleWidth = actions.map { ($0.title as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:13,weight:.medium)]).width }.max() ?? 0
        let width = min(360,max(190,anchor?.width ?? 0,ceil(titleWidth) + 92))
        let view = NSHostingView(rootView:ActionList(actions:actions,selection:panel.selection,width:width) { [weak panel] action in
            panel?.choose(action)
        }.padding(shadowInset))
        panel.contentView = view
        // Align to the button or the context click, excluding the shadow margins.
        let menu = NSRect(origin:.zero,size:view.fittingSize).insetBy(dx:shadowInset,dy:shadowInset)
        let x = min(max(anchor?.minX ?? point.x-4,area.minX+4),area.maxX-menu.width-4)
        var top = anchor.map { $0.minY-6 } ?? point.y+4
        if let anchor, top-menu.height < area.minY+4, anchor.maxY+6+menu.height <= area.maxY-4 {
            top = anchor.maxY + 6 + menu.height
        }
        let y = min(max(top-menu.height,area.minY+4),area.maxY-menu.height-4)
        let frame = NSRect(origin:NSPoint(x:x,y:y),size:menu.size)
        panel.setFrame(frame.insetBy(dx:-shadowInset,dy:-shadowInset),display:true)
        window.addChildWindow(panel,ordered:.above)
        // A click in an inactive window can present a panel without making it key.
        // In that case there will be no resignKey callback to close it.
        panel.outsideMonitor = NSEvent.addLocalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown,.keyDown]) { [weak panel] event in
            guard let panel, event.window !== panel else {return event}
            if event.type == .keyDown, event.window === panel.parent, panel.handleKey(event) {return nil}
            panel.dismissMenu(restoreFocus:false)
            return event
        }
        NotificationCenter.default.addObserver(panel,selector:#selector(closeWithParent),
                                                name:NSWindow.willCloseNotification,object:window)
        NotificationCenter.default.addObserver(panel,selector:#selector(closeWithParent),
                                                name:NSApplication.didResignActiveNotification,object:NSApp)
        panel.makeKeyAndOrderFront(nil)
    }

    private func choose(_ action:LibraryAction) {
        guard action.enabled else {return}
        dismissMenu()
        action.run()
    }

    @objc private func closeWithParent(_ notification:Notification) {
        dismissMenu(restoreFocus:false)
    }

    private func dismissMenu(restoreFocus:Bool = true) {
        if let outsideMonitor {
            NSEvent.removeMonitor(outsideMonitor)
            self.outsideMonitor = nil
        }
        NotificationCenter.default.removeObserver(self,name:NSWindow.willCloseNotification,object:parent)
        NotificationCenter.default.removeObserver(self,name:NSApplication.didResignActiveNotification,object:NSApp)
        if Self.current === self {Self.current = nil}
        guard let parent else {return}
        parent.removeChildWindow(self)
        orderOut(nil)
        if restoreFocus && NSApp.isActive && NSApp.keyWindow == nil {parent.makeKey()}
    }

    override func resignKey() {
        super.resignKey()
        if parent != nil {dismissMenu(restoreFocus:false)}
    }

    override func sendEvent(_ event:NSEvent) {
        if event.type == .leftMouseDown || event.type == .rightMouseDown,
           let bounds = contentView?.bounds,
           !bounds.insetBy(dx:Self.shadowInset,dy:Self.shadowInset).contains(event.locationInWindow) {
            dismissMenu()
            return
        }
        if event.type == .keyDown && handleKey(event) {return}
        super.sendEvent(event)
    }

    private func handleKey(_ event:NSEvent) -> Bool {
        guard event.modifierFlags.intersection([.command,.control,.option]).isEmpty else {return false}
        let active = actions.filter(\.enabled)
        let index = active.firstIndex { $0.id == selection.id }
        switch event.keyCode {
        case 53: dismissMenu()
        case 36,76,49: if let index {choose(active[index])}
        case 125,126:
            guard !active.isEmpty else {return true}
            let down = event.keyCode == 125
            let next = (index ?? (down ? -1 : 0)) + (down ? 1 : -1)
            selection.id = active[(next + active.count) % active.count].id
            selection.scrollTarget = selection.id
        default: return false
        }
        return true
    }
}

private struct ActionList: View {
    @Environment(\.pixelLength) private var pixel
    let actions:[LibraryAction]
    let selection:ActionSelection
    let width:CGFloat
    let choose:(LibraryAction) -> Void

    var body: some View {
        Group {
            if actions.count > 10 {
                ScrollViewReader { proxy in
                    ScrollView { rows }
                        .frame(height:350)
                        .onChange(of:selection.scrollTarget,initial:true) { _, id in
                            if let id {proxy.scrollTo(id)}
                        }
                }
            } else {
                rows
            }
        }
        .padding(7).frame(width:width)
        .background {
            let shape = RoundedRectangle(cornerRadius:15)
            shape.fill(Color.libraryPane)
                .shadow(color:Color.libraryBlack.opacity(0.10),radius:7,y:3)
                .overlay(shape.strokeBorder(Color.libraryBlack.opacity(0.08),lineWidth:pixel))
        }
        .libraryAppearance()
    }

    private var rows: some View {
        VStack(spacing:1) {
            ForEach(actions) { action in
                let active = selection.id == action.id
                if action.divider {Divider().padding(.horizontal,9).padding(.vertical,5)}
                Button {choose(action)} label: {
                    HStack(spacing:10) {
                        InterfaceIcon(name:action.icon,size:19,color:action.iconTint)
                            .environment(\.interfaceIconHover,active)
                        Text(verbatim:action.title)
                            .font(.system(size:13,weight:active ? .medium : .regular))
                            .lineLimit(1).truncationMode(.middle)
                            .foregroundStyle(action.icon == "trash" ? Color.red : Color.libraryBlack)
                        Spacer(minLength:4)
                        if action.checked {
                            Image(systemName:"checkmark").font(.system(size:12,weight:.semibold))
                                .accessibilityHidden(true)
                        }
                    }
                    .padding(.horizontal,10).frame(height:34)
                    .background { SidebarRowBackground(selected:active).scaleEffect(x:1,y:0.9) }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).disabled(!action.enabled)
                .accessibilityAddTraits(action.checked ? .isSelected : [])
                .id(action.id)
                .onHover { inside in
                    if inside && action.enabled {selection.id = action.id}
                    else if active {selection.id = nil}
                }
            }
        }
    }
}
