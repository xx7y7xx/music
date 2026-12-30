import SwiftUI
import AppKit
import PlayerCore

final class AppState: ObservableObject {
    enum Phase: Equatable {
        case idle
        case scanning
        case done
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var index: LibraryIndex?
    @Published private(set) var progress: ScanProgress?
    @Published private(set) var currentLibraryPath: String?
    @Published private(set) var cacheError: String?
    /// 封面解析器（扫描完成后创建）：目录 jpg → 内嵌封面 → 占位；主色取色。
    @Published private(set) var coverResolver: CoverResolver?

    // MARK: 界面导航（M3）

    /// 当前目录（从曲库根开始的目录名路径；空数组 = 根）。变化即写入「上次目录」。
    @Published var currentPath: [String] = [] {
        didSet {
            guard oldValue != currentPath else { return }
            UserDefaults.standard.set(currentPath, forKey: PlayerDefaults.lastDirectory)
        }
    }
    /// 全曲库搜索词（非空时主区显示搜索结果）。
    @Published var searchText: String = ""
    /// 只看有问题的曲目（对目录网格 / 曲目列表 / 搜索生效）。
    @Published var onlyProblems: Bool = false
    /// 问题面板里点开的类别（非 nil 时主区显示该类别的全部曲目）。
    @Published var problemCategory: ProblemCategory?
    @Published var showProblemPanel: Bool = false
    /// 沉浸播放页是否展开。
    @Published var isImmersive: Bool = false
    /// 问题面板「定位」后要高亮并滚动到的曲目 relativePath（一次性）。
    @Published var flashTrack: String?
    /// 顶部提示条（如「上次播放的曲目已不存在」）；可手动关闭。
    @Published var notice: String?
    /// 曲库所在卷已卸载（U 盘拔出）：RootView 显示「U 盘已拔出」空状态。
    @Published private(set) var isLibraryUnmounted = false

    // MARK: 歌单（只读：卡根 `_explaylist_data/*.m3u`，见 docs/devices.md §5）

    /// 卡上歌单（按文件名排序；扫描时现读，不进索引缓存）。
    @Published private(set) var playlists: [Playlist] = []
    /// fileName → 与曲库对齐后的歌单（行状态：曲目 / 缺文件 / 无法解析）。
    @Published private(set) var resolvedPlaylists: [String: ResolvedPlaylist] = [:]
    /// 当前选中的歌单 fileName（`abc.m3u`）；nil = 不在歌单视图。
    @Published var selectedPlaylist: String?

    /// 当前选中歌单的对齐结果（未选中 / 已失效 → nil）。
    var currentPlaylist: ResolvedPlaylist? {
        guard let selectedPlaylist else { return nil }
        return resolvedPlaylists[selectedPlaylist]
    }

    static let libraryPathKey = "libraryPath"

    /// 播放控制器（M2 起）：扫描完成后注入曲库索引。
    let player = PlaybackController()

    // MARK: 派生数据

    var problemSummary: ProblemSummary? {
        index.map { ProblemSummary(index: $0) }
    }

    /// 当前目录节点；路径失效时返回 nil。
    var currentFolder: FolderNode? {
        guard let root = index?.root else { return nil }
        return Self.folder(at: currentPath, in: root)
    }

    static func folder(at path: [String], in root: FolderNode) -> FolderNode? {
        var node = root
        for name in path {
            guard let next = node.children.first(where: { $0.name == name }) else { return nil }
            node = next
        }
        return node
    }

    // MARK: 导航动作

    /// 切到某个目录（侧栏或面包屑）；同时退出搜索与问题类别视图。
    func navigate(to path: [String]) {
        guard let root = index?.root, Self.folder(at: path, in: root) != nil else { return }
        currentPath = path
        searchText = ""
        problemCategory = nil
        selectedPlaylist = nil
    }

    /// 打开歌单（只读）：切到歌单视图，退出搜索 / 问题类别 / 筛选 / 问题面板。
    func openPlaylist(fileName: String) {
        guard resolvedPlaylists[fileName] != nil else { return }
        selectedPlaylist = fileName
        searchText = ""
        problemCategory = nil
        onlyProblems = false
        flashTrack = nil
        showProblemPanel = false
    }

    /// 从问题面板点开某个类别：主区显示该类别下全部曲目。
    func openProblemCategory(_ category: ProblemCategory) {
        searchText = ""
        onlyProblems = false
        problemCategory = category
        showProblemPanel = false
        selectedPlaylist = nil
    }

    func clearProblemCategory() {
        problemCategory = nil
    }

    /// 问题面板里的「定位」：跳到曲目所在目录、清掉筛选并高亮该行。
    func locate(relativePath: String) {
        let components = relativePath.split(separator: "/").map(String.init)
        guard !components.isEmpty else { return }
        let folderPath = Array(components.dropLast())
        if let root = index?.root, Self.folder(at: folderPath, in: root) == nil { return }
        currentPath = folderPath
        searchText = ""
        problemCategory = nil
        selectedPlaylist = nil
        onlyProblems = false
        showProblemPanel = false
        flashTrack = relativePath
    }

    func clearFlash(_ relativePath: String) {
        if flashTrack == relativePath { flashTrack = nil }
    }

    private let cacheStore = IndexCacheStore()
    private var scanToken = 0
    private var workspaceObservers: [NSObjectProtocol] = []

    /// 为什么扫描：决定扫完之后怎么处理导航 / 续播。
    enum ScanReason {
        /// 启动或换曲库：恢复上次目录与上次曲目 / 进度（换曲库时记忆已清空，等于从头开始）。
        case launch
        /// 手动「重新扫描」：回到根目录，不恢复续播。
        case manual
        /// U 盘重新插入：停留在原目录，并恢复上次曲目 / 进度（保持暂停）。
        case remount
    }

    static let shared = AppState()

    private init() {
        observeVolumeMounts()
        if let path = UserDefaults.standard.string(forKey: Self.libraryPathKey), !path.isEmpty {
            currentLibraryPath = path
            startScan(path: path, reason: .launch)
        }
    }

    func chooseLibrary() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.prompt = "选择曲库"
        panel.message = "选择 U 盘（或任意包含 FLAC / MP3 的文件夹）作为曲库"
        panel.directoryURL = URL(fileURLWithPath: "/Volumes", isDirectory: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let isSameLibrary = (url.path == currentLibraryPath)
        UserDefaults.standard.set(url.path, forKey: Self.libraryPathKey)
        if !isSameLibrary {
            // 换曲库：清掉上一曲库的续播与目录记忆，避免串库。
            let defaults = UserDefaults.standard
            defaults.removeObject(forKey: PlayerDefaults.lastTrackPath)
            defaults.removeObject(forKey: PlayerDefaults.lastPosition)
            defaults.removeObject(forKey: PlayerDefaults.lastDirectory)
        }
        currentLibraryPath = url.path
        isLibraryUnmounted = false
        notice = nil
        selectedPlaylist = nil
        startScan(path: url.path, reason: .manual)
    }

    func rescan() {
        if let path = currentLibraryPath, FileManager.default.fileExists(atPath: path) {
            startScan(path: path, reason: .manual)
        } else {
            chooseLibrary()
        }
    }

    func startScan(path: String, reason: ScanReason = .manual) {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
            phase = .failed("未找到曲库：\(path)\n请插入 U 盘，或重新选择文件夹。")
            return
        }

        scanToken += 1
        let token = scanToken
        phase = .scanning
        index = nil
        playlists = []
        resolvedPlaylists = [:]
        cacheError = nil
        notice = nil
        showProblemPanel = false
        isImmersive = false
        progress = ScanProgress(filesFound: 0, filesProcessed: 0, currentPath: "")

        let previous = cacheStore.load(rootPath: path)
        let scanner = LibraryScanner(rootURL: URL(fileURLWithPath: path, isDirectory: true))

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                let result = try scanner.scan(previous: previous) { p in
                    DispatchQueue.main.async {
                        guard let self, self.scanToken == token else { return }
                        self.progress = p
                    }
                }
                // 歌单文件很小：跟扫描同一后台闭包现读现对齐，不进 IndexSnapshot 缓存（m3u 改了不会陈旧）。
                let rootURL = URL(fileURLWithPath: result.rootPath, isDirectory: true)
                let loadedPlaylists = PlaylistReader.load(rootURL: rootURL)
                let tracksByPath = Dictionary(uniqueKeysWithValues: result.tracks.map { ($0.relativePath, $0) })
                var resolvedPlaylists: [String: ResolvedPlaylist] = [:]
                for playlist in loadedPlaylists {
                    resolvedPlaylists[playlist.fileName] = PlaylistResolver.resolve(playlist, tracksByPath: tracksByPath)
                }
                DispatchQueue.main.async {
                    guard let self, self.scanToken == token else { return }
                    self.player.setLibrary(result)
                    self.coverResolver = CoverResolver(rootURL: URL(fileURLWithPath: result.rootPath, isDirectory: true))
                    self.player.artworkProvider = { [weak self] track in
                        self?.coverResolver?.coverImage(for: track)
                    }
                    self.index = result
                    self.searchText = ""
                    self.onlyProblems = false
                    self.problemCategory = nil
                    self.showProblemPanel = false
                    self.isImmersive = false
                    self.flashTrack = nil
                    self.playlists = loadedPlaylists
                    self.resolvedPlaylists = resolvedPlaylists
                    // 选中的歌单还在就原地刷新，不在了回目录根
                    if let selected = self.selectedPlaylist, resolvedPlaylists[selected] == nil {
                        self.selectedPlaylist = nil
                    }
                    switch reason {
                    case .launch:
                        self.restoreNavigation(in: result)
                        self.restoreResumeState(in: result)
                    case .remount:
                        // 停留在原目录（失效则回根），并恢复上次曲目 / 进度（保持暂停）。
                        if Self.folder(at: self.currentPath, in: result.root) == nil {
                            self.currentPath = []
                        }
                        self.restoreResumeState(in: result)
                    case .manual:
                        self.currentPath = []
                    }
                    self.isLibraryUnmounted = false
                    self.phase = .done
                    self.progress = nil
                    do {
                        try self.cacheStore.save(
                            rootPath: result.rootPath,
                            generatedAt: result.generatedAt,
                            tracks: result.tracks
                        )
                    } catch {
                        // 缓存写失败不影响本次浏览，但要在界面明说
                        self.cacheError = "索引缓存写入失败：\(error.localizedDescription)"
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    guard let self, self.scanToken == token else { return }
                    self.phase = .failed("扫描失败：\(error.localizedDescription)")
                }
            }
        }
    }

    // MARK: - U 盘拔插（M6）

    private func observeVolumeMounts() {
        let center = NSWorkspace.shared.notificationCenter
        let willUnmount = center.addObserver(forName: NSWorkspace.willUnmountNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, let volumeURL = Self.volumeURL(from: note), self.isLibrary(onVolume: volumeURL) else { return }
            // 卸载前先暂停，避免播放中对即将消失的卷继续读取。
            self.player.pauseForSystemEvent()
        }
        let didUnmount = center.addObserver(forName: NSWorkspace.didUnmountNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, let volumeURL = Self.volumeURL(from: note), self.isLibrary(onVolume: volumeURL) else { return }
            self.player.pauseForSystemEvent()
            self.isLibraryUnmounted = true
            self.showProblemPanel = false
            self.isImmersive = false
        }
        let didMount = center.addObserver(forName: NSWorkspace.didMountNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, self.isLibraryUnmounted,
                  let volumeURL = Self.volumeURL(from: note), self.isLibrary(onVolume: volumeURL) else { return }
            self.remountIfAvailable()
        }
        workspaceObservers = [willUnmount, didUnmount, didMount]
    }

    private static func volumeURL(from note: Notification) -> URL? {
        note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL
    }

    /// 曲库路径是否就在这个卷上（等于卷根，或在其子目录里）。
    private func isLibrary(onVolume volumeURL: URL) -> Bool {
        guard let libraryPath = currentLibraryPath else { return false }
        let volume = volumeURL.standardizedFileURL.path
        let library = URL(fileURLWithPath: libraryPath).standardizedFileURL.path
        return library == volume || library.hasPrefix(volume.hasSuffix("/") ? volume : volume + "/")
    }

    private func remountIfAvailable() {
        guard let path = currentLibraryPath else { return }
        if FileManager.default.fileExists(atPath: path) {
            isLibraryUnmounted = false
            startScan(path: path, reason: .remount)
        } else {
            // 挂载通知有时早于文件系统可用，稍等一次再试。
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                guard let self, self.isLibraryUnmounted, FileManager.default.fileExists(atPath: path) else { return }
                self.isLibraryUnmounted = false
                self.startScan(path: path, reason: .remount)
            }
        }
    }

    // MARK: - 启动恢复（M6：上次目录 + 上次曲目 / 位置）

    private func restoreNavigation(in index: LibraryIndex) {
        let saved = UserDefaults.standard.stringArray(forKey: PlayerDefaults.lastDirectory) ?? []
        if Self.folder(at: saved, in: index.root) != nil {
            currentPath = saved
        } else {
            currentPath = []
        }
    }

    private func restoreResumeState(in index: LibraryIndex) {
        let defaults = UserDefaults.standard
        guard let path = defaults.string(forKey: PlayerDefaults.lastTrackPath), !path.isEmpty else { return }
        let position = max(0, defaults.double(forKey: PlayerDefaults.lastPosition))
        guard let track = index.tracks.first(where: { $0.relativePath == path }) else {
            // 上次曲目已不在曲库里：清掉记录，只保留上次目录（已由 restoreNavigation 恢复），并提示。
            defaults.removeObject(forKey: PlayerDefaults.lastTrackPath)
            defaults.removeObject(forKey: PlayerDefaults.lastPosition)
            notice = "上次播放的曲目已不存在"
            return
        }
        let components = path.split(separator: "/").map(String.init)
        let folderPath = Array(components.dropLast())
        guard let folder = Self.folder(at: folderPath, in: index.root) else { return }
        let queue = folder.tracks.map(\.relativePath)
        guard let start = queue.firstIndex(of: path) else { return }
        player.restore(track: track, position: position, queueTrackIDs: queue, startAt: start)
    }
}
