# 播放器：启动先显缓存索引 + 后台刷新（启动扫描优化）

日期：2027-01-01
状态：已实施（2027-01-01；`npm run app:test` 171 tests / 21 suites 全绿、`npm run app:build`、`npm run typecheck` 通过；computer use 冒烟见 §6.5；代码改动未提交，等用户验收 / 指示）
依据：`docs/research/2026-12-31-player-startup-scan-research.md`（业界做法 + 现状诊断）、`docs/plans/2026-12-31-player-logic-unit-tests.md`（PlayerCore 纯类型先例）

## 1. 一句话

启动 / U 盘重插时不再进全屏扫描页：先把本地缓存快照重建的索引立刻显示出来（毫秒级，不碰 U 盘），扫描退到后台低 IO 优先级运行、完成后只做数据原子替换，不打断浏览 / 播放 / 歌单编辑；另加「启动时检查更新」开关（默认开）。**不缩短扫描本身**，只让扫描不再挡人、不再抢前台 IO。

## 2. 背景与现状（行号以 2027-01-01 工作区 effba9d 为准）

问题：MusicPlayer 启动卡在「正在扫描曲库… / 正在枚举目录…」。直接的诱因（P7 写盘占满 U 盘 IO）已消失，但链路本身仍是调研点名的反模式：

- `AppState.startScan`（335–454）：`phase = .scanning`、`index = nil`、`catalog = nil`（349–351）；`cacheStore.load` 在主线程解码 586 KB JSON（361）；扫描队列 `qos: .userInitiated`（364）；完成回调在主线程 `player.setLibrary(result)` + 整串重置（`searchText=""`、`onlyProblems=false`、`showProblemPanel=false`、`isImmersive=false`、`flashTrack=nil`、`playlistDraft=nil` 等在 `startScan` 开头 342–359）并在主线程 `cacheStore.save`（436–445）。
- `LibraryScanner.scan`（16–99）：阶段 1 单线程递归全量枚举（`collectDirectory` 132–195）；阶段 2 逐首比对 `fileSize` + `modifiedAt`，不命中就 `AudioMetadataReader.read` 读文件头（45–79）；`ScanStats` 只有总耗时（`Models.swift` 155–167）。
- `PlaybackController.setLibrary`（106–123）：会 `engine.stop()`、清空队列与当前曲目——后台刷新完成时若直接调用，会把用户正在播的歌停掉。
- `RootView`（17–27、58–62）：`phase == .done` 才显示 `LibraryView`，否则是 `scanningView` 全屏页。
- 缓存：`IndexCacheStore`（schema v2，`~/Library/Caches/MusicPlayer/index-<路径哈希>.json`），`IndexSnapshot` 存 `tracks`（含 `relativePath`、`fileSize`、`modifiedAt`、`hasLRC`、`folderHasImage` 等完整 `Track`）与 `generatedAt`，**不含目录树**（`Models.swift` 204–217 注释：目录树每次重扫重建）。

用户已拍板（2027-01-01）：

1. 范围：P1（缓存首屏 + 后台刷新）+ P2（降 IO 优先级 + 分阶段计时）+ P3（启动检查开关）**同批做**。
2. 续播恢复时机：**缓存首屏即恢复**（不刷新时等刷新完）。
3. P3 开关**默认开**。
4. 目录粒度增量、FSEvents 本批**不做**（见 §7）。

## 3. 原则与边界

1. **只读、不改写盘策略**：不动音频文件、不写标签、不改歌单写盘；索引缓存仍是可再生的本机缓存（`~/Library/Caches`）。
2. **缓存 schema 不变**（保持 v2）：不把目录树塞进 `IndexSnapshot`；缓存树由 `IndexSnapshot.tracks` 的 `relativePath` 纯计算重建（PlayerCore 纯函数，可单测），老缓存直接可用。
3. **刷新不打断用户**：后台刷新完成只换数据，不重置导航 / 搜索 / 筛选 / 沉浸页 / 歌单草稿 / 播放队列。
4. **显式失败**：刷新失败不清界面、不吞错——橙色提示条明说「当前显示的是上次缓存（生成于 …）」；无缓存 / 手动重扫路径保持全屏失败页。
5. **`@Published` 只在主线程写**；缓存读写、解码、建树、建 catalog、写缓存全部在后台线程。

## 4. PlayerCore 新增 / 修改

### 4.1 `LibraryIndex.fromSnapshot(_:)`（新文件 `PlayerCore/IndexRestore.swift`）

```swift
extension LibraryIndex {
    /// 从缓存快照重建索引（纯计算，不碰盘、不读 U 盘）。
    /// 目录树由 tracks[].relativePath 拼回；目录/曲目排序与 LibraryScanner 一致。
    public static func fromSnapshot(_ snapshot: IndexSnapshot) -> LibraryIndex
}
```

语义：

| 项 | 规则 |
|---|---|
| `rootPath` / `generatedAt` | 取快照原值（`generatedAt` 保持「这份数据是什么时候扫出来的」语义，供界面显示缓存时间） |
| `rootName` | `rootPath` 末段路径名（同 `LibraryScanner` 的 `rootURL.lastPathComponent`） |
| 目录树 | 按 `relativePath` 逐段补建中间目录；每个目录的子目录按 `localizedStandardCompare` 升序（同 `LibraryScanner.swift` 187），目录内曲目按 `fileName` 自然序（同 183） |
| 扁平 `tracks` | 与 `buildNode`（197–215）同序：本目录曲目在前，子目录递归在后（深度优先先序） |
| `FolderNode.hasImage` | 该目录直属曲目里任一 `folderHasImage == true` 即为 true（见 §8 已知差异：纯图无曲目录无法恢复） |
| `stats` | `ScanStats(totalAudioFiles: tracks.count, cacheHits: tracks.count, headerReads: 0, elapsedSeconds: 0)`（不参与界面展示，仅保持字段完整） |

### 4.2 `ScanStats` 增加分阶段计时（`Models.swift`）

```swift
public struct ScanStats: Equatable, Sendable {
    public var totalAudioFiles: Int
    public var cacheHits: Int
    public var headerReads: Int
    public var elapsedSeconds: Double
    /// 阶段 1 目录枚举耗时（秒）
    public var enumerateSeconds: Double
    /// 阶段 2 逐首取元数据耗时（秒）
    public var headerSeconds: Double

    public init(
        totalAudioFiles: Int, cacheHits: Int, headerReads: Int, elapsedSeconds: Double,
        enumerateSeconds: Double = 0, headerSeconds: Double = 0
    )
}
```

`LibraryScanner.scan` 在 `collectDirectory` 前后、阶段 2 循环前后各取一次 `Date()` 填入；`elapsedSeconds` 口径不变。新参数带默认值 0，既有构造点（`ResumePlannerTests.swift:40`）不改也能编译。

### 4.3 `IOThrottle`（新文件 `PlayerCore/IOThrottle.swift`）

```swift
import Darwin

/// 扫描线程降 IO 优先级（调研方案 E：setiopolicy_np + IOPOL_THROTTLE）。
public enum IOThrottle {
    /// 记录当前线程旧策略并设为 IOPOL_THROTTLE（IOPOL_TYPE_DISK / IOPOL_SCOPE_THREAD）。
    /// 返回旧策略供 restore；未能设置时返回 -1（不中止扫描，由调用方记日志）。
    public static func enable() -> Int32
    /// 恢复到 enable() 返回的旧策略；saved < 0 时什么也不做。
    public static func restore(_ saved: Int32)
}
```

注意（2027-01-01 实施时实测）：**dispatch 全局队列的 worker 线程上 `setiopolicy_np(IOPOL_TYPE_DISK, IOPOL_SCOPE_THREAD, IOPOL_THROTTLE)` 返回 EINVAL（errno 22）**，主线程与自建 `Thread`（pthread）上返回 0 正常；`DispatchQueue(label:).sync`（跑在调用线程）正常、`.async`（新 worker 线程）EINVAL。因此扫描任务改为跑在自建 `Thread`（`AppState.runOnScanThread`，线程名 `MusicPlayer.scan`）而不是 `.utility` 全局队列；线程结束即退出，无需担心复用。`IOThrottleTests` 同样在自建 `Thread` 里断言策略生效与恢复（dispatch worker 线程上测不出）。另外 `IOPOL_SCOPE_THREAD` 的设置仍必须 `defer restore`，以免污染线程后续任务。

## 5. MusicPlayer 改动

### 5.1 `PlaybackController.updateLibrary(_:)`

```swift
/// 后台刷新完成：只替换曲目映射与根 URL；不停播、不动队列与当前曲目（与 setLibrary 区分）。
func updateLibrary(_ index: LibraryIndex) {
    tracksByPath = Dictionary(uniqueKeysWithValues: index.tracks.map { ($0.relativePath, $0) })
    rootURL = URL(fileURLWithPath: index.rootPath, isDirectory: true)
}
```

`setLibrary`（106–123）保持原样，只给「无缓存 / 手动重扫」路径用。

### 5.2 `AppState` 状态新增

```swift
enum Phase: Equatable {
    case idle
    case restoringCache     // 新增：尝试读缓存首屏（.launch / .remount 且缓存文件存在）；RootView 显示窗口底色空白页
    case scanning
    case done
    case failed(String)
}

/// 后台刷新状态（缓存首屏已在显示时）；nil = 没有在刷新
struct BackgroundRefresh: Equatable {
    var progress: ScanProgress?
    var startedAt: Date
    /// 首屏显示的缓存快照生成时间
    var sourceGeneratedAt: Date
}

@Published private(set) var backgroundRefresh: BackgroundRefresh?
/// 后台刷新失败提示（与 cacheError 分开；LibraryView 橙色提示条）
@Published private(set) var refreshError: String?
/// 最近一次扫描统计（tooltip / 日志用）
@Published private(set) var lastScanStats: ScanStats?
/// P3：启动时检查更新（默认 true；didSet 写 UserDefaults）
@Published var isStartupCheckUpdatesEnabled: Bool
```

`PlayerDefaults` 新增 `static let startupCheckUpdates = "startupCheckUpdates"`；读取口径：`UserDefaults.standard.object(forKey:) as? Bool ?? true`（缺省视为开）。

### 5.3 `startScan` 拆成两条路径

入口校验、清草稿 / 弹窗 / token 递增、`cacheError = nil`、`refreshError = nil`、`notice`（丢草稿提示）等主线程前置逻辑不变（342–359）。之后按「是否缓存优先」分流：

`wantsCacheFirst = (reason == .launch || reason == .remount)`。

#### 路径 A：缓存首屏 + 后台刷新（`.launch` / `.remount`）

1. 主线程：若 `IndexCacheStore.cacheFileURL(forRootPath:)` 文件存在 → `phase = .restoringCache`（RootView 显示窗口底色空白，避免闪「尚未选择曲库」/全屏扫描页）；文件不存在 → 直接走路径 B。**不清 `index` / `catalog` / `progress`**（初启本就是 nil）。
2. 后台 `DispatchQueue.global(qos: .utility)`：
   - `let snapshot = cacheStore.load(rootPath: path)`（读 + 解码都在后台）。
   - 命中：`let cachedIndex = LibraryIndex.fromSnapshot(snapshot)`、`let cachedCatalog = LibraryCatalog(tracks: cachedIndex.tracks)`（`LibraryCatalog` 是 `Sendable` 纯值，可在后台建）。
   - 未命中 / 损坏 / schema 不符：转路径 B（回主线程置 `phase = .scanning` 后照原逻辑全屏扫描）。
3. 回主线程 `applyCachedDisplay`（guard `scanToken == token`）：
   - `player.setLibrary(cachedIndex)`（此刻尚无播放，等价于今天的首次注入）；`coverResolver = CoverResolver(rootURL:)`；注入 `player.artworkProvider`；`catalog = cachedCatalog`；`index = cachedIndex`；`isLibraryUnmounted = false`；`phase = .done`。
   - `backgroundRefresh = BackgroundRefresh(progress: nil, startedAt: Date(), sourceGeneratedAt: snapshot.generatedAt)`。
   - **续播恢复放到下一轮 runloop**（`DispatchQueue.main.async`）：`player.restore` 内部 `engine.load(url:)` 是同步磁盘读，放到首帧渲染之后再执行，避免挡首屏。恢复逻辑与现 `.launch` / `.remount` 分支逐字一致：
     - `.launch`：`savedDirectory = defaults.stringArray(lastDirectory) ?? []`；`.remount`：`savedDirectory = currentPath`。
     - `ResumePlanner.plan(savedDirectory:savedTrackPath:savedPosition:index: cachedIndex)` → `currentPath = plan.directory`；`staleTrackNotice` → 删两条 key + 写 `notice`；`restore` → `player.restore(...)`；`validateLibraryRoute()`。
   - P3 判定：若 `reason == .launch && !isStartupCheckUpdatesEnabled` → 不启动后台刷新：`backgroundRefresh = nil`，此处结束（界面显示缓存，无刷新指示）。`.remount` 不受开关影响。
4. 后台刷新（同一 `.utility` 队列任务；若步骤 3 判定不刷新则跳过）：
   - `let savedPolicy = IOThrottle.enable(); defer { IOThrottle.restore(savedPolicy) }`，整段扫描 IO 在节流策略下执行。
   - 先读歌单：`Self.playlistSnapshot(rootPath: path, tracks: cachedIndex.tracks)`（`_explaylist_data/*.m3u` 只有几 KB）→ 回主线程 guard token 后发布 `playlists / resolvedPlaylists / playlistHashes`（此时不可能有草稿）。侧栏歌单区不再空白等整个扫描。
   - `let result = try LibraryScanner(rootURL:).scan(previous: snapshot) { p in ... }`：progress 回主线程写 `backgroundRefresh?.progress`（**不再写 `progress`**，那是全屏扫描页用的）。
   - 后台线程算 `let playlists = Self.playlistSnapshot(rootPath: result.rootPath, tracks: result.tracks)`，然后回主线程 `applyBackgroundRefreshResult`（见 5.4）。
   - 后台线程 `cacheStore.save(rootPath:generatedAt:tracks:)`（**离开主线程**）；失败回主写 `cacheError`（文案同现状 444）。
5. 失败分支（后台刷新抛错，回主 guard token）：
   - 走路径 A：`backgroundRefresh = nil`；若 `isLibraryUnmounted`（U 盘已拔出）则不写提示（由拔出空状态接管）；否则 `refreshError = "后台刷新失败：<error.localizedDescription>（当前显示的是上次缓存，生成于 <yyyy-MM-dd HH:mm>）"`。不清 `index`，不进 `.failed`，不动播放。
   - 走路径 B：保持现状 `phase = .failed("扫描失败：…")`。

#### 路径 B：全屏扫描（无缓存 / `.manual` 手动重扫 / 换曲库 / 路径 A 未命中缓存）

与现状逐字一致：`phase = .scanning`、`index = nil`、`catalog = nil`、清歌单、`progress` 归零、全屏 `scanningView`；扫描队列同样改 `.utility` + `IOThrottle`（见 §5.5）；完成回调原逻辑（`setLibrary` + 整串重置 + 按 reason 恢复续播 / `.manual` 回 `.albums` + `phase = .done` + `progress = nil`）。唯一差异：`cacheStore.save` 从主线程移到后台队列，失败仍回主写 `cacheError`。

#### token 与并发

- `startScan` 开头 `scanToken += 1`（不变）；路径 A 的各回主步骤、路径 B 的完成回调都 `guard self.scanToken == token`，过期的刷新结果直接丢弃。
- 刷新进行中用户点「重新扫描」/ 换曲库 → 新 `startScan` 走路径 B（`.manual`），清掉 `backgroundRefresh`、进全屏扫描页，旧刷新被 token 丢弃。

### 5.4 后台刷新完成的合并（只换数据，不重置用户操作）

| 字段 | 刷新完成时 |
|---|---|
| `index` / `catalog` | 替换为新扫描结果 |
| `player` | `player.updateLibrary(result)`（不停播、不动队列 / 当前曲目）；**不调** `setLibrary` |
| `coverResolver` / `artworkProvider` | 重建并注入（同现状 377–380） |
| `playlists` / `resolvedPlaylists` / `playlistHashes` | 用新结果替换；`selectedPlaylist` 仅在新结果里已不存在时清空 |
| `playlistDraft` / `playlistDialog` / `pendingPlaylistAction` | **一律不动**（用户可能正在编辑歌单或弹着确认框） |
| `currentPath` | 新树里 `folder(at:)` 仍存在则保留，否则 `[]` |
| `libraryRoute` | `validateLibraryRoute()`（专辑 / 艺术家被删才回退） |
| `searchText` / `onlyProblems` / `problemCategory` / `showProblemPanel` / `isImmersive` / `flashTrack` / `notice` | **全部不动**（与现状 383–388 的整串重置不同） |
| `phase` / `progress` | 保持 `.done`；`progress` 本就是 nil |
| `backgroundRefresh` | 置 nil |
| `lastScanStats` | 存入本次 `result.stats`，并 `os.Logger` 打一行：`[scan] total=… enumerate=… header=… cacheHits=… headerReads=… throttled=<bool>` |
| `errorMessage`（播放器） | 不动 |

### 5.5 扫描队列（路径 A 后台刷新与路径 B 共用）

原 `DispatchQueue.global(qos: .userInitiated)`（364）改为自建 `Thread`（`AppState.runOnScanThread`，线程名 `MusicPlayer.scan`，见 §4.3 的 EINVAL 实测）；线程内 `IOThrottle.enable()` / `defer IOThrottle.restore(...)` 包住扫描（路径 A 还包住先发布的歌单读取与缓存写盘）。扫描完成/失败后同样写 `lastScanStats` 与日志。路径 A 读缓存/建树仍在 `DispatchQueue.global(qos: .utility)`（不涉及 IO 节流）。

### 5.6 界面

| 位置 | 改动 |
|---|---|
| `RootView.swift` | `switch state.phase` 增 `case .restoringCache`: 仅铺窗口底色（与 `idle` 同底色，不显示文案 / 转圈，通常几十毫秒）；`showsLibrary` 仅 `.done` 为 true，不变 |
| `LibraryView.swift` | `cacheError` 提示条（38–48）旁新增同款橙色提示条：`refreshError != nil` 时显示，右侧 `xmark` 关闭（`state.refreshError = nil`，需变 `var` 或加 `clearRefreshError()`）；文案见 §5.3 |
| `SidebarView.swift` footer（问题胶囊上方） | `backgroundRefresh != nil` 时一行小字：小号 `ProgressView` + `后台刷新中 123/1446`（`progress == nil` 时显示「后台刷新中…」）；`.help` 显示 `上次刷新：总 x.xs（枚举 a.as · 读头 b.bs；命中 n · 读头 m）`（取 `lastScanStats`）；完成后该行消失 |
| `SidebarView.swift` header 菜单（127–139） | 插入 `Toggle("启动时检查更新", isOn: $state.isStartupCheckUpdatesEnabled)`，位于「重新扫描」与「选择其他文件夹…」之前；菜单 help 同步更新（「重新扫描 / 启动时检查更新 / 选择其他文件夹」）。若 `Menu` 里 `Toggle` 渲染异常则退回 `Button` + `Label(..., systemImage: enabled ? "checkmark" : "")` |

P3 行为矩阵：

| 场景 | 开（默认） | 关 |
|---|---|---|
| 启动、缓存命中 | 首屏缓存 + 后台刷新 | 首屏缓存，**不刷新**（无刷新指示行） |
| 启动、无缓存 | 全屏扫描 | 全屏扫描（没东西可显，照扫） |
| U 盘重插（`.remount`） | 首屏缓存 + 后台刷新 | 首屏缓存 + 后台刷新（插拔是明确变更点，不受开关影响） |
| 手动「重新扫描」/ 换曲库 | 全屏扫描 | 全屏扫描 |
| 运行中切换开关 | 仅影响下次启动；不立即触发 / 中止扫描 | 同 |

## 6. 测试与验收

### 6.1 单测（`npm run app:test`）

- 新 `SnapshotIndexTests.swift`：
  1. 夹具目录扫描 → 构造 `IndexSnapshot(schemaVersion: 2, …)` → `LibraryIndex.fromSnapshot`：`rootPath/rootName/generatedAt`、每个 `FolderNode` 的 `name/relativePath/hasImage`、子目录自然序、目录内曲目自然序、扁平 `tracks` 深度优先序、每首 `Track` 全字段相等（`hasLRC` / `folderHasImage` 保留）。
  2. 根目录直属曲目 + 多级子目录混合：`folder(at:)` 逐级可达。
  3. 已知差异：夹具里放一个空目录、一个只有 jpg 没有音频的目录 → 真实扫描树里有、`fromSnapshot` 树里没有（断言并注释指向 §8）。
  4. `fromSnapshot` 对 `stats`：`totalAudioFiles == tracks.count`、`cacheHits == tracks.count`、`headerReads == 0`。
- `ScannerTests.swift` 补：`enumerateSeconds >= 0`、`headerSeconds >= 0`、`enumerateSeconds + headerSeconds <= elapsedSeconds + 1e-6`。
- 新 `IOThrottleTests.swift`：`enable()` 期间 `getiopolicy_np(IOPOL_TYPE_DISK, IOPOL_SCOPE_THREAD) == IOPOL_THROTTLE`；`restore()` 后等于进入前的值；嵌套 / 重复 enable-restore 不泄漏。
- 既有 166 个用例全绿。

### 6.2 命令

`npm run app:test`、`npm run app:build`、`npm run typecheck` 全绿后再交用户。

### 6.3 手工冒烟（用户插 U 盘 `/Volumes/NO NAME` 实测，实施后附清单与结果）

1. 有缓存冷启动：窗口秒开显专辑墙；侧栏出现「后台刷新中 x/y」；完成后指示消失、界面不跳回首页、当前目录 / 搜索不被重置。
2. 缓存首屏恢复上次曲目（暂停态），播放键从上次秒数继续。
3. 刷新期间点另一首播放：刷新完成不停播、队列 / 当前曲目不被清空。
4. 刷新期间新建 / 编辑歌单草稿：完成后草稿保留、可保存。
5. 刷新期间改一个文件（加 / 删 / `touch` 改 mtime）：完成后曲目数 / 字段更新，且不重置视图。
6. 删除该曲库的索引缓存文件后启动：仍走全屏扫描页（无缓存路径不变）。
7. 手动「重新扫描」：仍走全屏扫描页（与现状一致）。
8. 刷新中拔出 U 盘：进「U 盘已拔出」空状态；重插 → 缓存首屏 + 后台刷新。
9. 模拟刷新失败（如刷新中把卷卸载 / 改为不可读）：出现橙色「后台刷新失败…上次缓存（生成于 …）」条，界面仍可用、不崩、不进全屏失败页。
10. 关掉「启动时检查更新」后重启：秒开显缓存、无刷新指示；手动重扫 / 拔插重挂仍扫描。
11. 分阶段耗时落在日志与 tooltip：无并发写入时记录一次实测值（枚举 / 读头 / 总耗时、命中数）。

### 6.4 computer use 实机测试（agent 执行，2027-01-01 补充）

上表 §6.3 由 agent 用 WorkBuddy computer use 尽量自动走一遍（不是 E2E，一次冒烟；与 `2026-12-31-player-logic-unit-tests.md` §9.1 同一套做法）。

前置条件与准备：

- `npm run app:build` 生成 `dist/MusicPlayer.app`；确认 `/Volumes/NO NAME` 已挂载，且 `~/Library/Caches/MusicPlayer/index-<路径哈希>.json` 存在（没有则先启动一次 app 让缓存落盘，退出后再开始）。
- 用 computer use / `osascript -e 'quit app "MusicPlayer"'` 退出已有 MusicPlayer 进程，再 `open dist/MusicPlayer.app` 冷启动计时。
- 截图与过程记录存 `/tmp/mp-startup-test/`；每条用例记 pass/fail、耗时、异常截图名。
- 已知工具噪声（沿用 2026-12-31 记录）：WorkBuddy computer-use helper 点击时偶发自身 SIGTRAP 崩溃、甚至导致 app 被重启（pid 变、走续播恢复）；遇此情况重试一次并在结果里注明，不当作产品缺陷。`M` / `Space` 本地 NSEvent 监听 AX 按键送不到，键盘快捷键不纳入本套测试。
- 跑完把实际结果（每条 pass/fail + 首屏出现耗时、后台刷新耗时、分阶段统计日志一行）追加到 §6.5。

| 编号 | 操作（computer use） | 期望 |
|---|---|---|
| CU-1 秒开 | `open dist/MusicPlayer.app` 后立刻截图（≤1s 内）；再查 AX 树 | 首屏已是资料库专辑墙（不是「正在扫描曲库… / 正在枚举目录…」全屏页，也不闪「尚未选择曲库」）；窗口可点击 |
| CU-2 刷新指示 | 启动后 1s 内看侧栏底部（问题胶囊上方） | 出现「后台刷新中 …」（进度小字 / 进度条）；等待其消失并记录耗时；完成后点「歌曲」看总数与缓存一致（1446 首） |
| CU-3 不重置用户状态 | 刷新进行中切到「歌曲」、搜索框输入「晴天」并停在结果页 | 刷新完成后搜索词、当前视图、列表内容不被重置回专辑墙；指示行消失 |
| CU-4 续播 | 启动前确认 `lastTrackPath` 有值；冷启动后看播放条 | 播放条显示上次曲目且处于暂停态；点击播放键从上次秒数继续（不是 0:00） |
| CU-5 刷新期间播歌 | 刷新进行中在专辑墙点某张卡片的播放按钮 | 开始播放后刷新完成：不停播、不跳回、当前曲目与队列保留、进度继续走 |
| CU-6 变更被发现 | 退出 app → 在 U 盘某专辑目录 `cp` / `touch` 一个新音频文件 → 重新启动 | 首屏先显缓存（旧曲目数）；「后台刷新中」结束后该专辑曲目数 +1；视图未被重置 |
| CU-7 无缓存回退 | 退出 app → 把索引缓存文件挪到 `/tmp/mp-startup-test/` → 启动 | 走原全屏扫描页，扫完显示资料库；之后把缓存文件放回（或保留新生成的） |
| CU-8 手动重扫 | 侧栏 ⋯ 菜单 →「重新扫描」 | 进全屏扫描页（与现状一致），完成后回「专辑」 |
| CU-9 启动开关 | ⋯ 菜单关闭「启动时检查更新」→ 退出 → 重启 app，等 2s 看侧栏；再打开开关重启 | 关闭时：秒开显缓存、**无**「后台刷新中」指示；打开后重启：恢复出现刷新指示 |
| CU-10 拔插（可选，需 U 盘在位） | `diskutil unmount` → 看窗口；`diskutil mount` 重挂 | 卸载后显示「U 盘已拔出」空状态；重挂后先显缓存首屏 + 后台刷新，回原目录且不自动续播 |

不可用 computer use 验证、留人工/命令行代做的项：CU-10 的 `diskutil` 命令本身、CU-6 的 `cp`/`touch` 造变更、模拟后台刷新失败（卸载卷或 `chmod` 造不可读，需谨慎，失败分支至少用单测 + 人工确认）。刷新失败提示条（§5.3 第 5 条）若无法安全模拟，标注「未实测，逻辑见单测/代码」交用户决定是否另测。

### 6.5 实测记录（2027-01-01，agent 用 computer use 逐项走）

环境：`dist/MusicPlayer.app`（2027-01-01 01:15 构建，含本次改动）；U 盘 `/Volumes/NO NAME` 已挂载，缓存 `~/Library/Caches/MusicPlayer/index-3098cc9f44b3ef3b.json`（1446 首）；截图见 `/tmp/mp-startup-test/`。测试用 `openApp(path)` 在 computer use cell 内冷启动计时，AX 轮询取状态；「刷新中」长窗口用**把缓存前 60 首 `modifiedAt` 改 +5 秒**造 60 次读头（不动 U 盘上的音频；刷新完成后 app 自己重写正确缓存）。实测完成后已清理：U 盘 `__test__/zz-startup-test.mp3` 与其 `._` 伴生文件已删、缓存从备份恢复、UserDefaults 的 `lastTrackPath`/`lastDirectory` 恢复原值、临时 `startupCheckUpdates` 键已删（回默认开）。

| 编号 | 结果 | 实测记录 |
|---|---|---|
| CU-1 秒开 | pass | `openApp` 返回后轮询：1.55–1.90s 内 AX 已是资料库界面（`专辑、332 / 艺术家、36 / 歌曲、1,446 / 问题、1,275`），全程**未出现**「正在扫描曲库…」或「尚未选择曲库」；截图 `cu2e-refreshing.png`（刷新中首屏） |
| CU-2 刷新指示 | pass | 首次轮询即见 `后台刷新中 0/1446`/`1/1446`，约 2.08s 到 `2/1446`；全部命中缓存时整次刷新 ~1.8–2.1s 内消失；60 首失效时 ~26s（约 0.43s/首读头）走完 60 首；完成后无残留指示行 |
| CU-3 不重置用户状态 | pass（60 首失效，刷新中窗口 ~26s） | 刷新到 `7/1446` 时点侧栏「歌曲」并在搜索框输入「晴天」→ 结果 2 行（`1、晴天、周杰伦…`、`2、明天晴天、孙燕姿…`）；等刷新结束（25.98s）：搜索框值仍 `晴天`、仍在歌曲结果页、2 行结果保留，未回专辑墙 |
| CU-4 续播 | pass | 启动后播放条显示上次曲目「懦夫」（源 `lastTrackPath`，`play.fill 播放` = 暂停态）；点播前 AX 已带 `懦夫` 行 |
| CU-5 刷新期间播歌 | pass（60 首失效） | 刷新 `8/1446` 时点歌曲行 `1、Shine Your Way` → 1s 内播放条变 `pause.fill desc=暂停`（播放中）；刷新在 26.29s 结束后仍为 `pause.fill 暂停`，未停播、未跳回、未清队列 |
| CU-6 变更被发现 | pass | U 盘 `__test__/` 放入 11 字节 `zz-startup-test.mp3` → 冷启动首屏（1.795s）侧栏已是 `歌曲、1,447`（刷新单首很快，首轮轮询已完成替换）；删文件并恢复缓存后回 1,446 |
| CU-7 无缓存回退 | pass | 把索引缓存挪走后冷启动：AX 出现「正在扫描曲库… / 逐个读取文件头（标签 / 封面是否存在），不读音频本体」全屏页（1446 首全读头实测 >2 分钟，未等扫完即退出，后续用备份恢复缓存）；确认无缓存仍走原全屏扫描路径 |
| CU-8 手动重扫 | pass | 侧栏「更多」菜单 `AXPick`→「重新扫描」：出现全屏扫描页（`逐个读取文件头…`），完成后回「专辑」332 张 / 歌曲 1,446（全部命中缓存时数秒内） |
| CU-9 启动开关 | pass | 菜单关「启动时检查更新」→ `defaults` 写 0；重启：1.74s 出资料库、4s 内**无**「后台刷新」行、无扫描页、1,446 首；菜单开回（defaults 写 1）→ 重启首屏即见 `后台刷新中 1/1446`→ `5/1446`（配合 60 首失效造窗） |
| CU-10 拔插 | 跳过 | `docs/toolchain.md` 明确「不要拿真实 U 盘试卸载」；本次未用 `hdiutil` 迷你卷另测，留在用户插 U 盘复核项 |

补充：`IOThrottle` 生效路径单测覆盖（自建 Thread 上 `enable` 后为 `IOPOL_THROTTLE`，`restore` 回原值）；`os.Logger` 的 `[scan]` 行在沙箱内用 `/usr/bin/log show` 读不到（`Cannot run while sandboxed`），由用户可在 Console 自查 `category == "scan"`。刷新失败提示条未在实机安全模拟（逻辑见 §5.3 / `finishBackgroundRefreshFailure`）。测试期间改动了续播记忆（播了 Shine Your Way）：已把 `lastTrackPath`/`lastDirectory` 恢复原值，`lastPosition` 原值未记录、置 0。

## 7. 非目标（明确不做）

- **不做目录粒度增量**：改文件标签不会更新父目录 mtime（调研里 Clementine 的坑，P7 这类外部工具写标签只看目录 mtime 会漏更新），单独做有正确性风险；要安全必须配 FSEvents 指明变更路径，另行评估。
- **不做 FSEvents**：先单独实测 FAT32 U 盘拔插 / 改文件能否收到事件、持久事件是否可用，未实测不进主流程（另开 plan）。
- 不并行读文件头、不换 SQLite（调研结论：慢盘上并发随机读更糟，586 KB JSON 当前够用）。
- 不改 `IndexSnapshot` 结构 / 缓存 schema（保持 v2）、不改扫描匹配口径（size + mtime 容差 0.001）、不改标签读取器。
- 不写任何标签 / 音频文件、不改目录结构、不改歌单写盘与备份逻辑、不引新依赖。
- 不改路径 B（无缓存 / 手动重扫）的全屏扫描页行为与文案（仅扫描队列 QoS、IO 节流、缓存写盘改后台、计时）。

## 8. 已知差异与风险

| 项 | 说明 |
|---|---|
| 缓存首屏数据可能比磁盘旧 | 刷新完成前显示的是上次快照；完成后自动替换（不重置视图）。上次扫描失败或 P7 类批量改标签后，首屏会短暂显示旧字段 |
| 无音频目录不可见 | 纯缓存重建的树不含没有音频的目录（空目录、只有 jpg 的目录），刷新完成后由真实树补齐；根目录有 jpg 但根下无直属曲目时 `root.hasImage` 也恢复不了（只影响根卡片图，刷新后恢复） |
| 上次曲目实际已删 | 基于缓存恢复会走到 `engine.load` 失败并显示「无法恢复上次曲目：…」（与今天行为一致）；刷新完成后该曲目不再存在于索引。不做额外自动纠正 |
| 续播恢复略滞后首帧 | `restore` 放到首帧后下一轮 runloop；极端慢盘上 `engine.load` 可能要几百毫秒，但此时界面已出来、可交互 |
| 刷新与用户操作竞争 | 合并规则见 §5.4；刷新中用户点「重新扫描」/ 换曲库 → 旧刷新按 token 丢弃 |
| 全库失效（P7 场景） | 刷新仍需逐首读头（和今天一样慢），但界面可用且 IO 被节流；这是 P1+P2 的设计目标，不试图让缓存「不失效」 |
| `setiopolicy_np` 线程复用 | 必须 `defer restore`；测试覆盖恢复语义；设置失败不中止扫描，只记日志。dispatch worker 线程上直接 EINVAL，故扫描跑自建 `Thread`（见 §4.3） |

## 9. 实施步骤（获批后按序）

1. `PlayerCore/IndexRestore.swift`（`LibraryIndex.fromSnapshot`）+ `SnapshotIndexTests.swift`。
2. `Models.swift` 的 `ScanStats` 扩展 + `LibraryScanner` 分阶段计时 + `ScannerTests` 断言。
3. `PlayerCore/IOThrottle.swift` + `IOThrottleTests.swift`。
4. `PlaybackController.updateLibrary(_:)`。
5. `AppState`：`Phase.restoringCache`、`BackgroundRefresh` / `refreshError` / `lastScanStats` / `isStartupCheckUpdatesEnabled`；`startScan` 拆路径 A / B；`applyCachedDisplay`、`applyBackgroundRefreshResult`、后台歌单先发布、缓存写盘移后台、日志。
6. `RootView`、`LibraryView`、`SidebarView`、`PlayerDefaults` 的界面与开关。
7. 全量 `npm run app:test` / `app:build` / `typecheck`；按 §6.4 用 computer use 走 CU-1…CU-10，结果记入 §6.5；用户插 U 盘按 §6.3 复核；把实测记录与结果补进本文档（状态改「已实施」）。
