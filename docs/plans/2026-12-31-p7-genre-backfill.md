# 2026-12-31 Phase 7 计划：流派补齐（927 首缺）+ 既有错值清洗（131 首）+ 写法规范（388 首）

> 状态：**进行中**（2026-12-31 12:00 立档；用户已定口径 = 24 词表、单值英文粗类；已确认「需要清洗」；**只读映射预览脚本 `out/p7/genre_preview.py` 已就绪并冒烟通过，待跑全量预览 → 用户确认写入计划 → 写盘**）。
> 前置调研：[`docs/research/2026-12-31-genre-sources-probe.md`](../research/2026-12-31-genre-sources-probe.md)（15 张样本专辑实测）、[`docs/research/2026-12-31-genre-standards-research.md`](../research/2026-12-31-genre-standards-research.md)（ID3 / DDEX / Apple / MusicBrainz / Spotify 规范）
> 数据快照：播放器索引缓存 `~/Library/Caches/MusicPlayer/index-3098cc9f44b3ef3b.json`（1,446 首，2026-12-30 23:47 重扫后；S2 写盘 4 首封面未重扫，流派字段不受影响）
> 上一阶段：[`2026-12-30-p6-remaining-fixes.md`](./2026-12-30-p6-remaining-fixes.md)（S1/S2 已写盘，S3–S5 待办；本阶段独立立项，不动 P6 硬缺陷口径）

## 1. 一句话

缺流派 927 首（64%）＋ 既有流派 519 首里 **131 首是明显错值**（年份 `2013`、Owl City 75 首 `Blues`、南拳妈妈 `Blues/Other`、Westlife `A Cappella`）＋ **31 首写法不规范**（`Pop\Rock` 等）。
按用户 2026-12-31 确认的口径：**每首写 1 个英文粗类，取自 24 词表**；数据源顺序 iTunes（整专匹配）→ MusicBrainz release-group → MusicBrainz artist → 留空。先跑只读映射预览（每张专辑落到哪个粗类、多少映射不上），确认后再写。

## 2. 现状（2026-12-31 只读统计，n=1,446）

| 项 | 首数 | 说明 |
|---|---|---|
| 缺流派 | 927 | 278 张专辑 / 15 个目录（周杰伦 163、Westlife 127、Pink Floyd 101、孙燕姿 95、BSB 83、Owl City 78、许巍 64、谢霆锋 50、Linkin Park 49、南拳妈妈 46、Daft Punk 29、Avril 19、动力火车 15、Cooper PlayList 7、`__test__` 1）；格式 FLAC 796 / MP3 131 |
| 既有流派 | 519 | FLAC 404 / MP3 115（**播放器已读出 FLAC 流派**，见 §6） |
| ├ 明显错值（重判） | **131** | 15 组：Owl City 75 首 `Blues`（11 张专辑）、南拳妈妈 34 首 `Blues 13 + Other 21`（2 张）、Avril《Avril Lavigne》16 首 `2013`、Westlife《Gravity》6 首 `A Cappella` |
| ├ 写法不规范（静态规范） | **31** | `Pop\Rock` 20→`Pop/Rock`、`Alt. Rock` 2→`Alternative`、`Top 40` 2→`Pop`、`青少年流行音乐` 1→`Pop`、`Electropop/Pop` 1→`Electronic`、`Soundtrack/Pop/Dance-pop` 1→`Soundtrack`、`Disco/Funk/Dance/Electronic` 2→`Funk`、`Progressive Rock` 1→`Rock`、`Alternative & Indie` 1→`Alternative` |
| └ 已在表内且规范（不动） | 357 | `Pop/Rock` 305、`Pop` 26、`Rock` 14、`Alternative` 9、`Funk` 2、`Electronic` 1 |

- 既有流派完整取值分布 20 种（`Pop/Rock` 305、`Blues` 88、`Pop` 26、`Other` 21、`Pop\Rock` 20、`2013` 16、`Rock` 14、`Alternative` 9、`A Cappella` 6、`Top 40` 2、`Funk` 2、`Alt. Rock` 2、`青少年流行音乐` 1、`Disco/Funk/Dance/Electronic` 1、`Disco/Funk/Dance/Pop/Electronic` 1、`Electropop/Pop` 1、`Electronic` 1、`Soundtrack/Pop/Dance-pop` 1、`Progressive Rock` 1、`Alternative & Indie` 1）。
- 11 个「缺流派 + 错值」同键组（如 `Avril Lavigne / Avril Lavigne` 13 首缺流派 + 16 首 `2013`、`Owl City / Ocean Eyes` 等）：同键一次解析，缺流派曲目补值、错值曲目覆盖。
- `__test__/周杰伦 – 爱在西元前.flac` 1 首在缺流派 927 内（测试目录副本，写盘时单独决定是否跳过）。

## 3. 口径（用户 2026-12-31 确认，采纳行业调研建议）

- **每首 1 个英文粗类**，单一值、纯文本；不写多值（ID3v2.3 不支持；iTunes 对 UTF-8 多值会拼成 `RockElectronicGoth`）、不写中文、不写 ID3v1 `(编号)`。
- **24 词表**：`Pop`、`Pop/Rock`、`Rock`、`Alternative`、`Hard Rock`、`Metal`、`Punk`、`Electronic`、`Funk`、`R&B/Soul`、`Hip-Hop/Rap`、`Jazz`、`Blues`、`Country`、`Folk`、`Classical`、`Soundtrack`、`Reggae`、`Latin`、`World`、`Easy Listening`、`Vocal`、`Gospel`、`Comedy`。
- 与既有 519 首的值风格一致（本库既有值就是 Apple 风格英文粗类）。
- 映射：iTunes `primaryGenreName`（TW 区繁体中文先转简）与 MusicBrainz 细流派（`mandopop`/`nu metal`/`disco`…）都映射进同一张表（映射表在 `out/p7/genre_preview.py` 的 `RAW_MAP`；映射不上的留 `UNMAPPED` 交人工，不猜）。

## 4. 数据源与检索顺序（iTunes 主源 → MB 回退）

| 顺位 | 来源 | 置信度 | 取值 | 门槛 |
|---|---|---|---|---|
| 1 | **iTunes Search API** `primaryGenreName` | high | 整专一个粗标签（`華語流行樂`、`流行樂`、`硬搖滾`、`電子音樂`、`原聲帶`…） | `search?entity=album`（TW 先、US 后；term=主艺人+专辑名，去括号变体）→ 候选（专辑名或艺人 sim≥1）按 album sim 降序 → `lookup?id=&entity=song` 拉曲目表 → **整专匹配**：曲目标题归一相同/包含 + 时长 Δ≤3s 的配对数 ≥ 0.8×min(本地组曲目数, 候选曲目数)（本地组可能混同专辑多版本）；单曲组（本地 1 首）另要求专辑名 sim≥1 或候选 ≤6 首 |
| 2 | **MusicBrainz release-group genres** | medium | 细流派多值，取 count 最高且能映射进 24 词表的 | `releasegroup:"<专辑>" AND artist:"<艺人>"`（原 + 繁体变体，sim≥1）→ `release-group/<id>?inc=genres` |
| 3 | **MusicBrainz artist genres** | low | 艺人整体风格 | `artist/?query=<艺人>` → `artist/<id>?inc=genres` |
| 4 | 无 | — | 留空 | — |

- 参考实测（15 张样本）：iTunes 13/15、MB RG 5/15、MB artist 抽查 7/7、Deezer 7/15（日文化，不采用）。
- 写入口径：high 可自动写（预览后用户确认批次）；medium 进报告抽查后可写；low 只作建议、不自动写（除非用户逐条确认）。
- 沿用 runbook §3 的 MB 限速 / 503 退避、繁转简、不改目录 / 文件名。

## 5. 清洗方案（用户 2026-12-31 确认「需要清洗」）

> 与 AGENTS.md「只补空缺、不覆盖」的例外：用户明确批准清洗既有错值；写入前仍做全量快照 + 备份 + 写后 PCM / STREAMINFO 校验，可回滚。

**A. 重判 131 首（15 组，错值覆盖）**：走 §4 同一取源逻辑，新值覆盖旧值。

| 组 | 首数 | 旧值 | 预期新值（待预览确认） |
|---|---|---|---|
| Owl City 11 张专辑 | 75 | `Blues` | iTunes `電子音樂` → `Electronic`（《The Croods》原声应为 `Soundtrack`） |
| 南拳妈妈《优の良曲 南搞小孩》《决斗巴哈》 | 34 | `Blues` 13 + `Other` 21 | iTunes `華語流行樂` → `Pop` |
| Avril Lavigne《Avril Lavigne》 | 16 | `2013`（年份误填） | iTunes 无此专辑结果 → MB RG `rock` → `Rock`（medium；待预览） |
| Westlife《Gravity》 | 6 | `A Cappella` | iTunes `流行樂` → `Pop` |

**B. 静态规范 388 首**：按 `STATIC_MAP` 统一写法（31 首变更、357 首不动，见 §2），不联网、不改语义。

**C. 不动**：357 首已规范值；歌词 1,272 首（既定不做）；缺封面 / 年份 / 曲序等仍归 P6。

## 6. 为什么不需要做 FLAC 流派读取隔离测试（2026-12-31 查证）

原本担心 927 首缺流派里 796 首是 FLAC，而 `docs/devices.md` 只测过 MP3 的 `TCON`。查证后**不需要**新测试：

1. **缓存实证**：已有流派的 519 首里 **404 首是 FLAC**（115 首 MP3），流派值都被 MusicPlayer.app 读出 → FLAC 流派读取早已在真实数据上生效。
2. **源码实证**：`player/Sources/PlayerCore/FlacMetadataReader.swift:161` 读 Vorbis Comment 的 `GENRE`；同文件 `:175` 若 Vorbis 没有则取前置 ID3 的 `prefix.genre`；`ID3Reader.swift:103` 读 `TCON`。
3. **双标签特例也通过**：`Linkin Park/Linkin Park - Leave out All the Rest (Live).flac` 的 Genre 只在 `ID3v2_3:Genre=Alternative`（Vorbis 无 Genre），缓存读出 `genre=Alternative` → 前置 ID3 fallback 生效。
4. 面板数字来自 MusicPlayer.app 的索引缓存（`index-3098cc9f44b3ef3b.json`），不是随身听。**随身听（Shanling M1 Plus）是否显示流派仍未测**，本阶段不涉及（若日后要在随身听上按流派浏览，另按 `devices.md` §6 测）。

→ 已把上述证据补进 `docs/devices.md` §3 流派行。

## 7. 执行步骤

| 步 | 内容 | 状态 |
|---|---|---|
| P7-1 | 只读映射预览：`out/p7/genre_preview.py`（282 组 = 缺流派 278 键 + 清洗重判 4 个纯清洗键；927 缺 + 131 清洗 + 388 静态，带断言、断点续跑） | 脚本就绪 + 冒烟 3 组通过（2026-12-31）；**待跑全量**（约 15–40 分钟，交用户终端执行） |
| P7-2 | 预览结果汇总：每组落到哪个粗类 / source / 置信度 / UNMAPPED 清单；`preview.json` | 待 P7-1 |
| P7-3 | 用户确认写入计划（哪些 high 自动写、medium 是否抽查、low 是否留空、`__test__` 是否跳过） | 待 P7-2 |
| P7-4 | 写盘：`out/p7/genre_apply.py`（快照 → 备份 → 写 Vorbis `GENRE` / ID3 `TCON` → 回读 + PCM / STREAMINFO 校验 → 可回滚） | 待 P7-3 |
| P7-5 | 用户重扫播放器复核：缺流派 927 → 预期值（待预览后填）；错值 131 首改正 | 待 P7-4 |

## 8. 验收口径

- 缺流派：预览命中率（high + medium）与留空清单；写后缺流派数下降量与预览一致。
- 清洗：131 首错值全部改正；388 首静态规范中 31 首写法变更、357 首值不变；写后 exiftool 回读仅 `GENRE` / `TCON` 变化，音频流前后一致。
- 不改文件名、不动目录结构、不改其他标签字段。

## 9. 决策记录

- 2026-12-31：用户确认词表用 24 词草案（单值英文粗类）；确认「先跑只读映射预览再定」；确认「需要清洗」旧错值；询问 FLAC 测试必要性 → 查证已实证，免测。
- 2026-12-31：流派不采用 Deezer（日文化）；MB 只作回退（覆盖低、限速）；iTunes 为主源但必须整专匹配（文本 top1 会错配，如范特西→依然范特西）。
- 2026-12-31：`Pop\Rock`（反斜杠）等 31 首写法统一归入静态规范；`A Cappella` 6 首（Westlife《Gravity》）与 `Blues` / `Other` / `2013` 一并列重判组（数据源可给更准的粗类）。
