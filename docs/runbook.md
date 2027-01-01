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
| iTunes Search API | 封面补充（低置信候选，人工确认）；**标签回退**（MB 重试仍不可用时，规则见 §3 末尾） | iTunes Search API（`entity=album` 搜索 / `lookup?entity=song`，细节见 §4） | 辅助 | `2026-12-28-p5-remaining-fixes.md` T1/T2、§12；`2026-12-30-p6-remaining-fixes.md` §10 |
| Deezer | 封面补充（CAA / iTunes 之后第三轮）与封面核对参考；**标签回退第二顺位**（同 §3 末尾） | Deezer 搜索接口（artist + album 检索，再 plain 标题检索） | 辅助（封面；2026-12-28 用户批准；标签回退 2026-12-30 用户批准） | `2026-12-28-p5-remaining-fixes.md` §9、§11；`2026-12-30-p6-remaining-fixes.md` §10 |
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

**MusicBrainz 不可用时的回退（2026-12-30 用户批准；出处 `docs/plans/2026-12-30-p6-remaining-fixes.md` §10）**：

- **触发条件**：MB 已按 ≥2.2s 间隔 + 退避重试 3 次仍失败（503 / 超时 / 不可达）→ 标 `mb_unavailable`，这时才转回退源。**MB 正常返回但无匹配（no_match）不得转回退源硬凑**，仍按 L4 留空或进 L3。
- **来源与入口**（按顺位）：
  1. iTunes Search API：`https://itunes.apple.com/search?term=<艺人>+<专辑名>&entity=album&country=<US|TW|HK>`（country 依次试，见 §4 坑）→ 取 `collectionId` 后 `https://itunes.apple.com/lookup?id=<collectionId>&entity=song&country=TW`，字段 trackName / artistName / collectionName / discNumber / trackNumber / trackTimeMillis / releaseDate。
  2. Deezer：`https://api.deezer.com/search/album?q=artist:"<艺人>" album:"<专辑>"` → `https://api.deezer.com/album/<id>/tracks`，字段 title / artist / duration / track_position / disk_number / release_date（华语覆盖弱、本机出口 IP 艺人名会日文化，见 §4）。
- **写入门槛（比 MB 更严）**：必须**整专匹配**——候选专辑曲目表与本地同专辑组的曲名重合 ≥80% 且曲序对齐，且每首时长 Δ≤3s，才可按 L2 写入；只有文字命中、缺时长佐证的只算 L3 候选（人工确认）或留空。单曲文本搜索不做写入依据。
- **年份坑**：iTunes `releaseDate` / Deezer `release_date` 常是数字再版年，**不可当首发年**（例：许巍《南无观世音菩萨》iTunes 2010-02-01 / 2015-05-26，MB 首版 2006-08-09；《红星一号》iTunes 1995-09-30 与 MB 一致）。与 MB 冲突时以 MB 为准或留空。
- **写入标注**：回退源写入的值在报告里标 `source: itunes|deezer` 与 match 依据（专辑 + 曲序 + 时长 Δ），仍守只补空缺、繁转简、不改目录 / 文件名。酷我 / 百度等页面只作核对、不作写入来源（§4 口径不变）。

写入规则：

- MP3 写 ID3v2.3 + UTF-16；FLAC 的 Vorbis Comment 用 UTF-8。
- MusicBrainz 返回的繁体中文写入前转简体（只影响补空缺写入的值）。
- 年份写标准帧：ID3v2.3 `TYER`、v2.4 `TDRC`；**不要只写 `TXXX:Year`**（随身听不认，见 `docs/devices.md` §2）。
- 流派按下方「流派口径」写；不硬凑，候选指向不明确或映射不上词表就留空。
- 已有值与在线值冲突：不改，单列冲突表交人工决定。

**流派口径（2026-12-31 用户批准，P7；出处 `docs/plans/2026-12-31-p7-genre-backfill.md`）**：

- **写法**：每首 **1 个英文粗类**、单一纯文本值（不写多值、不写中文、不写 ID3v1 `(编号)`）。取自 24 词表：`Pop`、`Pop/Rock`、`Rock`、`Alternative`、`Hard Rock`、`Metal`、`Punk`、`Electronic`、`Funk`、`R&B/Soul`、`Hip-Hop/Rap`、`Jazz`、`Blues`、`Country`、`Folk`、`Classical`、`Soundtrack`、`Reggae`、`Latin`、`World`、`Easy Listening`、`Vocal`、`Gospel`、`Comedy`。
- **来源顺序**（每张缺流派专辑先走 iTunes，失败再退 MB）：
  1. **iTunes Search API** `primaryGenreName`（主源，high）：`search?term=<主艺人>+<专辑>&entity=album&country=TW`（无果再 US）→ 候选按专辑名/艺人 sim 过滤 → `lookup?id=&entity=song` 拉曲目表 → **整专匹配**（曲目标题归一相同/包含 + 时长 Δ≤3s，配对数 ≥0.8×min(本地组曲目数, 候选曲目数)；单曲组另需专辑名 sim≥1 或候选 ≤6 首）。**不要按文本 top1 直接取**（`范特西` 会错配 `依然范特西`、`Avril Lavigne` 会错配 `Head Above Water`）。TW 区返回繁体中文，先繁转简再映射。
  2. **MusicBrainz release-group genres**（medium）：`releasegroup:"<专辑>" AND artist:"<艺人>"`（原 + 繁体变体，标题 sim≥1）→ `release-group/<id>?inc=genres` → 取 count 最高且能映射进 24 词表的。
  3. **MusicBrainz artist genres**（low）：`artist/?query=<艺人>` → `artist/<id>?inc=genres`；默认只作建议不自动写；**2026-12-31 P7 批次经用户确认 193 首全部写入**。
  4. 都没有 / 映射不上词表 → **留空**（标 `UNMAPPED` / `none` 交人工）。P7 批次里 7 首未映射电影原声（Daft Punk《TRON: Legacy》5、Owl City《The Croods》2）经用户确认为 `Soundtrack`。
- **映射**：iTunes 繁中名与 MB 细流派统一映射进 24 词表（`out/p7/genre_preview.py` 的 `RAW_MAP`）；`mandopop`→`Pop`、`nu metal`→`Metal`、`disco`→`Electronic`、`pop rock`→`Pop/Rock`…；`ballad`→`Pop`、`a cappella`→`Vocal`。
- **既有值清洗（用户 2026-12-31 批准「需要清洗」，属「只补空缺」的例外）**：`Blues` / `Other` / `2013` / `A Cappella` 四类错值共 131 首（15 组）按同源重判覆盖；其余既有值按 `STATIC_MAP` 静态规范（`Pop\Rock`→`Pop/Rock` 等 31 首）。写前快照 + 备份 + 写后 PCM / STREAMINFO 校验，可回滚。
- **设备读取**：MusicPlayer.app 读 MP3 `TCON` 与 FLAC Vorbis `GENRE`（无则前置 ID3 `TCON`），见 `docs/devices.md` §3；随身听流派显示未测。
- **写盘实现（P7-4，`out/p7/genre_apply.py`）**：只改 FLAC Vorbis `GENRE`（单值 UTF-8）与 MP3 ID3v2 `TCON`（UTF-16）；MP3 的 ID3v1 / APEv2 与原有 ID3 版本（v2.3 保持 v2.3、原 v2.4 保持 v2.4）原样保留；带 ID3v2 前缀的 FLAC 前缀原样保留，仅当前缀里已有 `TCON` 时同步改成同值（避免双标签流派打架）。写前全量标签快照 + 标签区字节备份（`out/p7/apply/backup/`）+ MP3 PCM md5 基线，写后逐文件回读 + 全量 ffmpeg PCM md5 校验；`--rollback` 按字节还原。
- **P7-4 执行结果（2026-12-31，教训）**：1065 个文件标签全部写对，但 **27 个 FLAC 音频尾部受损**（19 尾端截断 0.01–0.10s、7 末帧损坏、1 首《练习》中段缺帧），1038 通过；用户决定暂不修复，清单见 [`docs/research/2026-12-31-p7-apply-damage.md`](./research/2026-12-31-p7-apply-damage.md)。原因：`in_place` 分支 `_keep_padding` 没扣新增字段长度，Flac 元数据增长仍触发 mutagen 搬移整段音频，U 盘上 27 个丢尾；`rewrite_prefix` 与 `mp3_splice` 零失败。**以后写 U 盘 FLAC 的规则**：不改会移动音频的元数据长度（或用临时文件 + `fsync` + `os.replace`），且**每个文件写完立即校验该文件 PCM**，发现失败即停，不再批末统一验。

## 4. 缺封面

**判定**：有内嵌封面（FLAC `PICTURE` block / MP3 `APIC`）或同目录 jpg 即算有；播放器读取顺序：同目录 jpg（文件名排序第一张）→ 内嵌封面 → 渐变占位（`player.md` §5.3）。

**来源优先级与操作**：

1. **本地同目录 jpg**（P3 统计 193 张）：已有图直接用。注意尺寸——曾出现 1500×1500、>1MB 的大图，老 MP3 设备可能不显示或卡顿（`docs/research/2026-12-28-p4-apply.md` 遗留风险，待真机实测）。
1b. **同专辑复用（按 album 归一化分组，别只看 artist+album）**：同一张专辑里 `artist` 标签不同的曲目（演唱会专辑的嘉宾曲、合作曲）要复用该专辑已核对并写入的封面，否则会因 artist 不同被漏组。例：演唱会专辑《新城主力唱好霆锋弦烧音乐Live》的 容祖儿《怯》、Twins《恋爱在过天 (Live)》《神奇两女侠 (Live)》复用谢霆锋组已写的 iTunes 封面；《释放》的 谢霆锋&蔡卓妍《爱》复用《釋放 (國)》封面（2026-12-31 补写 3 首，复验 54→51）。
2. **Cover Art Archive（MB release-group / release + CAA）**：**每次都对缺图组重新做 MusicBrainz 检索**（不能只查指纹命中的 RG——P3 只查过 `cover_inputs.rg_ids` 的 127 个，把 Avril 三张单曲等整批漏成「无图」）。
   - 找 RG：`musicbrainz.org/ws/2/release-group/?query=releasegroup:"<归一专辑名>" AND artist:"<艺人>"&fmt=json`（专辑名先去 `[] () （）【】` 修饰），要求标题 sim≥1 且艺人 sim≥1。
   - **同名多版用 release 曲目表定夺**：对候选 RG 取 `release?release-group=<rgid>&inc=media+recordings`，逐 release 比对本地曲目名（重合数）。反例：Pink Floyd《Arnold Layne》搜索首条是 2020 同名「Arnold Layne (live)」单曲（错），应选 1967 单曲 `186a9cc6-…`；同法排除 live / remaster / 合辑。
   - **目录号 / 条码是可靠标识**：目录名里的 `[BVCA-29601.Japan]` → MB `release?query=catno:BVCA-29601` 得精确 release（曲目、时长与本地文件对上）再取图。
   - 取图：`https://coverartarchive.org/release-group/<mbid>/front-500`（或 `/release/<mbid>/front-500`）。`front-500` 会 302 到 archive.org 节点，偶发 502 / 超时，重试一次即可。
   - **404 = 该 release-group 无正面图**，转下一步。
   - **MusicBrainz 限流**：每秒 1 次仍会间歇 `HTTP 503 Service Temporarily Unavailable`；**503 不是「无匹配」**——降速（≥2s 间隔）+ 退避重试，失败的单独标 `mb_error`，不能并入无匹配统计（探针曾把 25 组 503 当无匹配）。
   - **MB 的 503 可能是「全局忙」而非本机配额**：响应头 `x-ratelimit-zone: global` / `Retry-After: 2`、正文 `The MusicBrainz web server is currently busy.`。按 `Retry-After` 退避（≥2.5s，重试 6 次）比固定 5/10/15s 快得多；仍失败标 `mb_error` 留待重跑（P6 S2，2026-12-31）。
   - **MB 检索不做简繁转换、RG 题名可能是英文或署 Various Artists**：本地「LIVE暴风现场」（简中）在 MB 是 `Power Station and Speed (LIVE)`（英文题名，artist 動力火車，RG `a8ba25f8`）；`artist:"谢霆锋&蔡卓妍"` 这类合作串要拆开查；《魔霆痴狂》在 MB 署 Various Artists（RG `3a818930`，CAA 404）。查不到时先试繁体变体 / 拆艺人 / 只按 `releasegroup` 查再按 credit 过滤，**不要据此断言 MB 无此专辑**（P6 S2）。
   - **标题要求归一后完全相等（sim≥1）会漏掉 MB 题名带多/少修饰的 RG**：本地 album 标签常有笼统后缀或不全（`无形的他全精选` → MB RG `f4fd3f91`「無形的他 Invisible」；`Leave Out All the Rest disc2` → MB RG `688a6e98` 单曲；`FIFA 11` → RG `b837a8f2`「FIFA 11 Soundtrack」）。查 MB 时同时用**去后缀词（全精选 / 精选集 / 精选 / 国语专辑 / disc2…）+ 繁体**，标题接受「sim≥1 或归一后互相包含」，艺人接受互相包含并单独标出 Various Artists（P6 S2 复核，2026-12-31）。
   - **MB/CAA 曲目时长可与本地精确对上作强证据**：如《無形的他》t8 298.7 / t9 263.3 vs 本地 298.73 / 263.09（Δ≤0.2s）；LP 单曲 JP 版 WPCR-13283 t2 live Detroit 208.2s = 本地 208.23s。反过来，**时长差 >3s 就是不合入的门槛**（《Magic Ballads》2.18 The Rose / Westlife MB 236.8s vs 本地 219.16s Δ17.6s，说明合辑收的是另一版本 → 留空）。
   - **CAA front-500 可能是实物翻拍图**（带塑封反光 / 促销条 / 边缘）：同设计可作「与 iTunes 图同图」的独立确认，但写入优先用 iTunes 600px 干净数字图（例：《無形的他》CAA `f4fd3f91` 449×500 翻拍 vs iTunes 545067545 600×600）。
   - **非官方拼盘 / 游戏原声合辑：MB 有条目 ≠ 能当专辑封面**：`FIFA 11 Soundtrack`（RG `b837a8f2`）是游戏曲目清单拼的合辑（RYM 标 Bootleg/Unauthorized，iTunes/Deezer 均无此专辑），CAA 图只是 EA SPORTS FIFA 11 游戏盒封面 → 不写入（P6 S2 复核）。
3. **iTunes Search API**：`entity=album`，term = 主艺人 + 归一专辑名（去掉 `[] () （）【】` 修饰）。注意：
   - 带 `country=cn` **返回空**；国家依次试 **US → TW → HK**。繁体中文专辑名（《愛如少年》《在別處》《釋放》《零距離》）只有台湾区有，用简体名搜不到——必须试 TW 区。
   - 匹配要求**专辑与艺人都匹配**（复用 P3 的 `sim`：zhconv 繁转简 + 小写 + 去标点）。
   - `artworkUrl100` 把 `100x100bb` 换成 `600x600bb` 得 600px。
   - 结果属**低置信候选**，必须人工在并排预览页勾选确认，不自动写入（P3 共 33 首 / P5 T2）。
   - **不要用按歌名搜到的结果当候选**：歌名命中常落在别的专辑上——`Complicated (The Matrix Mix)` 按歌名在 iTunes 只命中 `Let Go`、`Greatest Hits`、`12" Masters - The Essential Mixes`（不是 2002 单曲封面）。单曲标签的曲目不能拿专辑图凑；歌名搜索只作线索。
   - **数字再版的封面可能是 CD 碟面图，不是封套正面**：如《红星一号》iTunes `1760540978` 的 600px 图是红五星碟面（"中國紅星系列"），实物封套正面是黄底「紅星壹號」——不能当 front cover 写，宁可留空（P6 S1，2026-12-30）。
   - **term 里带 `&` 的艺人串会 0 命中**：`谢霆锋&蔡卓妍 释放` 搜不到，拆成 `谢霆锋 释放` 才命中 `釋放 (國)`（P6 S2）。
   - **专辑名带笼统后缀时搜不到**：`无形的他全精选` 按原串 0 命中，去掉「全精选/精选/国语专辑/ disc2」等后缀得「无形的他」后命中 `無形的他 (國)`，须用曲目表重合（2/2）确认；本地 album 标签不改（P6 S2）。
4. **Deezer**（CAA 无图且 iTunes 无匹配后的再查；P5 对 89 首「无图」再查一轮拿到 10 首 / 5 组）：
   - 先 `artist:"<艺人>" album:"<专辑>"` 检索，无结果再 plain 标题检索。
   - **plain 模式不校验艺人，会错配**：曾把 Avril Lavigne《I'm With You》错配到 Red Hot Chili Peppers《I'm with You》。第 2 轮起要求**标题精确 + 艺人相似**，专辑名先去 `[] () （）【】` 修饰归一重查。
   - 本机出口 IP 下 Deezer 艺人名会本地化成日文（如 ピンク・フロイド），匹配以「专辑标题 + 搜索排位」为主。
   - 中文专辑名需**人工映射并显式标注**，如《创：战纪 电影原声带》→ `TRON: Legacy`、《月之背影》→ `The Dark Side of the Moon`，不算自动匹配。
   - Deezer 只有专辑版、没有单曲版时，单曲候选不要拿专辑图凑（Avril 三首单曲判无）。
5. **无图**：留空，不硬凑。**注意旧结论已被推翻**：原记「P5 确认无图可找 89 首」是只按 album 标签搜 iTunes/Deezer 的结果；对这些组补做 MusicBrainz release-group 搜索 + CAA（2026-12-29）又找回 13 组 / 21 首（Avril 三单、Pink Floyd 四张 60 年代单曲、Westlife/BSB/LP/许巍），另有 25 组当时撞 MB 503 仍未定。真正无源（MB 无匹配 / CAA 404 / 非正式合集）才留空。

**写入前核对**：候选封面先做独立核对（Deezer 封面逐像素比对 / Web 图目视 / MB release 曲目表重合 / 目录号对上 / MB 曲目时长与本地 Δ≤0.2s 精确吻合，结果落 review 页），用户确认后才写（P5 §9–§13 口径）。Web 图片参考（百度百科 / 搜狐 / B站 / 虎扑 / 酷我等，以及碟面实拍 / 拍卖实物照）**只用于核对、不作写入来源**；核对依据写进 review 记录。多源同图时：CAA 翻拍 + iTunes 数字图 + 网页实物照各自独立，均可写进核对依据，写入图选最干净的（一般 iTunes 600px）。

**写入格式**：FLAC 嵌入 `PICTURE` block，MP3 写 `APIC`（Front Cover）；先用小样本验证 exiftool 写法与音频流不变。

**原则**：缺图宁可留空、播放器优雅降级，也绝不把未确认或错误的封面写死进文件（`AGENTS.md`）。

## 5. 缺歌词

**当前策略（2027-01-01 起，方案 A 已落地）**：**用 LRCLIB 联网补空缺**——只补没有同名 `.lrc` 的曲目；已有 174 个 `.lrc` 一律不动。方案与依据见 `docs/plans/2027-01-01-lyrics-backfill.md`、`docs/research/2026-12-31-lyrics-sources-research.md`。

> 沿革：2026-12-27 首轮 `initial-decisions.md` 写的「本轮不联网补……另议」只是暂缓项，后被 P5 / P6 沿用成「不做」；2026-12-31 启动调研 + 全库探测，2027-01-01 用户批准方案 A 并完成写入。

**已确认口径（2026-12-31 / 2027-01-01，用户）**：

- 只走 **LRCLIB**（维持 `AGENTS.md`「不使用非官方华语音乐接口」；Musixmatch / Genius / Apple Music / lrcmux / Lyricify 均不采用）。
- 中文歌词写入前**转简体**（沿用 D5 繁转简口径）；只转歌词正文，时间标签原样。
- 只接受**带时间轴**的 `.lrc`；纯文本不算命中、不写入。
- 只新建、绝不覆盖；不动音频、标签、文件名、目录。

**人工补歌词的约定**（播放器读取口径，`player.md` §5.5、`docs/devices.md` §3）：

- 文件与音频**同名同目录**：如 `周杰伦-简单爱.flac` ↔ `周杰伦-简单爱.lrc`。
- 编码探测顺序：BOM → 严格 UTF-8 → GB18030（覆盖 GBK）；**建议写 UTF-8（无 BOM）**。实测周杰伦 162 首为 GBK、Cooper PlayList 为 UTF-8。
- 解析：`[mm:ss.xx]` / `[mm:ss.xxx]` 行时间；一行多时间标签拆成多行；`[ti:]` `[ar:]` 等元信息标签忽略；无时间轴纯文本会显示但标「无时间轴」。
- 歌词不是标签字段，不写进音频文件。
- 设备兼容：M1 Plus 与 MusicPlayer.app 都读同名 `.lrc`；M1 Plus 实测 UTF-8 无 BOM / 带 BOM / GBK 均可（2027-01-01，`docs/devices.md` §7），不读内嵌歌词。

**歌词来源：LRCLIB（已采纳，2027-01-01）**。调研与证据见 `docs/research/2026-12-31-lyrics-sources-research.md`；入口、方法与结果：

- 入口：`https://lrclib.net/api`（免 key；带可识别 `User-Agent`、遵守 `Retry-After`；只按探测快照 `id` 调 `GET /api/get/{id}`，不重新搜索、不换候选）。
- 流程（脚本 `out/lyrics-apply/lyrics_apply.py`，gitignored；子命令 `fetch` / `report` / `apply` / `verify` / `rollback`）：
  1. `fetch`：取 `syncedLyrics` → 校验（id / 标题 / 艺人 / 专辑 / 时长差 ≤1s / 非纯音乐）→ 正文 `zhconv` 繁转简 → 校验（≥1 行有效时间戳、最晚时间戳 ≤ 本地时长 +5s、无控制字符、无行内逐字标签）→ 本地 `staged.jsonl`（不写 U 盘；断点续跑）。
  2. `report`：`out/lyrics-apply/report.html`（汇总 / 按歌手 / 繁简「原→简」对照 / 随机 20 首 / 异常与排除清单 / 全量明细；本地看，歌词不入 git）。
  3. `apply`：只写 `fetch` ok 的条目 → 同名 `.lrc`（**UTF-8 无 BOM + CRLF**；只新建，临时文件 → fsync → 原子改名，目标已存在就跳过）→ `manifest.json` + 写前快照 `manifest-before.json`。
  4. `verify`：sha256 / UTF-8 / 解析 / 音频 size+mtime / 旧 `.lrc` sha256 / 无清单外 `.lrc`。
  5. `rollback [--dry-run]`：按 manifest 删，只删 sha256 仍等于 manifest 的记录。
- 探测结果（`out/lyrics-probe/probe_lrclib.py`，2027-01-01）：已查 1270 首中严格可写候选 **923 首（72.7%）**——英文 89.9%、中文仅 20.1%；其余 plain 50 / instrumental 40 / unsure 14 / none 242 / no_tags 1 / 门控未过 1。明细见调研文档 §6。
- 实际写入（2027-01-01）：`fetch` ok **917**（L1 889 / L2 28；繁转简 44 首 1260 行）、`ts_overrun` 6 首不写（`out/lyrics-apply/fetch_failures.txt`，交人工）；`apply` 917/917 成功（14 秒）→ `verify` 0 失败；磁盘 `.lrc` 174 → 1091，音频与旧 `.lrc` 未变；app 重扫后缺歌词 **1272 → 355**（3 首沉浸页抽检通过）；`rollback --dry-run` 可列 917 首。
- 剩余 355 首缺歌词构成：none 242 + plain 50 + instrumental 40（本不需词）+ unsure 14 + ts_overrun 6 + no_tags 1 + 门控未过 1 + `__test__` 1。
- 已知限制：中文覆盖低（要提高只能人工补，或改 `AGENTS.md` 约束另议）；不写逐字歌词（播放器只解析行级）；不翻译；不校正时间轴。
- 已评估不采用：Musixmatch（收费、免费层截断、API 条款限非商业）；Genius（官方 API 不提供歌词正文）；Apple Music（需订阅 / MusicKit）；Spotify、YouTube（流媒体歌词为授权内容，无开放歌词来源可用）；lrcmux / Lyricify 等聚合或依赖非官方华语平台接口（酷狗、网易云、QQ 音乐等，触碰 `AGENTS.md` 硬约束）。

评估新来源时须满足：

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
