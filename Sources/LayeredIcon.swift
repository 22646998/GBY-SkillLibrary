import SwiftUI
import AppKit
import KubaiIcons

/// Store the icon mapping separately from editable skill titles and categories.
struct IconDirectory: Decodable {
    let sidebar: [String:String]
    let skills: [String:String]

    static let bundled: IconDirectory = {
        guard let url = Bundle.main.url(forResource:"index", withExtension:"json", subdirectory:"Kubai"),
              let data = try? Data(contentsOf:url),
              let index = try? JSONDecoder().decode(IconDirectory.self, from:data) else {
            return IconDirectory(sidebar:[:], skills:[:])
        }
        return index
    }()

    func icon(for scope: Scope) -> String {
        if case .software(let app) = scope {return app.icon}
        if case .promptCategory(let id) = scope {
            return sidebar[id == nil ? "未分类" : "提示词分类"] ?? "folder"
        }
        if scope.label == "摄影" { return "camera" }
        return sidebar[scope.label] ?? sidebar["其他"] ?? "folder-open"
    }
}

extension EnvironmentValues {
    // nil lets an independent icon track its own bounds.
    @Entry var interfaceIconHover: Bool? = nil
}

private struct IconHoverRegion: ViewModifier {
    @State private var inside = false

    func body(content:Content) -> some View {
        content.environment(\.interfaceIconHover, inside)
            .onHover { inside = $0 }
    }
}

extension View {
    func iconHoverRegion() -> some View { modifier(IconHoverRegion()) }
}

private extension Color {
    init(kubai rgb: UInt32) {
        self.init(.sRGB, red:Double(rgb >> 16)/255, green:Double((rgb >> 8) & 255)/255, blue:Double(rgb & 255)/255)
    }
}

struct ToolbarLineIcon: View {
    let symbol: KubaiLineName
    let size: CGFloat
    let color: Color
    @Environment(\.interfaceIconHover) private var active
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        KubaiLineIcon(symbol,isActive:enabled ? active : false,size:size,strokeWidth:1.5,
                      variant:.outline,color:color)
            .id(symbol)
    }
}

/// Controls and navigation use native motion. Skill artwork goes directly to LayeredIcon.
struct InterfaceIcon: View {
    let name: String
    let size: CGFloat
    var color: Color? = nil
    @Environment(\.interfaceIconHover) private var active
    @Environment(\.isEnabled) private var enabled

    private static let equivalents: [String:KubaiDuotoneName] = [
        "palette":.paintbrush, "brain":.bot, "languages":.bookOpen
    ]

    var body: some View {
        if let symbol = KubaiDuotoneName(rawValue:name) ?? Self.equivalents[name] {
            let tint = color ?? Color(kubai:KubaiMixed.rgb(symbol.rawValue))
            KubaiDuotoneIcon(symbol,isActive:enabled ? active : false,size:size,color:tint)
                .id(symbol)
        } else {
            // Older custom categories can use layered icons with no duotone equivalent.
            LayeredIcon(name:name,size:size * 1.15)
                .frame(width:size,height:size)
        }
    }
}

extension Label where Title == Text, Icon == InterfaceIcon {
    @MainActor init(_ title:String, kubai name:String, size:CGFloat = 16, color:Color? = nil) {
        self.init { Text(verbatim:title) } icon: { InterfaceIcon(name:name,size:size,color:color) }
    }
}

struct LayeredIcon: View {
    let name: String
    let size: CGFloat
    var selected = false
    var folder = "Kubai"
    var localImage: URL?

    // Cache native colour images. All SVG masks and filters are baked into the
    // transparent resources at export, so scrolling never starts a web view.
    private static let cache: NSCache<NSString,NSImage> = {
        let cache = NSCache<NSString,NSImage>()
        cache.countLimit = 256
        return cache
    }()
    private static func load(_ name: String, folder: String, localImage: URL?) -> NSImage? {
        let key = (localImage?.path ?? (folder + "/" + name)) as NSString
        if let image = cache.object(forKey:key) {return image}
        guard let url = localImage ?? Bundle.main.url(forResource:name, withExtension:"png", subdirectory:folder),
              let image = NSImage(contentsOf:url) else {return nil}
        image.isTemplate = false
        cache.setObject(image, forKey:key)
        return image
    }

    var body: some View {
        Group {
            if let image = Self.load(name,folder:folder,localImage:localImage)
                ?? (folder == "Thiings" ? Self.load("puzzle-piece",folder:folder,localImage:nil) : nil) {
                Image(nsImage:image)
                    .renderingMode(.original)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .shadow(color:selected ? .white.opacity(0.7) : .clear, radius:1)
            } else {
                Image(systemName:"square.stack.3d.up").foregroundStyle(Color.secondary)
            }
        }
        .frame(width:size,height:size)
        .accessibilityHidden(true)
    }
}

struct SkillIcon: View {
    let skill: Skill
    let size: CGFloat

    var body: some View {
        let art = skill.artwork
        if CardArtwork.cards.isEmpty {
            let image = art == .generic ? (IconDirectory.bundled.sidebar[skill.category] ?? "puzzle") : art.file
            LayeredIcon(name:image,size:size * 0.84).frame(width:size,height:size)
        } else {
            LayeredIcon(name:art.file,size:size * art.size / 56,folder:"Thiings",localImage:art.cachedURL)
                .frame(width:size,height:size)
        }
    }
}

struct SidebarRowLabel: View {
    let title: String
    let icon: String
    let selected: Bool
    var hovered = false

    var body: some View {
        HStack(spacing:10) {
            InterfaceIcon(name:icon,size:21)
                .frame(width:18,height:20)
            Text(verbatim:title)
                .font(.system(size:13,weight:selected ? .medium : .regular))
                .foregroundStyle(selected || hovered ? Color.libraryBlack : Color.secondary)
                .lineLimit(1)
        }
    }
}

struct SidebarRenameEditor: View {
    let library: Library
    let scope: Scope
    let creating: Bool
    @State private var name: String
    @State private var icon: String
    @State private var choosingIcon = false
    @State private var selection: TextSelection?
    @State private var issue = ""
    @FocusState private var editing: Bool
    @Environment(\.dismiss) private var dismiss

    init(library:Library,scope:Scope,creating:Bool = false) {
        self.library = library
        self.scope = scope
        self.creating = creating
        _name = State(initialValue:creating ? "" : library.displayName(for:scope))
        _icon = State(initialValue:creating ? "folder" : library.sidebarIcon(for:scope))
    }

    private var defaultIcon: String { creating ? "folder" : IconDirectory.bundled.icon(for:scope) }

    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            Text(creating ? "新建分类" : "改名").font(.title2.bold())
            if creating {
                Text("在「\(library.displayName(for:scope))」下创建二级分类。")
                    .font(.callout).foregroundStyle(.secondary)
            }
            HStack(spacing:12) {
                Button { choosingIcon = true } label: {
                    HStack(spacing:3) {
                        InterfaceIcon(name:icon,size:30)
                        Image(systemName:"chevron.down").font(.caption.weight(.medium)).foregroundStyle(Color.secondary)
                    }
                    .padding(.horizontal,7).padding(.vertical,3)
                    .background(.quaternary,in:RoundedRectangle(cornerRadius:10))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).iconHoverRegion().accessibilityLabel("更换图标").help("更换图标")
                .popover(isPresented:$choosingIcon,arrowEdge:.bottom) {
                    SidebarIconPicker(icon:$icon,defaultIcon:defaultIcon)
                        .libraryAppearance()
                }
                TextField("名称",text:$name,selection:$selection)
                    .textFieldStyle(.roundedBorder).controlSize(.large)
                    .focused($editing).accessibilityLabel("名称")
                    .onChange(of:name) { issue = "" }
            }
            if !issue.isEmpty { Text(issue).font(.callout).foregroundStyle(.red) }
            HStack {
                if !creating && library.sidebarPreferences[scope] != nil {
                    Button("恢复默认") {
                        name = library.defaultName(for:scope)
                        icon = defaultIcon
                        issue = ""
                    }
                }
                Spacer()
                Button("取消"){dismiss()}.keyboardShortcut(.cancelAction)
                Button(creating ? "创建" : "保存") {
                    do {
                        if creating, case .source(let origin) = scope {
                            try library.createSkillCategory(in:origin,name:name,icon:icon)
                        } else {
                            try library.renameSidebar(scope,name:name,icon:icon)
                        }
                        dismiss()
                    } catch { issue = error.localizedDescription }
                }
                .keyboardShortcut(.defaultAction).buttonStyle(PrimaryButton())
                .disabled(name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(22).frame(width:388)
        .onAppear {
            editing = true
            selection = TextSelection(range:name.startIndex..<name.endIndex)
        }
    }
}

private struct SidebarIconPicker: View {
    @Binding var icon: String
    let defaultIcon: String
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var category = ""
    @FocusState private var searching: Bool

    // Keep the skill matching catalogue independent of the sidebar picker.
    private static let catalog: IconCatalog = {
        let original = IconCatalog.bundled.options
        let byID = Dictionary(uniqueKeysWithValues: original.map { ($0.id,$0) })
        let animated = KubaiDuotoneName.allCases.map { icon in
            let id = icon.rawValue
            return byID[id] ?? IconOption(id:id,title:icon.tags.first ?? id,
                                          category:icon.category,keywords:id.replacingOccurrences(of:"-",with:" "))
        }
        return IconCatalog(animated + original.filter { KubaiDuotoneName(rawValue:$0.id) == nil })
    }()

    private func choose(_ id: String) {
        icon = id
        dismiss()
    }

    var body: some View {
        let catalog = Self.catalog
        let choices = catalog.matches(query,category:category)
        let colors = KubaiMixed.grid(choices.map(\.id),columns:8)
        VStack(spacing:12) {
            HStack {
                Text("更换图标").font(.headline)
                Text("\(choices.count) 枚").font(.callout).foregroundStyle(Color.secondary).monospacedDigit()
                Spacer()
                Button("默认图标") { choose(defaultIcon) }
            }
            HStack(spacing:10) {
                HStack(spacing:6) {
                    Image(systemName:"magnifyingglass").foregroundStyle(Color.secondary)
                    TextField("搜索图标，例如相机、AI",text:$query)
                        .textFieldStyle(.plain).focused($searching)
                        .onSubmit {
                            if !query.isEmpty, let first = choices.first { choose(first.id) }
                        }
                    if !query.isEmpty {
                        Button {
                            query = ""
                            searching = true
                        } label: {
                            Image(systemName:"xmark.circle.fill").foregroundStyle(Color.secondary)
                        }
                        .buttonStyle(.plain).accessibilityLabel("清除搜索")
                    }
                }
                .padding(.horizontal,9).frame(height:28)
                .background(.quaternary,in:RoundedRectangle(cornerRadius:8))
                Picker("图标分类",selection:$category) {
                    Text("全部分类").tag("")
                    Divider()
                    ForEach(catalog.categories,id:\.self) { Text($0).tag($0) }
                }.labelsHidden().frame(width:122)
            }
            ScrollView {
                LazyVGrid(columns:Array(repeating:GridItem(.fixed(42),spacing:6),count:8),spacing:6) {
                    ForEach(Array(choices.enumerated()),id:\.element.id) { index,option in
                        IconChoice(option:option,tint:Color(kubai:colors[index]),selected:option.id == icon) { choose(option.id) }
                    }
                }
                .padding(.vertical,3)
            }
            .frame(height:240)
            .id([category,query])
            .overlay {
                if choices.isEmpty {
                    VStack(spacing:9) {
                        Text("没找到匹配的图标").foregroundStyle(Color.secondary)
                        Button("查看全部图标") {
                            query = ""
                            category = ""
                            searching = true
                        }
                    }
                }
            }
        }
        .padding(16).frame(width:436)
        .onAppear { searching = true }
    }
}

private struct IconChoice: View {
    let option: IconOption
    let tint: Color
    let selected: Bool
    let choose: () -> Void
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius:10,style:.continuous)
        Button(action:choose) {
            InterfaceIcon(name:option.id,size:30,color:tint)
                .environment(\.interfaceIconHover,hovering)
                .frame(width:42,height:42)
                .background(Color.primary.opacity(selected ? 0.11 : hovering ? 0.055 : 0),in:shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(selected ? 0.24 : 0),lineWidth:1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(option.title + " · " + option.id)
        .accessibilityLabel(option.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
