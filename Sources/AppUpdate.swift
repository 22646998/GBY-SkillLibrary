import AppKit
import CryptoKit
import Observation

enum UpdateError: Error, LocalizedError {
    case unavailable, limited, invalidRelease, invalidPackage, incompatible, installLocation, install, restart, recovery

    var errorDescription: String? {
        switch self {
        case .unavailable: "暂时无法连接 GitHub，请检查网络后重试。"
        case .limited: "GitHub 请求次数已达上限，请稍后重试。"
        case .invalidRelease: "发行信息不完整，暂时无法自动更新。"
        case .invalidPackage: "安装包校验失败，已停止更新。"
        case .incompatible: "当前 macOS 版本不支持此更新。"
        case .installLocation: "请将应用移到可写的「应用程序」文件夹后重试。"
        case .install: "安装失败，请检查磁盘空间和应用管理权限。"
        case .restart: "新版未能启动，已恢复原版本。可前往发行页手动安装。"
        case .recovery: "新版未能启动，自动恢复失败。请从发行页重新安装。"
        }
    }
}

struct AppRelease: Sendable, Equatable {
    static let repository = "22646998/GBY-SkillLibrary"
    static let releases = URL(string:"https://github.com/\(repository)/releases")!
    static let endpoint = URL(string:"https://api.github.com/repos/\(repository)/releases/latest")!
    let version: String
    let url: URL
    let bytes: Int
    let digest: String

    private struct Metadata: Decodable {
        let tag_name: String
        let draft, prerelease: Bool
        let assets: [Asset]
        struct Asset: Decodable {
            let name, browser_download_url: String
            let size: Int
            let digest: String?
        }
    }

    // Only the numeric, stable version format used by the packaging script is eligible.
    private static func numbers(_ value:String) -> [Int]? {
        let fields = value.split(separator:".",omittingEmptySubsequences:false)
        guard fields.count == 3 else {return nil}
        let parts = fields.compactMap {Int($0)}
        guard parts.count == 3, parts.allSatisfy({$0 >= 0}),
              parts.map(String.init).joined(separator:".") == value else {return nil}
        return parts
    }

    private static func newerVersion(_ tag:String, current:String) throws -> String? {
        guard tag.hasPrefix("v"), let latest = numbers(String(tag.dropFirst())),
              let installed = numbers(current) else {throw UpdateError.invalidRelease}
        guard installed.lexicographicallyPrecedes(latest) else {return nil}
        return String(tag.dropFirst())
    }

    static func imageURL(_ version:String) -> URL {
        releases.appending(path:"download/v\(version)/GBY-SkillLibrary-\(version)-macOS-universal.dmg")
    }

    private init(version:String, bytes:Int, digest:String) throws {
        guard (1...256*1024*1024).contains(bytes),
              digest.hasPrefix("sha256:"), digest.utf8.count == 71,
              digest.dropFirst(7).allSatisfy({$0.isASCII && $0.isHexDigit}) else {
            throw UpdateError.invalidRelease
        }
        self.version = version
        self.url = Self.imageURL(version)
        self.bytes = bytes
        self.digest = digest.lowercased()
    }

    static func available(in data:Data, current:String) throws -> AppRelease? {
        guard let info = try? JSONDecoder().decode(Metadata.self,from:data),
              !info.prerelease, !info.draft else {throw UpdateError.invalidRelease}
        guard let version = try newerVersion(info.tag_name,current:current) else {return nil}
        let url = imageURL(version)
        guard let asset = info.assets.first(where:{$0.name == url.lastPathComponent}),
              asset.browser_download_url == url.absoluteString,
              let digest = asset.digest else {throw UpdateError.invalidRelease}
        return try AppRelease(version:version,bytes:asset.size,digest:digest)
    }

    static func pageVersion(_ page:URL?, current:String) throws -> String? {
        guard let page, page == releases.appending(path:"tag/\(page.lastPathComponent)") else {
            throw UpdateError.invalidRelease
        }
        return try newerVersion(page.lastPathComponent,current:current)
    }

    // Only use GitHub's asset row for this exact DMG, never the release notes.
    static func fromAssets(_ assets:Data, version:String, bytes:Int) throws -> AppRelease {
        let link = "href=\"\(imageURL(version).path)\""
        let html = String(decoding:assets,as:UTF8.self)
        guard let row = html.components(separatedBy:"</li>").first(where:{$0.contains(link)}),
              let match = row.range(of:">sha256:[a-fA-F0-9]{64}<",options:.regularExpression) else {
            throw UpdateError.invalidRelease
        }
        let digest = String(row[match].dropFirst().dropLast())
        return try AppRelease(version:version,bytes:bytes,digest:digest)
    }

    func verify(image:URL) throws {
        guard try image.resourceValues(forKeys:[.fileSizeKey]).fileSize == bytes else {throw UpdateError.invalidPackage}
        let data = try Data(contentsOf:image,options:.mappedIfSafe)
        let hash = SHA256.hash(data:data).map {String(format:"%02x",$0)}.joined()
        guard digest == "sha256:" + hash else {throw UpdateError.invalidPackage}
    }
}

private final class ReleaseRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session:URLSession, task:URLSessionTask, willPerformHTTPRedirection response:HTTPURLResponse,
                    newRequest request:URLRequest, completionHandler:@escaping @Sendable (URLRequest?) -> Void) {
        guard task.originalRequest?.url?.host == "github.com",
              let url = request.url, url.scheme == "https", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443,
              ["github.com","release-assets.githubusercontent.com","objects.githubusercontent.com"].contains(url.host ?? "")
        else {completionHandler(nil);return}
        completionHandler(request)
    }
}

enum UpdateService {
    private static let session:URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForResource = 300
        return URLSession(configuration:config,delegate:ReleaseRedirects(),delegateQueue:nil)
    }()

    private static func validate(_ response:URLResponse) throws {
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: return
        case 403,429: throw UpdateError.limited
        default: throw UpdateError.unavailable
        }
    }

    static func latest(current:String) async throws -> AppRelease? {
        var request = URLRequest(url:AppRelease.endpoint,timeoutInterval:20)
        request.setValue("application/vnd.github+json",forHTTPHeaderField:"Accept")
        request.setValue("GBY-SkillLibrary",forHTTPHeaderField:"User-Agent")
        do {
            let (data,response) = try await session.data(for:request)
            try validate(response)
            return try AppRelease.available(in:data,current:current)
        } catch UpdateError.limited {
            // The unauthenticated REST quota is shared by everyone on the same network.
            return try await latestFromPage(current:current)
        }
    }

    static func latestFromPage(current:String) async throws -> AppRelease? {
        var request = URLRequest(url:AppRelease.releases.appending(path:"latest"),timeoutInterval:20)
        request.httpMethod = "HEAD"
        let (_,page) = try await session.data(for:request)
        try validate(page)
        guard let version = try AppRelease.pageVersion(page.url,current:current) else {return nil}
        let url = AppRelease.releases.appending(path:"expanded_assets/v\(version)")
        let (assets,response) = try await session.data(from:url)
        try validate(response)
        guard response.url == url else {throw UpdateError.invalidRelease}
        request.url = AppRelease.imageURL(version)
        let (_,image) = try await session.data(for:request)
        try validate(image)
        guard let size = (image as? HTTPURLResponse)?.value(forHTTPHeaderField:"Content-Length"),
              let bytes = Int(size) else {throw UpdateError.invalidRelease}
        return try AppRelease.fromAssets(assets,version:version,bytes:bytes)
    }

    static func download(_ release:AppRelease) async throws -> URL {
        let (image,response) = try await session.download(from:release.url)
        do {
            try validate(response)
            try release.verify(image:image)
            return image
        } catch {
            try? FileManager.default.removeItem(at:image)
            throw error
        }
    }
}

enum UpdateInstaller {
    private static let name = "GBY技能库.app"

    static func canReplace(_ target:URL, current:String) -> Bool {
        let fm = FileManager.default
        let parent = target.deletingLastPathComponent()
        let roots = ["/Applications",fm.homeDirectoryForCurrentUser.appending(path:"Applications").path]
        let info = NSDictionary(contentsOf:target.appending(path:"Contents/Info.plist"))
        return target.lastPathComponent == name && roots.contains(parent.path) &&
            target.resolvingSymlinksInPath().path == target.path && fm.isWritableFile(atPath:parent.path) &&
            fm.isWritableFile(atPath:target.path) && info?["CFBundleIdentifier"] as? String == "com.gby.skilllibrary" &&
            info?["CFBundleShortVersionString"] as? String == current
    }

    private static func run(_ tool:String, _ arguments:[String]) throws {
        let process = Process()
        process.executableURL = URL(filePath:tool)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {throw UpdateError.install}
    }

    private static func validate(_ app:URL, version:String) throws {
        let plist = app.appending(path:"Contents/Info.plist")
        let executable = app.appending(path:"Contents/MacOS/GBY技能库")
        guard [app,plist,executable].allSatisfy({$0.path == $0.resolvingSymlinksInPath().path}),
              FileManager.default.isExecutableFile(atPath:executable.path),
              let info = NSDictionary(contentsOf:plist),
              info["CFBundleIdentifier"] as? String == "com.gby.skilllibrary",
              info["CFBundleShortVersionString"] as? String == version,
              info["CFBundleExecutable"] as? String == "GBY技能库",
              info["CFBundlePackageType"] as? String == "APPL",
              let minimum = info["LSMinimumSystemVersion"] as? String else {throw UpdateError.invalidPackage}
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let installed = "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
        guard installed.compare(minimum,options:.numeric) != .orderedAscending else {throw UpdateError.incompatible}
        do {try run("/usr/bin/codesign",["--verify","--deep","--strict","--all-architectures",app.path])}
        catch {throw UpdateError.invalidPackage}
    }

    // Stage on the application's own volume. Never recursively remove a mount point.
    static func stage(_ image:URL, release:AppRelease, target:URL) throws -> URL {
        let fm = FileManager.default
        let mount = fm.temporaryDirectory.resolvingSymlinksInPath().appending(path:"GBY-\(UUID())")
        try fm.createDirectory(at:mount,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer {rmdir(mount.path)}
        try run("/usr/bin/hdiutil",["attach","-readonly","-nobrowse","-noautoopen","-mountpoint",mount.path,image.path])
        defer {try? run("/usr/bin/hdiutil",["detach",mount.path])}
        let source = mount.appending(path:name)
        try validate(source,version:release.version)
        let folder = try fm.url(for:.itemReplacementDirectory,in:.userDomainMask,appropriateFor:target,create:true)
            .resolvingSymlinksInPath()
        let staged = folder.appending(path:name)
        do {
            try fm.copyItem(at:source,to:staged)
            // Carry the system download quarantine through the disk-image copy.
            if let quarantine = try image.resourceValues(forKeys:[.quarantinePropertiesKey]).quarantineProperties,
               try staged.resourceValues(forKeys:[.quarantinePropertiesKey]).quarantineProperties == nil {
                try (staged as NSURL).setResourceValue(quarantine,forKey:.quarantinePropertiesKey)
            }
            try validate(staged,version:release.version)
            return staged
        } catch {
            try? fm.removeItem(at:folder)
            throw error
        }
    }

    @MainActor static func launch(_ app:URL) async throws {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        config.activates = true
        let newApp = try await NSWorkspace.shared.openApplication(at:app,configuration:config)
        guard newApp.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              !newApp.isTerminated else {throw UpdateError.restart}
    }

    // Keep the previous app until Launch Services accepts the new instance.
    @MainActor static func replace(_ target:URL, with staged:URL, launch:(URL) async throws -> Void) async throws {
        func swap() -> Bool {renamex_np(staged.path,target.path,UInt32(RENAME_SWAP)) == 0}
        guard swap() else {throw UpdateError.install}
        do {try await launch(target)}
        catch {
            guard swap() else {throw UpdateError.recovery}
            throw UpdateError.restart
        }
    }
}

@MainActor @Observable
final class AppUpdates {
    enum Phase {case idle, checking, confirming, downloading, staging, restarting}
    private let defaults: UserDefaults
    private let fetch: @Sendable (String) async throws -> AppRelease?
    private var nextAttempt = Date.distantPast
    private(set) var phase = Phase.idle
    private(set) var availableVersion: String?
    private(set) var lastCheck: Date?
    private(set) var issue: String?
    let current: String
    var automatic: Bool {
        didSet {
            defaults.set(automatic,forKey:"updates.automatic")
            if automatic {nextAttempt = .distantPast}
        }
    }

    init(defaults:UserDefaults, current:String = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "",
         fetch:@escaping @Sendable (String) async throws -> AppRelease? = UpdateService.latest) {
        self.defaults = defaults
        self.fetch = fetch
        self.current = current
        automatic = defaults.object(forKey:"updates.automatic") as? Bool ?? true
        if defaults.string(forKey:"updates.installed") == current {
            lastCheck = defaults.object(forKey:"updates.checked") as? Date
            availableVersion = defaults.string(forKey:"updates.available")
        }
    }

    var installing:Bool {phase != .idle && phase != .checking}

    var status: String {
        switch phase {
        case .checking: return "正在检查更新…"
        case .confirming: return "正在核对发行版本…"
        case .downloading: return "正在下载并校验安装包…"
        case .staging: return "正在验证应用并准备安装…"
        case .restarting: return "正在安装，即将重新启动…"
        case .idle:
            if let issue {return issue}
            if availableVersion != nil {return "当前版本 \(current) · 安装后将自动重启。"}
            guard let lastCheck else {return "可以随时手动检查 GitHub 正式版。"}
            return "暂无可用更新 · \(lastCheck.formatted(date:.abbreviated,time:.shortened)) 检查"
        }
    }

    func checkIfDue() async {
        guard automatic, Date() >= nextAttempt else {return}
        if let lastCheck, (0..<86400).contains(Date().timeIntervalSince(lastCheck)) {return}
        await check()
    }

    func check() async {
        guard phase == .idle else {return}
        phase = .checking
        defer {phase = .idle}
        do {_ = try await refresh()}
        catch {report(error)}
    }

    private func refresh() async throws -> AppRelease? {
        let release = try await fetch(current)
        issue = nil
        availableVersion = release?.version
        lastCheck = Date()
        defaults.set(availableVersion,forKey:"updates.available")
        defaults.set(lastCheck,forKey:"updates.checked")
        defaults.set(current,forKey:"updates.installed")
        return release
    }

    private func report(_ error:Error) {
        issue = (error as? UpdateError)?.localizedDescription ??
            (phase == .staging ? UpdateError.install : UpdateError.unavailable).localizedDescription
        nextAttempt = Date().addingTimeInterval(3600)
    }

    func install(blocker:() -> String?) async {
        guard phase == .idle, let selected = availableVersion else {return}
        if let reason = blocker() {issue = reason;return}
        let target = Bundle.main.bundleURL
        guard UpdateInstaller.canReplace(target,current:current) else {issue = UpdateError.installLocation.localizedDescription;return}
        phase = .confirming
        defer {phase = .idle}
        do {
            // The cached version is for display only. Resolve the asset from GitHub
            // again and never install a different version from the one selected.
            guard let release = try await refresh(), release.version == selected else {return}
            phase = .downloading
            let image = try await UpdateService.download(release)
            defer {try? FileManager.default.removeItem(at:image)}
            phase = .staging
            let staged = try await Task.detached(priority:.userInitiated) {
                try UpdateInstaller.stage(image,release:release,target:target)
            }.value
            var cleanUp = true
            defer {if cleanUp {try? FileManager.default.removeItem(at:staged.deletingLastPathComponent())}}
            if let reason = blocker() {issue = reason;return}
            guard UpdateInstaller.canReplace(target,current:current) else {throw UpdateError.installLocation}
            phase = .restarting
            do {
                try await UpdateInstaller.replace(target,with:staged,launch:UpdateInstaller.launch)
            } catch UpdateError.recovery {
                cleanUp = false
                throw UpdateError.recovery
            }
        } catch {report(error);return}
        NSApp.terminate(nil)
    }
}
