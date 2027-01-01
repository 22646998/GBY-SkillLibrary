import SwiftUI
import AppKit
import ImageIO
import QuickLook
import UniformTypeIdentifiers

struct PromptList: View {
    @Bindable var library: Library
    let focus: FocusState<Bool>.Binding
    let contentWidth: CGFloat
    let waterfall: WaterfallNavigation<UUID>?
    @State private var ratios: [PromptImage:CGFloat] = [:]

    var body: some View {
        let covers = waterfall == nil ? [] : library.promptResults.compactMap { $0.images.first }
        Group {
            if covers.allSatisfy({ratios[$0] != nil}) {
                cards
            } else {
                ProgressView().controlSize(.small).frame(maxWidth:.infinity,maxHeight:.infinity)
            }
        }
        .task(id:covers) {
            let missing = Set(covers.filter {ratios[$0] == nil})
            guard !missing.isEmpty else {return}
            let shelf = library.shelf
            let sizes = await Task.detached(priority:.userInitiated) {
                Dictionary(uniqueKeysWithValues:missing.map { image in
                    (image,PromptImage.coverRatio(at:shelf.url(image)))
                })
            }.value
            guard !Task.isCancelled else {return}
            ratios.merge(sizes) {_,new in new}
        }
    }

    private var cards: some View {
        LibraryCards(items:library.promptResults,selection:$library.selectedPrompt,columns:1,focus:focus,
                     contentWidth:contentWidth,waterfall:waterfall) { entry in
            let imageURL = entry.images.first.map {library.shelf.url($0)}
            if waterfall != nil {
                PromptTile(entry:entry,imageURL:imageURL,ratio:entry.images.first.flatMap {ratios[$0]} ?? 1)
                    .help(entry.displayTitle)
            } else {
                PromptCard(entry:entry,imageURL:imageURL).help(entry.displayTitle)
            }
        } accessory: { _ in
            EmptyView()
        } menu: { entry in
            [
                LibraryAction("复制提示词","copy") {library.copy(entry.text,message:"提示词已复制")},
                LibraryAction("编辑","pencil",enabled:library.canBeginPrompt) {library.beginPrompt(entry)},
                LibraryAction("删除提示词…","trash",divider:true,enabled:library.promptDraft == nil) {
                    library.deletingPrompt = entry
                }
            ]
        }
    }
}

private struct PromptTile: View {
    let entry: LibraryPrompt
    let imageURL: URL?
    let ratio: CGFloat
    private let inset: CGFloat = 9
    @State private var visible = false

    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            if let imageURL {
                // Reserve space before decoding so cards stay put as the user scrolls.
                Color.clear.aspectRatio(min(3,max(0.6,ratio)),contentMode:.fit)
                    .overlay {
                        if visible {
                            PromptThumbnail(url:imageURL,bytes:nil,edge:nil)
                                .clipShape(LibraryCardSurface.shape(inset:inset))
                        }
                    }
                    .accessibilityHidden(true)
            }
            Text(verbatim:entry.displayTitle)
                .font(.system(size:14,weight:.regular)).lineLimit(2)
                .fixedSize(horizontal:false,vertical:true)
                .padding(.horizontal,5)
            if imageURL == nil {
                Text(verbatim:entry.summary ?? entry.text)
                    .font(.callout).foregroundStyle(Color.secondary).lineLimit(5)
                    .fixedSize(horizontal:false,vertical:true)
                    .padding(.horizontal,5)
            }
        }
        .frame(maxWidth:.infinity,alignment:.leading)
        .padding(inset).padding(.bottom,5).padding(.top,imageURL == nil ? 5 : 0)
        .onScrollVisibilityChange(threshold:0.01) {visible = $0}
    }
}

private struct PromptCard: View {
    let entry: LibraryPrompt
    let imageURL: URL?

    var body: some View {
        HStack(spacing:13) {
            if let imageURL {
                PromptThumbnail(url:imageURL,bytes:nil,edge:48)
            } else {
                InterfaceIcon(name:"quote",size:40).frame(width:48,height:48)
            }
            VStack(alignment:.leading,spacing:6) {
                Text(verbatim:entry.displayTitle).font(.system(size:14,weight:.semibold)).lineLimit(1)
                Text(verbatim:entry.summary ?? entry.text).font(.callout).foregroundStyle(Color.secondary).lineLimit(1)
            }
            .frame(maxWidth:.infinity,alignment:.leading)
        }
        .padding(.horizontal,14)
        .frame(maxWidth:.infinity,minHeight:78,alignment:.leading)
        .contentShape(Rectangle()).iconHoverRegion()
    }
}

struct NewPromptPreview: View {
    let draft: PromptDraft
    let library: Library

    var body: some View {
        if draft.item.hasPreviewContent {
            PromptContent(item:draft.item,library:library,draft:draft)
        } else {
            Color.white
        }
    }
}

struct PromptContent: View {
    let item: LibraryPrompt
    let library: Library
    var draft: PromptDraft? = nil
    @State private var preview: URL?
    var body: some View {
        let title = draft?.titleText ?? item.displayTitle
        ScrollView {
            VStack(alignment:.leading,spacing:19) {
                HStack {
                    Label(library.displayName(for:.promptCategory(item.categoryID)),kubai:library.sidebarIcon(for:.promptCategory(item.categoryID))).iconHoverRegion()
                        .lineLimit(1).foregroundStyle(Color.secondary)
                    Spacer()
                    if draft == nil {
                        Button {library.beginPrompt(item)} label: {Label("编辑提示词",kubai:"pencil")}
                            .disabled(!library.canBeginPrompt)
                            .buttonStyle(SettingsButtonStyle()).fixedSize().help("编辑  ⌘E")
                        LibraryMenuButton(actions:{
                            [LibraryAction("删除提示词…","trash",enabled:library.promptDraft == nil) {
                                library.deletingPrompt = item
                            }]
                        }) {
                            Label("更多",kubai:"circle-ellipsis",size:17).labelStyle(.iconOnly)
                        }
                        .buttonStyle(SettingsButtonStyle(iconOnly:true))
                        .fixedSize().help("更多")
                    }
                }
                .frame(minHeight:32)
                if !title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
                    Text(verbatim:title).font(.title.weight(.semibold))
                        .textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                }
                if let summary = item.summary, !summary.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
                    Text(verbatim:summary).foregroundStyle(Color.secondary).textSelection(.enabled)
                        .fixedSize(horizontal:false,vertical:true)
                }
                if item.canSave {
                    UsageCardGroup {
                        UsageCard(title:"提示词",text:item.text,copyIconInHeader:true) {
                            library.copy(item.text,message:"提示词已复制")
                        }
                        .accessibilityLabel("复制提示词")
                        .help("复制正文  ⇧⌘C")
                    }
                }
                if !item.images.isEmpty {
                    HStack {
                        Text("图片").font(.system(size:15,weight:.semibold))
                        Text("\(item.images.count)").foregroundStyle(Color.secondary)
                    }
                    LazyVStack(spacing:16) {
                        ForEach(item.images) { image in
                            let url = library.shelf.url(image)
                            if let draft {
                                PromptDetailImage(url:url,bytes:draft.media[image.id])
                            } else {
                                Button {preview = url} label: {
                                    PromptDetailImage(url:url,bytes:nil)
                                }
                                .buttonStyle(.plain).help("预览图片").accessibilityLabel("预览图片")
                                .libraryContextMenu {
                                    [LibraryAction("预览图片","eye"){preview = url},
                                     LibraryAction("复制图片","copy"){library.copyImage(at:url)},
                                     LibraryAction("在访达中显示","folder-open"){
                                        NSWorkspace.shared.activateFileViewerSelecting([url])
                                     }]
                                }
                            }
                        }
                    }
                    .frame(maxWidth:.infinity)
                }
            }
            .frame(maxWidth:DetailLayout.maxWidth,alignment:.leading)
            .padding(DetailLayout.margin)
            .frame(maxWidth:.infinity)
            .compactVerticalScroller()
        }
        .quickLookPreview($preview, in:draft == nil ? item.images.map {library.shelf.url($0)} : [])
    }
}

private struct PromptDetailImage: View {
    let url: URL
    let bytes: Data?
    @Environment(\.displayScale) private var displayScale
    @State private var pixels: CGSize?
    @State private var visible = false

    var body: some View {
        Group {
            if let pixels {
                let size = PromptImage.detailSize(pixels:pixels,displayScale:displayScale,maxWidth:DetailLayout.maxWidth)
                let limit = Int(ceil(max(size.width,size.height) * displayScale))
                Color.white.aspectRatio(pixels.width / pixels.height,contentMode:.fit)
                    .frame(maxWidth:size.width)
                    .overlay {
                        if visible {
                            PromptThumbnail(url:url,bytes:bytes,edge:nil,pixelLimit:limit)
                                .id(limit)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius:12,style:.continuous))
                    .onScrollVisibilityChange(threshold:0.01) {visible = $0}
            } else {
                ProgressView().controlSize(.small).frame(height:100)
            }
        }
        .task(id:url) {
            let size = await Task.detached(priority:.userInitiated) { [url,bytes] in
                PromptImage.pixelSize(at:url,bytes:bytes)
            }.value
            guard !Task.isCancelled else {return}
            pixels = size ?? CGSize(width:128,height:128)
        }
    }
}

struct PromptThumbnail: View {
    let url: URL
    let bytes: Data?
    let edge: CGFloat?
    var pixelLimit: Int? = nil
    @State private var thumbnail: NSImage?
    @State private var failed = false
    var body: some View {
        ZStack {
            if let thumbnail {
                Image(nsImage:thumbnail).resizable().scaledToFit()
            } else if failed {
                Image(systemName:"photo.badge.exclamationmark").foregroundStyle(Color.secondary)
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .frame(width:edge,height:edge)
        .background(.white,in:RoundedRectangle(cornerRadius:9,style:.continuous))
        .contentShape(Rectangle())
        .task(id:url) {
            failed = false
            thumbnail = nil
            let sourceURL = url
            let sourceData = bytes
            let maxPixels = pixelLimit ?? (edge == nil ? 760 : 360)
            let cg = await Task.detached(priority:.userInitiated) { () -> CGImage? in
                guard let source = PromptImage.source(at:sourceURL,bytes:sourceData) else {return nil}
                return CGImageSourceCreateThumbnailAtIndex(source,0,[
                    kCGImageSourceCreateThumbnailFromImageAlways:true,
                    kCGImageSourceCreateThumbnailWithTransform:true,
                    kCGImageSourceThumbnailMaxPixelSize:maxPixels
                ] as CFDictionary)
            }.value
            guard !Task.isCancelled else {return}
            if let cg {thumbnail = NSImage(cgImage:cg,size:.zero)}
            else {failed = true}
        }
    }
}

struct PromptCategoryEditor: View {
    let library: Library
    let existing: PromptCategory?
    let onCreated: ((UUID) -> Void)?
    @State private var draft: PromptCategory
    @State private var errorText = ""
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    init(library: Library, existing: PromptCategory?, onCreated: ((UUID) -> Void)? = nil) {
        self.onCreated = onCreated
        self.library = library
        self.existing = existing
        _draft = State(initialValue:existing ?? PromptCategory())
    }

    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            Label(onCreated != nil ? "新建分组" : existing == nil ? "新建提示词分类" : "重命名分类",
                  kubai:existing == nil ? "folder-plus" : "folder")
                .font(.title3.weight(.semibold))
            TextField(onCreated == nil ? "分类名称" : "分组名称",text:$draft.name).textFieldStyle(.roundedBorder).controlSize(.large)
                .focused($focused)
            if !errorText.isEmpty { Text(errorText).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("取消"){dismiss()}.keyboardShortcut(.cancelAction).buttonStyle(SettingsButtonStyle())
                Button(existing == nil ? "新建" : "保存") {
                    do {
                        try library.createOrRename(draft,select:onCreated == nil)
                        onCreated?(draft.id)
                        dismiss()
                    }
                    catch {errorText = error.localizedDescription}
                }
                .disabled(draft.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction).buttonStyle(PrimaryButton()).controlSize(.large)
            }
        }.padding(22).frame(width:370).onAppear {focused = true}
    }
}

struct PromptAlerts: ViewModifier {
    @Bindable var library: Library
    func body(content:Content) -> some View {
        content
            .alert("删除提示词？",isPresented:Binding(get:{library.deletingPrompt != nil},set:{if !$0 {library.deletingPrompt=nil}}),presenting:library.deletingPrompt){item in
                Button("取消",role:.cancel) {}
                Button("删除",role:.destructive){library.deleteLibraryPrompt(item)}
            } message:{item in
                Text("「\(item.displayTitle)」和保存在此应用中的配图将一起删除。原始图片会保留。")
            }
            .alert("删除分类？",isPresented:Binding(get:{library.deletingCategory != nil},set:{if !$0 {library.deletingCategory=nil}}),presenting:library.deletingCategory){category in
                Button("取消",role:.cancel) {}
                Button("删除分类",role:.destructive){library.deleteCategory(category)}
            } message:{category in
                Text("「\(category.name)」中的提示词将移到「\(library.displayName(for:.promptCategory(nil)))」，图片也会保留。")
            }
            .alert("操作未完成",isPresented:Binding(get:{library.shelfError != nil},set:{if !$0 {library.shelfError=nil}})) {
                Button("好",role:.cancel){}
            } message:{Text(library.shelfError ?? "")}
    }
}

struct LibraryPromptEditor: View {
    let library: Library
    @Bindable var draft: PromptDraft
    @FocusState private var writing: Bool
    @State private var needsText = false

    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:10) {
                InterfaceIcon(name:draft.isNew ? "file-plus" : "notebook-pen",size:19)
                    .frame(width:28,height:28)
                    .background(Color.gray.opacity(0.10),in:RoundedRectangle(cornerRadius:8))
                Text(draft.isNew ? "新建提示词" : "编辑提示词")
                    .font(.system(size:16,weight:.semibold))
                Spacer()
                Button("取消") {library.cancelPrompt()}
                    .buttonStyle(.plain).foregroundStyle(Color.secondary)
                    .padding(.trailing,6)
                Button(action:save) {
                    HStack(spacing:5) {
                        if library.writingPrompt {
                            ProgressView().controlSize(.small)
                        } else {
                            ToolbarLineIcon(symbol:.save,size:16,color:.white)
                        }
                        Text("保存").font(.system(size:12,weight:.medium))
                    }
                    .foregroundStyle(.white)
                    .frame(width:74,height:30)
                    .background(Color.libraryBlack,in:Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain).iconHoverRegion().keyboardShortcut("s").help("保存提示词  ⌘S")
            }
            .padding(.horizontal,20).frame(height:52)
            Divider()
            VStack(alignment:.leading,spacing:0) {
                PromptHeading(library:library,draft:draft)
                    .padding(.top,20).padding(.bottom,18)
                Divider()
                TextEditor(text:$draft.bodyText)
                    .font(.system(size:15)).lineSpacing(5)
                    .foregroundStyle(Color.libraryBlack)
                    .scrollContentBackground(.hidden)
                    .scrollIndicators(.never)
                    .focused($writing).focusEffectDisabled()
                    .accessibilityLabel("提示词正文")
                    .overlay(alignment:.topLeading) {
                        if draft.item.text.isEmpty {
                            Text("在此编写提示词…").font(.system(size:15))
                                .foregroundStyle(.tertiary).padding(.leading,5)
                                .allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                    .padding(.horizontal,-5)
                    .padding(.vertical,18)
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
                if needsText && !draft.item.canSave {
                    Text("请填写提示词。").font(.callout).foregroundStyle(.red).padding(.bottom,8)
                } else if !draft.message.isEmpty {
                    Text(verbatim:draft.message).font(.callout).foregroundStyle(.red)
                        .lineLimit(2).help(draft.message).padding(.bottom,8)
                }
                PromptAttachments(library:library,draft:draft)
                    .padding(.bottom,20)
            }
            .padding(.horizontal,26)
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity)
        .background(Color.white.ignoresSafeArea())
        .disabled(library.writingPrompt || draft.loading)
        .onAppear {writing = true}
        .task(id:draft.item.needsTitle ? draft.item.text : nil) {
            guard draft.item.needsTitle else {return}
            let input = draft.item.text
            do {try await Task.sleep(for:.milliseconds(350))} catch {return}
            let title = await PromptTitle.suggest(input)
            guard !Task.isCancelled, draft.item.needsTitle, draft.item.text == input else {return}
            draft.item.generatedTitle = title
        }
    }

    private func save() {
        guard draft.item.canSave else {
            needsText = true
            writing = true
            return
        }
        Task {
            do {try await library.savePromptDraft()}
            catch {draft.message = error.localizedDescription}
        }
    }

}

private struct PromptHeading: View {
    let library: Library
    @Bindable var draft: PromptDraft
    @State private var newCategory = false

    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack(alignment:.top,spacing:12) {
                TextField("提示词标题",text:$draft.titleText,
                          prompt:Text("提示词标题…").foregroundColor(Color(white:0.79)),axis:.vertical)
                .font(.system(size:28,weight:.bold))
                .lineLimit(1...3).frame(maxWidth:.infinity,alignment:.leading)
                .accessibilityLabel("提示词标题").help("标题留空时会根据正文自动生成")
                categoryMenu.padding(.top,4)
            }
            TextField("描述",text:Binding(
                get:{draft.item.summary ?? ""},set:{draft.item.summary = $0}
            ),prompt:Text("添加一句话描述（可选）…").foregroundColor(Color(white:0.72)))
            .font(.system(size:14)).foregroundStyle(Color.secondary)
            .accessibilityLabel("描述，选填")
        }
        .textFieldStyle(.plain)
        .sheet(isPresented:$newCategory) {
            PromptCategoryEditor(library:library,existing:nil) { id in
                draft.item.categoryID = id
                draft.message = ""
            }
            .libraryAppearance()
        }
    }

    private var categoryMenu: some View {
        let group = draft.item.categoryID.map {library.displayName(for:.promptCategory($0))}
        let icon = draft.item.categoryID.map {library.sidebarIcon(for:.promptCategory($0))} ?? "folder"
        return LibraryMenuButton(actions:groupActions) {
            HStack(spacing:6) {
                InterfaceIcon(name:icon,size:17)
                Text(verbatim:group ?? "选择分组").lineLimit(1).truncationMode(.middle).frame(minWidth:50,maxWidth:104)
                Image(systemName:"chevron.down").font(.system(size:10,weight:.medium)).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(SettingsButtonStyle()).fixedSize()
        .accessibilityLabel("选择分组").accessibilityValue(group ?? library.displayName(for:.promptCategory(nil)))
        .help(group ?? "选择分组")
    }

    private func groupActions() -> [LibraryAction] {
        let groups: [UUID?] = [nil] + library.shelf.categories.map { $0.id }
        var choices = groups.map { id in
            let scope = Scope.promptCategory(id)
            return LibraryAction(library.displayName(for:scope),library.sidebarIcon(for:scope),
                                 checked:draft.item.categoryID == id,id:id?.uuidString ?? "uncategorized") {
                draft.item.categoryID = id
            }
        }
        choices.append(LibraryAction("新建分组…","folder-plus",divider:true) {newCategory = true})
        return choices
    }
}

private struct PromptAttachments: View {
    let library: Library
    @Bindable var draft: PromptDraft
    @State private var choosingFiles = false
    @State private var hovering = false

    private struct AttachmentLabel: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing:6) {
                configuration.icon.frame(width:18,height:18)
                configuration.title
            }
        }
    }

    var body: some View {
        VStack(spacing:10) {
            HStack(spacing:14) {
                Text("图片").font(.system(size:13,weight:.medium))
                Text(draft.item.images.isEmpty ? "选填" : "\(draft.item.images.count) 张")
                    .foregroundStyle(Color.secondary).padding(.leading,-8)
                Spacer()
                if draft.loading { ProgressView().controlSize(.small) }
                Button {pasteImages()} label: {Label("粘贴图片",kubai:"clipboard")}.iconHoverRegion()
                Button {choosingFiles = true} label: {Label("选择图片",kubai:"image-plus")}.iconHoverRegion()
            }
            .font(.system(size:12)).labelStyle(AttachmentLabel()).buttonStyle(.borderless)
            Group {
                if draft.item.images.isEmpty {
                    Button {choosingFiles = true} label: {
                        Label("拖入图片或点此选择",kubai:"images",size:19).iconHoverRegion()
                            .font(.system(size:13)).foregroundStyle(Color.secondary)
                            .frame(maxWidth:.infinity,maxHeight:.infinity).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                } else {
                    ScrollView(.horizontal) {
                        HStack(spacing:10) {
                            ForEach(draft.item.images) {image in
                                PromptThumbnail(url:library.shelf.url(image),bytes:draft.media[image.id],edge:68)
                                    .overlay(alignment:.topTrailing) {
                                        Button {
                                            draft.item.images.removeAll { $0.id == image.id }
                                            draft.media[image.id] = nil
                                        } label: {
                                            Image(systemName:"xmark.circle.fill")
                                                .symbolRenderingMode(.palette).foregroundStyle(.white,Color.libraryBlack.opacity(0.7))
                                                .font(.system(size:17))
                                        }.buttonStyle(.plain).padding(3).help("移除此图").accessibilityLabel("移除此图")
                                    }
                            }
                        }.padding(10)
                    }
                }
            }
            .frame(maxWidth:.infinity).frame(height:88)
            .background(hovering ? Color.libraryBlack.opacity(0.08) : Color.secondary.opacity(0.035),in:RoundedRectangle(cornerRadius:10))
            .overlay(RoundedRectangle(cornerRadius:10).strokeBorder(hovering ? Color.libraryBlack : Color.secondary.opacity(0.31),style:StrokeStyle(lineWidth:1,dash:[5,4])).allowsHitTesting(false))
            .contentShape(Rectangle())
            .dropDestination(for:URL.self) { urls,_ in
                let files = urls.filter(\.isFileURL)
                guard !files.isEmpty && !draft.loading && !library.writingPrompt else {return false}
                importImages(files)
                return true
            } isTargeted: { hovering = $0 }
        }
        .fileImporter(isPresented:$choosingFiles,allowedContentTypes:[.image],allowsMultipleSelection:true) { result in
            do {importImages(try result.get())}
            catch {draft.message = error.localizedDescription}
        }
    }

    private func pasteImages() {
        let board = NSPasteboard.general
        let urls = (board.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL]) ?? []
        if !urls.isEmpty {importImages(urls);return}
        if let data = board.data(forType:.png) ?? board.data(forType:.tiff) {
            importImages([],pasted:data)
        } else {
            draft.message = "剪贴板中没有图片。"
        }
    }

    private func importImages(_ urls:[URL], pasted:Data? = nil) {
        guard !draft.loading && !library.writingPrompt else {return}
        draft.message = ""
        draft.loading = true
        Task {
            defer {draft.loading = false}
            do {
                let result = try await Task.detached(priority:.userInitiated) {
                    if let pasted {return [(try PromptImage.importing(pasted),pasted)]}
                    return try urls.map {url in
                        let access = url.startAccessingSecurityScopedResource()
                        defer {if access {url.stopAccessingSecurityScopedResource()}}
                        let bytes = try Data(contentsOf:url)
                        return (try PromptImage.importing(bytes),bytes)
                    }
                }.value
                for (image,data) in result {
                    draft.media[image.id] = data
                    draft.item.images.append(image)
                }
            } catch {draft.message = error.localizedDescription}
        }
    }
}
