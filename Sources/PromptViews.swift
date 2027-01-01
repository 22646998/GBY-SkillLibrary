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
    @State private var visible = false

    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            if let imageURL {
                // Reserve space before decoding so cards stay put as the user scrolls.
                Color.white.aspectRatio(min(3,max(0.6,ratio)),contentMode:.fit)
                    .overlay {
                        if visible {PromptThumbnail(url:imageURL,bytes:nil,edge:nil)}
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
        .padding(9).padding(.bottom,5).padding(.top,imageURL == nil ? 5 : 0)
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
                LayeredIcon(name:IconDirectory.bundled.sidebar["提示词正文"] ?? "quote",size:48)
            }
            VStack(alignment:.leading,spacing:6) {
                Text(verbatim:entry.displayTitle).font(.system(size:14,weight:.semibold)).lineLimit(1)
                Text(verbatim:entry.summary ?? entry.text).font(.callout).foregroundStyle(Color.secondary).lineLimit(1)
            }
            .frame(maxWidth:.infinity,alignment:.leading)
        }
        .padding(.horizontal,14)
        .frame(maxWidth:.infinity,minHeight:78,alignment:.leading)
    }
}

struct PromptContent: View {
    let item: LibraryPrompt
    let library: Library
    @State private var preview: URL?
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:19) {
                HStack {
                    Label(library.displayName(for:.promptCategory(item.categoryID)),systemImage:"folder")
                        .lineLimit(1).foregroundStyle(Color.secondary)
                    Spacer()
                    Button("编辑提示词",systemImage:"pencil") {library.beginPrompt(item)}
                        .disabled(!library.canBeginPrompt)
                        .buttonStyle(SettingsButtonStyle()).fixedSize().help("编辑  ⌘E")
                    Menu {
                        Button("删除提示词…",systemImage:"trash",role:.destructive){library.deletingPrompt = item}
                            .disabled(library.promptDraft != nil)
                    } label: {
                        Label("更多",systemImage:"ellipsis.circle").labelStyle(.iconOnly)
                    }
                    .menuIndicator(.hidden).menuStyle(.button)
                    .buttonStyle(SettingsButtonStyle(iconOnly:true))
                    .fixedSize().help("更多")
                }
                Text(verbatim:item.displayTitle).font(.title.weight(.semibold))
                    .textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                if let summary = item.summary {
                    Text(verbatim:summary).foregroundStyle(Color.secondary).textSelection(.enabled)
                        .fixedSize(horizontal:false,vertical:true)
                }
                UsageCardGroup {
                    UsageCard(title:"提示词",text:item.text,copyIconInHeader:true) {
                        library.copy(item.text,message:"提示词已复制")
                    }
                    .accessibilityLabel("复制提示词")
                    .help("复制正文  ⇧⌘C")
                }
                if !item.images.isEmpty {
                    HStack {
                        Text("图片").font(.system(size:15,weight:.semibold))
                        Text("\(item.images.count)").foregroundStyle(Color.secondary)
                    }
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:108,maximum:180),spacing:10)],spacing:10) {
                        ForEach(item.images) { image in
                            let url = library.shelf.url(image)
                            Button {preview = url} label: {
                                PromptThumbnail(url:url,bytes:nil,edge:108)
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
            }
            .frame(maxWidth:DetailLayout.maxWidth,alignment:.leading)
            .padding(DetailLayout.margin)
            .frame(maxWidth:.infinity)
            .compactVerticalScroller()
        }
        .quickLookPreview($preview, in:item.images.map {library.shelf.url($0)})
    }
}

struct PromptThumbnail: View {
    let url: URL
    let bytes: Data?
    let edge: CGFloat?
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
            let maxPixels = edge == nil ? 760 : 360
            let cg = await Task.detached(priority:.userInitiated) { () -> CGImage? in
                let source: CGImageSource?
                if let sourceData {
                    source = CGImageSourceCreateWithData(sourceData as CFData, nil)
                } else {
                    source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil)
                }
                guard let source else {return nil}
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
    @State private var draft: PromptCategory
    @State private var errorText = ""
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    init(library: Library, existing: PromptCategory?) {
        self.library = library
        self.existing = existing
        _draft = State(initialValue:existing ?? PromptCategory())
    }

    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            Label(existing == nil ? "新建提示词分类" : "重命名分类",systemImage:"folder")
                .font(.title3.weight(.semibold))
            TextField("分类名称",text:$draft.name).textFieldStyle(.roundedBorder).controlSize(.large)
                .focused($focused)
            if !errorText.isEmpty { Text(errorText).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("取消"){dismiss()}.keyboardShortcut(.cancelAction)
                Button(existing == nil ? "新建" : "保存") {
                    do {try library.createOrRename(draft); dismiss()}
                    catch {errorText = error.localizedDescription}
                }
                .disabled(draft.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction).buttonStyle(PrimaryButton())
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
                Image(systemName:"doc.text")
                    .font(.system(size:15,weight:.medium)).foregroundStyle(Color(white:0.64))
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
                            SaveGlyph().stroke(style:StrokeStyle(lineWidth:1.1,lineJoin:.round))
                                .frame(width:11,height:11).accessibilityHidden(true)
                        }
                        Text("保存").font(.system(size:12,weight:.medium))
                    }
                    .foregroundStyle(.white)
                    .frame(width:74,height:30)
                    .background(Color.libraryBlack,in:Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain).keyboardShortcut("s").help("保存提示词  ⌘S")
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

    private struct SaveGlyph: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path()
            p.move(to:.zero)
            p.addLine(to:CGPoint(x:r.width*0.72,y:0))
            p.addLine(to:CGPoint(x:r.width,y:r.height*0.28))
            p.addLine(to:CGPoint(x:r.width,y:r.height))
            p.addLine(to:CGPoint(x:0,y:r.height))
            p.closeSubpath()
            p.addRect(CGRect(x:r.width*0.22,y:0,width:r.width*0.46,height:r.height*0.31))
            p.addRect(CGRect(x:r.width*0.20,y:r.height*0.55,width:r.width*0.60,height:r.height*0.45))
            return p
        }
    }
}

private struct PromptHeading: View {
    let library: Library
    @Bindable var draft: PromptDraft
    @State private var newCategory = false
    @State private var categoryName = ""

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
        .alert("新建分组",isPresented:$newCategory) {
            TextField("分组名称",text:$categoryName)
            Button("取消",role:.cancel){}
            Button("新建") {
                do {
                    let category = PromptCategory(name:categoryName)
                    try library.createOrRename(category,select:false)
                    draft.item.categoryID = category.id
                    draft.message = ""
                } catch {draft.message = error.localizedDescription}
            }.disabled(categoryName.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
        }
    }

    private var categoryMenu: some View {
        let group = draft.item.categoryID.map {library.displayName(for:.promptCategory($0))}
        return Menu {
            Picker("选择分组",selection:$draft.item.categoryID) {
                Text(library.displayName(for:.promptCategory(nil))).tag(nil as UUID?)
                ForEach(library.shelf.categories) {category in
                    Text(verbatim:category.name).tag(Optional(category.id))
                }
            }.pickerStyle(.inline).labelsHidden()
            Divider()
            Button("新建分组…",systemImage:"folder.badge.plus") {
                categoryName = ""
                newCategory = true
            }
        } label: {
            HStack(spacing:6) {
                Image(systemName:"folder")
                Text(verbatim:group ?? "选择分组").lineLimit(1).frame(minWidth:50,maxWidth:104)
                Image(systemName:"chevron.down").font(.system(size:9,weight:.medium))
            }
            .font(.system(size:12)).foregroundStyle(Color.secondary)
            .padding(.horizontal,12).frame(height:27)
            .background(Color.black.opacity(0.04),in:Capsule())
            .overlay(Capsule().strokeBorder(.black.opacity(0.06)))
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .fixedSize()
        .help(group ?? "选择分组")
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
                Button("粘贴图片",systemImage:"doc.on.clipboard"){pasteImages()}
                Button("选择图片",systemImage:"photo.badge.plus"){choosingFiles = true}
            }
            .font(.system(size:12)).labelStyle(AttachmentLabel()).buttonStyle(.borderless)
            Group {
                if draft.item.images.isEmpty {
                    Button {choosingFiles = true} label: {
                        Label("拖入图片或点此选择",systemImage:"photo.on.rectangle")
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
