# 播放器：AppState / PlaybackController 判定逻辑下沉 PlayerCore 与单测

日期：2026-12-31
状态：已实施（2026-12-31；手工冒烟通过；`M` / `Space` 本地键盘监听与自然播完未自动化，见 §9）

## 1. 一句话

把 `AppState`（881 行）与 `PlaybackController`（494 行）里「输入状态 → 输出动作」的判定抽成 PlayerCore 的纯函数 / 纯结构体并补单测；`@Published` 状态、SwiftUI 绑定和所有 I/O 留在原地不动。不引入 E2E、不建 executable 测试 target、不 mock `PlayerEngine`。

背景（2026-12-31 讨论「MusicPlayer 要不要上 E2E」）：结论是不上——XCUITest 需要完整 Xcode / 工程与可访问性标注，高风险面（媒体键、控制中心、U 盘拔插、AVFoundation 真实解码）E2E 够不到，SwiftUI 懒加载控件定位脆；与 `2026-12-27-player.md` §8 一致。真正的空缺在中间层：`player/Tests` 现有 105 个 `@Test` 全在 PlayerCore，UI / 协调层 0 个。

现状依据（行号以 2026-12-31 当前工作区为准）：

- `AppState.swift`：`highlightedLibrarySection` 169–178、`validateLibraryRoute` 206–219、`locate` 266–292、`playlistEditLockReason` 480–488、`editablePlaylists` 491–497、`defaultNewPlaylistName` 542–549、`quickAddToPlaylist` 655–688、`restoreNavigation` 854–861、`restoreResumeState` 863–880、静态 `folder(at:in:)` 137–144。
- `PlaybackController.swift`：`volume` 的 `didSet` 48–60、`init` 71–100、`previous` 180–191、`seek` 195–202、`stepVolume` 226–229、`toggleMute` 232–234、`cycleRepeatMode` 238–246、`saveResumeState` 272–284、`restore` 287–314（位置夹取在 302）、`tick` 484–493（2 秒落盘在 490）。
- 仓库无 `.xcodeproj`、无 CI；`player/Package.swift` 只有 `PlayerCore`、`MusicPlayer`、`PlayerCoreTests` 三个 target，测试目标只依赖 PlayerCore。

## 2. 原则与边界

1. **只抽判定，不搬状态**：`@Published` 仍是唯一状态源；AppState / PlaybackController 读状态 → 调纯函数 → 应用返回值并做 I/O（UserDefaults、文件、AVAudioPlayer）。
2. **纯类型只进 PlayerCore**，不 `import SwiftUI` / `AppKit`（先例：`PlayerCore/ShortcutRouter.swift`、`Playback/PlayQueue.swift`）。
3. **行为逐字等价**：文案、阈值、取整、守卫顺序一律照搬现状；边界值写成单测。

**非目标（明确不做）**：

- 不把 AppState 改造成 reducer / store，不迁移视图，不改 `AppState` 的 `@Published` 属性集合与名字；
- 不给 `MusicPlayer` 可执行 target 建测试 target，不抽 `PlayerEngine` 协议、不 mock 音频与系统通知；
- 不写 XCUITest / E2E；不引入新依赖；
- 不改用户可见行为、文案、UserDefaults key、歌单写盘格式。

## 3. 抽取单元

### 3.1 `ResumePlanner`（启动 / U 盘重挂的恢复决策）

**为什么**：恢复规则由 `restoreNavigation` + `restoreResumeState` + 重挂分支三处拼出，分支多（目录失效、曲目不在索引、所在目录不在树、路径不在目录曲目），而且一边读配置一边写配置（找不到曲目要清 key 并提示）。判错的表现是回到错误目录、误清续播记录或静默丢曲目。

**现状语义**：

| 情况 | 结果 |
|---|---|
| 保存的目录在曲库目录树里存在 | 恢复该目录；否则 `[]`（重挂时对 `currentPath` 做同样校验，见 442–444） |
| `lastTrackPath` 为空 / 无此 key | 不恢复曲目，不提示 |
| 曲目不在 `index.tracks` | 清掉 `lastTrackPath` / `lastPosition`，顶部提示「上次播放的曲目已不存在」 |
| 曲目所在目录不在目录树里 | 静默不恢复（不清 key、不提示） |
| 路径不在该目录 `folder.tracks` 里 | 静默不恢复 |
| 正常 | 队列 = 该目录 `folder.tracks` 的自然序（`relativePath` 列表），起点 = 该路径下标，位置 = `max(0, lastPosition)`（不夹到时长，夹取留给 `PlaybackController.restore` 302 行） |

`.manual`（手动重扫）分支只有两行（`currentPath = []`、`libraryRoute = .albums`，447–450），不抽。

**PlayerCore 新文件 `ResumePlanner.swift`**：

```swift
public struct ResumePlan: Equatable, Sendable {
    public struct Restore: Equatable, Sendable {
        public var track: Track
        public var position: TimeInterval
        public var queueTrackIDs: [String]
        public var startIndex: Int
    }
    /// 恢复到哪个目录（校验后；不成立为 []）
    public var directory: [String]
    /// 非 nil = 要恢复的曲目与队列
    public var restore: Restore?
    /// 非 nil 时调用方清 lastTrackPath / lastPosition 并显示该提示（"上次播放的曲目已不存在"）
    public var staleTrackNotice: String?
}

public enum ResumePlanner {
    public static func plan(
        savedDirectory: [String],
        savedTrackPath: String?,
        savedPosition: TimeInterval,
        index: LibraryIndex
    ) -> ResumePlan
}
```

**接入**：

- `.launch`：`plan(savedDirectory: defaults.stringArray(forKey: lastDirectory) ?? [], savedTrackPath: defaults.string(forKey: lastTrackPath), savedPosition: defaults.double(forKey: lastPosition), index: result)`；`currentPath = plan.directory`；`staleTrackNotice != nil` → 删两条 key + 写 `notice`；`restore` 非 nil → `player.restore(track:position:queueTrackIDs:startAt:)`。删掉 `restoreNavigation` / `restoreResumeState` 两个私有方法。
- `.remount`：同一函数，`savedDirectory: self.currentPath`。
- 目录查找下沉：AppState 的静态 `folder(at:in:)`（137–144）移为 PlayerCore `Models.swift` 的 `FolderNode` 扩展 `public func folder(at path: [String]) -> FolderNode?`；AppState 内 8 处调用点改成 `root.folder(at:)`（视图未直接调用该静态方法）。

### 3.2 `VolumeRules` + `MuteMemory`（音量 / 静音联动）

**为什么**：`volume` 的 `didSet` 同时干了同步 engine、写 UserDefaults、记静音前音量、维护 `isMuted` 四件事，静音语义分散在 `didSet` / `init` / `stepVolume` / `toggleMute` 四处；手测很容易漏掉「静音状态退出再启动，按 M 应回到 0.7」这类组合。

**现状语义**：

- 启动：有存档 → `min(1, max(0, saved))`；无存档 → 0.7。结果 > 0 → `volumeBeforeMute` = 该值、未静音；== 0 → 静音，`volumeBeforeMute` 保持默认 0.7（不持久化）。
- 设音量（`didSet`）：> 0 → 记住新值并解除静音；== 0 → 静音；`didSet` 自身不夹取（Slider 限 0…1，步进自己夹取）。
- 步进：`min(1, max(0, volume + delta))` 后 `(x * 100).rounded() / 100`。
- 静音键：`volume > 0 ? 0 : volumeBeforeMute`。

**PlayerCore 新文件 `Playback/VolumeRules.swift`**：

```swift
public enum VolumeRules {
    public static let defaultVolume: Double = 0.7
    /// 启动归一：nil → default；否则夹到 [0, 1]
    public static func normalized(saved: Double?) -> Double
    /// ±步进：夹到 [0, 1] 后保留两位小数
    public static func stepped(from volume: Double, by delta: Double) -> Double

    /// 静音联动的记忆（不存当前音量；当前音量仍是 controller 的 @Published volume）
    public struct MuteMemory: Equatable, Sendable {
        public private(set) var volumeBeforeMute: Double
        public private(set) var isMuted: Bool
        /// 启动归一后的音量 → 初始静音态；volumeBeforeMute 初值恒为 defaultVolume
        public init(volume: Double)
        /// 音量被设成 volume 之后的记忆与静音态（与原 didSet 逐字一致）
        public mutating func volumeChanged(to volume: Double)
        /// 静音键要把音量设成的目标值：> 0 → 0；== 0 → volumeBeforeMute
        public func toggledTarget(currentVolume: Double) -> Double
    }
}
```

**接入**（`PlaybackController`）：

- `static let defaultVolume = VolumeRules.defaultVolume`（原 0.7 的唯一来源；无外部引用）。
- **保留 `@Published var volume: Double` 存储属性**（`PlayerBarView.swift:92` 用 `$player.volume` 绑定，不能改成计算属性）。`didSet` 改为：`muteMemory.volumeChanged(to: volume)` → 同步 `isMuted = muteMemory.isMuted`、`engine.volume`、`UserDefaults`。
- `init`：读存档（无 key 传 nil）→ `normalized` → 赋 `volume`；`muteMemory = MuteMemory(volume: initial)`；`isMuted = muteMemory.isMuted`。
- `stepVolume`：`volume = VolumeRules.stepped(from: volume, by: delta)`。
- `toggleMute`：`volume = muteMemory.toggledTarget(currentVolume: volume)`。

### 3.3 `PlaybackRules` + `RepeatMode.next`（播放位置与模式判定）

**为什么**：位置夹取与阈值散在 7 处，公式各差一点（`duration - 0.05`、`> 3`、`>= 2`），改一处极易漏改另一处。

**现状公式**：

| 判定 | 现状位置 | 公式 |
|---|---|---|
| seek / scrub 夹取 | 197、206 | `max(0, min(t, max(duration, 0)))` |
| 暂停后按播放是否从头 | 157–160 | `duration > 0 && current >= duration - 0.05` |
| 上一首回本曲开头还是切上一曲 | 183 | `currentTime > 3` → 回开头（等于 3 不回） |
| 续播落盘位置 | 275–279 | 拖动中 `max(0, current)`；否则 `max(0, min(current, max(duration, 0)))` |
| 恢复时位置夹取 | 302 | `min(max(0, p), max(0, duration - 0.05))` |
| tick 每 2 秒落盘 | 490 | `abs(current - lastPersisted) >= 2` |
| 循环模式轮换 | 238–246 | off → all → one → off |

**PlayerCore 新文件 `Playback/PlaybackRules.swift`**：

```swift
public enum PlaybackRules {
    public static let previousRestartThreshold: TimeInterval = 3
    public static let endRestartTolerance: TimeInterval = 0.05
    public static let resumePersistStep: TimeInterval = 2

    public enum PreviousAction: Equatable, Sendable { case restartCurrent, goBack }

    public static func clampedSeekTarget(_ time: TimeInterval, duration: TimeInterval) -> TimeInterval
    public static func resumePosition(currentTime: TimeInterval, duration: TimeInterval, isSeeking: Bool) -> TimeInterval
    public static func restorePosition(_ position: TimeInterval, duration: TimeInterval) -> TimeInterval
    public static func shouldRestartFromBeginning(currentTime: TimeInterval, duration: TimeInterval) -> Bool
    public static func previousAction(currentTime: TimeInterval) -> PreviousAction
    public static func shouldPersistResumePosition(currentTime: TimeInterval, lastPersisted: TimeInterval) -> Bool
}
```

`RepeatMode.next`（`off → all → one → off`）加在 `Playback/PlayQueue.swift` 里 `RepeatMode` 的扩展。

**接入**：`playbackController` 的 `seek(to:)`、`scrub(to:)`、`togglePlayPause()`、`previous()`、`saveResumeState()`、`restore(...)`、`tick()`、`cycleRepeatMode()` 换成调用；`PlayerEngine`、`Timer`、`NowPlayingBridge`、队列装配与错误文案不动。

### 3.4 `PlaylistEditPolicy`（歌单编辑保护判定）

**为什么**：写盘保护的用户侧判定全在 AppState（只读锁因、可快捷添加列表、新歌单默认名、快捷添加的哈希 / 重复 / 锁定前置），任何一处放宽都会写坏卡上文件或产生重复行；文案也是用户排障依据。

**现状规则**：

| 判定 | 现状 | 规则 |
|---|---|---|
| 只读锁因 | 480–488 | `readError` 非 nil → 「歌单无法读取（…），已锁定为只读」；含 `.invalid` 行 → 「歌单含无法解析的行，已锁定为只读（避免写回时损坏）；请先在文本编辑器里修好卡上文件」；否则 nil |
| 可快捷添加歌单 | 491–497 | 编辑草稿存在 → `[]`；否则有对齐结果且 `isEditable` 的（保留原顺序） |
| 新歌单默认名 | 542–549 | 「新建歌单」，重名（小写比较）→ 「新建歌单 2」「新建歌单 3」… |
| 快捷添加前置 | 655–672 | 顺序：① 现算哈希与扫描时哈希相等（`guard let currentHash, currentHash == expected`）否则 stale；② 用卡上内容建 `PlaylistDraft` 失败 → 锁定；③ 草稿已有该 `relativePath` → 重复提示（标题取 `track.title ?? track.fileName`，歌单名取草稿名）；④ 可追加（`append` 可能抛 FAT32 校验错，交调用方 catch 成「添加失败」） |

**PlayerCore 新文件 `PlaylistEditPolicy.swift`**：

```swift
public enum QuickAddDecision: Equatable, Sendable {
    case append(PlaylistDraft)
    case staleCard
    case locked(message: String)
    case alreadyInPlaylist(notice: String)
}

public enum PlaylistEditPolicy {
    public static func lockReason(_ resolved: ResolvedPlaylist) -> String?
    public static func isEditable(_ resolved: ResolvedPlaylist) -> Bool
    public static func editablePlaylists(
        playlists: [Playlist],
        resolved: [String: ResolvedPlaylist],
        isEditing: Bool
    ) -> [Playlist]
    public static func defaultNewPlaylistName(existingNames: [String]) -> String
    public static func quickAddDecision(
        resolved: ResolvedPlaylist,
        currentHash: String?,
        expectedHash: String?,
        track: Track
    ) throws -> QuickAddDecision
}
```

**接入**：

- `AppState.playlistEditLockReason` / `isPlaylistEditable` / `editablePlaylists` 保留同名（视图调用点 `ContentAreaView.swift:461-462`、`565`、`570` 不动），方法体一行委托；删除私有 `defaultNewPlaylistName`，改用 policy。
- `quickAddToPlaylist` 保留三个守卫（非编辑态、曲库就绪、目标歌单存在且可编辑）与 `PlaylistStore.save` / `reloadPlaylists` / notice / dialog 赋值；中间判定换成 `try PlaylistEditPolicy.quickAddDecision(...)` 的 switch：
  - `.append(let draft)` → `PlaylistStore.save(...)` + 现有成功路径；
  - `.staleCard` → `reloadPlaylists()`；`notice = "卡上歌单已变化，已刷新，请重试"`；
  - `.locked(let message)` → `playlistDialog = .error(title: "无法添加", message: message)`；
  - `.alreadyInPlaylist(let notice)` → `notice = ...`；
  - `catch` → `playlistDialog = .error(title: "添加失败", message: Self.message(for: error))`（判定与保存共用原 catch 文案）。

### 3.5 `LibraryNavigation`（资料库高亮 / 路由校验 / 定位路径）

**为什么**：主区优先级（歌单编辑 > 问题类别 > 歌单 > 搜索 > 资料库 / 文件夹）决定侧栏高亮；重扫 / 重挂后资料库路由校验；「定位」的目录路径计算。资料库视图是 2026-12-31 新加的，规则多且互相牵连。

**现状语义**：

- `highlightedLibrarySection`（169–178）：有歌单草稿 / 问题类别 / 选中歌单 / 搜索词 trim 后非空，任一成立 → nil；否则 `.albums|.album` → `.albums`，`.artists|.artist` → `.artists`，`.songs` → `.songs`，`.folders` → nil。
- `validateLibraryRoute`（206–219）：`catalog` 为 nil → `.albums`；`.album(id)` / `.artist(id)` 在 catalog 里查不到 → `.albums`；其余不变。
- `locate`（266–292）：`relativePath` 按 `/` 切分；空 → 忽略；目录 = 去掉末段；根目录树里不存在该目录 → 忽略。

**类型迁移**：`LibraryRoute`、`LibrarySection` 从 AppState 嵌套枚举迁到 PlayerCore（`LibraryRoute` 仅在 AppState 内部引用；`LibrarySection` 另被 `SidebarView.swift:274` 以 `AppState.LibrarySection` 引用，`typealias` 可保名）。

**PlayerCore 新文件 `LibraryNavigation.swift`**：

```swift
public enum LibraryRoute: Equatable, Sendable {
    case folders, albums, artists, songs
    case album(String), artist(String)
}
public enum LibrarySection: Equatable, Sendable { case albums, artists, songs }

public enum LibraryNavigation {
    public static func highlightedSection(
        route: LibraryRoute,
        hasPlaylistDraft: Bool,
        problemCategory: ProblemCategory?,
        selectedPlaylist: String?,
        searchText: String
    ) -> LibrarySection?

    /// 重扫 / 换库 / 重挂后校验资料库路由：catalog 为 nil 或对应专辑 / 艺术家不存在 → .albums
    public static func validatedRoute(_ route: LibraryRoute, catalog: LibraryCatalog?) -> LibraryRoute

    /// 曲目所在目录路径（问题面板「定位」用）；空路径或目录不存在 → nil
    public static func folderPath(forTrackAt relativePath: String, root: FolderNode) -> [String]?
}
```

**接入**：AppState 删除两个嵌套枚举声明，在类内保留 `typealias LibraryRoute = PlayerCore.LibraryRoute`、`typealias LibrarySection = PlayerCore.LibrarySection`；`highlightedLibrarySection` 改为委托（传 `hasPlaylistDraft: playlistDraft != nil` 等）；`validateLibraryRoute` 改为 `libraryRoute = LibraryNavigation.validatedRoute(libraryRoute, catalog: catalog)`；`locate` / `performLocate` 的路径计算与校验换成 `folderPath(forTrackAt:root:)`（两处都调，保持原双重校验）。

## 4. 文件清单

**新增（PlayerCore）**

| 文件 | 内容 |
|---|---|
| `player/Sources/PlayerCore/ResumePlanner.swift` | `ResumePlan`、`ResumePlanner` |
| `player/Sources/PlayerCore/Playback/VolumeRules.swift` | `VolumeRules`、`MuteMemory` |
| `player/Sources/PlayerCore/Playback/PlaybackRules.swift` | `PlaybackRules` |
| `player/Sources/PlayerCore/PlaylistEditPolicy.swift` | `PlaylistEditPolicy`、`QuickAddDecision` |
| `player/Sources/PlayerCore/LibraryNavigation.swift` | `LibraryRoute`、`LibrarySection`、`LibraryNavigation` |

**修改（PlayerCore）**：`Models.swift`（`FolderNode.folder(at:)`）、`Playback/PlayQueue.swift`（`RepeatMode.next`）。

**修改（MusicPlayer）**：`AppState.swift`（委托 + 删重复逻辑 + typealias）、`PlaybackController.swift`（委托，保留所有 `@Published` 属性与 `volume` 的 `$` 绑定）。

**新增测试（`player/Tests/PlayerCoreTests/`）**：`ResumePlannerTests.swift`、`VolumeRulesTests.swift`、`PlaybackRulesTests.swift`、`PlaylistEditPolicyTests.swift`、`LibraryNavigationTests.swift`。

**不动**：`Views/`、`Support/`、`RootView.swift`、`LibraryView.swift`（含 `PlayerBarView.swift:92`）、`scripts/`、`Package.swift`、`AppDelegate.swift`。

## 5. 测试清单

测试数据按既有惯例：每个测试文件自带私有 `track(...)` 构造 helper（同 `LibraryCatalogTests.swift`）；`FolderNode` / `LibraryIndex` 用 `@testable import PlayerCore` 直接构造内部 init。

| 测试文件 | 重点用例 | 约数 |
|---|---|---|
| `ResumePlannerTests` | 目录有效 / 无效回 `[]`；`trackPath` 为 nil / 空串；曲目不在索引 → notice 且不恢复；目录不在树 → 静默；路径不在目录曲目 → 静默；正常恢复（队列 = 目录自然序、起点下标正确、根目录直属曲目 folderPath 为空、多级目录拆分）；负位置夹 0；超过时长的位置原样透传（夹取留给 controller） | 13 |
| `VolumeRulesTests` | `normalized`：nil → 0.7、<0 → 0、>1 → 1、0.4 → 0.4；`MuteMemory(0)` 静音且 before = 0.7；`volumeChanged(0.5)` 解除静音并记 before；`volumeChanged(0)` 置静音；静音中 `volumeChanged(0.3)` 解除并记 0.3；`toggledTarget` 两态；连按两次回到原音量；静音退出重启 → 按 M 回 0.7；`stepped`：0.7+0.05=0.75、0.99+0.05=1、0.02−0.05=0、0+0.05=0.05、0.1+0.05=0.15 | 12 |
| `PlaybackRulesTests` | `clampedSeekTarget` 负值 / 超时长 / duration 0；`resumePosition` 拖动中不按 duration 夹但 ≥ 0、非拖动按 [0, duration] 夹；`restorePosition` 负 → 0、超 → duration−0.05、duration 0 / 0.01 → 0；`shouldRestartFromBeginning`：duration 0 → false、current == duration−0.05 → true、差 0.06 → false；`previousAction`：3.0 → goBack、3.01 → restartCurrent、0 → goBack；`shouldPersistResumePosition`：差 1.99 → false、2.0 / 倒退 2.0 → true；`RepeatMode.next` 三轮循环 | 12 |
| `PlaylistEditPolicyTests` | 锁因：readError / 含 `.invalid` / 正常 nil；`isEditable` 与锁因互斥；`editablePlaylists`：编辑中空、缺对齐结果跳过、锁定跳过、顺序保持；`defaultNewPlaylistName`：空 → 新建歌单、已存在 → 新建歌单 2、再已有 2 → 新建歌单 3；`quickAddDecision`：append 后草稿多一行且 `isNew`、重复提示含标题与歌单名、title 为 nil 用 fileName、currentHash nil → staleCard、不等 → staleCard、不等且含非法行仍 staleCard（哈希优先）、相等但含非法行 → locked、expectedHash nil → staleCard、非法路径 append 抛错 | 12 |
| `LibraryNavigationTests` | `highlightedSection`：草稿 / 问题类别 / 选中歌单 / 搜索非空 → nil；搜索全空白 → 仍高亮；`.albums` / `.album(id)` → albums；`.artists` / `.artist(id)` → artists；`.songs` → songs；`.folders` → nil；`validatedRoute`：catalog nil → albums、album / artist 查不到 → albums、查得到保留、其余原样；`folderPath`：空 → nil、根目录曲目 → `[]`、多级去末段、目录不存在 → nil | 10 |

合计新增约 59 个用例，加上现有 105 个 ≈ 164 个。

## 6. 实施顺序

每步独立编译、独立跑测试、可单独回退；每步结束 `npm run app:test` 必须全绿（原 105 个一直保留），再进下一步。

| 步 | 内容 | 验证 |
|---|---|---|
| 1 | `FolderNode.folder(at:)`、`LibraryRoute` / `LibrarySection` 下沉、`RepeatMode.next`；换 AppState / PlaybackController 调用点 | `npm run app:test`、`npm run app:build` |
| 2 | `ResumePlanner` + `ResumePlannerTests`；AppState 接入 | 同上 |
| 3 | `PlaybackRules` + `PlaybackRulesTests`；PlaybackController 接入 | 同上 |
| 4 | `VolumeRules` / `MuteMemory` + `VolumeRulesTests`；PlaybackController 接入 | 同上 |
| 5 | `PlaylistEditPolicy` + `PlaylistEditPolicyTests`；AppState 接入 | 同上 |
| 6 | `LibraryNavigation` + `LibraryNavigationTests`；AppState 接入 | 同上 + `npm run typecheck` |
| 7 | 收尾：全量测试、`npm run app:build`，交用户手工冒烟 | 见 §7 |

提交由用户决定，不自动 commit。

## 7. 验收

- `npm run app:test` 全绿（约 164 个，原 105 个一个不少）。
- `npm run app:build` 通过；`npm run typecheck` 通过（TS 未动）。
- 用户手工冒烟（沿用实盘环境，只走被抽过的路径）：
  1. **音量 / 静音**：Slider 拖动与静音钮联动；`M` 静音再按恢复原音量；`⌘↑/↓` 步进 5%；把音量拖到 0 再退出重开 → 仍静音，按 `M` 回到 0.7。
  2. **续播**：播到中间暂停 → 退出重开 → 回到上次目录、曲目暂停在原秒，按播放继续；若上次播的曲目已不在库里 → 顶部提示「上次播放的曲目已不存在」，目录照常恢复。
  3. **上一首 / 循环**：播 5 秒按 `⌘←` 回本曲开头；2 秒内按 `⌘←` 切上一首；顺序 / 列表循环 / 单曲循环各走一遍自然播完与末曲行为。
  4. **歌单**：含无法解析行的 m3u 显示锁定且编辑禁用；改卡上 m3u 后在曲目右键快捷添加 → 提示「卡上歌单已变化，已刷新，请重试」；重复添加同一首 → 「已在歌单中」；正常添加并保存成功。
  5. **资料库**：专辑 / 艺术家 / 歌曲 / 文件夹间切换，侧栏高亮跟随；打开歌单或输入搜索时高亮消失、清空后回来；U 盘重插后停留在原目录，资料库页正常。
- 可选只读实盘抽检：`MUSIC_TEST_LIBRARY="/Volumes/NO NAME" npm run app:test`（`RealLibraryTests` 只读不写盘）。

## 8. 风险与回退

| 风险 | 对策 |
|---|---|
| 行为漂移（阈值、取整、守卫顺序） | 现状公式逐字搬；边界值写成单测（0.05 / 3.0 / 2.0 / duration 0 / 哈希与锁定的先后）；每个接入点在 diff 里保持「一进一出」 |
| `$player.volume` 绑定被破坏 | 明确保留 `@Published var volume` 存储属性 + `didSet`，不改 `PlayerBarView.swift:92` |
| 状态双源 | 纯类型不持有任何 `@Published`；AppState / PlaybackController 的 `@Published` 是唯一状态源；`MuteMemory` 只是 controller 内部派生记忆，每次 `volume` 变化后同步回 `isMuted` |
| 范围蔓延成状态机重构 | §2 非目标写死；每个新类型单文件、无外部依赖；单测不碰文件系统 / UserDefaults / 真实音频 / AppKit |
| 断言文案导致文案改动即红 | 只对用户可见的锁因 / 提示文案断言（它们本身就是契约），不断言无关标点 |

**回退**：按步回退；纯函数新增文件可整文件删除；AppState / PlaybackController 的接入点都是局部调用替换，不涉及状态存储迁移。

## 9. 实施结果（2026-12-31）

- 7 步全部完成：新增 PlayerCore 5 个文件 + `Models.swift` / `PlayQueue.swift` 两处扩展；`AppState.swift` 与 `PlaybackController.swift` 改为委托调用（净 -51 行）；新增 5 个测试文件、61 个用例。
- 验证：`npm run app:test` 166 个用例 / 19 个 suite 全绿（原 105 个未改动）；`npm run app:build` 通过；`npm run typecheck` 通过。
- 与方案的偏差：仅用例数（实际 61，计划约 59）——`PlaybackRulesTests` 合并为 10 个、`LibraryNavigationTests` 拆为 13 个，覆盖点不变；`PlaylistEditPolicyTests` 的锁定夹具须用 `.unrecognized` 的 `PlaylistEntry`（`PlaylistDraft(playlist:)` 读的是 `playlist.entries` 而非 `resolved.rows`），夹具已按真实结构构造。
- 未做：`MUSIC_TEST_LIBRARY` 实盘抽检可选。

### 9.1 手工冒烟（Computer Use / AX，2026-12-31 21:53–22:10）

| 项 | 结果 |
|---|---|
| 1 音量 / 静音 | Slider 拖到 0 → `volume=0` 落盘；退出重开 slider 仍为 0；`⌘↑/↓` 步进 0→0.05→…→0.7→0.75→调低回 0.7（夹取与两位小数正确）。**未自动化**：`M`、`Space`（本地 NSEvent 监听）——AX 按键与系统 CGEvent 均未送达应用；逻辑由 `VolumeRulesTests` 覆盖，键位映射由 `ShortcutRouterTests` 覆盖，这两键仍建议人工点一下 |
| 2 续播 | 启动恢复上次曲目《懦夫》暂停于 0:08（存档 8.98s）；点播放从 0:14 续到 0:17；退出重开后仍恢复为 0:08 暂停 |
| 3 上一首 / 循环 | 播到 17s 按 `⌘←` 回本曲开头 0:00；3 秒内再按 `⌘←` 切上一首《懦夫》（3:38）；循环按钮点击 4 次 `off→all→one→off`（`UserDefaults.repeatMode` 与图标 `repeat` / `repeat.1` 核对，回到 off）。**未实时等**：自然播完（由 `PlayQueueTests.advanceAfterEnd` 覆盖） |
| 4 歌单 | 临时 `zz-smoke-locked` / `zz-smoke-edit`：含无法解析行的歌单显示 0 首 / 1 个条目不可播放、`编辑` 禁用、行标「无法解析的路径」，且不出现在曲目右键「添加到歌单」子菜单（锁定歌单被过滤）；外部改卡上 `zz-smoke-edit` 后快捷添加 → 提示「卡上歌单已变化，已刷新，请重试」且文件未改；再次添加成功（3 行、UTF-8、CRLF、`A:\` 反斜杠；备份为改前 sha）；重复添加 → 「「Prologue」已在歌单「zz-smoke-edit」中」且文件 sha 不变。临时歌单、`._` 侧车与本次备份已清理，卡上恢复原 4 个 m3u |
| 5 资料库 / U 盘 | 专辑 / 艺术家 / 歌曲切换后侧栏高亮跟随；搜索「晴天」得 2 个结果且高亮消失，清空后回歌曲并恢复高亮；打开歌单 `def` 高亮转到歌单；`diskutil unmount` → 显示「U 盘已拔出」空状态并暂停；`diskutil mount` → 自动重扫回到「周杰伦」目录、恢复《懦夫》暂停于 0:08 |
