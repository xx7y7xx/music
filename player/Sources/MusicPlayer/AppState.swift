import SwiftUI
import AppKit
import os
import PlayerCore

final class AppState: ObservableObject {
    enum Phase: Equatable {
        case idle
        /// 缓存首屏加载中（`.launch` / `.remount` 且缓存文件存在）：RootView 只铺窗口底色，通常几十毫秒。
        case restoringCache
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

    // MARK: 启动缓存首屏与后台刷新（2027-01-01 启动优化）

    /// 后台刷新状态：缓存首屏已在显示、后台扫描进行中时为非 nil；nil = 没在刷新。
    struct BackgroundRefresh: Equatable {
        var progress: ScanProgress?
        var startedAt: Date
        /// 首屏显示的缓存快照生成时间。
        var sourceGeneratedAt: Date
    }

    @Published private(set) var backgroundRefresh: BackgroundRefresh?
    /// 后台刷新失败提示（不清界面；LibraryView 橙色提示条，可手动关闭）。
    @Published var refreshError: String?
    /// 最近一次扫描的统计（日志 / 提示用）。
    @Published private(set) var lastScanStats: ScanStats?
    /// 启动时是否在后台检查更新（默认开；只影响启动，不影响 U 盘重插与手动重新扫描）。
    @Published var isStartupCheckUpdatesEnabled: Bool {
        didSet {
            guard oldValue != isStartupCheckUpdatesEnabled else { return }
            UserDefaults.standard.set(isStartupCheckUpdatesEnabled, forKey: PlayerDefaults.startupCheckUpdates)
        }
    }

    private let scanLogger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "MusicPlayer", category: "scan")

    // MARK: 资料库视图（专辑 / 艺术家 / 歌曲）

    /// 主区内容路由 / 侧栏分区：类型已下沉到 PlayerCore（`PlayerCore.LibraryRoute` / `LibrarySection`）。
    typealias LibraryRoute = PlayerCore.LibraryRoute
    typealias LibrarySection = PlayerCore.LibrarySection

    @Published var libraryRoute: LibraryRoute = .albums
    /// 从索引派生出的专辑 / 艺术家 / 歌曲目录（扫描完成后构建；纯计算，不写盘）。
    @Published private(set) var catalog: LibraryCatalog?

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

    // MARK: 歌单编辑（方案 B：只写 `_explaylist_data/*.m3u`）

    enum PlaylistDialog: Equatable {
        case error(title: String, message: String)
        case confirmDelete(fileName: String)
        case unsaved(name: String)
    }

    private enum PendingPlaylistAction {
        case navigate([String])
        case openLibrary(LibraryRoute)
        case openPlaylist(String)
        case openProblemCategory(ProblemCategory)
        case locate(String)
        case rescan
        case chooseLibrary
        case newPlaylist
        case closeDraft
    }

    /// 编辑中的歌单草稿（非 nil = 主区显示 PlaylistEditorView）
    @Published var playlistDraft: PlaylistDraft?
    /// 错误 / 删除确认 / 未保存确认
    @Published var playlistDialog: PlaylistDialog?
    private var pendingPlaylistAction: PendingPlaylistAction?
    /// 每次读卡时记录的各歌单文件 sha256（打开草稿 / 快捷添加时做外部变更检测）
    private var playlistHashes: [String: String] = [:]

    /// 有未保存的歌单修改
    var hasUnsavedPlaylistDraft: Bool { playlistDraft?.isDirty == true }

    /// 当前曲库根 URL（写盘用）
    private var libraryRootURL: URL? {
        index.map { URL(fileURLWithPath: $0.rootPath, isDirectory: true) }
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
        index?.root.folder(at: currentPath)
    }

    // MARK: 导航动作

    /// 切到某个目录（侧栏或面包屑）；同时退出搜索与问题类别视图。有未保存草稿先确认。
    func navigate(to path: [String]) {
        guard let root = index?.root, root.folder(at: path) != nil else { return }
        if hasUnsavedPlaylistDraft {
            promptUnsaved(action: .navigate(path))
            return
        }
        performNavigate(to: path)
    }

    private func performNavigate(to path: [String]) {
        guard let root = index?.root, root.folder(at: path) != nil else { return }
        playlistDraft = nil
        currentPath = path
        searchText = ""
        problemCategory = nil
        selectedPlaylist = nil
        libraryRoute = .folders
    }

    /// 当前应高亮的侧栏「资料库」分区；主区被歌单 / 问题类别 / 搜索 / 歌单编辑占用或停在目录视图时为 nil。
    var highlightedLibrarySection: LibrarySection? {
        LibraryNavigation.highlightedSection(
            route: libraryRoute,
            hasPlaylistDraft: playlistDraft != nil,
            problemCategory: problemCategory,
            selectedPlaylist: selectedPlaylist,
            searchText: searchText
        )
    }

    /// 进入资料库视图（专辑 / 艺术家 / 歌曲 / 专辑详情 / 艺术家详情）。有未保存歌单草稿先确认。
    func openLibrary(_ route: LibraryRoute) {
        guard index != nil, let catalog else { return }
        switch route {
        case .album(let id): guard catalog.album(id: id) != nil else { return }
        case .artist(let id): guard catalog.artist(id: id) != nil else { return }
        default: break
        }
        if hasUnsavedPlaylistDraft {
            promptUnsaved(action: .openLibrary(route))
            return
        }
        performOpenLibrary(route)
    }

    private func performOpenLibrary(_ route: LibraryRoute) {
        playlistDraft = nil
        selectedPlaylist = nil
        problemCategory = nil
        searchText = ""
        flashTrack = nil
        showProblemPanel = false
        libraryRoute = route
    }

    /// 重扫 / 换库后校验当前资料库路由是否还成立；不成立就回专辑墙。
    private func validateLibraryRoute() {
        libraryRoute = LibraryNavigation.validatedRoute(libraryRoute, catalog: catalog)
    }

    /// 打开歌单：切到歌单视图，退出搜索 / 问题类别 / 筛选 / 问题面板。有未保存草稿先确认。
    func openPlaylist(fileName: String) {
        if playlistDraft?.originalFileName == fileName { return } // 正在编辑这个歌单：留在编辑器
        guard resolvedPlaylists[fileName] != nil else { return }
        if hasUnsavedPlaylistDraft {
            promptUnsaved(action: .openPlaylist(fileName))
            return
        }
        performOpenPlaylist(fileName: fileName)
    }

    private func performOpenPlaylist(fileName: String) {
        guard resolvedPlaylists[fileName] != nil else { return }
        playlistDraft = nil
        selectedPlaylist = fileName
        searchText = ""
        problemCategory = nil
        onlyProblems = false
        flashTrack = nil
        showProblemPanel = false
    }

    /// 从问题面板点开某个类别：主区显示该类别下全部曲目。有未保存草稿先确认。
    func openProblemCategory(_ category: ProblemCategory) {
        if hasUnsavedPlaylistDraft {
            promptUnsaved(action: .openProblemCategory(category))
            return
        }
        performOpenProblemCategory(category)
    }

    private func performOpenProblemCategory(_ category: ProblemCategory) {
        playlistDraft = nil
        searchText = ""
        onlyProblems = false
        problemCategory = category
        showProblemPanel = false
        selectedPlaylist = nil
    }

    func clearProblemCategory() {
        problemCategory = nil
    }

    /// 问题面板里的「定位」：跳到曲目所在目录、清掉筛选并高亮该行。有未保存草稿先确认。
    func locate(relativePath: String) {
        guard let root = index?.root,
              LibraryNavigation.folderPath(forTrackAt: relativePath, root: root) != nil else { return }
        if hasUnsavedPlaylistDraft {
            promptUnsaved(action: .locate(relativePath))
            return
        }
        performLocate(relativePath: relativePath)
    }

    private func performLocate(relativePath: String) {
        guard let root = index?.root,
              let folderPath = LibraryNavigation.folderPath(forTrackAt: relativePath, root: root) else { return }
        playlistDraft = nil
        currentPath = folderPath
        searchText = ""
        problemCategory = nil
        selectedPlaylist = nil
        libraryRoute = .folders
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
        isStartupCheckUpdatesEnabled = PlayerDefaults.isStartupCheckUpdatesEnabled
        observeVolumeMounts()
        if let path = UserDefaults.standard.string(forKey: Self.libraryPathKey), !path.isEmpty {
            currentLibraryPath = path
            startScan(path: path, reason: .launch)
        }
    }

    func chooseLibrary() {
        if hasUnsavedPlaylistDraft {
            promptUnsaved(action: .chooseLibrary)
            return
        }
        performChooseLibrary()
    }

    private func performChooseLibrary() {
        playlistDraft = nil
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
        if hasUnsavedPlaylistDraft {
            promptUnsaved(action: .rescan)
            return
        }
        performRescan()
    }

    private func performRescan() {
        playlistDraft = nil
        if let path = currentLibraryPath, FileManager.default.fileExists(atPath: path) {
            startScan(path: path, reason: .manual)
        } else {
            performChooseLibrary()
        }
    }

    func startScan(path: String, reason: ScanReason = .manual) {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
            phase = .failed("未找到曲库：\(path)\n请插入 U 盘，或重新选择文件夹。")
            return
        }

        let droppedDraft = playlistDraft != nil
        playlistDraft = nil
        pendingPlaylistAction = nil
        playlistDialog = nil

        scanToken += 1
        let token = scanToken
        backgroundRefresh = nil
        refreshError = nil
        cacheError = nil
        notice = droppedDraft ? "重新扫描：未保存的歌单修改已丢弃" : nil
        showProblemPanel = false
        isImmersive = false

        if reason == .launch || reason == .remount {
            startCacheFirstScan(path: path, reason: reason, token: token)
        } else {
            startFullScreenScan(path: path, reason: reason, token: token)
        }
    }

    // MARK: - 启动扫描（路径 A：缓存首屏 + 后台刷新 / 路径 B：全屏扫描）

    /// 路径 A：`.launch` / `.remount` 先显示缓存快照重建的资料库，扫描退到后台低 IO 优先级运行。
    private func startCacheFirstScan(path: String, reason: ScanReason, token: Int) {
        guard FileManager.default.fileExists(atPath: cacheStore.cacheFileURL(forRootPath: path).path) else {
            // 没有缓存文件：没东西可先显示，走全屏扫描
            startFullScreenScan(path: path, reason: reason, token: token)
            return
        }
        // 读缓存通常只要几十毫秒：期间显示窗口底色空白，避免闪「尚未选择曲库」/ 全屏扫描页
        phase = .restoringCache
        let rootURL = URL(fileURLWithPath: path, isDirectory: true)
        let store = cacheStore
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let snapshot = store.load(rootPath: path) else {
                // 缓存损坏 / schema 不符：退回全屏扫描（现状行为）
                DispatchQueue.main.async {
                    guard let self, self.scanToken == token else { return }
                    self.startFullScreenScan(path: path, reason: reason, token: token)
                }
                return
            }
            let cachedIndex = LibraryIndex.fromSnapshot(snapshot)
            let cachedCatalog = LibraryCatalog(tracks: cachedIndex.tracks)
            DispatchQueue.main.async {
                guard let self, self.scanToken == token else { return }
                self.applyCachedDisplay(
                    cachedIndex: cachedIndex,
                    cachedCatalog: cachedCatalog,
                    snapshot: snapshot,
                    rootURL: rootURL,
                    reason: reason,
                    token: token
                )
            }
        }
    }

    /// 缓存首屏：用缓存索引立即替换界面状态，再决定是否后台刷新 / 恢复续播。
    private func applyCachedDisplay(
        cachedIndex: LibraryIndex,
        cachedCatalog: LibraryCatalog,
        snapshot: IndexSnapshot,
        rootURL: URL,
        reason: ScanReason,
        token: Int
    ) {
        player.setLibrary(cachedIndex)
        coverResolver = CoverResolver(rootURL: rootURL)
        player.artworkProvider = { [weak self] track in
            self?.coverResolver?.coverImage(for: track)
        }
        catalog = cachedCatalog
        index = cachedIndex
        progress = nil
        isLibraryUnmounted = false
        phase = .done

        let shouldRefresh = reason == .remount || isStartupCheckUpdatesEnabled
        backgroundRefresh = shouldRefresh
            ? BackgroundRefresh(progress: nil, startedAt: Date(), sourceGeneratedAt: snapshot.generatedAt)
            : nil

        // 续播恢复放到下一轮 runloop：restore 里 engine.load 是同步磁盘读，别挡首帧渲染。
        DispatchQueue.main.async { [weak self] in
            guard let self, self.scanToken == token else { return }
            self.restoreNavigationAndResume(reason: reason, index: cachedIndex)
        }

        if shouldRefresh {
            startBackgroundRefresh(
                path: rootURL.path,
                snapshot: snapshot,
                cachedIndex: cachedIndex,
                rootURL: rootURL,
                token: token
            )
        }
    }

    /// 在自建线程上跑扫描任务：dispatch 全局队列的 worker 线程上 `setiopolicy_np` 返回 EINVAL
    /// （2027-01-01 本机实测），设不上 IOPOL_THROTTLE，所以扫描用独立 Thread（`IOThrottle` 只在自建线程上生效）。
    private func runOnScanThread(_ body: @escaping () -> Void) {
        let thread = Thread(block: body)
        thread.name = "MusicPlayer.scan"
        thread.start()
    }

    /// 后台刷新：节流 IO 跑扫描；完成只换数据（不重置导航 / 搜索 / 歌单草稿 / 播放）。
    private func startBackgroundRefresh(
        path: String,
        snapshot: IndexSnapshot,
        cachedIndex: LibraryIndex,
        rootURL: URL,
        token: Int
    ) {
        let store = cacheStore
        runOnScanThread { [weak self] in
            let savedPolicy = IOThrottle.enable()
            defer { IOThrottle.restore(savedPolicy) }
            let throttled = savedPolicy >= 0

            // 歌单只有几 KB：先按缓存曲目对齐发布一次，侧栏歌单区不必等整个扫描。
            let earlyPlaylists = Self.playlistSnapshot(rootPath: path, tracks: cachedIndex.tracks)
            DispatchQueue.main.async {
                guard let self, self.scanToken == token else { return }
                self.publishPlaylists(earlyPlaylists)
            }

            let scanner = LibraryScanner(rootURL: rootURL)
            do {
                let result = try scanner.scan(previous: snapshot) { p in
                    DispatchQueue.main.async {
                        guard let self, self.scanToken == token else { return }
                        self.backgroundRefresh?.progress = p
                    }
                }
                let playlists = Self.playlistSnapshot(rootPath: result.rootPath, tracks: result.tracks)
                let catalog = LibraryCatalog(tracks: result.tracks)
                DispatchQueue.main.async {
                    guard let self, self.scanToken == token else { return }
                    self.applyBackgroundRefreshResult(result, catalog: catalog, playlists: playlists)
                    self.logScanStats(result.stats, throttled: throttled, source: "background")
                }
                // 缓存写盘放后台，不占主线程；失败回主线程提示（文案同现状）
                do {
                    try store.save(rootPath: result.rootPath, generatedAt: result.generatedAt, tracks: result.tracks)
                } catch {
                    DispatchQueue.main.async {
                        guard let self, self.scanToken == token else { return }
                        self.cacheError = "索引缓存写入失败：\(error.localizedDescription)"
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    guard let self, self.scanToken == token else { return }
                    self.finishBackgroundRefreshFailure(error)
                }
            }
        }
    }

    /// 后台刷新完成：只换数据，不重置用户操作（导航 / 搜索 / 筛选 / 沉浸页 / 歌单草稿 / 播放）。
    private func applyBackgroundRefreshResult(
        _ result: LibraryIndex,
        catalog newCatalog: LibraryCatalog,
        playlists snapshot: (playlists: [Playlist], resolved: [String: ResolvedPlaylist], hashes: [String: String])
    ) {
        player.updateLibrary(result)
        coverResolver = CoverResolver(rootURL: URL(fileURLWithPath: result.rootPath, isDirectory: true))
        player.artworkProvider = { [weak self] track in
            self?.coverResolver?.coverImage(for: track)
        }
        catalog = newCatalog
        index = result
        publishPlaylists(snapshot)
        if !currentPath.isEmpty, result.root.folder(at: currentPath) == nil {
            currentPath = []
        }
        validateLibraryRoute()
        lastScanStats = result.stats
        backgroundRefresh = nil
    }

    private func finishBackgroundRefreshFailure(_ error: Error) {
        let sourceGeneratedAt = backgroundRefresh?.sourceGeneratedAt
        backgroundRefresh = nil
        // U 盘已拔出由拔出空状态接管，不再叠刷新失败提示
        guard !isLibraryUnmounted else { return }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        let stamp = sourceGeneratedAt.map { formatter.string(from: $0) } ?? "未知时间"
        refreshError = "后台刷新失败：\(error.localizedDescription)（当前显示的是上次缓存，生成于 \(stamp)）"
    }

    private func publishPlaylists(
        _ snapshot: (playlists: [Playlist], resolved: [String: ResolvedPlaylist], hashes: [String: String])
    ) {
        playlists = snapshot.playlists
        resolvedPlaylists = snapshot.resolved
        playlistHashes = snapshot.hashes
        if let selected = selectedPlaylist, snapshot.resolved[selected] == nil {
            selectedPlaylist = nil
        }
    }

    /// 路径 B：全屏扫描页（无缓存 / 手动重扫 / 换曲库）。行为与 2027-01-01 之前一致。
    private func startFullScreenScan(path: String, reason: ScanReason, token: Int) {
        guard scanToken == token else { return }
        phase = .scanning
        index = nil
        catalog = nil
        playlists = []
        resolvedPlaylists = [:]
        playlistHashes = [:]
        progress = ScanProgress(filesFound: 0, filesProcessed: 0, currentPath: "")

        let store = cacheStore
        let scanner = LibraryScanner(rootURL: URL(fileURLWithPath: path, isDirectory: true))

        runOnScanThread { [weak self] in
            let savedPolicy = IOThrottle.enable()
            defer { IOThrottle.restore(savedPolicy) }
            let throttled = savedPolicy >= 0

            let previous = store.load(rootPath: path)
            do {
                let result = try scanner.scan(previous: previous) { p in
                    DispatchQueue.main.async {
                        guard let self, self.scanToken == token else { return }
                        self.progress = p
                    }
                }
                // 歌单文件很小：跟扫描同一后台闭包现读现对齐，不进 IndexSnapshot 缓存（m3u 改了不会陈旧）。
                let snapshot = Self.playlistSnapshot(rootPath: result.rootPath, tracks: result.tracks)
                let catalog = LibraryCatalog(tracks: result.tracks)
                DispatchQueue.main.async {
                    guard let self, self.scanToken == token else { return }
                    self.applyFullScreenScanResult(result, catalog: catalog, playlists: snapshot, reason: reason)
                    self.logScanStats(result.stats, throttled: throttled, source: "fullscreen")
                }
                do {
                    try store.save(rootPath: result.rootPath, generatedAt: result.generatedAt, tracks: result.tracks)
                } catch {
                    DispatchQueue.main.async {
                        guard let self, self.scanToken == token else { return }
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

    /// 全屏扫描完成：保留 2027-01-01 之前的行为（整串重置 + 按 reason 恢复 / 回根）。
    private func applyFullScreenScanResult(
        _ result: LibraryIndex,
        catalog newCatalog: LibraryCatalog,
        playlists snapshot: (playlists: [Playlist], resolved: [String: ResolvedPlaylist], hashes: [String: String]),
        reason: ScanReason
    ) {
        player.setLibrary(result)
        coverResolver = CoverResolver(rootURL: URL(fileURLWithPath: result.rootPath, isDirectory: true))
        player.artworkProvider = { [weak self] track in
            self?.coverResolver?.coverImage(for: track)
        }
        catalog = newCatalog
        index = result
        searchText = ""
        onlyProblems = false
        problemCategory = nil
        showProblemPanel = false
        isImmersive = false
        flashTrack = nil
        playlists = snapshot.playlists
        resolvedPlaylists = snapshot.resolved
        playlistHashes = snapshot.hashes
        // 选中的歌单还在就原地刷新，不在了回目录根
        if let selected = selectedPlaylist, snapshot.resolved[selected] == nil {
            selectedPlaylist = nil
        }
        switch reason {
        case .launch, .remount:
            restoreNavigationAndResume(reason: reason, index: result)
        case .manual:
            currentPath = []
            libraryRoute = .albums
        }
        isLibraryUnmounted = false
        phase = .done
        progress = nil
        lastScanStats = result.stats
    }

    /// 启动 / 重挂的续播恢复（缓存首屏与全屏扫描共用）：
    /// 启动取上次目录；重挂停留在原目录（失效则回根）；两者都恢复上次曲目 / 进度（保持暂停）。
    private func restoreNavigationAndResume(reason: ScanReason, index: LibraryIndex) {
        let defaults = UserDefaults.standard
        let savedDirectory: [String]
        if reason == .launch {
            savedDirectory = defaults.stringArray(forKey: PlayerDefaults.lastDirectory) ?? []
        } else {
            savedDirectory = currentPath
        }
        let plan = ResumePlanner.plan(
            savedDirectory: savedDirectory,
            savedTrackPath: defaults.string(forKey: PlayerDefaults.lastTrackPath),
            savedPosition: defaults.double(forKey: PlayerDefaults.lastPosition),
            index: index
        )
        currentPath = plan.directory
        if let staleNotice = plan.staleTrackNotice {
            // 上次曲目已不在曲库里：清掉记录，只保留上次目录，并提示。
            defaults.removeObject(forKey: PlayerDefaults.lastTrackPath)
            defaults.removeObject(forKey: PlayerDefaults.lastPosition)
            notice = staleNotice
        }
        if let restore = plan.restore {
            player.restore(
                track: restore.track,
                position: restore.position,
                queueTrackIDs: restore.queueTrackIDs,
                startAt: restore.startIndex
            )
        }
        validateLibraryRoute()
    }

    private func logScanStats(_ stats: ScanStats, throttled: Bool, source: String) {
        let message = String(
            format: "source=%@ total=%.2fs enumerate=%.2fs header=%.2fs cacheHits=%d headerReads=%d throttled=%@",
            source, stats.elapsedSeconds, stats.enumerateSeconds, stats.headerSeconds,
            stats.cacheHits, stats.headerReads, throttled ? "yes" : "no"
        )
        scanLogger.info("[scan] \(message, privacy: .public)")
    }

    // MARK: - 歌单编辑动作（方案 B）

    func isPlaylistEditable(_ resolved: ResolvedPlaylist) -> Bool {
        PlaylistEditPolicy.isEditable(resolved)
    }

    func playlistEditLockReason(_ resolved: ResolvedPlaylist) -> String? {
        PlaylistEditPolicy.lockReason(resolved)
    }

    /// 可快捷添加的目标歌单（编辑中 / 锁定歌单不出现）
    var editablePlaylists: [Playlist] {
        PlaylistEditPolicy.editablePlaylists(
            playlists: playlists,
            resolved: resolvedPlaylists,
            isEditing: playlistDraft != nil
        )
    }

    func beginEditingPlaylist(fileName: String) {
        guard let resolved = resolvedPlaylists[fileName] else { return }
        if let reason = playlistEditLockReason(resolved) {
            playlistDialog = .error(title: "无法编辑", message: reason)
            return
        }
        guard let baseHash = playlistHashes[fileName] else {
            playlistDialog = .error(title: "无法编辑", message: "读取卡上歌单的哈希失败，请重新扫描后再试。")
            return
        }
        guard let draft = PlaylistDraft(playlist: resolved.playlist, baseHash: baseHash) else {
            playlistDialog = .error(title: "无法编辑", message: "这个歌单无法转成可编辑草稿。")
            return
        }
        playlistDraft = draft
        selectedPlaylist = fileName
        searchText = ""
        problemCategory = nil
        onlyProblems = false
        flashTrack = nil
        showProblemPanel = false
    }

    func requestNewPlaylist() {
        guard index != nil else { return }
        if hasUnsavedPlaylistDraft {
            promptUnsaved(action: .newPlaylist)
        } else {
            beginNewPlaylist()
        }
    }

    private func beginNewPlaylist() {
        guard index != nil else { return }
        playlistDraft = PlaylistDraft(name: defaultNewPlaylistName())
        selectedPlaylist = nil
        searchText = ""
        problemCategory = nil
        onlyProblems = false
        flashTrack = nil
        showProblemPanel = false
    }

    private func defaultNewPlaylistName() -> String {
        PlaylistEditPolicy.defaultNewPlaylistName(existingNames: playlists.map(\.name))
    }

    func updateDraftName(_ name: String) {
        guard var draft = playlistDraft else { return }
        draft.name = name
        playlistDraft = draft
    }

    func addTrackToDraft(_ track: Track) {
        guard var draft = playlistDraft else { return }
        do {
            try draft.append(relativePath: track.relativePath)
            playlistDraft = draft
        } catch {
            playlistDialog = .error(title: "无法添加", message: Self.message(for: error))
        }
    }

    func removeDraftRow(at index: Int) {
        guard var draft = playlistDraft, draft.rows.indices.contains(index) else { return }
        draft.remove(at: index)
        playlistDraft = draft
    }

    func moveDraftRows(fromOffsets: IndexSet, toOffset: Int) {
        guard var draft = playlistDraft else { return }
        draft.move(fromOffsets: fromOffsets, toOffset: toOffset)
        playlistDraft = draft
    }

    /// 保存当前草稿；成功则退出编辑、刷新歌单并选中写出的文件
    func saveEditingPlaylist() {
        _ = saveDraft()
    }

    @discardableResult
    private func saveDraft() -> Bool {
        guard let draft = playlistDraft else { return false }
        guard let index, let rootURL = libraryRootURL else {
            playlistDialog = .error(title: "保存失败", message: "曲库尚未就绪，无法写盘。")
            return false
        }
        let existing = playlists.map(\.fileName)
        let libraryPaths = Set(index.tracks.map(\.relativePath))
        do {
            let savedFileName = try PlaylistStore.save(
                draft: draft,
                rootURL: rootURL,
                existingFileNames: existing,
                libraryPaths: libraryPaths,
                backupRoot: PlaylistStore.defaultBackupRootURL()
            )
            playlistDraft = nil
            pendingPlaylistAction = nil
            reloadPlaylists()
            selectedPlaylist = savedFileName
            searchText = ""
            problemCategory = nil
            onlyProblems = false
            flashTrack = nil
            showProblemPanel = false
            notice = "已保存到 \(PlaylistReader.folderName)/\(savedFileName)；在设备上「全选删除歌单」后点「导入歌单」生效"
            return true
        } catch {
            playlistDialog = .error(title: "保存失败", message: Self.message(for: error))
            return false
        }
    }

    /// 取消编辑：有未保存改动先确认
    func cancelEditingPlaylist() {
        guard let draft = playlistDraft else { return }
        if draft.isDirty {
            promptUnsaved(action: .closeDraft)
        } else {
            playlistDraft = nil
        }
    }

    func requestDeletePlaylist(fileName: String) {
        if playlistDraft?.originalFileName == fileName {
            playlistDialog = .error(title: "无法删除", message: "这个歌单正在编辑中，请先保存或取消编辑，再删除。")
            return
        }
        playlistDialog = .confirmDelete(fileName: fileName)
    }

    func confirmDeletePlaylist(fileName: String) {
        playlistDialog = nil
        guard let rootURL = libraryRootURL else { return }
        do {
            _ = try PlaylistStore.delete(
                fileName: fileName,
                rootURL: rootURL,
                backupRoot: PlaylistStore.defaultBackupRootURL()
            )
            if selectedPlaylist == fileName { selectedPlaylist = nil }
            reloadPlaylists()
            let name = (fileName as NSString).deletingPathExtension
            notice = "已删除歌单「\(name)」（原文件已备份到本机 PlaylistBackups）；设备里的旧歌单需在设备上「全选删除歌单」后重新导入"
        } catch {
            playlistDialog = .error(title: "删除失败", message: Self.message(for: error))
        }
    }

    /// 曲目行右键「添加到歌单」：立即读改写卡上文件（校验 hash 防过期）
    func quickAddToPlaylist(fileName: String, track: Track) {
        guard playlistDraft == nil else { return }
        guard let index, let rootURL = libraryRootURL else { return }
        guard let resolved = resolvedPlaylists[fileName], isPlaylistEditable(resolved) else { return }
        let currentHash = (try? PlaylistStore.hashOfFile(rootURL: rootURL, fileName: fileName)) ?? nil
        do {
            let decision = try PlaylistEditPolicy.quickAddDecision(
                resolved: resolved,
                currentHash: currentHash,
                expectedHash: playlistHashes[fileName],
                track: track
            )
            switch decision {
            case .append(let draft):
                let savedFileName = try PlaylistStore.save(
                    draft: draft,
                    rootURL: rootURL,
                    existingFileNames: playlists.map(\.fileName),
                    libraryPaths: Set(index.tracks.map(\.relativePath)),
                    backupRoot: PlaylistStore.defaultBackupRootURL()
                )
                reloadPlaylists()
                let name = (savedFileName as NSString).deletingPathExtension
                notice = "已添加到歌单「\(name)」；在设备上「全选删除歌单」后点「导入歌单」生效"
            case .staleCard:
                reloadPlaylists()
                notice = "卡上歌单已变化，已刷新，请重试"
            case .locked(let message):
                playlistDialog = .error(title: "无法添加", message: message)
            case .alreadyInPlaylist(let noticeMessage):
                notice = noticeMessage
            }
        } catch {
            playlistDialog = .error(title: "添加失败", message: Self.message(for: error))
        }
    }

    // MARK: 歌单弹窗（确认 / 错误 / 未保存）

    func clearPlaylistDialog() {
        playlistDialog = nil
    }

    func cancelPendingPlaylistAlert() {
        pendingPlaylistAction = nil
        playlistDialog = nil
    }

    func discardPendingPlaylistAction() {
        let action = pendingPlaylistAction
        pendingPlaylistAction = nil
        playlistDialog = nil
        playlistDraft = nil
        if let action { performPending(action) }
    }

    func savePendingPlaylistAction() {
        guard let action = pendingPlaylistAction else {
            playlistDialog = nil
            return
        }
        pendingPlaylistAction = nil
        guard saveDraft() else { return } // 失败：草稿保留，error dialog 已设置
        playlistDialog = nil
        performPending(action)
    }

    private func promptUnsaved(action: PendingPlaylistAction) {
        pendingPlaylistAction = action
        playlistDialog = .unsaved(name: playlistDraft?.name ?? "")
    }

    private func performPending(_ action: PendingPlaylistAction) {
        switch action {
        case .navigate(let path): performNavigate(to: path)
        case .openLibrary(let route): performOpenLibrary(route)
        case .openPlaylist(let fileName): performOpenPlaylist(fileName: fileName)
        case .openProblemCategory(let category): performOpenProblemCategory(category)
        case .locate(let relativePath): performLocate(relativePath: relativePath)
        case .rescan: performRescan()
        case .chooseLibrary: performChooseLibrary()
        case .newPlaylist: beginNewPlaylist()
        case .closeDraft: playlistDraft = nil
        }
    }

    /// 退出 app 前调用（AppDelegate）：有未保存草稿时弹 NSAlert；返回 true = 可以退出
    func confirmTerminationWithUnsavedDraft() -> Bool {
        guard let draft = playlistDraft, draft.isDirty else {
            playlistDraft = nil
            return true
        }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "歌单「\(draft.name)」有未保存的修改"
        alert.informativeText = "退出前要保存吗？不保存将丢失本次修改。"
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "丢弃更改")
        alert.addButton(withTitle: "取消")
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            return saveDraft()
        case .alertSecondButtonReturn:
            playlistDraft = nil
            return true
        default:
            return false
        }
    }

    private static func message(for error: Error) -> String {
        if let localized = error as? LocalizedError, let description = localized.errorDescription {
            return description
        }
        return error.localizedDescription
    }

    /// 只重读歌单（不重扫全库）：保存 / 快捷添加 / 删除后调用
    func reloadPlaylists() {
        guard let index else { return }
        let snapshot = Self.playlistSnapshot(rootPath: index.rootPath, tracks: index.tracks)
        playlists = snapshot.playlists
        resolvedPlaylists = snapshot.resolved
        playlistHashes = snapshot.hashes
        if let selected = selectedPlaylist, snapshot.resolved[selected] == nil {
            selectedPlaylist = nil
        }
    }

    /// 读卡根 `_explaylist_data/*.m3u` + 各文件 sha256 + 与曲库索引对齐
    private static func playlistSnapshot(
        rootPath: String,
        tracks: [Track]
    ) -> (playlists: [Playlist], resolved: [String: ResolvedPlaylist], hashes: [String: String]) {
        let rootURL = URL(fileURLWithPath: rootPath, isDirectory: true)
        let loaded = PlaylistReader.load(rootURL: rootURL)
        let tracksByPath = Dictionary(uniqueKeysWithValues: tracks.map { ($0.relativePath, $0) })
        var resolved: [String: ResolvedPlaylist] = [:]
        var hashes: [String: String] = [:]
        for playlist in loaded {
            resolved[playlist.fileName] = PlaylistResolver.resolve(playlist, tracksByPath: tracksByPath)
            if let hash = (try? PlaylistStore.hashOfFile(rootURL: rootURL, fileName: playlist.fileName)) ?? nil {
                hashes[playlist.fileName] = hash
            }
        }
        return (loaded, resolved, hashes)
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
}
