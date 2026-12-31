# 2026-12-30 MusicPlayer 只读引入 M1 Plus 歌单（方案 A）

> 状态：**已完成**（选 A；2026-12-30 已实施并推送 `a4551b0`，用户验收通过，见 §12 实施记录）。
> 格式依据：`docs/research/2026-12-30-m1plus-m3u-playlist.md`、`docs/devices.md` §5（实测：卡根 `_explaylist_data/*.m3u`，
> 无头无 `#EXTINF`，一行一条 `A:\` + 反斜杠绝对路径，UTF-8 无 BOM，CRLF；导入靠设备侧「导入歌单」）。
> 后续（方案 B：Mac 侧编辑写回）已另立 plan 并实施：`docs/plans/2026-12-30-player-playlist-editing.md`（提交 `9aaa061`）。

## 1. 现状（2026-12-30 读码）

- 播放器目前没有任何「歌单」概念：侧栏只有目录树（`SidebarView.swift:12-29`），主区按 `problemCategory > 搜索 > 目录` 三态切换
  （`ContentAreaView.swift:10-24`）；`Track.relativePath`（`Models.swift:68-117`）即队列用的 trackID。
- 播放入口 `PlaybackController.play(trackIDs:startAt:)`（`PlaybackController.swift:133-142`）接收**任意 `[String]` trackID 列表 + 起始下标**，
  不要求来自目录 —— 歌单播放直接复用它，不动队列逻辑。
- 扫描器会递归所有目录（`LibraryScanner.swift:132-193`，只跳 `.` 开头项与 `System Volume Information`），
  所以卡根 `_explaylist_data/` 现在会作为「0 首曲目的文件夹」出现在目录树里。
- 索引缓存 `IndexSnapshot`（`Models.swift:193-205`）只存曲目；扫描每次都会重新枚举目录，但只对音频读文件头 / 走缓存。
- 扫描完成在后台线程组装 `LibraryIndex`，回主线程设 `index`（`AppState.swift:189-237`）；重扫 / 重插 / 换库都走同一个 `startScan`。

## 2. 数据来源与解析规则（PlayerCore 纯逻辑，不写盘）

目录：`<曲库根>/_explaylist_data/`（**只认根级这一层**，不递归子目录）。

读取（`PlaylistReader.load(rootURL:)`）：

- 目录不存在 → 返回空数组（没有歌单，不算错）。
- 只收扩展名为 `.m3u` 的普通文件；**跳过 `.` 开头的一切文件**（`._*` AppleDouble、`.DS_Store`）。
- 按文件名 `localizedStandardCompare` 排序。
- 文件读失败 / 非合法 UTF-8 → 仍返回该歌单，`readError` 带原因、`entries` 为空，界面显式展示（不静默丢）。

解析（`PlaylistReader.parse(text:)`）：

| 输入 | 处理 |
|---|---|
| 换行 | 按 `\n` 切行，去掉行尾 `\r`（CRLF / LF 都吃） |
| 空行、纯空白行 | 忽略 |
| `#` 开头行 | 忽略（兼容 `#EXTM3U`/`#EXTINF` 等指令行；**不解析**其内容） |
| 文件头 BOM | 有则剥掉（设备导出没有 BOM，防御性） |
| 路径行 | 认 `^[A-Za-z]:[\\/]` 盘符前缀（导出实测是 `A:\`）+ 其后内容；剥前缀、`\` → `/`、得到卡内相对路径（如 `孙燕姿/2005 - 完美的一天/01 - 完美的一天.flac`）。**不做 trim、不做 Unicode 归一化、不改大小写** |
| 不符合盘符前缀（如 `/孙燕姿/...`、相对路径、空路径、带前导 `/` 的转换结果） | 记为 `unrecognized`，原样保留该行，界面标「无法解析的路径」 |

与曲库对齐（`PlaylistResolver.resolve(_:tracksByPath:)`，`tracksByPath` 来自 `index.tracks`）：

- `parsed` 且相对路径 **精确命中** `tracksByPath` → `track(Track)`；
- `parsed` 但索引里没有 → `missing(relativePath)`，界面标「不在曲库中」（不在索引：文件不存在，或不是受支持的 FLAC / MP3）；
- `unrecognized` → `invalid(rawLine)`；
- 顺序 / 重复条目**原样保留**（m3u 行序即播放顺序；同一首出现两次就两行）；
- 每行带 `number`（1 起，含失效行），即歌单页显示的序号 = 文件条目位置。

## 3. 模块与类型（新增 `player/Sources/PlayerCore/Playlists.swift`）

```swift
public struct PlaylistEntry: Equatable, Sendable {
    public enum PathState: Equatable, Sendable {
        case parsed(relativePath: String)   // 卡内相对路径，用 "/" 分隔
        case unrecognized
    }
    public let lineNumber: Int              // 原文件行号（1 起，供排查）
    public let rawLine: String
    public let pathState: PathState
}

public struct Playlist: Equatable, Sendable {
    public let fileName: String             // 如 "abc.m3u"（视图标识 / id）
    public let name: String                 // 去 .m3u 扩展名，显示用
    public let entries: [PlaylistEntry]
    public let readError: String?           // 非 nil 时 entries 为空
}

public struct ResolvedPlaylist: Equatable, Sendable {
    public enum Row: Equatable, Sendable {
        case track(Track, number: Int)
        case missing(relativePath: String, number: Int)
        case invalid(rawLine: String, number: Int)
    }
    public let playlist: Playlist
    public let rows: [Row]
    public var playableTrackIDs: [String]   // 只含 .track 的 relativePath，按序
    public var playableCount: Int
    public var issueCount: Int              // missing + invalid
    public func playableIndex(ofRowAt index: Int) -> Int?  // 行下标 → playableTrackIDs 下标
}

public enum PlaylistReader {
    public static let folderName = "_explaylist_data"
    public static func relativePath(fromLine line: String) -> String?
    public static func parse(text: String) -> [PlaylistEntry]
    public static func load(rootURL: URL) -> [Playlist]
}

public enum PlaylistResolver {
    public static func resolve(_ playlist: Playlist, tracksByPath: [String: Track]) -> ResolvedPlaylist
}
```

纯函数为主；`load` 只读文件与列目录，**不含任何写 / 创建 / 删除 API 调用**（代码评审时 grep 确认）。

## 4. 界面与交互

### 4.1 侧栏（`SidebarView.swift`）

- 滚动区顶部加「歌单」分组（仅当 `state.playlists` 非空时显示）：小标题「歌单」，下面每个歌单一行
  （`music.note.list` 图标 + `playlist.name` + 右侧可播放数，样式对齐目录行 `SidebarNodeView`）。
- 选中态：`state.selectedPlaylist == fileName && state.problemCategory == nil && 搜索词为空`，高亮样式同目录行。
- 目录树行的 `isActive`（`SidebarNodeView.isActive`，`SidebarView.swift:125-129`）补充 `state.selectedPlaylist == nil`，避免两处同时高亮。
- 歌单分组与目录树之间用一条 `Divider()` 隔开。

### 4.2 主区（`ContentAreaView.swift`）

切换优先级改为：`problemCategory > 选中歌单 > 搜索 > 目录`。

新增 `PlaylistView`（放 `ContentAreaView.swift` 私有 struct，与 `SearchListView` 同风格）：

- 标题行：歌单名（15 bold）+ `N 首`（可播放数）+ 若有失效条目：橙色 `M 个条目不可播放`。
- 副行（11.5 secondary）：`_explaylist_data/<fileName>`，小字说明来源。
- `readError != nil`：橙色提示条显示 `无法读取歌单：<原因>`，不列曲目。
- 否则 `TrackListHeaderRow()` + `LazyVStack`：
  - `.track` → 复用 `TrackRowView`（`rowIndex: number`、`showFolderPath: false`、`isCurrent: marker.currentPath == track.relativePath`、`isFlashing: false`、`onTap:` 见下）；
  - `.missing` → 灰色行：`序号 · ⚠ 不在曲库中` + 相对路径小字（悬停提示：不存在，或不是受支持的 FLAC / MP3）；
  - `.invalid` → 灰色行：`序号 · ⚠ 无法解析的路径` + 原始行小字；
  - 失效行不可点（无 tap 动作）。
- 空歌单（0 条目）：居中「这个歌单是空的」。
- 播放：点第 k 行（`.track`）→ `state.player.play(trackIDs: resolved.playableTrackIDs, startAt: resolved.playableIndex(ofRowAt: k)!)`；队列 = 歌单内可播放曲目（行序），失效行不入队。
- 同一首在歌单里重复出现时，播放行高亮会同时亮两行（`marker` 只按 `relativePath` 判定，接受，不做特殊处理）。

### 4.3 工具栏

- 「只看有问题的曲目」按钮的 disabled / 置灰条件（`LibraryView.swift:137-139`）加上 `|| state.currentPlaylist != nil`；歌单视图不吃该筛选。
- 搜索框输入非空时的 `onChange`（`LibraryView.swift:104-108`）除清 `problemCategory` 外，同时清 `selectedPlaylist`。

### 4.4 导航互斥（`AppState`）

- 新增 `@Published var selectedPlaylist: String?`（存 `fileName`）；派生 `var currentPlaylist: ResolvedPlaylist?`。
- `openPlaylist(fileName:)`：存在才切；置 `selectedPlaylist`、清 `searchText` / `problemCategory` / `onlyProblems` / `flashTrack`、`showProblemPanel = false`。
- `navigate(to:)`、`openProblemCategory(_:)`、`locate(relativePath:)` 末尾都清 `selectedPlaylist = nil`。

## 5. 状态、刷新与异常

- `startScan`：扫描开始时 `playlists = []`；后台闭包里 `scanner.scan` 返回后紧接 `PlaylistReader.load(rootURL:)` +
  `PlaylistResolver.resolve`（拿 `result.tracks` 建字典），与 `index` 一起回主线程赋值（`AppState.swift:197-237`）。
  歌单文件只有几 KB，不额外起线程、不进 `IndexSnapshot` 缓存（每次扫描现读，m3u 改了不会因音频缓存命中而陈旧）。
- 扫描完成后：若 `selectedPlaylist` 在新 `playlists` 里仍存在则保留（重扫后原地刷新歌单页）；不存在则置 `nil` 回目录根。
- 拔卡：现有 `isLibraryUnmounted` 空状态不变；重插 `remount` 走同一 `startScan`，歌单随扫描刷新。
- 只在「重新扫描 / 重插卡 / 启动 / 换库」时刷新歌单，不做 FSEvents 实时监视（界面提示靠文档 + 歌单页副行显示的来源路径）。
- 扫描器（`LibraryScanner.collectDirectory`）：根级目录名为 `_explaylist_data` 时跳过、不建 `FolderNode`（它不是音乐目录，由歌单功能接管）；
  **只在 `relativePath.isEmpty`（顶层）时生效**，深层同名目录照旧显示。它里面没有音频，跳过不影响 `totalAudioFiles` 与问题统计。

## 6. 改动清单

| 文件 | 改动 |
|---|---|
| `player/Sources/PlayerCore/Playlists.swift`（新） | §3 的类型与 `PlaylistReader` / `PlaylistResolver` |
| `player/Sources/PlayerCore/LibraryScanner.swift` | `collectDirectory` 顶层跳过 `_explaylist_data` |
| `player/Sources/MusicPlayer/AppState.swift` | `playlists` / `selectedPlaylist` / `currentPlaylist`、`openPlaylist`、扫描后加载解析、各导航互斥清空 |
| `player/Sources/MusicPlayer/Views/SidebarView.swift` | 「歌单」分组 + 选中态；目录行 `isActive` 加 `selectedPlaylist == nil` |
| `player/Sources/MusicPlayer/Views/ContentAreaView.swift` | 切换优先级 + 私有 `PlaylistView` |
| `player/Sources/MusicPlayer/LibraryView.swift` | 工具栏禁用条件 + 搜索 onChange 清 `selectedPlaylist` |
| `player/Tests/PlayerCoreTests/PlaylistTests.swift`（新） | §7 单测 |
| `README.md` | 「功能」加歌单一条；「数据与边界」写明仍只读、歌单来自卡上 `_explaylist_data/*.m3u`（只读、不写回）；不写回、不自动刷新说明 |
| `TODO.md` | 该条记「A 已实施」，写明 B 仍未做 |

## 7. 单测（`npm run app:test` 新增 `PlaylistTests`，全部用字符串 / 临时目录夹具，不放音频）

1. 用 `docs/research/...` 里 `abc.m3u` 的 6 行原文做夹具：6 条全 `parsed`，相对路径正确（中文、空格、全角括号、en dash）。
2. `A:\a\b.flac` → `a/b.flac`；盘符大小写 / `A:/` 也认；`/a/b.flac`、`a\b.flac`、`C:` 后为空 → `unrecognized`。
3. CRLF 与 LF 解析结果相同；空行 / 纯空白行 / `#EXTM3U` / `#EXTINF:1,x` 被忽略；带 BOM 的文本可解析。
4. 非法 UTF-8 字节 → `load` 返回 `readError != nil` 的歌单（不丢）。
5. `load` 临时目录：建 `_explaylist_data/` 放 `b.m3u`、`a.m3u`、`._x.m3u`、`.DS_Store`、`note.txt` → 只出 `a`、`b` 且按名排序；
   无 `_explaylist_data/` → 返回空、不抛错。
6. `resolve`：命中 → `.track`；索引里没有 → `.missing`；`unrecognized` → `.invalid`；顺序 / 重复条目保留；
   `playableTrackIDs` 只含 `.track`；`playableIndex(ofRowAt:)` 在失效行夹在中间时映射正确。
7. `LibraryScanner`：根级 `_explaylist_data/` 不出现在 `index.root.children`，深层同名目录仍出现，音频计数不变。

## 8. 交付前自测（我用 computer use 手动走查，不加 E2E 测试、不入库）

单测（§7）只覆盖 PlayerCore 纯逻辑；侧栏分组、导航互斥、播放队列这些 SwiftUI 行为我在交付前**自己用 computer use 在本机真实 app 上手动走查**，发现问题就地修、修完重跑单测/构建并重走相关步骤。**不新增 E2E 脚本、测试目标或依赖，不往仓库里放任何夹具**。走查用卡上现有 4 个歌单（只读，不写卡）：

1. **基线**：走查前后各记一次 `/Volumes/NO NAME/_explaylist_data/` 的 `ls -la` + 每个 `*.m3u` 的 sha256，比对必须完全一致（证明确实只读、没写卡）。
2. **启动**：侧栏顶部出现「歌单」组，4 个歌单都在（`abc` 6 首、`T5-exportfmt` 4 首，`对比` / `west life` 数量与文件条数一致）；**目录树里不再出现** `_explaylist_data` 文件夹。
3. **`T5-exportfmt`**：主区 4 行、序号 1–4、顺序 = 完美的一天 → Get Lucky → Motherboard → Forever；副行显示 `_explaylist_data/T5-exportfmt.m3u`；点第 2 首 → 播放条显示 Get Lucky 且进度时间在走；连点「下一首」→ Motherboard → Forever（队列 = 歌单可播行序，跨目录曲目入队）；不崩、无错误提示。
4. **`abc`**：6 首、序号 1–6，中文 / 空格 / 全角括号路径都在；点其中一首能播。
5. **导航互斥**：选着歌单点侧栏某目录 → 目录视图、目录行高亮、歌单行取消高亮；点回歌单后在搜索框输入词 → 切搜索结果、歌单取消选中；清空搜索回到目录（不自动回歌单）；打开问题面板点一个类别 → 该类别视图优先，歌单取消选中。
6. **工具栏**：选中歌单时「只看有问题的曲目」按钮为禁用 / 置灰态；退出歌单后恢复可用。
7. **重扫与重启**：在歌单页点「重新扫描」→ 歌单仍在、页面不崩、选中态合理；退出 app 重开 → 4 个歌单与数量一致，基线比对零写入。
8. **异常形态**（缺文件行 / 无法解析行 / 读取失败 / 空歌单 / 重复条目）：真卡上不制造这些文件，**由 §7 单测覆盖**；若走查中想顺手确认界面表现，我可在 `/tmp` 临时建一个小库用 app 打开看一眼，测完即删、不入库。

说明：
- 我听不到声音：播放以「播放条=播放中、进度在走、下一首按队列正确切换、无错误提示、不崩」为准；真卡实际发声留给用户按 §9 抽检确认。
- 听不到的还有「拔卡/重插」的卷事件（要走现有的 `remount` 路径）：走查里用退出重开覆盖冷启动路径，真拔插留给用户抽检。
- 走查中发现的任何问题（产品 bug 或 plan 设计遗漏）：记录现象（预期 vs 实际）→ 修代码或按 §11 调设计 → 重跑 `app:test` / `app:build` / `typecheck` → 重走相关步骤，直到全部通过；结论写进 §12「实施记录」。

## 9. 验收

自动化门槛（全过才交付）：`npm run app:test`（含 §7 单测）、`npm run app:build`、`npm run typecheck` 通过；§8 手动走查全部通过、卡上 m3u 前后 sha256 一致。

用户真卡抽检（可选、轻量；卡上现有 `abc` 6 首、`对比` 2 首、`west life`、`T5-exportfmt` 4 首）：

1. 插卡打开真实 app：侧栏顶部出现「歌单」组，列出 4 个歌单，名称与数量对得上（`T5-exportfmt` 4 首；`abc` 6 首；`对比` 2 首）；目录树里**不再出现** `_explaylist_data` 文件夹。
2. 点 `T5-exportfmt`：4 行，顺序 = 完美的一天 → Get Lucky → Motherboard → Forever；点第 2 首**能听到声音**，播完接第 3 首。
3. 点 `abc`：6 首都在，能播。
4. 选歌单 → 点目录 / 输入搜索词，高亮与视图互斥正常。
5. 退出重开 / 拔掉重插卡：歌单仍在；卡上 m3u 的 mtime / 内容不变（手工比对）。

## 10. 明确不做 / 已知限制

- 不编辑、不新建、不删除、不排序歌单；不写卡；设备「导入歌单」仍需手动。
- 不认 `.m3u8`、不探测 GBK、不解析 `#EXTINF`、不认 `../` 或正斜杠路径（实测设备只导出 `A:\` 反斜杠；其他写法显示为「无法解析」）。
- 不记忆「上次从哪个歌单播」：续播 / 重插恢复仍把队列设为上次曲目所在目录（现状逻辑，`AppState.restoreResumeState`）。
- 歌单里的曲目不进问题面板 / 问题计数；搜索不搜歌单名。
- 不做歌单封面、不监听文件变化。

## 11. 如需改选（备查）

- 歌单分组改放侧栏底部：把 §4.1 的「顶部」挪到目录滚动区末尾即可，其余不变。
- 失效行要不要允许点击定位到其所在目录：本轮不做，只显示路径。

## 12. 实施记录（交付时填）

- 日期 / 提交：2026-12-30；随本次 `feat(player): read-only card playlists (plan A)` 提交。
- `npm run app:test`（78 tests / 12 suites，含新增 `PlaylistTests` 7 条）/ `app:build` / `typecheck`：全过。
- §8 手动走查（computer use，真实卡 `/Volumes/NO NAME`，只读）结论：全部通过 ——
  1) 基线：走查前后 `_explaylist_data/*.m3u` 的 sha256 与 mtime/size 两次比对完全一致，卡上零写入；
  2) 启动：侧栏顶部「歌单」组列出 4 个（`abc` 5 首、`T5-exportfmt` 4 首、`west life` 12 首、`对比` 2 首），目录树无 `_explaylist_data`；
  3) `T5-exportfmt`：4 行序号 1–4、顺序 完美的一天 → Get Lucky → Motherboard → Forever；点第 2 首播放条显示 Get Lucky、进度在走；连点「下一首」→ Motherboard → Forever → 回到完美的一天（队列恰为歌单 4 首，跨目录入队）；不崩；
  4) `abc`：5 首可播 + 1 条 `.ape` 行标灰（见下）；点第 3 行（前面夹着失效行）播放正常，「下一首」从第 3 行跳到第 4 行（失效行不入队、下标映射正确）；`对比` 2 首（两个不同目录的《爱在西元前》）正常；`west life` 12 首 + 103 条标灰正常；
  5) 导航互斥：选歌单点侧栏目录 → 目录高亮、歌单取消；点回歌单输入 `Get` → 搜索结果、歌单取消；清空搜索回目录视图（不回歌单）；问题面板点「缺封面」→ 主区 `问题 · 缺封面 64 首`、歌单取消；
  6) 选歌单时「只看有问题的曲目」按钮为 disabled；回目录后恢复可用；
  7) 歌单页点「重新扫描」→ 仍在 `T5-exportfmt` 页原地刷新 4 首（播放按设计停止）；退出重开 → 4 个歌单仍在、数量一致；
  8) 异常形态（缺文件 / 无法解析 / 读失败 / 空歌单 / 重复条目）未在真卡制造文件，由 §7 单测覆盖。
- 自测发现并修复的问题（现象 / 原因 / 改法）：
  1) `abc` 第 2 条 `梁静茹 - 丝路.ape` 文件真实存在，但扫描器只收 FLAC / MP3，不在索引里 → 原计划行文案「文件不存在」误导。改法：行文案改「不在曲库中」（悬停提示：不存在或不是受支持的 FLAC / MP3），标题橙字改「M 个条目不可播放」；同步改 §2 / §4.2 文案与单测不受影响（单测断言状态枚举，不依赖文案）。
