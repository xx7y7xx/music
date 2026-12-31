# 2026-12-28 Phase 5 计划：P4 之后的剩余待补项

> 状态：**已完成**（T1/T1b/T2/T4 与 §11–§13 的补充轮均已写入并复验；剩余工作见 [`2026-12-30-p6-remaining-fixes.md`](./2026-12-30-p6-remaining-fixes.md)）。
> 工作单（12-28 快照，300 首口径；**已过期**，P6 起改用 P6 工作单）：[`docs/research/2026-12-28-p5-remaining-worklist.json`](../research/2026-12-28-p5-remaining-worklist.json)
> 数据快照：播放器索引缓存 `~/Library/Caches/MusicPlayer/index-3098cc9f44b3ef3b.json`（schema 2，2026-12-28 21:04:42 生成，rootPath `/Volumes/NO NAME`，1446 首）

## 1. 一句话

P4 把「计划内可写」的 1292 个文件全部写成功（`out/p4/apply_report.json`：`ok 1292 / fail 0 / bad_pcm 0`）。面板仍有 1445 首问题，是因为最大两块「缺歌词 1272」「缺流派 927」按既定决定不修（1145 首只剩这两项）。本轮只处理剩下可行动的 **300 首**：能自动或半自动推进的只有封面 **181 首**（T1 143 + T1b 5 + T2 33），其余是匹配不到、只能人工或留空（T3a/T3b/T3c），外加一个播放器口径差（T4 8 首）。

## 2. 现状（面板口径，n=1446）

| 类别 | 数量 | 归属 |
|---|---|---|
| 缺封面 | 284 | T1 143 · T1b 5 · T2 33 · T3b 14 · 无图可找 89（不做） |
| 缺年份 | 89 | T4 8 · T3a 44 · T3c 23 · T3b 14 |
| 缺曲序 | 87 | T3a 45 · T3c 26 · T3b 14 · T4 2 |
| 缺标题 / 歌手 / 专辑 | 15 / 15 / 14 | T3b 14 · T3c 1（Linkin Park 混音版缺 title+artist） |
| 完全没有标签 | 14 | T3b（许巍 7 + 动力火车 7） |
| 读取失败 | 0 | — |
| 缺流派 | 927 | **不做**（既定：不硬凑） |
| 缺歌词 | 1272 | **不做**（既定：本轮不联网补，另议） |

去重关系：可行动 300 = 缺封面 284 ∪ 缺字段 95（重叠 79）= 有任务覆盖的 257 + 仅缺封面且确认无图可找的 43（范围外）。
另：P4 文档写 `year after 1365`、面板读到 1357，差的 8 首已定位为 **T4**（不是漏修）。

## 3. 任务清单

| id | 任务 | 首数 | 性质 | 输入 | 产出 |
|---|---|---|---|---|---|
| **T1** | 封面补查：P4 补上 album 后没重查封面 | 143 | 自动（查图→dry-run→确认→写） | worklist `tasks[id=T1].tracks`（path/artist/album） | 候选图 + dry-run 报告 |
| **T1b** | CAA 网络错误重试 | 5 | 自动（一次重试） | 4 首 SSL EOF + 1 首 502 | 同上 |
| **T2** | iTunes 低置信候选，人工过目 | 33 | 人工勾选 | worklist 里 `itunesFile`（P3 已下载 13 张） | 并排预览页 + 确认 JSON |
| **T3a** | 缺 year/track：A 组未匹配到同名 release-group | 45 | 只能人工（L3）或留空 | `l3_candidates.json` A 组 unmatched 39 组 | 默认留空 |
| **T3b** | 完全无标签、MISS 无候选 | 14 | 只能人工（L3）或留空 | 许巍 7 + 动力火车 7 | 默认留空 |
| **T3c** | 缺字段：零星个案 | 28 | 只能人工或留空 | 22 首缺 year+track、4 首仅缺曲序、1 首仅缺年份、1 首缺 title+artist | 默认留空 |
| **T4** | 口径差：year 存在 `TXXX:Year`，播放器读不到 | 8 | 待定（二选一，见 §6） | Cooper PlayList 8 个 MP3 | a) 改播放器读取；b) 写回 TYER |

### T1 · 封面补查（143 首）
- **为什么当时没写**：P3 做封面映射时这批还没有专辑名，被归为 `none_unknown_album`；P4 确认 B 组（143 首）补上 album 后，封面查询没跟着重跑（`out/p3/cover_map.json` 仍是 P3 时的快照）。
- **怎么做**：用 `album` 标签 + `artist` 查 CAA（release-group / release front）→ 无图再 iTunes Search API。已知注意点（`docs/research/2026-12-27-p3-l3-and-covers.md` §接口要点）：CAA `front-500` 会 302 到 archive.org、偶发 502/超时；iTunes 带 `country=cn` 返回空，用默认（US）或 `TW`；`artworkUrl100` 里 `100x100bb` → `600x600bb` 得 600px。
- **注意**：这批专辑名多为精选/合集（「后街男孩精选集」「CS音乐 (CS Movies Cool)」「FIFA 11」…），查不到就留空并记录，不硬凑。
- **其中 1 首**（`Linkin Park、Bun B - Roads Untraveled - 混音版.flac`）同时缺 title+artist，也出现在 T3c。

### T1b · 网络错误重试（5 首）
`Linkin Park - Leave out All the Rest (Live).flac`（502）与 许巍《完美生活》《时光》《漫步》《蓝莲花》（SSL EOF）——不是无图，重试一次即可。

### T2 · iTunes 低置信封面（33 首）
`out/p4/confirmed.json` 原话「itunes 低置信 33 首本轮不写」。做成并排预览页（本地曲目信息 + `itunesFile` 候选图）人工勾选；确认的写入、未确认保持现状。其中 18 首同时缺字段（也在 T3a/T3c）。

### T3a / T3b / T3c · 只能人工或留空（87 首）
- T3a：`l3_candidates.json` A 组 39 组 / 60 首未匹配到同名 release-group（其中 45 首仍在缺 year/track）；专辑名多是 live/精选合集（Musique Vol 1、Reborn 演唱会…）。
- T3b：MISS 14 首（AcoustID 有指纹分但没关联到 MusicBrainz recording；`docs/research/2026-12-27-p2-full-match.md`），六项标签与封面全空。
- T3c：其余 28 首逐条看 worklist `missing`；含 L1 判不符 1 首、`L2-dir-nofile` 1 首（Owl City《03. Shooting Star》）。
- 默认：留空（按「只补空缺、不硬凑」）；如要人工补，须走 L3 确认，且逐条记录来源。

### T4 · TXXX:Year 口径差（8 首）
- 证据：解析 `Cooper PlayList/Owl City - Fireflies.mp3` 的 ID3v2.3 帧：`TIT2/TPE1/TRCK/TALB` 正常，年份在 `TXXX`（description = `Year`，值 2009），**没有标准 `TYER`**。exiftool 能读（P2/P4 口径认为已有年份，所以不会补）；播放器 `ID3Reader` 只认 `TIT2/TPE1/TALB/TYER/TDRC/TRCK/TCON`（`player/Sources/PlayerCore/ID3Reader.swift:85`），不读 TXXX → 面板显示缺年份。
- 8 首里 6 首只缺 year；2 首（`When Can I See You Again`、`Try Everything`）还缺 track。
- 二选一（见 §6）。

**T4 追加：先验证随身听（2026-12-28 晚）**

文件侧事实（只读检查全部 246 个 MP3 的年份帧）：

| 年份所在帧 | 首数 | 说明 |
|---|---|---|
| `TYER`（ID3v2.3 标准） | 232 | 其中 187 首另有一个无关的 `TXXX:ID` |
| `TDRC`（ID3v2.4 标准） | 3 | 播放器已能读 |
| **只在 `TXXX:Year`** | 8 | 6 首 v2.3 + 2 首 v2.4；**且 ID3v1 的 Year 字段为空** → 就是 T4 |
| 完全无年份帧 | 3 | 狼戈-苹果香、韩红-天路、Owl City-Shooting Star（属 T3c，不是 T4） |

- 结论：T4 是 8 首历史遗留，不是系统性问题。MusicPlayer 侧 a/b 任一即可；随身听侧「大概率只认标准帧（TYER 或 ID3v1 Year）」是**推断**，需实测。
- 为什么先验证：决定写盘配方（只写 TYER 够不够？是否要连 ID3v1 Year 一起写？）；若随身听界面根本不显示年份，则 T4 对设备侧无意义，按 MusicPlayer 需求写回 TYER 即可（a 不必做）。
- **Step 1 基线（零写入，用户做）**：随身听插卡，对比两首现有文件看年份——`Cooper PlayList/Owl City - Fireflies.mp3`（只在 TXXX:Year）vs 任一在 MusicPlayer 里显示有年份的 MP3（年份在 TYER，如 南拳妈妈 目录）。记录「显示 / 不显示 / 无年份字段」。
- **Step 2 隔离测试（写 U 盘测试目录 `__test__/t4-year/`，需用户批准）**：同一首 Fireflies 做 3 个副本——A 原样（仅 TXXX:Year）；B 加标准 `TYER=2009`（保留 TXXX）；C 只写 `TYER=2009` + 删 `TXXX:Year` + 写 `ID3v1 Year=2009`。看设备上哪个显示年份，定写入配方（B 行 → 只写 TYER；只有 C 行 → 连 ID3v1 一起写）。
- **Step 3 正式修 8 首**：按写盘纪律（写前快照 → 写 → PCM/MD5 校验 → exiftool 读回 → 重扫 MusicPlayer 复验）。2 首缺曲序（无 `TRCK` 帧）无依据不猜，仍留空。

**验证结果（2026-12-28 22:05，用户实测随身听）**

- Step 1 基线：Fireflies（只在 TXXX:Year）→ 显示「年代未知」；南拳妈妈-香草吧唧（`TYER`）→ 显示 2004。
- Step 2 隔离测试（`__test__/t4-year/`，三副本，校验记录 `out/p5/t4-verify.json`）：
  - A 原样（仅 TXXX:Year）→ **年代未知**
  - B `+TYER`（保留 TXXX:Year，ID3v1 Year 空）→ **2009**
  - C `TYER` + 删 TXXX:Year + ID3v1 Year=2009 → **2009**
- **结论：设备只认标准 `TYER`（ID3v2.3）；不需要改 ID3v1、不需要保留/删除 TXXX。选定 b 方案：给 8 首写回标准 `TYER`；MusicPlayer 的 `ID3Reader` 已读 `TYER`（`ID3Reader.swift:99`），a 方案（读 TXXX）不必做。**
- 正式写入配方：新增 `TYER`（UTF-16，同 P4）；TXXX:Year / TXXX:Genre / 其他帧 / ID3v1 原样保留；2 首原为 ID3v2.4（When Can I See You Again、Try Everything）按 P4 同款 `update_to_v23()` 转 v2.3 再写（P4 对全部 MP3 均如此）；2 首仍缺曲序不猜。

**Step 3 执行结果（2026-12-28 22:20，用户批准「开始」后执行）**

- 8 / 8 写入成功，校验全过（`out/p5/t4-apply.json`）；写前快照：`out/p5/t4-before/`（8 个原文件整份副本，回滚 = 覆盖回原处）。
- 写入值：1980 / 1980 / 2009 / 2015 / 2012 / 2016 / 2025 / 2019（现场从各文件 `TXXX:Year` 读取，非手抄）。
- 逐项校验结果（8 首全部通过）：PCM MD5 写前后一致；ID3v2 之后的部分（音频 + ID3v1 尾）字节级不变；ID3v1 尾 128 字节未变；`TYER` 写入正确（UTF-16）；`TXXX:Year` 保留；无帧丢失；exiftool 读回年份正确。
- 2 首 v2.4→v2.3 的文件：`USLT` 歌词文本与 `APIC` 字节和快照完全一致（When Can I See You Again 2 帧歌词相同）；因帧重编码文件变小（−3926 / −7848 字节）；其余 6 首各 +23 字节。
- 复验（2026-12-28 22:25 用户确认）：MusicPlayer 重新扫描后**缺年份 89 → 81** ✓。测试目录 `__test__/t4-year/` 与回滚快照 `out/p5/t4-before/`（含彩排副本 `out/p5/rehearsal/`）已删；仅保留报告 `out/p5/t4-apply.json`、`t4-verify.json`、`rehearsal-result.json`。

## 4. 本轮不做（范围外）

| 项 | 数量 | 依据 |
|---|---|---|
| 缺歌词 | 1272 | `docs/plans/2026-12-27-initial-decisions.md`：本轮不联网补歌词，另议；全库仅 174 首有 `.lrc` |
| 缺流派 | 927 | `docs/research/2026-12-27-p2-full-match.md`：「按既定策略留空（不硬凑）」；P4 写入字段里没有 genre |
| 缺封面且确认无图 | 89 | 63 首 iTunes 无可靠匹配 + 26 首 CAA 404；其中 46 首还缺字段（已进 T3 任务），43 首仅缺封面无任务 |

## 5. 工作单 JSON 用法

`docs/research/2026-12-28-p5-remaining-worklist.json`（schemaVersion 1）：顶层含 `source`、`panelCounts`、`actionableSummary`、`tasks[{id,title,count,how,tracks[]}]`、`outOfScope`；每条 track 有 `path`（相对 `libraryRoot`）、`format`、`artist/album/title`（有则带）、`missing`（播放器口径待补项，不含 lyrics）。

```sh
# 某任务的曲目路径
jq -r '.tasks[] | select(.id=="T1") | .tracks[].path' docs/research/2026-12-28-p5-remaining-worklist.json
# 全部任务计数
jq -r '.tasks[] | "\(.id)\t\(.count)"' docs/research/2026-12-28-p5-remaining-worklist.json
```

## 6. 待用户决定

1. **是否开始、先做哪几项**：建议 T1 + T1b 一起跑（同一套查图流程），T2 随后人工过目；T3 默认留空。
2. **T4 已定（2026-12-28 22:05 实测）**：随身听与 MusicPlayer 都读标准 `TYER`——给 8 首写回 `TYER` 即可（配方见 T4 小节）；不改播放器（a 不做），不动 ID3v1、保留 TXXX。待批准后执行 Step 3（写盘）。
3. **T3a/T3b/T3c（87 首字段缺失，含 14 首完全无标签）**：是否值得人工补？默认接受留空。
4. **歌词 / 流派**是否另立阶段（需先改既定政策）。
5. **执行方式**：修复仍走本机脚本（P4 的 writer/apply 在 `out/p4/`，gitignored）；写入前必须 dry-run 报告 + 用户确认。

## 7. 验收口径（重扫播放器后对照）

| 指标 | 当前 | T1+T1b 全成功 | 再加 T2 全收 | 再加 T4 选 b |
|---|---|---|---|---|
| 缺封面 | 284 | 136 | 103 | 103 |
| 缺年份 | 89 | 89 | 89 | 81 |
| 缺曲序 | 87 | 87 | 87 | 87 |
| 可行动曲目（去重，不含歌词/流派） | 300 | 153 | 138 | 132 |
| 面板问题曲目 | 1445 | 约 1445 | 约 1445 | 约 1444 |

上表是上限估算（T1 的合集专辑很可能查不到图）；「面板问题曲目」受歌词 1272 / 流派 927 支配，不修这两项就几乎不变。每一项写入都要满足 AGENTS.md：只补空缺不覆盖、写前快照、写后校验音频流一致、不改文件名/目录结构。

## 8. 约束（沿用 AGENTS.md）

- 只补空缺，不覆盖；已有值不同单列冲突表交人工。
- 依据分级：L1/L2 可自动写；L3 必须人工确认；多候选或只能靠文件名猜的一律留空。
- 原始文件只读（scan/match/report 阶段不写盘）；只有用户确认 dry-run 报告后的 apply 才写。
- 显式失败，不兜底：缺 `exiftool`/`fpcalc`/网络不可达/匹配不唯一 → 报错停住，不静默跳过。
- 播放器只读、不写 U 盘；写入后须在播放器「…」菜单「重新扫描」再核对数字。

## 9. T1 / T1b 执行结果（2026-12-28 深夜，已完成）

**流程**：`out/p5/cover_query.py`（MusicBrainz→CAA→iTunes 查询）→ `cover_verify.py`（独立参考核对：Deezer 封面 + Web 图片搜索）→ 用户确认「全部」→ `cover_apply.py` dry-run → 用户终端 `--apply` → 播放器重扫复验。

- **候选**：T1 143 首 → 60 组（(主艺人, 专辑) 归一化去重）；有候选 48 组 / 130 首（iTunes exact 32 · contains 8、CAA exact 2、Deezer exact 5 · contains 1），无候选 12 组 / 13 首。T1b 2 组 / 5 首 → CAA 重试拿到图（2 组）。
- **核对**：48 组 verified（自动逐像素比对 + 参考源选错/版本差时的逐张目视 + Web 图片），2 组 no_ref（许巍《生活不止眼前的苟且》、Westlife《B-Sides, Rarities and Remixes》）。用户选「全部」（50 组 / 135 首）。
- **写入**：`cover_apply.py --apply` → **ok 134 / fail 0**（134 首 FLAC 全部 rewrite 模式，文件总增 10.56 MB；PICTURE=1·字节 md5=封面·type Front·mime/宽高 + STREAMINFO `md5_signature` 前后一致 134/134；许巍《第三极》sig=0 另做 ffmpeg PCM MD5 一致）。
- **跳过 1 首**：`Linkin Park/Linkin Park - Leave out All the Rest (Live).flac`——ID3v2 前缀的「拼接 FLAC」，P4 的 FLAC 写入器不支持，未写封面（另议）。
- **回滚**：写前原始 metadata 区快照在 `out/p5/cover_apply_snapshot/`（`--rollback` 可回滚）；逐首记录 `out/p5/cover_apply.jsonl`。
- **用户复验**：MusicPlayer 重扫后**缺封面 284 → 150** ✓（150 = T2 33 + 无图 89 + T3b 无标签 14 + T1 无候选 13 + 跳过 1）。
- **新数据源**：Deezer（用户 2026-12-28 批准）：既作候选源（补 T1 无候选组 6 组）也作核对参考源。注意本机出口 IP 下 Deezer 艺人名会本地化成日文（如 ピンク・フロイド），匹配以「专辑标题 + 搜索排位」为主。
- **剩余（未做）**：T2 33 首（P3 的 iTunes 低置信候选尚未处理）；无图 89 首可考虑用 Deezer 再查一轮；T1 无候选 13 首；1 首 ID3v2 前缀 FLAC；T3a/T3b/T3c 87 首默认留空；歌词/流派仍属范围外。

## 10. T2 执行结果（2026-12-29 凌晨，已完成）

**对象**：P3 阶段把 iTunes 封面标为「低置信、本轮不写」的 33 首（13 组），候选图已在 `out/p3/covers/itunes/`。

**流程**：`out/p5/t2_build.py`（按候选图分组 + 核对）→ 用户确认「开始」→ `out/p5/t2_apply.py` dry-run（+副本彩排）→ 用户终端 `--apply` → 播放器重扫复验。

- **核对**（同 T1 口径：Deezer 参考逐像素 + Web 图片搜索/目视）：
  - **12 组 / 32 首 verified**：Deezer 逐像素一致 4 组（Avril Lavigne《Nobody's Home》3 首、狼戈《苹果香》1、Daft Punk《Musique Vol 1》2、许巍《此时此刻演唱会 LIVE纪录辑》2）；Web 图/目视 6 组（孙燕姿《自选集》12、谢霆锋《新城主力唱好霆锋弦烧音乐 Live》6、Reborn 北京站 ×2 各 1、钟镇涛&谢霆锋《漫漫人生路》1、容祖儿&谢霆锋《让我们走下去》1）；补查 2 组（谢霆锋《异想天开》搜狐缩略图 mae 3.6、谢霆锋《英皇钢琴热恋系列》与百度百科/QQ/酷我曲目年份厂牌一致）。
  - **1 组 / 1 首 rejected**：Various Artists《100 Greatest Rock Guitar Solos》——P3 配的是另一张合辑《Guitar Solos》的图，判无效、留空（另未找到真正对应的封面）。
- **写入**：`t2_apply.py --apply` → **ok 32 / fail 0**（FLAC 31 首全部 rewrite + MP3 1 首 `Cooper PlayList/狼戈-苹果香(DJ默涵版).mp3` 重建 ID3v2 块；文件总增 2.33 MB）。
  - FLAC 校验（31/31）：PICTURE=1、字节 md5=封面、type=Front、mime/宽高正确、STREAMINFO `md5_signature` 前后一致。
  - MP3 校验（1/1）：APIC=1 且 md5 一致、type=Front、mime OK、PCM MD5 前后相同、ID3v2 之后字节与 ID3v1 尾不变、其它帧文本不变（TIT2/TPE1/TALB/COMM）、保持 v2.3。
  - 写前先在副本上彩排 1 首 MP3 + 1 首 FLAC 全过（彩排副本已清）。
- **回滚**：写前原始元数据区快照在 `out/p5/t2_apply_snapshot/`（32 个，`--rollback` 可回滚）；逐首记录 `out/p5/t2_apply.jsonl`。
- **用户复验**：MusicPlayer 重扫后**缺封面 150 → 118** ✓。
- **剩余缺封面 118 首**：无图 89（P3 查过 CAA 404 / iTunes 无匹配，可考虑用 Deezer 再查一轮）+ T3b 无标签 14 + T1 无候选 13 + ID3v2 前缀 FLAC 跳过 1 + Various Artists 无效候选 1。

## 11. 补充：无图 89 首用 Deezer 再查（2026-12-29 凌晨，已完成）

**对象**：§9/§10 之后仍缺封面且 P3 查过「确实无图」的 89 首（取当前索引缓存缺封面 ∩ `out/p3/cover_map.json` src=none_no_image 的 90 首，去掉 1 首 T1b 已取图但写入时跳过的 ID3v2 前缀 FLAC）= 48 组（按 主艺人 + album 标签 归一化分组）。用户 2026-12-29 批准「无图那 89 首用 Deezer 再查一轮」。

**查询（两轮）**：
- 第 1 轮 `out/p5/deezer89_query.py`（复用 `cover_verify.deezer_lookup`：先 `artist:"x" album:"y"`，再 plain）→ 3 组；其中 **Avril Lavigne《I'm With You》错配**到 Red Hot Chili Peppers《I'm with You》（plain 模式标题精确不校验艺人）。
- 第 2 轮 `out/p5/deezer89_pass2.py`：plain 模式要求标题精确且艺人相似；专辑标签去掉 `[] () （）【】` 修饰后归一重查 → 剔除错配 1 组，补回 Pink Floyd《The Dark Side Of The Moon [2011 - Remaster] (2011 - Remaster)》→ `The Dark Side of the Moon`（id 12114240）。自动结果 **3 组 / 8 首**。
- 另 **2 组中文专辑名人工映射**（显式标注，不算自动匹配）：Daft Punk《创：战纪 电影原声带》→ `TRON: Legacy`（id 321108967，2010，Walt Disney，22 首，含 The Game Has Changed）；Pink Floyd《月之背影》→ `The Dark Side of the Moon`（QQ音乐/新浪资料《月之背影》即该专辑，1973 EMI；曲目 Us And Them）。

**核对**（`out/p5/deezer89_build.py` 落盘 → `deezer89_candidates.json` / `deezer89_review.html`）：
- Avril《My Happy Ending》：Deezer 单曲（UPC 828766309751）；Web 图（虎扑 600×600）与候选逐像素一致（mae 0.9, ham 0）。
- Avril《Don't Tell Me》：Deezer 单曲（UPC 828766153750）；百度百科图同设计（色调偏深：mae 31.6 / ham 11）+ Salvos CD 实拍碟面红色 don't tell me 字样一致。
- Pink Floyd《The Dark Side Of The Moon [2011 - Remaster]…》：与 T1 已核对的 Dark Side 组同一张 12114240（三棱镜+彩虹、无文字版）。
- Daft Punk TRON: Legacy：与 Web 唱片实拍（VINYL EDITION 版）同设计（黑底蓝光 TRON LEGACY 标志）。Pink Floyd 月之背影：封面同 12114240。
- 用户确认「开始，全要」（5 组 / 10 首）。

**写入**（`out/p5/deezer89_apply.py`，agent 后台执行）→ **ok 10 / fail 0**（10 首 FLAC 全部 rewrite，共 279.4 MB，文件总增 350,631 字节；封面全部 500×500 JPEG：8 首 exact + 2 首 mapped）。
- 校验（10/10）：PICTURE=1、字节 md5=封面、type=Front、mime/宽高正确、STREAMINFO `md5_signature` 前后一致；无 sig=0。
- 回滚：`out/p5/deezer89_apply_snapshot/`（10 个，`--rollback` 可回滚）；逐首记录 `out/p5/deezer89_apply.jsonl`。
- **用户复验**：MusicPlayer 重扫后**缺封面 118 → 108** ✓。

**Deezer 也没有的 43 组 / 79 首**（改写 §10 末条）：
- Deezer 无该艺人目录：许巍（只有灿烂/那一年/此时此刻现场/无尽光芒等，无《爱如少年》《在别处》《一时》）、谢霆锋（Deezer 艺人页 0 张专辑）、动力火车（无《LIVE暴风现场》）、Twins/容祖儿/王杰的演唱会。
- 单曲封面 Deezer 没有、只有专辑版：Avril《Complicated》《Sk8er Boi》《I'm With You》（Deezer 只有《Let Go》封面，不配单曲）。
- 非正式合集 / 论坛资源 / 游戏原声：BSB 精选集、Westlife iTunes Essentials / 音乐天堂 / 磨坊论坛、CS音乐、劲舞团、FIFA 11、Linkin Park 精选等。
- 现场 / 盗版：Pink Floyd Oakland Colliseum 9-5-77、许巍留声十年、英皇三周年慈善演唱会等。

**剩余缺封面 108 首**：Deezer 也没有的 79 + T3b 无标签 14 + T1 无候选 13 + ID3v2 前缀 FLAC 跳过 1 + Various Artists 无效候选 1。

## 12. 补充：Deezer 也没有的 79 首用 iTunes 再查（2026-12-29 凌晨，已完成）

**对象**：§11 写完后仍缺封面、Deezer 也没有的 79 首 / 43 组（`out/p5/deezer89_v2.json` 里 result≠found 且不在 `deezer89_candidates.json` 的组）。用户 2026-12-29 指示「那 79 首 Deezer 没的，再补一轮再查」。

**查询**（`out/p5/itunes79_query.py`，第 3 轮）：iTunes Search API（`entity=album`），term =「主艺人 + 归一专辑名」（去掉 `[] () （）【】` 修饰），国家依次 US → TW → HK；匹配沿用 P3 的 `sim`（zhconv 繁转简 + 小写 + 去标点）并要求**专辑与艺人都匹配**；封面 `artworkUrl100` → 600×600 下到 `out/p5/covers/itunes79/`。→ **找到 6 组 / 23 首**（3 exact + 3 contains）；其余 37 组 / 56 首 iTunes 也没有。P3 当时没命中的主要原因是这几张是繁体中文专辑（《愛如少年》《在別處》《釋放》《零距離》），iTunes 台湾区有、按简体名字搜不到。

**核对**（`out/p5/itunes79_build.py` → `itunes79_candidates.json` / `itunes79_review.html`）：

| 专辑标签 | 首数 | iTunes TW 匹配 | 核对依据 |
|---|---|---|---|
| 许巍《爱如少年》| 7 | 愛如少年（2008-10-15，13 首）exact | 与 T1 已核对并写入的 2 首（家、彩云之巅）用图逐字节相同（md5 a7312368c7、mae 0）|
| 许巍《在别处》| 6 | 在別處（1997-04-01，10 首）exact | 与 T1 已写入的 1 首（路的尽头）用图逐像素一致（mae 0）|
| 谢霆锋《释放》| 7 | 釋放 (國)（2005-11-25，12 首）contains | Web 图：百度百科 536×732 mae 0.7、B站 630×760 mae 18.1；本地 7 首（上一次下一次/你微笑时好美/勇者之歌/寂寞堂口/拒绝孤独/河水倒流/爱回来）为该专辑曲目 |
| 谢霆锋《零距离》| 1 | 零距離（2000-05-01，11 首）exact | Web 图：百度百科 536×543 mae 19.8 / ham 7 |
| 谢霆锋《回甘(独唱版)》| 1 | 回甘 (國) - EP（2015-09-08，4 首）contains | Web 图：百度百科/搜狐/搜狗 300–550px mae 1.3–1.8 |
| 谢霆锋《20Twenty Best Selection（YH）》| 1 | 20 Twenty（2000-08-01，15 首）contains | Web 图（酷我/OpenFLAC 500×500）同设计（黄底+沙发+「Nicholas Tse 20 Twenty Best Selection by Nicholas Tse」，mae 35.3 / ham 16）；引用图右上角带「謝霆鋒」、裁切更紧，iTunes 版无中文名、黑边更宽 |

用户确认「开始，全要」（6 组 / 23 首）。

**写入**（`out/p5/itunes79_apply.py`，agent 后台执行）→ **ok 23 / fail 0**（23 首 FLAC 全部 rewrite，共 722.1 MB，文件总增 1,567,571 字节）。
- 封面 600×600 ×16 + 440×600 ×7；exact 14 首 + contains 9 首。
- 校验（23/23）：PICTURE=1、字节 md5=封面、type=Front、mime/宽高正确、STREAMINFO `md5_signature` 前后一致；**11 首原 `md5_signature=0`**，额外用 ffmpeg PCM MD5 前后对比一致。
- 用户 2026-12-29 02:30 指示删除全部回滚快照（`cover_apply_snapshot` / `t2_apply_snapshot` / `deezer89_apply_snapshot` / `itunes79_apply_snapshot`，约 2.3 MB）；`out/p5/` 的脚本、候选 JSON、核对记录、确认页、执行日志保留。

**复验（不经用户手点）**：
- 直扫 U 盘文件：原缓存（00:29，缺 118）里 118 首中 33 首磁盘已有内嵌 PICTURE（= Deezer 10 + iTunes 23）→ 仍缺 **85 首** ✓。
- agent 打开 `dist/MusicPlayer.app`（`AppState.init` 启动自动扫描），02:41:48 新缓存：tracks 1446、**缺封面 85** ✓（同版：缺年份 81、缺曲序 87、缺标题/歌手/专辑 15/15/14、无标签 14、缺流派 927、缺歌词 1272、读取失败 0）。
- 口径说明：全盘「无内嵌 PICTURE」90 首 = 缺封面 85 + 5 首 **ID3v2 前缀拼接 FLAC**（Daft Punk《Disc Wars》《Face to face》《Finale》《Recognizer》《Revolution 909》，封面在 ID3v2 APIC，exiftool 可读、播放器可见，不算缺封面）。

**剩余缺封面 85 首**：Deezer/iTunes 都没有 56 + T3b 无标签 14 + T1 无候选 13 + ID3v2 前缀 FLAC 跳过 1（Linkin Park《Leave out All the Rest (Live)》）+ Various Artists 无效候选 1。56 首的构成：Avril 三首单曲（两源只有《Let Go》专辑版，不配单曲封面）、后街男孩/Westlife 等非正式合集与论坛资源、CS音乐/劲舞团/FIFA 11 等游戏原声、演唱会现场、谢霆锋其余单曲与精选、动力火车《LIVE暴风现场》、许巍《一时》《留声十年》等。

**范围外观察（只记录，未动）**：
- `许巍/许巍 - 像风一样自由 (Live).flac` 的实际内容是《美丽的女人》（《爱如少年》第 6 首）：AcoustID 指纹 score 1.0（`out/p2/acoustid.jsonl` → recording cf6e9608-…《美丽的女人》197.0s，release 爱如少年 track position 6）、AudioTranscribe 转写歌词与《美丽的女人》一致（「心里总有个梦想…」）、百度百科/MusicBrainz/iTunes 曲序三方吻合；文件名是旧错名，标签与封面均正确→ 2026-12-31 用户批准改名（`许巍/许巍 - 像风一样自由 (Live).flac` → `许巍/许巍 - 美丽的女人.flac`，md5 不变 `9f5bf828…`）；后经曲库整理并入 `许巍/2008 - 爱如少年/06 - 美丽的女人.flac`。
- 本地《爱如少年》只有 9/13 首（缺《故事》《天使》《难忘的一天》《风行》）。

## 13. 补充：剩余 85 首里的 MB+CAA 回收（2026-12-29 深夜，已完成）

**起因**：用户指出 `Complicated (The Matrix Mix).flac` 缺图不是「平台没封面」而是检索方法问题——此前两轮只按 album 标签搜 Deezer/iTunes（iTunes 按歌名能搜到，但命中 Let Go / Greatest Hits / 12" Masters 等**别的专辑**封面，不能当单曲封面）；P3 的 CAA 只查过指纹命中的 127 个 release-group，Avril 三张单曲等从未做过 MB/CAA 检索。同时立项准则（写入 `AGENTS.md` 硬约束）：**先修文件与标识，再按置信度分级回退；宁可优雅降级，不写错值**。

**检索**（`out/p5/mbcaa_probe.py` + `mbcaa_retry.py`，只读）：对剩余 85 首（52 组，按主艺人+album 标签）做 MusicBrainz `release-group` 搜索（`releasegroup:"<去修饰专辑名>" AND artist:"<艺人>"`，标题与艺人 sim≥1）→ 取 CAA `front-500`。
- 结果：**caa_ok 13 组 / 21 首**；caa_404 4 组；no_mb_match 9 组 / 13 首；**mb_error 25 组 / 33 首**（MB 间歇 503，探针中已按降速重试一轮，仍未定，不能并作无匹配）；T3b 无标签 14 首跳过（无可检索项）。
- 教训：1.05s 间隔仍会 503，降速到 ≥2s 并退避仍是间歇 503；须把 `mb_error` 单列。

**核对**（`out/p5/mbcaa_finalize.py`，慢速 2.2s + 503 重试）：13 组逐组取 `release?release-group=<rgid>&inc=media+recordings`，用 **release 曲目表与本地曲目名重合数**验证 RG，并检同名多版：
- **抓到 1 个错配并改**：Pink Floyd《Arnold Layne》探针首条是 2020 单曲 RG `901d4d61`（Arnold Layne (live)），按曲目表应选 **1967 单曲 `186a9cc6`**（release 曲目 Arnold Layne / Candy and a Currant Bun）。
- 其余 12 组重合 1/1–3/3（Avril《Complicated》3/4，未命中项 Tom-Lord-Alge Mix 为墨西哥 promo 独有混音；另用目录名里的目录号 **BVCA-29601** → MB release `ea9f2507`（JP 2002-07-10，曲目 1. Complicated (The Matrix mix) 244.7s / 2. I Don't Give 218.3s），与本地两文件逐条对上）。
- 结果：`out/p5/mbcaa_candidates.json` + `out/p5/mbcaa_review.html`（13 张卡全部 ✓ 已核对，CAA 500px 系列，尺寸 500×489–500×500）。用户确认「都认可」。
- 技术坑：`mbcaa_verify2.py` 那种「多候选 RG 逐一查 release + 再查 catno」一次 13 组要 10 分钟以上且被 MB 503 拖死，已改用 `mbcaa_finalize.py` 精简路径（每组 1 次 release 查询 + 1 次 CAA）。

**写入**（`out/p5/mbcaa_apply.py`，agent 后台执行）→ **ok 21 / fail 0**（21 首 FLAC 全 rewrite，共 594.5 MB，文件总增 1,409,087 字节）。
- 校验（21/21）：PICTURE=1、字节 md5=封面、type=Front、mime/宽高正确、STREAMINFO `md5_signature` 前后一致（无 sig=0）。
- 回滚：`out/p5/mbcaa_apply_snapshot/`（21 个，`--rollback` 可回滚）；`out/p5/mbcaa_apply.jsonl` 逐首记录。
- **复验**：重开 `dist/MusicPlayer.app`（启动自动扫描，23:48 新缓存）→ **缺封面 85 → 64** ✓（缺年份 81、缺曲序 87 不变）。

**剩余缺封面 64 首**：本轮 mb_error 25 组 / 33 首（MB 503，待补查）+ no_mb_match 9 组 / 13 首 + caa_404 4 组 / 4 首 + T3b 无标签 14 首。
**runbook 同步**（`docs/runbook.md` §4/§6，与本次同批）：CAA 步写明「每次对缺图组重做 MB RG 搜索（不只查指纹命中）；release 曲目表排除同名 live 版；目录号 catno 定位；503 ≠ 无匹配」；iTunes 步加「歌名搜到的结果不得当候选」；无图步推翻旧「89 首无图」结论；写入前核对补 release 曲目表/目录号。

## 14. 补记：§13 的 33 首补查 与 同专辑封面复用（2026-12-31，已完成）

**① 33 首补查**（`out/p5/mbcaa_probe2.py` → `out/p5/mbcaa_probe_r2.json`，只读）：MB 搜索接口整站 503 反复（`x-ratelimit-zone: global`，Retry-After 2s），轮询恢复后对 25 组逐组查、503 退避重试，耗时约 44 分钟 → **无新增 caa_ok**；17 组 `no_mb_match`；8 组仍 `mb_error`。后用 MB browse（MBID 取自 P2 AcoustID 缓存）+ artist 查询（browse 不受 503 影响）核对：8 组中 6 组在 MB 无同名 release-group（BSB《2HOT》、Pink Floyd《Oakland Colliseum 9-5-77》、Westlife《真爱无敌》、动力火车《LIVE暴风现场》、谢霆锋《魔霆痴狂》《爱你想你 2030》）；另 2 组的专辑已在库里写过封面（见 ②）。并行会话（P6 S2）之后又用「去笼统后缀 + 繁体 + 时长吻合」复核这 25 组：写入 4 首（《無形的他》2、《释放》爱 1、LP《Leave out All the Rest (Live)》1，`out/p6/s2_apply.py`），其余留空。

**② 同专辑封面复用**：扫描发现 4 首缺封面曲的 `album` 标签在库里已有核对过的封面，只因 `artist` 标签不同被分到别的组：
- 容祖儿《怯》、Twins《恋爱在过天 (Live)》《神奇两女侠 (Live)》——同《新城主力唱好霆锋弦烧音乐Live》，复用 T2 的 iTunes 封面 `out/p3/covers/itunes/7ec7e22d2244.jpg`（432×600，85,329 B；T2 时已目视核对）；
- 谢霆锋&蔡卓妍《爱》——同《释放》，P6 S2 已写（复用《釋放 (國)》封面）。

我这边 2026-12-31 写 3 首（`out/p5/reuse3_apply.py`；dry-run 3 首 0 problems；`--apply` **ok 3 / fail 0**）：校验 3/3 通过（PICTURE=1、字节 md5=封面、type=Front、mime/宽高、STREAMINFO 前后一致，无 sig=0）；exiftool 抽检三首 Title/Artist/Album 不变 + Front Cover 432×600。打开 `dist/MusicPlayer.app` 自动重扫（13:33 新缓存）：**缺封面 54 → 51** ✓（缺年份 67 / 缺曲序 73 不变）。
- 回滚快照保留未删（用户：暂时只做记录）：`out/p5/reuse3_apply_snapshot/`（3）+ `out/p5/mbcaa_apply_snapshot/`（21）。

**③ 剩余缺封面 51 首**：全部无源可补（非正式合集 / 论坛资源 / 游戏原声 / 现场 / 单曲无封面 / 无标签曲），就此收尾。
