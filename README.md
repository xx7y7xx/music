# music

补齐 U 盘 MP3 播放器曲库缺失元数据的 CLI 工具：**指纹优先、只补空缺、可回滚**。

> 在本仓库写代码前请先读 [`AGENTS.md`](./AGENTS.md)：工作纪律、硬约束与验收方式都在那里。

## 当前状态

**CLI 骨架阶段**：仅有目录结构、配置与 CLI 占位入口，业务逻辑尚未实现。另有独立的 **macOS 播放器 `MusicPlayer.app`**（SwiftUI + AVFoundation，播放 U 盘曲库；除歌单文件 `_explaylist_data/*.m3u` 外只读，见下文「macOS 播放器」）。

## 要解决的问题

曲库里有 1446 个音频文件（1200 FLAC + 246 MP3，外加 1 个整轨 APE），扫描结果：

- 六项齐全（歌名/歌手/专辑/年份/曲序/流派）仅 404 / 1446（28%），含内嵌封面的七项齐全 35 首
- 152 个 FLAC 完全没有标签；流派字段普遍是 `"None"` 或空格占位
- MP3 基本没有年份；内嵌封面仅 261 首（18%）
- Phase 2 全量匹配结果见 `docs/research/2026-12-27-p2-full-match.md`

本地文件名/目录名只作**检索词与同专辑分组线索**，不作为写入依据（大小写不一、错字、合辑混入等实例见 `docs/` 或后续调研记录）。

## 计划的流程

| 步骤 | 说明 |
|---|---|
| `scan` | 只读扫描曲库，统计标签缺失，导出快照基线 |
| `match` | 联网匹配候选：L1 指纹 → L2 整专 → L3 单曲文本 |
| `report` | 生成 dry-run 补齐报告（HTML），逐文件列出 现有值 / 建议值 / 来源 / 置信度 |
| `apply` | 用户确认后写入；写前导出回滚快照，写后校验音频流 |

### 依据分级（置信度决定是否可自动写）

| 级别 | 依据 | 处理 |
|---|---|---|
| L1 | 音频指纹唯一命中（Chromaprint → AcoustID → MusicBrainz recording），且时长吻合 | 可写 |
| L2 | 整专匹配：同目录曲目名集合与候选 release 曲目集重合 ≥80% 且曲序对齐 | 可写，进报告抽查 |
| L3 | 单曲文本匹配：歌名 + 歌手 + 时长三项吻合且唯一候选 | 标「待确认」，人工过目后才写 |
| L4 | 多候选 / 需要猜 | 不写，留空 |

## 依赖

- Node.js ≥ 22（TypeScript，ESM）
- `exiftool`、`ffmpeg`/`ffprobe`（读写标签、提取时长/校验音频流）
- `fpcalc`（Chromaprint 音频指纹）：`brew install chromaprint`
- AcoustID client key（免费注册）

外部命令缺失时程序必须显式报错并给出安装指引，不静默跳过。

## 数据源

- **主依据**：MusicBrainz + AcoustID（开放、可复现）
- **辅助**：iTunes Search API（英文曲目校验、封面）、Deezer（封面补充与核对）
- **不使用**：网易云 / QQ 音乐等非官方接口

各来源入口、检索顺序、置信度规则与「加新歌」流程见 [`docs/runbook.md`](./docs/runbook.md)。

## 开发

```sh
npm install
git config core.hooksPath .githooks   # 启用 pre-commit：改 docs/plans / docs/research 出现新来源时提醒同步 docs/runbook.md
npm run typecheck
npm run cli -- --help
npm run build
```

## macOS 播放器（MusicPlayer.app）

原生 SwiftUI + AVFoundation 的曲库播放器，直接播放 U 盘里的 FLAC / MP3（源码在 `player/`，与 TS CLI 互不依赖）。方案、决策与终验清单见 [`docs/plans/2026-12-27-player.md`](./docs/plans/2026-12-27-player.md)，Swift 工具链坑点见 [`docs/toolchain.md`](./docs/toolchain.md)。

### 功能

- **曲库浏览**：默认首屏是「资料库 · 专辑」封面墙（以目录为主、标签为辅聚合，可按艺术家/年份/专辑名排序）；侧栏另有「艺术家」（2×2 专辑封面拼贴头像）与「歌曲」（全库曲目表）；原目录树保留在「文件夹」。全曲库搜索；「只看有问题的曲目」筛选。规则见 [`docs/plans/2026-12-31-library-views.md`](./docs/plans/2026-12-31-library-views.md)。
- **歌单**：侧栏顶部列出卡根 `_explaylist_data/*.m3u`（山灵 M1 Plus 格式：一行一条 `A:\` 反斜杠绝对路径、UTF-8 无 BOM、CRLF）。点开按文件行序播放整个歌单（队列 = 歌单里可播放的曲目）；索引里找不到的文件（不存在或不是 FLAC / MP3）与无法解析的行会显式标灰并计数，不加入队列。
  - **编辑**（写入只限 `_explaylist_data/*.m3u`）：侧栏「歌单」组 `+` 新建；歌单页「编辑」改名 / 拖拽排序 / 移除行 / 「添加曲目…」从全曲库挑选；曲目行右键「添加到歌单」快捷追加（重复添加会提示已在歌单中，不改文件）；侧栏歌单右键「删除…」。
  - **写盘保护**：保存前校验文件名（FAT32 规则：非法字符、尾部空格 / 点、`name.m3u` ≤ 200 UTF-16、大小写不敏感查重、不允许仅大小写改名）与空歌单；用 base hash 检测外部修改（设备导出或手动改动）并拒绝覆盖；写前把原文件备份到 `~/Library/Application Support/MusicPlayer/PlaylistBackups/<yyyyMMdd-HHmmss>-<rand4>/`；临时文件 → `fsync` → 原子 `rename` → 回读校验；改名先备份再删旧；不删音频、清掉 `._` 侧车；未保存离开 / 退出会拦截。
  - **只读锁定**：含无法解析的行或读取失败的歌单禁用编辑并说明原因。
  - **同步工作流（卡上 m3u 为唯一事实源）**：Mac 侧改完卡上文件后，插卡在设备上「全选删除歌单 → 导入歌单」重建；不要在设备上编辑歌单或点「导出歌单」（会覆盖 / 重建卡上文件）。外部改 m3u 后在侧栏「…」菜单点「重新扫描」刷新。实测依据见 [`docs/devices.md` §5](./docs/devices.md)。
- **问题可见性（合并口径）**：问题 = 待补项（缺歌词 / 缺封面 / 缺标签字段 / 读取失败）；曲目行角标 + 目录 / 专辑卡片「缺 N」+ 侧栏底部胶囊 → 问题面板（按类别计数、可定位到曲目）。
- **播放**：FLAC / MP3（含「ID3v2 标签 + fLaC」拼接文件）；进度 / 音量 / 随机 / 列表循环 / 单曲循环；队列为所在目录自然顺序。
- **键盘快捷键**：`Space` 播放/暂停、`M` 静音、`⌘←/→` 上/下一首、`⌥←/→` 快退/快进 5 秒、`⌘↑/↓` 音量 ±5%；沉浸页 `←/→` 快退/快进（`⇧` 30 秒）、`↑/↓` 音量（详见 [`docs/plans/2026-12-29-player-keyboard-shortcuts.md`](./docs/plans/2026-12-29-player-keyboard-shortcuts.md)）。
- **封面**：同目录 jpg → 内嵌封面 → 渐变占位（资料库专辑封面：专辑目录 jpg → 专辑里首张内嵌封面 → 占位，不跨目录借图）；`~/Library/Caches/MusicPlayer/covers/` 缓存内嵌封面缩略图。
- **沉浸播放页**：大封面 + 主色模糊背景 + 歌词面板；`Esc` 或「返回」退出。
- **歌词**：同名 `.lrc`（UTF-8 / UTF-16 / GBK-GB18030 探测）；逐行高亮 + 自动滚动居中 + 点击跳转；「暂无歌词 / 歌词无法读取（带原因）/ 无时间轴」分开提示。
- **系统集成**：媒体键 + 控制中心「正在播放」（封面 / 标题 / 歌手 / 专辑）；Dock 右键菜单（播放暂停 / 上一首 / 下一首）；U 盘拔出暂停并显示空状态，重新插入自动重扫并回到原目录。
- **状态记忆**：曲库路径、音量、随机 / 循环模式、上次目录、上次曲目与秒数（恢复时保持暂停）、专辑排序；窗口尺寸由系统记住。

### 构建与运行

```sh
npm run app:test      # PlayerCore 单测（Swift Testing；脚本会按需传入 CLT 的 Testing.framework 路径）
npm run app:build     # release 构建 → 组装 dist/MusicPlayer.app → ad-hoc 签名
npm run app:open      # 打开 dist/MusicPlayer.app
```

需要 Xcode Command Line Tools（`swift`）；不需要完整 Xcode，无第三方依赖。把 `dist/MusicPlayer.app` 拖进「应用程序」即可。应用图标由 `scripts/make-icon.swift` 绘制后生成 `player/Resources/AppIcon.icns`。

### 数据与边界

| 数据 | 位置 |
|---|---|
| 曲库索引缓存、内嵌封面缩略图（可再生，删掉会自动重建） | `~/Library/Caches/MusicPlayer/` |
| 歌单改前备份（不自动清理；恢复时手动拷回卡上） | `~/Library/Application Support/MusicPlayer/PlaylistBackups/` |
| 偏好与续播（不可再生） | `~/Library/Preferences/io.github.xx7y7xx.music.player.plist`（UserDefaults） |

- **对 U 盘只读（唯一例外：歌单 `.m3u`）**：不写标签、不改音频文件名与目录结构、不联网补封面 / 歌词；只可写卡根 `_explaylist_data/*.m3u`（且有备份、外部变更检测与回读校验），目录树里不显示该非音乐目录。不碰 `.m3u8`、`#EXTINF`、GBK。
- 不处理整轨 APE + `.cue`；不做 EQ、AirPlay、多窗口、桌面歌词；不做设备双向同步、不监听文件变化、不自动保存；歌单不认 `../` 与正斜杠路径，也不记忆「上次从哪个歌单播」。
- 启动时扫描曲库：首次读文件头 + 探测 MP3 时长约十几秒（依 U 盘速度），之后走缓存只重读新增 / 变化文件；要强制重扫可在侧栏「…」菜单点「重新扫描」或删除缓存目录。

## 不做的事

- 不覆盖已有标签（本轮策略只补空缺；冲突项单列由人工决定）
- 不改文件名、不动目录结构（保护同名 `.lrc` 与播放列表）
- 不内嵌歌词、不做逐字歌词 / 翻译 / 时间轴校正（歌词只做同名 `.lrc` sidecar；缺的 `.lrc` 由 `out/lyrics-apply/` 的补齐流程按 `docs/runbook.md` §5 生成，已有 `.lrc` 不动）
