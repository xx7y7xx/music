# 2026-12-29 播放器键盘快捷键方案（方案 B + C 沉浸页方向键）

> 状态：**已完成**（步骤 1–6；2026-12-29 用户手工验收报 DONE，见 §7）。
> 前置：本轮会话里做过 4 个方案对比（A 极简 / B macOS 桌面习惯 / C 沉浸页方向键 / D 全键盘导航），用户选定「按推荐」＝ **B 全套 + C 的沉浸页方向键**，并让先写 plan。

## 1. 一句话

给 MusicPlayer 加一套键盘快捷键：`Space` 播放/暂停，`M` 静音，`⌘←/→` 切歌，`⌥←/→` 快退/快进 5 秒，`⌘↑/↓` 音量 ±5%；沉浸页里方向键接管为 `←/→` 快退/快进（`⇧` 30 秒）、`↑/↓` 音量。不带修饰键的键走 App 级 `NSEvent` 本地监听，带 `⌘/⌥` 的进菜单栏「播放」菜单。

现状依据（2026-12-29 读码）：
- 目前**只有** `Esc` 有键盘处理：`Support/EscapeKeyHandler.swift:12-30` 的 App 级 `NSEvent.addLocalMonitorForEvents`，用在 `ImmersivePlayerView.swift:62` 与 `ProblemPanelView.swift:23`。
- `MusicPlayerApp.swift:7-11` 的 Scene 没有 `.commands`，菜单栏是系统默认菜单；只有 Dock 右键菜单（`AppDelegate.swift:5-11`）带 3 个动作。
- `PlaybackController` 已有 `togglePlayPause()`(124)、`next()`(153)、`previous()`(160，>3s 回本曲开头)、`seek(to:)`(175，已 clamp + 存续播 + 刷 Now Playing)、`volume`(45，didSet 写 `PlayerDefaults.volume`)；**没有静音状态**。

## 2. 键位表（已定）

### 2.1 全局（主界面 + 沉浸页；输入状态下全部放行，见 §3）

| 键 | 动作 | 语义 | 长按连发 | 走哪条路 |
|---|---|---|---|---|
| `Space` | 播放 / 暂停 | `togglePlayPause()` | **忽略**（按住只切一次） | 本地监听 |
| `M` | 静音 / 恢复 | `toggleMute()`（新增，见 §4.1） | **忽略** | 本地监听 |
| `⌘←` / `⌘→` | 上一首 / 下一首 | `previous()` / `next()`，沿用 >3s 回本曲开头 | 允许（切歌连发） | 「播放」菜单 |
| `⌥←` / `⌥→` | 快退 / 快进 5 秒 | `seek(by: ∓5)`，clamp `[0, duration]` | 允许（连按累加） | 「播放」菜单 |
| `⌘↑` / `⌘↓` | 音量 + / − 5% | `stepVolume(by: ±0.05)`，clamp `[0, 1]` | 允许 | 「播放」菜单 |

### 2.2 仅沉浸页（`state.isImmersive == true` 且问题面板未打开）

| 键 | 动作 |
|---|---|
| `←` / `→` | 快退 / 快进 5 秒 |
| `⇧←` / `⇧→` | 快退 / 快进 30 秒 |
| `↑` / `↓` | 音量 ±5% |

`Esc`（退出沉浸页 / 关问题面板）已有实现，**本次不动**。

## 3. 判定规则（守卫顺序）

本地监听收到 `.keyDown`，按顺序判：

1. **修饰键精确匹配**：先 `event.modifierFlags.intersection([.command, .option, .control, .shift])` 再比（方向键事件自带 `.function` 标志，不能整串比；`EscapeKeyHandler.swift:18` 已是这种写法）。带任何修饰键的 `Space`/`M`（如 `⌘Space` Spotlight）一律放行；带修饰键的方向键放行给菜单。
2. **输入状态放行**：事件窗口不是主窗口（`NSOpenPanel` 等模态面板）→ 放行；主窗口 `firstResponder` 是 `NSTextView`（SwiftUI `TextField` 的 field editor）或 `hasMarkedText()`（输入法组字中）→ 放行。对应控件：工具栏搜索框（`LibraryView.swift:100`）。
3. **覆盖层优先**：`state.showProblemPanel == true` 时，沉浸页方向键规则不生效（放行，让面板滚动）；`Space`/`M` 不受影响。问题面板 zIndex 10 叠在沉浸页 5 之上（`LibraryView.swift:63-71`）。
4. **无当前曲目**：`Space` / `M` / 方向键仍是 no-op 并吞掉事件（macOS 滚动视图本来也不吃空格，不会造成「空格不能滚动」的困扰；`⌘` 类走菜单，由菜单项触发后的 guard 兜住）。
5. **长按**：`isARepeat == true` 且动作是切换型（`Space`、`M`）→ 吞掉、不执行；跳转型（seek / 音量 / 切歌）允许连发。

## 4. 设计细节

### 4.1 静音（新增状态，`PlaybackController.swift`）

- 新增 `private(set) var isMuted`；`private var volumeBeforeMute`（最近一次非零音量，初值 = 启动时读到的 volume，若为 0 则取 `defaultVolume`）。
- `volume` 现有初值 `0.7`（45 行）抽成 `static let defaultVolume = 0.7`，`volumeBeforeMute` 的兜底与初始值共用**同一个常量**，不新造数字。
- `volume` 的 didSet 里联动：`volume > 0` → 更新 `volumeBeforeMute` 并 `isMuted = false`；`volume == 0` → `isMuted = true`。拖滑块到 0/离开 0 自动同步，不会出现「滑块 50% 但仍显示静音」。
- `toggleMute()`：`isMuted` → `volume = volumeBeforeMute`；否则 → `volume = 0`（didSet 自动记 isMuted）。`M` 的语义就是「把音量调到 0 再调回来」，**不是独立通道**。
- `isMuted` **不持久化**：重启后按保存的 volume 恢复；若上次是静音退出（volume=0），`volumeBeforeMute` 取 `defaultVolume`，按 `M` 回到 0.7 而不是卡死在 0。

### 4.2 步长与边界

- seek：`seek(by: delta)` = `seek(to: currentTime + delta)`，复用现有 `seek(to:)`(175-182) 的 clamp / 存续播 / 刷 Now Playing；到 0 或末尾停住。
- 音量：`stepVolume(by delta)` = `min(1, max(0, volume + delta))`，再四舍五入到 2 位小数（`(x * 100).rounded() / 100`），避免连按累积出 `0.7000000001`。
- `previous()` 的 3 秒规则保留：`⌘←` 与播放条按钮同语义。

### 4.3 实现落点

| 文件 | 改动 | 说明 |
|---|---|---|
| `player/Sources/PlayerCore/ShortcutRouter.swift` | **新增**（纯逻辑，不 import AppKit） | `enum ShortcutAction`（togglePlayPause / mute / previous / next / seekBackward(秒) / seekForward / volumeUp / volumeDown）；`struct ShortcutContext { isImmersive: Bool; arrowsBlockedByOverlay: Bool }`；`func resolve(keyCode: UInt16, modifiers: ShortcutModifiers, isRepeat: Bool, context: ShortcutContext) -> ShortcutResolution`；`enum ShortcutResolution { case perform(ShortcutAction), consume, pass }`。keyCode：空格 49、M 46、←123 →124 ↓125 ↑126（按物理键位，不依赖当前布局字符）。`ShortcutModifiers` 自定义 OptionSet（command/option/shift/control），App 层负责从 `NSEvent.ModifierFlags` 映射。 |
| `player/Tests/PlayerCoreTests/ShortcutRouterTests.swift` | **新增** | 判定表逐行单测（见 §4.4） |
| `player/Sources/MusicPlayer/Support/KeyboardShortcutHandler.swift` | **新增** | 单个 App 级 `NSEvent.addLocalMonitorForEvents(matching: .keyDown)`：做 §3 的窗口 / firstResponder / 修饰键守卫 → 调 `ShortcutRouter.resolve` → `.perform` 执行并返回 nil；`.consume` 返回 nil；`.pass` 返回 event。以 ViewModifier 挂在 `LibraryView`（onAppear 装、onDisappear 拆，闭包 box 持有写法照抄 `EscapeKeyHandler.swift:12-37`）。LibraryView 只在曲库就绪时存在，扫描中 / 未选曲库 / 拔出 U 盘时监听自然不存在。 |
| `player/Sources/MusicPlayer/PlaybackController.swift` | 修改 | `defaultVolume` 常量、`isMuted` / `volumeBeforeMute`、`toggleMute()`、`stepVolume(by:)`、`seek(by:)`；volume didSet 联动（45-50 行）。 |
| `player/Sources/MusicPlayer/MusicPlayerApp.swift` | 修改 | Scene 加 `.commands { PlaybackCommands() }`：`CommandMenu("播放")` 依次放：上一首 `⌘←`、下一首 `⌘→`、分割线、快退 5 秒 `⌥←`、快进 5 秒 `⌥→`、分割线、音量调高 `⌘↑`、音量调低 `⌘↓`、分割线、播放 / 暂停（**不挂快捷键**）、静音 / 取消静音（**不挂快捷键**）。 |
| `player/Sources/MusicPlayer/Views/PlayerBarView.swift` | 微改 | 播放/暂停按钮 tooltip（46 行附近）改为「播放 / 暂停（空格）」。不加静音按钮。 |

**为什么 `Space`/`M` 不进菜单**：不带修饰键的菜单 key equivalent 会在文本输入之前被主菜单匹配掉（搜索框里打空格会变成播放/暂停）。所以纯键走本地监听、菜单只放带 `⌘/⌥` 的项；两个无捷径菜单项只为可点击与可发现。

### 4.4 单测判定表（`ShortcutRouterTests`）

| 输入 | 上下文 | 期望 |
|---|---|---|
| Space，无修饰，非 repeat | 普通 / 沉浸 | `.perform(.togglePlayPause)` |
| Space，`isRepeat = true` | 任意 | `.consume` |
| ⌘Space / ⌃Space / ⇧Space | 任意 | `.pass` |
| M，无修饰 | 任意 | `.perform(.mute)`；repeat → `.consume` |
| ← / → | 非沉浸 | `.pass` |
| ← / →，沉浸 | 沉浸 | `.perform(.seekBackward(5))` / `.seekForward(5)` |
| ⇧← / ⇧→，沉浸 | 沉浸 | `.perform(.seekBackward(30))` / `.seekForward(30)` |
| ↑ / ↓，沉浸 | 沉浸 | `.perform(.volumeUp)` / `.perform(.volumeDown)` |
| ←（沉浸）但 `arrowsBlockedByOverlay = true` | 问题面板打开 | `.pass` |
| ⌘←（沉浸） | 沉浸 | `.pass`（交给菜单） |
| 其它任意键（字母、Tab、Return…） | 任意 | `.pass` |

守卫（窗口 / firstResponder / 输入法）在 App 层，不进单测，进 §4.5 手工验收。

### 4.5 手工验收清单（批准实现后逐项过）

1. 主界面按 `Space`：播放 / 暂停；搜索框内按 `Space`：输入空格，不切播放。
2. 中文输入法在搜索框里打拼音、按 `Space` 选字：不触发播放。
3. 按住 `Space` 不放：只切换一次。
4. 沉浸页 `←/→` 快退/快进 5 秒；`⇧←/→` 30 秒；`↑/↓` 音量 ±5%，主条滑块跟着动。
5. 主界面（非沉浸）按方向键：不触发任何播放器动作。
6. `⌘←/→` 切歌；播放超过 3 秒按 `⌘←` 回到本曲开头。
7. `⌥←/→` 快进快退 5 秒；在 0 秒按 `⌥←`、在末尾按 `⌥→` 停住不越界。
8. `⌘↑/↓` 每次 5%；到 0 / 100% 停住；`M` 静音后再按 `M` 恢复原音量；把滑块拖离 0 后静音自动解除。
9. 打开问题面板（叠在沉浸页上）时：方向键滚动面板、不 seek；`Esc` 行为与现在一致。
10. 扫描中 / 未选曲库 / U 盘拔出状态按 `Space`：无反应、无报错。
11. 菜单栏「播放」菜单：8 项可点，6 项右侧显示对应快捷键符号。
12. **探针**：搜索框聚焦时按 `⌘←/→`、`⌥←/→`、`⌘↑/↓`——看是被菜单项截走还是执行了文本光标移动 / 无反应，记录实际表现（见 §6 风险 1）。
13. 搜索框输入文字 → 点曲目行开始播放 → 按 `Space`：看是否仍被搜索框吃成空格（见 §6 风险 2）。
14. 静音状态下退出再启动：音量 0 且按 `M` 回到 0.7；正常退出再启动：音量保持。

### 4.6 实施步骤

1. `ShortcutRouter.swift` + 单测 → `npm run app:test` 绿。
2. `PlaybackController`：`defaultVolume`、静音联动、`toggleMute()`、`stepVolume(by:)`、`seek(by:)`。
3. `KeyboardShortcutHandler.swift` + 挂 `LibraryView`。
4. `MusicPlayerApp` `.commands` + `PlayerBarView` tooltip。
5. `npm run app:build` → `npm run app:open`，用户过 §4.5 清单。
6. 验收通过后：README「macOS 播放器 → 功能」加一行快捷键说明；本文件 §7 补实测结果。

## 5. 不做（范围外）

- 方案 D：曲目列表 `↑/↓` 选中、`Enter` 播放、`⌘F` 聚焦搜索（要引入选中态 / 焦点模型，改动大）。
- 随机 / 循环的快捷键、可自定义键位、设置页、静音 UI 按钮。
- `Esc`、媒体键、Dock 右键菜单、Now Playing 的现有行为一律不改；不重构 `EscapeKeyHandler`。
- 歌词面板的键盘操作：沉浸页里方向键被 seek / 音量接管后，歌词不再能用方向键滚（触控板 / 滚轮仍可），这是方案 C 的已知取舍。

## 6. 风险与待确认

**风险（需要用 §4.5 的探针项实测，不预先断言）**

1. `⌘←/→`、`⌥←/→` 作为菜单快捷键，在搜索框聚焦时可能被主菜单先匹配（影响「移动光标到行首 / 按词移动」）。若探针 12 证实冲突，备选二选一：a) 菜单项去掉快捷键、改为并入本地监听（输入框时放行）；b) 菜单项在文本输入时校验禁用。到时按实测结果定。
2. 搜索框输入后点曲目行，搜索框可能仍保持 firstResponder（SwiftUI 按钮点击一般不夺焦点），此时 `Space` 会落进搜索框而不是播放/暂停。若探针 13 证实，二选一：接受（与部分原生应用一致）或点击曲目行 / 播放按钮时 `makeFirstResponder(nil)` 让搜索框失焦。
3. 方向键的 `modifierFlags` 带 `.function`：单测的 `ShortcutModifiers` 抽象不涉及；App 层映射时必须先取交集（§3.1）。

**待用户确认**

1. 步长用 **5 秒 / `⇧` 30 秒 / 音量 5%** 这组。
2. 静音语义 = 把音量调 0 再恢复，不持久化；`M` 在音量 0 时回到 `defaultVolume`(0.7)。
3. 菜单名「播放」、8 项结构（§4.3）可以。
4. `M` 用物理键位（keyCode 46）而不是布局字符——个人自用默认可以，若用非 QWERTY 布局要换判断方式。

## 7. 实施记录（2026-12-29，步骤 1–5 已完成）

- 新增：`player/Sources/PlayerCore/ShortcutRouter.swift`、`player/Sources/MusicPlayer/Support/KeyboardShortcutHandler.swift`、`player/Tests/PlayerCoreTests/ShortcutRouterTests.swift`。
- 修改：`PlaybackController.swift`（`defaultVolume` 常量、`isMuted` / `volumeBeforeMute`、`volume` didSet 联动、`toggleMute()`、`stepVolume(by:)`、`seek(by:)`）；`MusicPlayerApp.swift`（`PlaybackCommands`，菜单栏「播放」8 项）；`LibraryView.swift`（外层 ZStack 末尾 `.onKeyboardShortcuts(state:)`）；`PlayerBarView.swift`（播放/暂停 tooltip 加「（空格）」）。
- `npm run app:test`：71 tests / 11 suites 全过（含新增「键盘快捷键映射」8 个用例）。
- `npm run app:build`：release 构建成功；`npm run app:open` 已启动新构建，等用户按 §4.5 逐项验收。
- 待用户回传：§4.5 第 12、13 条探针结果（菜单 ⌘← 在搜索框是否抢光标；搜索后点曲目行再按空格是否落进搜索框）——决定要不要加菜单校验 / 点击曲目时让搜索框失焦。
- 步骤 6（README 功能一行 + 本节补验收结果）待验收通过后做。

### 7.1 验收与收尾（2026-12-29 晚）

- 用户手工验收后报「DONE」；§4.5 的 12、13 条探针结果未单独回报（若搜索框聚焦时 `⌘←/→` 或点曲目行后按空格确有异常，按 §6 风险 1 / 2 的备选处理）。
- README「macOS 播放器 → 功能」已补「键盘快捷键」一行并链接本文件（步骤 6 完成）。
