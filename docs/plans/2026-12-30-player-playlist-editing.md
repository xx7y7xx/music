# 方案 B：MusicPlayer 编辑卡上歌单（只写 `_explaylist_data/*.m3u`）

状态：已完成（提交 `9aaa061`；2026-12-30 实施并推送，用户确认测试通过——UI 拖拽换序 + 真机抽检，见 §12 实施记录）。前置设备实测已完成（`docs/research/2026-12-30-m1plus-m3u-playlist.md` 第二～四轮、`docs/devices.md` §5）。

## 1. 现状与前提

- 方案 A 已落地（提交 `3542b26`/`a4551b0`）：`PlayerCore/Playlists.swift` 只读解析 `_explaylist_data/*.m3u` 并按行序播放；`LibraryScanner` 顶层跳过该目录；侧栏顶部「歌单」分组 + `PlaylistView`；无任何写接口。
- 设备行为已实测确定：
  1. 设备歌单在**机内库**副本，不实时读卡；改/删卡上 m3u 后要点「导入歌单」才生效；
  2. **导入 = 全量 upsert**（无单选）：同名覆盖不重复；卡上已无的旧歌单**不删**；
  3. **删除歌单**（支持多选 + 全选）只删机内，**不动卡上文件**；
  4. **导出 = 全量覆盖写回** `_explaylist_data/`：会覆盖同名、**重建卡上已删的歌单**；mtime 全被写成设备固定时钟（`2020-04-08`），**不能作变更判断**；
  5. **清空重导已验证**：设备全选删除 → 点「导入歌单」→ 4 个歌单 1:1 恢复，卡上文件零改动。
- 因此定下的工作流（本次实现围绕它）：
  **卡上 `_explaylist_data/*.m3u` = 唯一事实源**；Mac 上增删改 → 写卡 → 用户在设备上「全选删除歌单 → 导入歌单」全量重建。**约定不在设备上编辑 / 导出**（导出会全量覆盖卡上文件）。
- 只读边界收窄（要改 `README.md`）：**音频、标签、目录、非 m3u 文件仍然只读**；唯一允许写的是 `_explaylist_data/` 顶层 `.m3u` 的新建 / 改写 / 删除，且只在用户明确点「保存」或「删除」时发生；不自动保存、不后台写、不监听文件系统。

## 2. 写盘契约（硬规则）

- **字节格式**（与 `abc.m3u` 一致）：UTF-8 无 BOM；CRLF，每行含末行；一行一条 `A:\` + 反斜杠路径；无 `#EXTM3U`/`#EXTINF`；无空行。文件名 `<歌单名>.m3u`。
- **行保真**：草稿每行存 `rawLine`；未改动的行（含移动后）原样回写；新增行由 `A:\` + `relativePath`（`/`→`\`）生成。整文件由「各行以 CRLF 连接 + 末尾 CRLF」重渲染——设备导出文件与本 app 写的文件往返**逐字节相等**（单测 golden 固定）。
  已知规范化（会记在文档）：注释行（`#`）与空行在改写时丢弃；LF-only / 带 BOM 的文件改写后归一化为 CRLF / 无 BOM。
- **可编辑性**：`readError != nil` 或含**无法解析**行（`.unrecognized`）的歌单**只读锁定**（编辑按钮 disabled + 写明原因，避免写坏）；含「不在曲库中」行（`.missing`）的歌单**可编辑**（缺文件行可保留 / 移动 / 删除，但**新增条目必须命中索引**）。
- **不允许保存空歌单**（0 行报错；设备对空 m3u 的行为未测，不猜）。
- **歌单名规则**（trim 首尾空白后校验）：非空；不以 `.` 开头；不含 `/ \ : * ? " < > |` 及控制字符；不以空格或点结尾；`name.m3u` 总长 ≤ 200 个 UTF-16 单元；**大小写不敏感查重**（FAT32 不区分大小写）：与现有其他歌单冲突报错；仅大小写不同的改名（`abc`→`ABC`）拒绝并说明。
- **外部变更检测**：打开草稿时记下原文件 sha256（`baseHash`；新建为 nil）。保存前重读卡上当前字节算 sha256，与 `baseHash` 不一致 → **拒绝保存**、草稿保留、提示「卡上文件已被外部修改（可能是设备导出），请重新扫描后再改」。
- **备份（卡外）**：任何改写 / 删除 / 改名前的原文件复制到 `~/Library/Application Support/MusicPlayer/PlaylistBackups/<yyyyMMdd-HHmmss>-<rand4>/<原文件名>`，核对备份 sha256 与原文件一致后才继续；备份失败则中止写盘。**不往卡上放备份**（不干扰设备扫描）；恢复 = 手动把备份拷回（不提供自动回滚 UI）；备份目录不自动清理。
- **原子写**：在 `_explaylist_data/` 写临时文件 `.MusicPlayer-<uuid>.tmp` → `fsync` → `rename(2)` 覆盖目标（同卷原子）；失败清掉 tmp；写完立刻**回读校验字节**与期望一致，不一致报错并告知备份位置。写后若 macOS 生成了 `._<fileName>` 侧车，删掉它（只删本次写出的那个）。
- **删除**：先备份 → 再 `unlink`。
- **改名** = 写新文件（备份旧 + 回读校验）→ 删旧文件（旧已在备份）；删旧失败明确报错（说明新文件已写入）。
- **范围锁死**：只碰 `_explaylist_data/` 顶层 `.m3u`（`.m3u` 小写后缀按现有 Reader 口径，跳过 `.` 开头）；不碰音频、标签、目录、子目录、非 m3u 文件；不写 `.m3u8`、不写 `#EXTINF`。

## 3. PlayerCore 新增：`player/Sources/PlayerCore/PlaylistWriter.swift`

纯逻辑 + 文件 I/O，可单测（`CryptoKit` 的 SHA256，同 `IndexCache`）：

- `public struct PlaylistDraft: Equatable`：`originalFileName: String?`（nil = 新建）、`name: String`、`rows: [Row]`、`baseHash: String?`。
  `Row { rawLine: String; relativePath: String?; isNew: Bool }`（`relativePath` 用于对齐索引，`isNew` 标记新增行必须命中索引）。
  附带纯逻辑：`init?(playlist:baseHash:)`（遇到 `.unrecognized` 返回 nil → 只读）、`move(from:to:)`、`remove(at:)`、`append(relativePath:)`、`isDirty`（对比原始行序 / 名称）。
- `public enum PlaylistWriter`：`fileName(forName:)`、`validateName(_:existing:originalFileName:) throws`（`PlaylistValidationError`：空 / 点开头 / 非法字符 / 尾空格或点 / 过长 / 冲突 / 仅大小写改名 / 空歌单 / 新增行未命中索引 / 行内含换行）、`line(forRelativePath:)`（`/`→`\`，拒 CR/LF）、`render(lines:) -> Data`（UTF-8 无 BOM、CRLF、末行 CRLF）。
- `public enum PlaylistStore`：`hash(of data: Data)`、`hashOfFile(rootURL:fileName:) throws -> String?`、`backup(...)`、`save(draft:rootURL:existingFileNames:backupRoot:) throws -> String`（校验 + 外部变更检测 + 备份 + 原子写 + 回读校验 + 改名删旧 + 侧车清理）、`delete(fileName:rootURL:backupRoot:) throws`。错误类型 `PlaylistStoreError`（`externalChange` / `backupFailed` / `writeFailed` / `verifyFailed` / `deleteFailed`），文案由 App 层映射。

## 4. AppState（`player/Sources/MusicPlayer/AppState.swift`）

- 新增状态：`@Published var playlistDraft: PlaylistDraft?`（非 nil = 编辑中）；`@Published var playlistAlert: PlaylistAlert?`（`error(title:message:)` / `confirmDelete(fileName:)` / `discardPending(action:)`）；`@Published var playlistEditorBusy = false`；`private var playlistHashes: [String: String]`（每次读卡时记录，用于快速添加的过期检测）；`private var playlistToken`（并发令牌，防止旧请求覆盖新结果）。
- `func reloadPlaylists()`：后台读 `PlaylistReader.load` + 各文件 sha256 → 用当前 `index` 的 tracks 做 `PlaylistResolver.resolve` → 回主线程赋值 `playlists` / `resolvedPlaylists` / `playlistHashes`；选中歌单还在就保留、不在则回目录根。（`startScan` 的后台段改成复用同一逻辑，去重。）
- 编辑动作：`beginEditingPlaylist(fileName:)`（锁定歌单拒绝并给错误）、`beginNewPlaylist()`（草稿名默认「新建歌单」，冲突自动加序号；空行）、`cancelEditingPlaylist()`（dirty 走确认）、`saveEditingPlaylist()`（校验 → `PlaylistStore.save` → reload → 选中写出的文件 → `notice` 提示「已保存到 `_explaylist_data/<文件名>`；在设备上全选删除歌单后点「导入歌单」生效」；失败保留草稿并弹错误）、`deletePlaylist(fileName:)`（走确认 → `PlaylistStore.delete` → reload → 若选中的被删则回目录根 → notice）。
- 草稿变更方法（供 UI）：`addTrackToDraft(_:)`、`removeDraftRow(at:)`、`moveDraftRows(from:to:)`、`updateDraftName(_:)`。
- 快捷添加：`quickAddToPlaylist(fileName:track:)`——仅无草稿时可用；歌单须可编辑；先重读卡上该文件：sha256 与 `playlistHashes[fileName]` 不一致 → `reloadPlaylists()` + notice「卡上歌单已变化，已刷新，请重试」；一致则 `PlaylistEntry` 原始行 + 生成新行 → 走同一套校验 / 备份 / 原子写 / 回读 → reload → notice；已在歌单里（同 `relativePath` 已有一行）→ 不写、notice 提示「已在歌单中」。
- **未保存保护**：`hasUnsavedPlaylistDraft`（dirty）。`navigate` / `openPlaylist` / `openProblemCategory` / `rescan` / `chooseLibrary` / `beginNewPlaylist` 增加 gating：dirty 时先弹确认（保存 / 丢弃更改 / 取消），待办动作存 `pendingAction`，保存成功后再执行；不 dirty 或确认后放行。`startScan` 清空草稿（remount 自动重扫直接丢弃并 notice）。搜索框与「只看有问题的曲目」在编辑态禁用（`LibraryView`）。

## 5. 界面

### 5.1 侧栏（`Views/SidebarView.swift`）

- 「歌单」组改为**只要曲库加载成功就显示**（`state.index != nil`），组标题行右侧加 `+` 按钮（新建歌单）；原先 `!playlists.isEmpty` 才显示的条件去掉。
- `SidebarPlaylistRow`：点击 → `state.requestOpenPlaylist`（走未保存保护）；右键菜单「删除…」（走确认）；编辑中（`playlistDraft?.originalFileName == fileName`）行尾显示 `pencil` 小标。
- 目录行点击 → 同样走未保存保护（`requestNavigate`）。

### 5.2 只读视图 → 编辑入口（`Views/ContentAreaView.swift`）

- `PlaylistView` 标题行右侧加「编辑」按钮（`pencil`）：可编辑 → `beginEditingPlaylist`；锁定（`readError` / 含无法解析行）→ disabled，`.help` 写明原因；新建中 / 编辑中由 `state.playlistDraft` 优先展示 `PlaylistEditorView`。
- `PlaylistEditorView`：
  - 顶栏：`TextField("歌单名", text: 绑定 draft.name)`（限宽约 240）、「保存」（`.borderedProminent`）、「取消」、dirty 时「未保存」小字；副行 `_explaylist_data/<当前名字>.m3u` 实时跟着输入走；并排一行提示「保存后在设备上：全选删除歌单 → 导入歌单」。
  - 曲目列表用 `List` + `.onMove` 支持拖拽排序（plain 样式）；每行：序号、`TrackRowView` 复用不了就同风格只读行（title / artist 或 `⚠ 不在曲库中` + 相对路径小字）、右侧移除按钮（`minus.circle`，不删音频）。空草稿显示「这个歌单还没有曲目」。
  - 底部「＋ 添加曲目…」打开 `TrackPickerSheet`：搜索框 + `state.index.tracks` 过滤（title / artist / album / fileName / relativePath，同 SearchListView 口径）+ 行尾 `+` 追加到草稿末尾，可连续添加；显示「已在歌单」标记但允许重复添加（不改语义，与 A 保留重复条目一致）。
  - 行序 / 移除 / 名称改动只改草稿，不写盘；点「保存」才写。
- `FolderContentView` / `SearchListView` 的 `TrackRowView` 外加 `.contextMenu`：「添加到歌单 → <歌单名列表>」（仅可编辑歌单；草稿存在或无歌单时不给菜单）→ `state.quickAddToPlaylist(...)`。
- 确认 / 错误弹窗挂在 `RootView`（或 `ContentAreaView`）：
  - 删除确认：「删除歌单「X」？只删卡上 `_explaylist_data/X.m3u`（不删音频文件）；设备里的旧歌单需在设备上清空后重新导入。」
  - 未保存确认：「歌单「X」有未保存的修改」→ 保存 / 丢弃更改 / 取消。
  - 错误 alert 显示 `playlistAlert` 文案。

### 5.3 其它

- `AppDelegate.applicationShouldTerminate`：有未保存草稿时拦下并弹确认（保存 / 丢弃 / 取消）。
- 播放不打断：草稿修改 / 保存 / 改名 / 删除都不改正在播放的队列（队列是点播时的快照）；下次点播用新行序。

## 6. 改动清单

| 文件 | 改动 |
|---|---|
| `player/Sources/PlayerCore/PlaylistWriter.swift`（新） | `PlaylistDraft` / `PlaylistWriter` / `PlaylistStore` / 错误类型（§3） |
| `player/Sources/MusicPlayer/AppState.swift` | 草稿 / 弹窗 / 哈希状态、`reloadPlaylists`、编辑保存删除、快捷添加、未保存保护、notice |
| `player/Sources/MusicPlayer/Views/SidebarView.swift` | 歌单组常显 + `+`、右键删除、编辑中标记、点击走 gating |
| `player/Sources/MusicPlayer/Views/ContentAreaView.swift` | 「编辑」按钮、`PlaylistEditorView`、`TrackPickerSheet`、曲目行右键「添加到歌单」 |
| `player/Sources/MusicPlayer/LibraryView.swift` | 编辑态禁用搜索框与「只看有问题的曲目」 |
| `player/Sources/MusicPlayer/RootView.swift` | 删除确认 / 未保存确认 / 错误 alert |
| `player/Sources/MusicPlayer/AppDelegate.swift` | 退出前未保存拦截 |
| `player/Tests/PlayerCoreTests/PlaylistWriterTests.swift`（新） | §7 单测 |
| `README.md` | 功能加「歌单编辑」；「数据与边界」改写只读口径（音频/标签/目录只读，仅 `_explaylist_data/*.m3u` 可写）、设备同步工作流（全选删除→导入）、备份目录、不用设备「导出」 |
| `TODO.md` | 记 B 已实施；后续可选事项（备份恢复 UI 等） |
| `docs/devices.md` §5 | 补「同步工作流」一行（已补删除/导入/导出语义） |

## 7. 单测（`npm run app:test` 新增 `PlaylistWriterTests`，临时目录 / 字符串夹具，不放音频）

1. **golden 往返**：`abc.m3u` 原文 → `parse` → `PlaylistDraft` → `render`，字节与原文逐字节相等（414 B，无 BOM，CRLF×6，末行 CRLF）。
2. 生成行：中文 / 空格 / 全角括号 / en dash / 多级路径 → `A:\...\...`（`/`→`\`）；含 `\n` 或 `\r` 报错。
3. 文件名：空、`.` 开头、各非法字符、尾空格 / 括号点、过长、大小写不敏感冲突、仅大小写改名拒绝；中文 / 空格 / 全角括号通过。
4. 新草稿保存到临时 `_explaylist_data/`：落盘字节符合格式、`PlaylistReader.load` 读回同序同数；目标已存在时拒绝覆盖。
5. 外部变更检测：保存 v1 → 改草稿 → 篡改文件 → `save` 抛 `externalChange` 且文件字节未变。
6. 备份 + 原子写：改写已有文件 → 备份目录里有改前字节（sha 一致）、目标为新字节、目录里无 `.tmp` 残留、无 `._*`。
7. 删除：备份生成、文件消失；不存在文件报明确错误。
8. 改名：新文件内容正确、旧文件删除、备份有旧内容；名冲突时新旧文件都不动。
9. 空草稿保存 → 报错，卡上无写入。
10. 不可编辑：含无法解析行的歌单 `PlaylistDraft.init?` 返回 nil；含「不在曲库中」行的可编辑，原样保留，删除该行后可保存；新增行不在索引 → 报错。
11. 规范化：LF-only + 带 BOM 输入改写后变无 BOM / CRLF；注释行改写后丢弃。

## 8. 交付前自测（我用 computer use 手动走查；不加 E2E，不往仓库放夹具）

真卡 `/Volumes/NO NAME`（先备份 + 记基线）：

0. **基线**：把卡上 4 个 m3u 备份到 `out/m3u-probe/pre-B/`，记录 sha256 / stat；记下 `_explaylist_data/` 文件清单与卡根其它文件（保证非目标文件不动）。
1. **新建**：侧栏 `+` → 改名 `zz-e2e` → 添加 2 首（含中文路径）→ 保存 → 卡上出现 `zz-e2e.m3u`：`xxd` 核对 UTF-8 无 BOM / CRLF×2 / 末行 CRLF / `A:\` 反斜杠 / 路径命中；无 `.tmp`、无 `._zz-e2e.m3u`；app 侧栏出现、计数 2、选中停在它。
2. **编辑**：拖拽换序、移除一行、再添加一行 → 保存 → 字节与顺序正确；备份目录出现改前副本（sha = 改前）。
3. **改名**：编辑里改名保存 → 新文件在、旧文件消失、内容一致。
4. **快捷添加**：目录 / 搜索结果右键「添加到歌单 → zz-e2e」→ 文件末尾多一行；重复添加同一首 → notice「已在歌单中」，文件 sha 不变。
5. **删除**：右键删除 → 确认弹窗文案含「不删音频 / 设备上清空重导」→ 卡上文件消失、备份在、侧栏移除回目录根。
6. **未保存保护**：改草稿后点别的歌单 / 目录 / 重新扫描 / 新建 → 弹「保存 / 丢弃更改 / 取消」；取消留草稿、丢弃放行、保存成功再跳转；退出 app 同样拦截。
7. **锁定**：真卡没有含无法解析行的歌单 → 界面锁定的真实表现用 `/tmp` 临时库看一眼（测完删）；逻辑由单测覆盖。
8. **外部变更**：外部篡改同样只在 `/tmp` 测试库验证（真卡不模拟设备导出），保存被拒绝且草稿保留。
9. **收尾**：确认卡上非目标文件（音频等）前后清单 / mtime 不变；用备份还原被改歌单、删掉 `zz-e2e.m3u`，最终卡上回到基线 4 个文件、sha 一致。
10. **你的真机抽检**（可选）：用 app 新建/改一个歌单 → 插卡设备「全选删除歌单 → 导入歌单」→ 看新歌单出现、能播。

发现产品 bug 就地修、重跑单测/构建并重走相关步骤；设计遗漏按 §11 更新本 plan；结论填 §12。

## 9. 验收

- `npm run app:test`（含 `PlaylistWriterTests`）、`npm run app:build`、`npm run typecheck` 全过。
- §8 走查通过；卡上非目标文件零改动，最终恢复基线。
- 你插卡按工作流（全选删除 → 导入）实测一次新建/改名的歌单能出现并播放。

## 10. 明确不做 / 已知限制

- 不做设备双向同步；设备侧仍需手动「全选删除歌单 → 导入歌单」；不在 app 里删设备内旧歌单。
- 不监听文件变化、不自动保存、不后台写；外部修改只在保存 / 快捷添加时用 hash 检测，列表刷新靠「重新扫描」或写后 reload。
- 不提供备份恢复 UI（手动从 `Application Support/MusicPlayer/PlaylistBackups/` 拷回）；备份目录不自动清理。
- 不保留注释 / 空行；LF-only / BOM 输入改写后归一化（见 §2）。
- 含「无法解析」行、读取失败的歌单只读；空歌单不允许保存。
- 不做歌单复制、跨歌单复制、侧栏拖放曲目；快捷添加入口只有目录 / 搜索行右键。
- 不碰音频 / 标签 / 目录 / 非 m3u 文件；不写 `.m3u8`、`#EXTINF`、GBK。

## 11. 如需改选（备查）

- 若设备以后支持「导入时自动清掉机内旧歌单」或出现新的同步方式，工作流一节与 UI 提示文案跟着改，写盘契约（§2）不变。

## 12. 实施记录（交付时填）

- 日期 / 提交：2026-12-30，实现与走查完成，用户确认「测试通过」（拖拽换序 + 真机抽检）后提交。
- `npm run app:test` / `app:build` / `typecheck` 结果：全过。`app:test` 89 tests / 13 suites passed（含新增 `PlaylistWriterTests` 11 条）；`app:build` 成功（`swift build -c release` + 组装 + ad-hoc 签名）；`npm run typecheck` 无错误。
- §8 手动走查结论 / 基线比对结果：
  - 基线（`out/m3u-probe/pre-B/`、`pre-B-{sha,stat,root}.txt`）：卡上 `_explaylist_data/` 5 个 m3u（`T5-exportfmt` / `abc` / `probe-extra` / `west life` / `对比`），卡文件总数 4310。
  - 1 新建：`zz-e2e`（Get Lucky + 完美的一天）保存 → `zz-e2e.m3u` 127B sha `e3f75a30…`；`xxd` 确认 UTF-8 无 BOM、`A:\` 反斜杠、CRLF、末行 CRLF；无 `.tmp` / `._` 残留；新建不产生备份；侧栏出现并选中、计数 2。搜索框与「只看有问题的曲目」在编辑时置灰。
  - 2 编辑：移除行（草稿 dirty，卡上文件 sha 未变）→ 「添加曲目…」加 Numb → 保存：110B sha `3e5d1a9e…` 顺序 [Get Lucky, Numb] 正确；备份 `20261230-224351-c444/zz-e2e.m3u` sha = 改前 `e3f75a30…`；无 `.tmp` / `._`。**拖拽换序未能在自动走查中执行**（见下「走查环境限制」），移动语义由 `PlaylistWriterTests` 单测覆盖；**用户鼠标拖拽确认通过**。
  - 3 改名：改 `abc` → 保存弹「保存失败 / 已有同名歌单（FAT32 不区分大小写）」且草稿保留；改 `zz-e2e-改名` 保存 → 新文件在、旧文件消失、sha 仍 `3e5d1a9e…`；备份 `20261230-224424-fbe1/zz-e2e.m3u`；无残留。
  - 4 快捷添加：搜索结果行右键 →「添加到歌单」子菜单 → 选 `zz-e2e-改名` → 文件末尾多一行 `A:\Daft Punk\Daft Punk、Pharrell Williams - Get Lucky (Feat. Pharrell Williams).flac`（197B sha `b1149079…`），备份 `20261230-224502-c9b4` 为改前内容；重复添加提示「「Get Lucky」已在歌单「zz-e2e-改名」中」，文件 sha 不变、无新备份。
  - 5 删除：侧栏歌单右键「删除…」→ 确认框标题「删除歌单「zz-e2e-改名」？」，正文含「不删音频文件 / 设备上『全选删除歌单』再导入」；取消不动；确认后卡上文件消失、备份 `20261230-224547-4749`（sha `b1149079…`）、侧栏移除并提示已删除（当时搜索词还在，回落到搜索结果）。
  - 6 未保存保护：草稿 dirty 后点别的歌单 / 点目录行 / 点 `+` / 「重新扫描」均弹「歌单「…」有未保存的修改（保存 / 丢弃更改 / 取消）」；取消留草稿；丢弃放行（`+` 进入新草稿；重新扫描执行并清草稿）；保存则先落盘再跳转（`zz-guard` 1 首保存后切到 `对比`）；`⌘Q` 退出弹 NSAlert 同样三选：取消（ESC）留草稿，丢弃更改退出且卡上文件 sha 不变。测试用 `zz-guard` 已从卡上删除（备份 `20261230-225044-910f`）。
  - 7 锁定（`/tmp` 临时库，测完已删、`libraryPath` 已改回 `/Volumes/NO NAME`）：含非法行的 `locked.m3u` 与坏编码 `badenc.m3u` 编辑按钮禁用，`badenc` 显示「无法读取歌单：不是合法的 UTF-8 文本」；含 1 条「不在曲库中」的 `ok.m3u` 仍可编辑；右键「添加到歌单」子菜单只列可编辑的 `ok`。
  - 8 外部变更（同一临时库）：编辑 `ok` 移除一行后从 shell 改写 `ok.m3u` → 保存弹「保存失败 / 卡上歌单文件已被外部修改（可能是设备导出或手动改动），已拒绝保存；请重新扫描后再改」；草稿保留且仍 dirty；磁盘文件保持外部版本 sha `15d5e68d…`、无新备份。
  - 9 收尾：卡上 `_explaylist_data/` 回到基线 5 个 m3u，sha256 与 `pre-B-sha.txt` 逐字节一致，mtime / 大小与 `pre-B-stat.txt` 一致（4 个 `2020-04-08 13:03:26`、`probe-extra` `2026-12-30 22:25:14`）；根目录清单与 `pre-B-root.txt` 一致（仅 `_explaylist_data` 目录自身 mtime 因增删文件变化）；卡文件总数 4310 与基线一致；音频等非目标文件零改动。走查产生的本机备份（5 个目录，均为 `zz-*` 测试歌单）保留在 `~/Library/Application Support/MusicPlayer/PlaylistBackups/`，未自动清理。
  - 走查环境限制：本次 computer-use 无法注入真实鼠标拖拽 / 坐标点击（需系统「辅助功能事件注入」授权，触发的授权弹窗已选 Deny；`/tmp` 的 Swift 事件助手同样无效），因此走查用 AX 操作 + 右键菜单 AX `Pick` 完成；**唯一未实测项 = §8 第 2 步的 UI 拖拽换序**（代码路径 `moveDraftRows` 与 `PlaylistDraft.move` 有单测覆盖）。
  - 10 真机抽检：**用户按工作流（全选删除歌单 → 导入歌单）实测通过**（app 改/建歌单 → 设备全选删除歌单 → 导入歌单 → 能出现并播放）。
- 自测发现并修复的问题（现象 / 原因 / 改法）：走查未发现需要改代码的问题（无新增修复）。观察：删除当前查看的歌单时若搜索框有词，会回落到搜索结果而非目录根（符合现有导航优先级，不算缺陷）。
