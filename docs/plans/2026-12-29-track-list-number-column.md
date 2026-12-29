# 2026-12-29 曲目列表 `#` 列改造方案

> 状态：**已完成**（选 A；2026-12-29 已实施并推送 f5aaea2，用户手工验收报 DONE，见 §6）。
> 调研依据：`docs/research/2026-12-29-track-list-number-column-survey.md`（截图 + 文字来源 + 未证实项）。

## 1. 现状（2026-12-29 读码）

- 表头 `TrackListHeaderRow`（`player/Sources/MusicPlayer/Views/TrackRowView.swift:123-140`）共 5 列：
  `#`(18, center) / `标题`(flex, leading) / `歌手`(132, leading) / `时长`(40, trailing) / `格式`(38, center)。
- 行 `TrackRowView`（同文件 `:9-121`）：`#` 列（`:22-29`）只在 `isCurrent` 时画 `speaker.fill` / `speaker.wave.2.fill`，其余行为空；**没有序号**。
  入参只有 `track / isCurrent / isPlaying / showFolderPath / isFlashing / onTap`（`:10-15`）。
- 用到 `TrackRowView` 的三处列表**都已经 `enumerated()` 拿到 `offset`**：
  - 目录曲目列表 `ContentAreaView.swift:66-78`（`tracks`）；
  - 搜索结果 `ContentAreaView.swift:299-310`（`hits`）；
  - 问题类别列表 `ContentAreaView.swift:368-379`（`hits`）。
  `offset` 已用于 `state.player.play(trackIDs: …, startAt: offset)`，加个 `rowIndex` 不需要动播放逻辑。
- `Track` 已有标签曲序 `trackNumber: Int?`（`player/Sources/PlayerCore/Models.swift:76`），目录列表按文件名自然序排，不按它排。

## 2. 调研给了什么

- 实拍到的三个桌面播放器 `#` 列**都放列表序号**：Spotify `1..N`、MusicBee `1. N.`、foobar2000 `01`。Apple 专辑页也是数字列；YouTube Music 新版网页左列换成了封面缩略图。
- 播放中行的叠加只有三种（都有截图）：**替换数字**（Spotify）、**数字保留 + 前置喇叭 + 整行高亮**（MusicBee）、**另开 Playing 列**（foobar2000）。
- `#` 的序号是**当前列表位置**，不是标签曲序（MusicBee 的 `#` 与 `Track#` 是分开的两个字段；iTunes 的 Track Number 是标签列）。
- 没有一家是「`#` 列常空、播放时才出现图标」——即当前实现的形态。

## 3. 方案对比

| 方案 | `#` 列平时显示 | 当前播放行 | 改动量 | 风险 / 缺点 |
|---|---|---|---|---|
| **A** 列表序号 + 播放中替换为喇叭（Spotify 式） | `1` `2` `3`… | 喇叭图标（位置同时序号的格，数字不显示）；行高亮沿用现有 `accentColor 0.14` | 小：`TrackRowView` 加一个 `rowIndex: Int`；3 个调用点传 `offset + 1`；表头/行 `#` 宽度 18 → 22 | 播放行的序号会消失（Spotify 实拍就是这样）；三位数序号（≥100 条）需靠 22pt 宽度兜住，字号 10.5 下 `100` 约 18pt，够 |
| **B** 列表序号保留 + 前置喇叭（MusicBee 式） | `1.` `2.` `3.`… | 喇叭 + `3.` 同现；行高亮沿用 | 小：同 A，但 `#` 列要放「图标 + 数字」两个元素，宽 18 不够，表头/行宽度 18 → 30；行里改成 `HStack(spacing: 2)` | 与「歌手」等列之间要多让出 12pt 宽度；喇叭和序号并列稍挤 |
| **C** `#` 列显示标签曲序 `Track#` | `track.trackNumber` 或空 | 喇叭替换 | 中：不需要 `rowIndex`，但要用已有 `trackNumber` | 曲序是标签里的值：可能缺失（问题面板本来就有「缺曲序」类）、多碟会重复（1..N 每碟重来）、音源标签不准时与列表顺序对不上；搜索结果 / 问题列表混多个专辑时数字重复没有意义。等于把「列表位置」这层信息丢了 |
| **D** 不改序号，只修表头语义 | 空 | 喇叭 | 最小：表头 `#` 改空白或喇叭图标 | 仍是一列几乎全空的列，占 18pt；与实拍到的任何一家都不像，只是让名字对得上。若确实不想显示序号才选它 |

## 4. 推荐 A

理由：三个列表已经用 `offset` 枚举，`#` 格里现有 `if isCurrent` 的图标分支，A 只需要补一个 `else` 显示数字、并把 `offset + 1` 传进来；不改数据模型、不改扫描、不改播放逻辑。语义与 Spotify 一致（本机用户最熟悉的流媒体参照），播放行由喇叭 + 现有行高亮双标识，不会丢状态。

### 4.1 改动清单（若选 A）

| 文件 | 行 | 改动 |
|---|---|---|
| `player/Sources/MusicPlayer/Views/TrackRowView.swift` | `10-15` | 新增 `let rowIndex: Int`（1 起） |
| 同上 | `22-29` | `Group` 内改为 `if isCurrent { 现有喇叭图标 } else { Text("\(rowIndex)").font(.system(size: 10.5).monospacedDigit()).foregroundStyle(.tertiary) }`；`.frame(width: 22)` |
| 同上 | `127` | `Text("#").frame(width: 22, alignment: .center)`（表头与行同宽） |
| `player/Sources/MusicPlayer/Views/ContentAreaView.swift` | `67`、`300`、`369` | 三处 `TrackRowView(...)` 加 `rowIndex: offset + 1` |

其余不动：`onTap` 的 `startAt: offset` 不改；歌手 / 时长 / 格式列不改；`Track`、扫描缓存、播放队列都不改。

### 4.2 语义约定（写进代码注释）

- 序号 = **当前显示列表里的位置**：
  - 目录曲目列表 → 当前目录 `tracks` 的显示顺序（自然文件名序，不是标签曲序）；
  - 搜索结果 → 命中列表顺序；问题类别列表 → 该类别命中顺序；
  - 打开「只看有问题的曲目」时，序号是**筛选后列表**的位置（Spotify 对筛选 / 搜索同样是按当前列表重新编号）。
- 序号与播放队列一致：点第 N 行播放的就是 `startAt: N-1`，与 `rowIndex` 同源。
- 三位数（≥100 条）不截断；若实测 22pt 仍挤，再调字号或宽度（不在本轮预先加逻辑）。

### 4.3 验收

1. `npm run app:build`（Swift 构建）与 `npm run app:test`（现有 PlayerCoreTests）全绿；`npm run typecheck` 不受影响照跑。
2. 手工看四点（用户打开 app 看一眼即可）：
   - 目录曲目列表：行首出现 `1 2 3…`，表头 `#` 对齐；
   - 播放第 3 行：第 3 行 `#` 格变成喇叭、数字消失，行高亮；切到别的行，原行恢复 `3`、新行变喇叭；
   - 搜索列表、问题类别列表：序号从 1 重新排；
   - 找一个大目录（≥100 首或 `onlyProblems` 打开后仍 ≥100）看三位数不挤。

### 4.4 若改选 B（备查）

`rowIndex` 的传法与 A 相同；`#` 格在 `isCurrent` 时渲染 `HStack(spacing: 2) { Image(speaker); Text("\(rowIndex).") }`，否则 `Text("\(rowIndex).")`；`#` 列宽与表头一起改为 30；其余同上。验收点同 4.3（第 2 点改为「喇叭 + 数字同在」）。

### 4.5 若改选 C / D（备查）

- C：`#` 格 `isCurrent ? 喇叭 : Text(track.trackNumber.map(String.init) ?? "")`；需接受曲序缺失为空、多碟重复、搜索/问题列表混专辑无意义；表头建议同时改为「曲序」。
- D：`TrackListHeaderRow` 的 `Text("#")` 改为空或喇叭 SF Symbol（`Image(systemName: "speaker")` 描边），列宽不变；行不改；不推荐。

## 5. 明确不做

- 不加鼠标悬停「数字变 ▶」交互（只有第三方仿写文章提到，无实拍依据，且要多一套 hover 状态）。
- 不改列表排序规则、不把标签曲序接进排序。
- 不改 `PlayerBarView` / 沉浸页 / 问题面板。

## 6. 验收记录

- 2026-12-29 用户选 A；按 §4.1 改 `TrackRowView.swift`（`rowIndex` + `#` 格分支 + 列宽 18→22）与 `ContentAreaView.swift` 三处 `rowIndex: offset + 1`。
  `npm run app:test` 71 tests / 11 suites 全过，`npm run app:build` 成功；提交 `f5aaea2` 并推送（含调研文档与截图）。
- 2026-12-29 23:53 用户手工验收报 **DONE**（按 §4.3 四点）。
