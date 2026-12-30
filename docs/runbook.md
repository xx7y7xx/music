# Runbook：给曲库找资源

> 用途：往曲库加新歌 / 补缺项时照这份跑。**来源、入口、检索顺序、置信度规则只在这里维护**——`docs/plans/` 记决策，`docs/research/` 记证据快照，这里放可执行的结论与指针。
> 维护义务见文末 §7：**新增或更换来源时，除了 plan / research，必须同步更新本文件。**

## 1. 总前提

动手前先读 `AGENTS.md`（工作纪律与硬约束）。要点：

- 只补空缺、不覆盖；L1 / L2 可自动写，L3 人工确认，L4 留空（`README.md` 依据分级）。
- 写盘前导出标签快照，写后校验音频流（PCM）不变；不改文件名、不动目录结构。
- 本地文件名 / 目录名只作检索词与同专辑分组线索，不作写入依据。
- 外部命令（`exiftool` / `ffmpeg` / `fpcalc`）缺失即报错退出，不静默跳过。

## 2. 数据源总表

| 来源 | 用途 | 入口 | 状态 | 出处 |
|---|---|---|---|---|
| MusicBrainz | 标签（歌名/歌手/专辑/年份/曲序/流派）、release / release-group | musicbrainz.org | 主依据 | `docs/plans/2026-12-27-initial-decisions.md` D2 |
| AcoustID | 指纹 → MusicBrainz recording 关联 | `fpcalc` 生成 Chromaprint 指纹 + AcoustID client key | 主依据 | 同上；`README.md` 依赖 |
| Cover Art Archive（CAA） | 封面（按 release-group / release 的 MBID 取图） | `https://coverartarchive.org/release-group/<mbid>/front-500` | 主依据（封面） | `docs/research/2026-12-27-p3-l3-and-covers.md` §二 |
| iTunes Search API | 英文曲目校验、封面补充（低置信候选，人工确认） | iTunes Search API（`entity=album` 搜索，细节见 §4） | 辅助 | `2026-12-28-p5-remaining-fixes.md` T1/T2、§12 |
| Deezer | 封面补充（CAA / iTunes 之后第三轮）与封面核对参考 | Deezer 搜索接口（artist + album 检索，再 plain 标题检索） | 辅助（封面；2026-12-28 用户批准） | `2026-12-28-p5-remaining-fixes.md` §9、§11 |
| 本地同目录 jpg | 封面（曲库已有图片） | 曲库目录内 jpg，按文件名排序取第一张 | 优先于在线来源 | `docs/plans/2026-12-27-player.md` §5.3 |
| 同名 `.lrc` | 歌词（人工放置） | 与音频同名同目录的 `.lrc` | 唯一歌词来源；**不联网补** | `docs/plans/2026-12-27-initial-decisions.md`「未决」；`player.md` §5.5 |
| 不用：Discogs | — | — | 不引入（需 token） | `2026-12-27-initial-decisions.md` D2 |
| 不用：网易云 / QQ 音乐等非官方接口 | — | — | 不使用（ToS 风险、随时失效） | 同上；`AGENTS.md` 硬约束 |

## 3. 缺标签字段（标题 / 歌手 / 专辑 / 年份 / 曲序 / 流派）

流程（按 `AGENTS.md` 与 `README.md` 既有决策整理）：

1. **先修文件与标识**：缺失标签先补、错误标识先纠正，再拿可靠标识检索；不要拿残缺或带修饰的名字硬查。
2. **L1 指纹**：`fpcalc` → AcoustID → MusicBrainz recording，且时长吻合 → 可写。
3. **L2 整专**：同目录曲目名集合与候选 release 曲目集重合 ≥80% 且曲序对齐 → 可写，进报告抽查。
4. **L3 单曲文本**：歌名 + 歌手 + 时长三项吻合且唯一候选 → 标「待确认」，人工过目后才写。
5. **L4**：多候选 / 需要猜 → 不写，留空。

检索回退：精确发行版 / 目录号 → 同名 release-group → 近似；低置信不写入（`AGENTS.md` 硬约束）。

写入规则：

- MP3 写 ID3v2.3 + UTF-16；FLAC 的 Vorbis Comment 用 UTF-8。
- MusicBrainz 返回的繁体中文写入前转简体（只影响补空缺写入的值）。
- 年份写标准帧：ID3v2.3 `TYER`、v2.4 `TDRC`；**不要只写 `TXXX:Year`**（随身听不认，见 `docs/devices.md` §2）。
- 流派不硬凑：仅当候选指向单一明确风格时填，否则留空。
- 已有值与在线值冲突：不改，单列冲突表交人工决定。

## 4. 缺封面

**判定**：有内嵌封面（FLAC `PICTURE` block / MP3 `APIC`）或同目录 jpg 即算有；播放器读取顺序：同目录 jpg（文件名排序第一张）→ 内嵌封面 → 渐变占位（`player.md` §5.3）。

**来源优先级与操作**：

1. **本地同目录 jpg**（P3 统计 193 张）：已有图直接用。注意尺寸——曾出现 1500×1500、>1MB 的大图，老 MP3 设备可能不显示或卡顿（`docs/research/2026-12-28-p4-apply.md` 遗留风险，待真机实测）。
2. **Cover Art Archive（MB release-group / release + CAA）**：**每次都对缺图组重新做 MusicBrainz 检索**（不能只查指纹命中的 RG——P3 只查过 `cover_inputs.rg_ids` 的 127 个，把 Avril 三张单曲等整批漏成「无图」）。
   - 找 RG：`musicbrainz.org/ws/2/release-group/?query=releasegroup:"<归一专辑名>" AND artist:"<艺人>"&fmt=json`（专辑名先去 `[] () （）【】` 修饰），要求标题 sim≥1 且艺人 sim≥1。
   - **同名多版用 release 曲目表定夺**：对候选 RG 取 `release?release-group=<rgid>&inc=media+recordings`，逐 release 比对本地曲目名（重合数）。反例：Pink Floyd《Arnold Layne》搜索首条是 2020 同名「Arnold Layne (live)」单曲（错），应选 1967 单曲 `186a9cc6-…`；同法排除 live / remaster / 合辑。
   - **目录号 / 条码是可靠标识**：目录名里的 `[BVCA-29601.Japan]` → MB `release?query=catno:BVCA-29601` 得精确 release（曲目、时长与本地文件对上）再取图。
   - 取图：`https://coverartarchive.org/release-group/<mbid>/front-500`（或 `/release/<mbid>/front-500`）。`front-500` 会 302 到 archive.org 节点，偶发 502 / 超时，重试一次即可。
   - **404 = 该 release-group 无正面图**，转下一步。
   - **MusicBrainz 限流**：每秒 1 次仍会间歇 `HTTP 503 Service Temporarily Unavailable`；**503 不是「无匹配」**——降速（≥2s 间隔）+ 退避重试，失败的单独标 `mb_error`，不能并入无匹配统计（探针曾把 25 组 503 当无匹配）。
3. **iTunes Search API**：`entity=album`，term = 主艺人 + 归一专辑名（去掉 `[] () （）【】` 修饰）。注意：
   - 带 `country=cn` **返回空**；国家依次试 **US → TW → HK**。繁体中文专辑名（《愛如少年》《在別處》《釋放》《零距離》）只有台湾区有，用简体名搜不到——必须试 TW 区。
   - 匹配要求**专辑与艺人都匹配**（复用 P3 的 `sim`：zhconv 繁转简 + 小写 + 去标点）。
   - `artworkUrl100` 把 `100x100bb` 换成 `600x600bb` 得 600px。
   - 结果属**低置信候选**，必须人工在并排预览页勾选确认，不自动写入（P3 共 33 首 / P5 T2）。
   - **不要用按歌名搜到的结果当候选**：歌名命中常落在别的专辑上——`Complicated (The Matrix Mix)` 按歌名在 iTunes 只命中 `Let Go`、`Greatest Hits`、`12" Masters - The Essential Mixes`（不是 2002 单曲封面）。单曲标签的曲目不能拿专辑图凑；歌名搜索只作线索。
4. **Deezer**（CAA 无图且 iTunes 无匹配后的再查；P5 对 89 首「无图」再查一轮拿到 10 首 / 5 组）：
   - 先 `artist:"<艺人>" album:"<专辑>"` 检索，无结果再 plain 标题检索。
   - **plain 模式不校验艺人，会错配**：曾把 Avril Lavigne《I'm With You》错配到 Red Hot Chili Peppers《I'm with You》。第 2 轮起要求**标题精确 + 艺人相似**，专辑名先去 `[] () （）【】` 修饰归一重查。
   - 本机出口 IP 下 Deezer 艺人名会本地化成日文（如 ピンク・フロイド），匹配以「专辑标题 + 搜索排位」为主。
   - 中文专辑名需**人工映射并显式标注**，如《创：战纪 电影原声带》→ `TRON: Legacy`、《月之背影》→ `The Dark Side of the Moon`，不算自动匹配。
   - Deezer 只有专辑版、没有单曲版时，单曲候选不要拿专辑图凑（Avril 三首单曲判无）。
5. **无图**：留空，不硬凑。**注意旧结论已被推翻**：原记「P5 确认无图可找 89 首」是只按 album 标签搜 iTunes/Deezer 的结果；对这些组补做 MusicBrainz release-group 搜索 + CAA（2026-12-29）又找回 13 组 / 21 首（Avril 三单、Pink Floyd 四张 60 年代单曲、Westlife/BSB/LP/许巍），另有 25 组当时撞 MB 503 仍未定。真正无源（MB 无匹配 / CAA 404 / 非正式合集）才留空。

**写入前核对**：候选封面先做独立核对（Deezer 封面逐像素比对 / Web 图目视 / MB release 曲目表重合 / 目录号对上，结果落 review 页），用户确认后才写（P5 §9–§13 口径）。Web 图片参考（百度百科 / 搜狐 / B站 / 虎扑 / 酷我等，以及碟面实拍）**只用于核对、不作写入来源**；核对依据写进 review 记录。

**写入格式**：FLAC 嵌入 `PICTURE` block，MP3 写 `APIC`（Front Cover）；先用小样本验证 exiftool 写法与音频流不变。

**原则**：缺图宁可留空、播放器优雅降级，也绝不把未确认或错误的封面写死进文件（`AGENTS.md`）。

## 5. 缺歌词

**当前策略（截至 2026-12-27，未变更）**：**不联网补歌词**；已有 `.lrc` 保留不动，另议。缺歌词 1272 首属「不做」（`docs/plans/2026-12-28-p5-remaining-fixes.md` §2）。

**人工补歌词的约定**（播放器读取口径，`player.md` §5.5、`docs/devices.md` §3）：

- 文件与音频**同名同目录**：如 `周杰伦-简单爱.flac` ↔ `周杰伦-简单爱.lrc`。
- 编码探测顺序：BOM → 严格 UTF-8 → GB18030（覆盖 GBK）；**建议写 UTF-8（无 BOM）**。实测周杰伦 162 首为 GBK、Cooper PlayList 为 UTF-8。
- 解析：`[mm:ss.xx]` / `[mm:ss.xxx]` 行时间；一行多时间标签拆成多行；`[ti:]` `[ar:]` 等元信息标签忽略；无时间轴纯文本会显示但标「无时间轴」。
- 歌词不是标签字段，不写进音频文件。

**歌词来源：待调研，当前无已登记来源。** 评估新来源时须满足：

- 遵守 `AGENTS.md`「不使用非官方华语音乐接口」；
- 确认授权 / 可复现性，明确是否可作写入依据；
- 落地后按 §7 记入本节，并在 `docs/plans/` 或 `docs/research/` 留出处。

## 6. 新加一首歌的 SOP

1. **放入曲库**：不改目录结构 / 文件名；支持 FLAC / MP3（含「ID3v2 标签 + fLaC」拼接文件）；整轨 APE + `.cue` 不支持。
2. **扫描看缺什么**：打开 MusicPlayer.app 重扫（侧栏「…」→「重新扫描」，或删 `~/Library/Caches/MusicPlayer/`），看「问题面板」缺哪些项。（CLI 的 scan/match/report/apply 仍是占位骨架，见 `src/cli.ts`。）
3. **缺标签字段** → 按 §3 走 L1/L2/L3；不确定留空。
4. **缺封面** → 按 §4：同目录 jpg → MB/CAA（先用目录号/曲目表定 RG）→ iTunes（低置信人工确认）→ Deezer → 留空。
5. **缺歌词** → 按 §5 人工放同名 `.lrc`；不自动联网补。
6. **写盘纪律**：只补空缺；写前快照（`exiftool -j`）→ 写 → 校验 PCM MD5 → exiftool 回读核对。
7. **验收抽检**：MusicPlayer.app + 随身听；新字段 / 换设备先对照 `docs/devices.md`（§6 新设备验证流程）。

## 7. 维护本文件（必须遵守）

- **触发条件**：新增 / 替换 / 弃用某个来源（网站、API、本地途径）；改变检索顺序或置信度 / 写入规则；发现某来源的接口限制、坑或新增写入格式约定。
- **要求**：在**同一个改动**里更新本文件对应条目——不能只写 `docs/plans/` 或 `docs/research/` 而漏掉 runbook。
- **新条目要写明**：名称、用途（字段 / 封面 / 歌词）、入口（URL / 接口 / 命令）、适用场景与置信度、已知坑或限制、验证日期、出处文档（plan / research 链接）。
- **分工**：详细调研数据、实验过程 → `docs/plans/` / `docs/research/`；本文件只留结论、入口、流程与指针，避免双源漂移。
- **无来源依据不写**：待定的来源明确标「待调研」，不写成推荐。
- **pre-commit 提醒**：`.githooks/pre-commit`（`git config core.hooksPath .githooks` 启用）会检查 `docs/plans/` 或 `docs/research/` 的改动——若新增行出现本文件尚未记录的来源词（或「新来源 / 更换来源」字样）且没有同批改本文件，阻止提交并提示；确认无需更新时用 `ALLOW_RUNBOOK_SKIP=1 git commit ...`（或 `--no-verify`）显式跳过。新增关注平台词加在脚本顶部 `SOURCE_KEYWORDS`。
