import Foundation
import ImageIO
import UniformTypeIdentifiers

struct PromptCategory: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var name: String

    init(id: UUID = UUID(), name: String = "") {
        self.id = id
        self.name = name
    }
}

struct PromptImage: Identifiable, Codable, Equatable, Hashable, Sendable {
    let id: UUID
    let fileExtension: String

    static func importing(_ data: Data) throws -> PromptImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              let type = CGImageSourceGetType(source),
              let imageType = UTType(type as String),
              imageType.conforms(to: .image),
              let suffix = imageType.preferredFilenameExtension,
              CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways:true,
                kCGImageSourceThumbnailMaxPixelSize:64
              ] as CFDictionary) != nil else {
            throw PromptIssue.invalidImage
        }
        return PromptImage(id: UUID(), fileExtension: suffix)
    }

    var filename: String {
        let safe = fileExtension.filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        return id.uuidString + "." + safe
    }

    static func source(at url:URL, bytes:Data?) -> CGImageSource? {
        if let bytes {return CGImageSourceCreateWithData(bytes as CFData,nil)}
        return CGImageSourceCreateWithURL(url as CFURL,nil)
    }

    // Read only the image header. The thumbnail decoder also applies EXIF rotation.
    static func pixelSize(at url:URL, bytes:Data? = nil) -> CGSize? {
        guard let source = source(at:url,bytes:bytes),
              let info = CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              let width = info[kCGImagePropertyPixelWidth] as? CGFloat,
              let height = info[kCGImagePropertyPixelHeight] as? CGFloat,
              width > 0, height > 0 else {return nil}
        let orientation = info[kCGImagePropertyOrientation] as? Int ?? 1
        return (5...8).contains(orientation) ? CGSize(width:height,height:width) : CGSize(width:width,height:height)
    }

    static func coverRatio(at url:URL) -> CGFloat {
        guard let size = pixelSize(at:url) else {return 1}
        return size.width / size.height
    }

    // One image pixel per display pixel, unless the column is narrower.
    static func detailSize(pixels:CGSize, displayScale:CGFloat, maxWidth:CGFloat) -> CGSize {
        let width = min(pixels.width / displayScale, maxWidth)
        return CGSize(width:width,height:width * pixels.height / pixels.width)
    }
}

struct LibraryPrompt: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var title = ""
    var text = "" {
        didSet {
            // Reflowing paragraphs should not change which sentence supplies the title.
            guard generatedTitle != nil, text != oldValue else {return}
            if !oldValue.lazy.filter({ !$0.isNewline }).elementsEqual(text.lazy.filter { !$0.isNewline }) {
                generatedTitle = nil
            }
        }
    }
    var categoryID: UUID?
    var images: [PromptImage] = []
    var generatedTitle: String?
    var summary: String?

    var canSave: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    var hasPreviewContent: Bool {
        canSave || !automatic || !images.isEmpty ||
            !(summary ?? "").trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
    }
    var automatic: Bool { title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }
    var displayTitle: String { automatic ? generatedTitle ?? "未命名提示词" : title }
    var needsTitle: Bool { automatic && generatedTitle == nil && canSave }
}

enum PromptIssue: LocalizedError {
    case invalidImage, duplicateCategory, emptyCategory, incomplete, unreadable, missingFolder, changed
    var errorDescription: String? {
        switch self {
        case .invalidImage: "图片无法打开，请换一张本机可读取的图片。"
        case .duplicateCategory: "这个分类名称已被使用。"
        case .emptyCategory: "请输入分类名称。"
        case .incomplete: "请填写提示词。"
        case .unreadable: "无法读取提示词资料。为保护原有内容，已暂停写入。"
        case .missingFolder: "分类已不存在，请重新选择。"
        case .changed: "资料已被其他程序更改，请重新打开应用后再试。"
        }
    }
}

// The sidebar library is independent of per-skill examples and the synced skill directories.
struct PromptStore: Sendable {
    struct Contents: Codable, Equatable, Sendable {
        var categories: [PromptCategory] = []
        var prompts: [LibraryPrompt] = []
    }

    static let defaultFolder = URL.applicationSupportDirectory
        .appending(path: "com.gby.skilllibrary/Prompts", directoryHint: .isDirectory)
    let folder: URL
    private var index: URL { folder.appendingPathComponent("prompts.json") }
    private var media: URL { folder.appendingPathComponent("Images", isDirectory:true) }
    private var data = Contents()
    private var lastRead: Data?
    private(set) var loadFailed = false

    var categories: [PromptCategory] { data.categories }
    var prompts: [LibraryPrompt] { data.prompts }

    init(folder: URL = defaultFolder) {
        self.folder = folder
        guard FileManager.default.fileExists(atPath:index.path) else { return }
        do {
            let bytes = try Data(contentsOf:index)
            data = try JSONDecoder().decode(Contents.self,from:bytes)
            lastRead = bytes
        } catch { loadFailed = true }
    }

    func url(_ image: PromptImage) -> URL {
        media.appendingPathComponent(image.filename)
    }

    func name(for id: UUID?) -> String {
        categories.first { $0.id == id }?.name ?? "未分类"
    }

    func count(in categoryID: UUID?) -> Int {
        prompts.filter { $0.categoryID == categoryID }.count
    }

    func matching(_ query: String, scope: Scope, uncategorized: String? = nil) -> [LibraryPrompt] {
        let tokens = query.split(whereSeparator: \.isWhitespace).map(String.init)
        return prompts.filter { item in
            if case .promptCategory(let id) = scope, item.categoryID != id { return false }
            if tokens.isEmpty { return true }
            let searchable = [item.displayTitle, item.summary ?? "", item.text, name(for:item.categoryID),
                              item.categoryID == nil ? (uncategorized ?? "") : ""]
            return tokens.allSatisfy { token in searchable.contains { $0.localizedStandardContains(token) } }
        }
    }

    mutating func saveCategory(_ category: PromptCategory) throws {
        var next = data
        var value = category
        value.name = value.name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !value.name.isEmpty else {throw PromptIssue.emptyCategory}
        guard !["提示词","未分类"].contains(value.name),
              !next.categories.contains(where: { $0.id != value.id && $0.name.localizedCaseInsensitiveCompare(value.name) == .orderedSame })
        else {throw PromptIssue.duplicateCategory}
        if let i = next.categories.firstIndex(where: {$0.id == value.id}) {
            next.categories[i] = value
        } else {
            next.categories.append(value)
        }
        try commit(next)
    }

    mutating func removeCategory(_ id: UUID) throws {
        var next = data
        next.categories.removeAll { $0.id == id }
        for i in next.prompts.indices where next.prompts[i].categoryID == id {
            next.prompts[i].categoryID = nil
        }
        try commit(next)
    }

    mutating func save(_ prompt: LibraryPrompt, mediaData: [UUID:Data] = [:]) throws {
        guard prompt.canSave else {throw PromptIssue.incomplete}
        if let id = prompt.categoryID, !categories.contains(where: { $0.id == id }) {throw PromptIssue.missingFolder}
        var next = data
        var value = prompt
        value.title = value.title.trimmingCharacters(in:.whitespacesAndNewlines)
        let summary = value.summary?.trimmingCharacters(in:.whitespacesAndNewlines) ?? ""
        value.summary = summary.isEmpty ? nil : summary
        if value.needsTitle { value.generatedTitle = PromptTitle.extract(value.text) }
        if !value.automatic { value.generatedTitle = nil }
        next.prompts.removeAll { $0.id == value.id }
        next.prompts.insert(value,at:0)
        try commit(next,mediaData:mediaData)
    }

    mutating func remove(_ id: UUID) throws {
        var next = data
        next.prompts.removeAll { $0.id == id }
        try commit(next)
    }

    // Commit the index after adding new images. Only then discard retired private copies.
    private mutating func commit(_ next: Contents, mediaData: [UUID:Data] = [:]) throws {
        guard !loadFailed else {throw PromptIssue.unreadable}
        let fm = FileManager.default
        if fm.fileExists(atPath:index.path) {
            guard try Data(contentsOf:index) == lastRead else {throw PromptIssue.changed}
        } else if lastRead != nil {throw PromptIssue.changed}
        let before = Set(data.prompts.flatMap(\.images))
        let after = Set(next.prompts.flatMap(\.images))
        let encoded = try JSONEncoder().encode(next)
        try fm.createDirectory(at:media,withIntermediateDirectories:true)
        var created: [URL] = []
        do {
            for image in after.subtracting(before) {
                guard let bytes = mediaData[image.id], !bytes.isEmpty else {throw PromptIssue.invalidImage}
                let file = url(image)
                try bytes.write(to:file,options:.withoutOverwriting)
                created.append(file)
            }
            try encoded.write(to:index,options:.atomic)
        } catch {
            for file in created {try? fm.removeItem(at:file)}
            throw error
        }
        data = next
        lastRead = encoded
        for image in before.subtracting(after) { try? fm.removeItem(at:url(image)) }
    }
}
