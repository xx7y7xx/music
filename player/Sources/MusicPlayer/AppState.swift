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

    /// 当前目录（从曲库根开始的目录名路径；空数组 = 根）。
    @Published var currentPath: [String] = []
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
    }

    /// 从问题面板点开某个类别：主区显示该类别下全部曲目。
    func openProblemCategory(_ category: ProblemCategory) {
        searchText = ""
        onlyProblems = false
        problemCategory = category
        showProblemPanel = false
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
        onlyProblems = false
        showProblemPanel = false
        flashTrack = relativePath
    }

    func clearFlash(_ relativePath: String) {
        if flashTrack == relativePath { flashTrack = nil }
    }

    private let cacheStore = IndexCacheStore()
    private var scanToken = 0

    init() {
        if let path = UserDefaults.standard.string(forKey: Self.libraryPathKey), !path.isEmpty {
            currentLibraryPath = path
            startScan(path: path)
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
        UserDefaults.standard.set(url.path, forKey: Self.libraryPathKey)
        currentLibraryPath = url.path
        startScan(path: url.path)
    }

    func rescan() {
        if let path = currentLibraryPath, FileManager.default.fileExists(atPath: path) {
            startScan(path: path)
        } else {
            chooseLibrary()
        }
    }

    func startScan(path: String) {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
            phase = .failed("未找到曲库：\(path)\n请插入 U 盘，或重新选择文件夹。")
            return
        }

        scanToken += 1
        let token = scanToken
        phase = .scanning
        index = nil
        cacheError = nil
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
                DispatchQueue.main.async {
                    guard let self, self.scanToken == token else { return }
                    self.player.setLibrary(result)
                    self.coverResolver = CoverResolver(rootURL: URL(fileURLWithPath: result.rootPath, isDirectory: true))
                    self.index = result
                    self.currentPath = []
                    self.searchText = ""
                    self.onlyProblems = false
                    self.problemCategory = nil
                    self.showProblemPanel = false
                    self.isImmersive = false
                    self.flashTrack = nil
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
}
