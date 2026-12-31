# 2026-12-31 Phase 7 计划：流派补齐（927 首缺）+ 既有错值清洗（131 首）+ 写法规范（388 首）

> 状态：**进行中 · 写盘完成，27 首 FLAC 音频受损暂缓修复**（2026-12-31 12:00 立档；15:04 全量预览 282/282 组完成；P7-4 写盘 18:38–20:47:50 跑完，**标签 1065/1065 全部写入成功**，但 C 阶段 PCM 校验 **27 首失败**（FLAC 尾端受损，详见 §11 与 [`docs/research/2026-12-31-p7-apply-damage.md`](../research/2026-12-31-p7-apply-damage.md)）；用户 2026-12-31 20:58 决定**暂不修复、暂不回滚**，待有原始文件时再补；P7-5 重扫待补完后进行）。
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
| P7-1 | 只读映射预览：`out/p7/genre_preview.py`（282 组 = 缺流派 278 键 + 清洗重判 4 个纯清洗键；927 缺 + 131 清洗 + 388 静态，带断言、断点续跑） | ✅ 2026-12-31 15:04 完成：282/282 组，errors=0，耗时 10492s（2h55m） |
| P7-2 | 预览结果汇总：每组落到哪个粗类 / source / 置信度 / UNMAPPED 清单；`preview.json` | ✅ 2026-12-31：[`docs/research/2026-12-31-p7-preview-summary.md`](../research/2026-12-31-p7-preview-summary.md)（high 125 组 697 首、medium 50 组 139 首、low 87 组 193 首、未映射 20 组 29 首） |
| P7-3 | 用户确认写入计划（哪些 high 自动写、medium 是否抽查、low 是否留空、`__test__` 是否跳过） | ✅ 2026-12-31 用户确认：high 全写；medium 全写并修正 3 处（`What Makes a Man` 跳过留空、`We've Got It Goin' On`→Pop、`Apples and Oranges`→Rock）；low 193 首全写；原声 7 首人工定 `Soundtrack`；`__test__` 跳过 → 计划 **1065 文件**（fill 903 + cleanup 131 + static 31），跳过 24 首；见 §10 |
| P7-4 | 写盘：`out/p7/genre_apply.py`（快照 → 备份 → 写 Vorbis `GENRE` / ID3 `TCON` → 回读 + PCM / STREAMINFO 校验 → 可回滚） | ⚠️ 2026-12-31 20:47:50 跑完：B 1065/1065 ok（fill 903 / cleanup 131 / static 31；FLAC 823 / MP3 242）；C PCM **27 失败**（3 类：尾端截断 19、末帧损坏 7、中段缺帧 1），1038 通过；27 首均为 `in_place` 分支 FLAC；另 7 个大小回缩但 PCM 完整。用户决定暂不修复，见 §11 |
| P7-5 | 用户重扫播放器复核：缺流派 927 → 预期值（待预览后填）；错值 131 首改正 | ⏳ 待 P7-4 遗留 27 首补齐后再重扫（标签已全部写入，重扫应显示流派补齐；27 首中《练习》可能因坏帧被播放器报错） |

## 8. 验收口径

- 缺流派：预览命中率（high + medium）与留空清单；写后缺流派数下降量与预览一致。
- 清洗：131 首错值全部改正；388 首静态规范中 31 首写法变更、357 首值不变；写后 exiftool 回读仅 `GENRE` / `TCON` 变化，音频流前后一致。
- 不改文件名、不动目录结构、不改其他标签字段。

## 9. 决策记录

- 2026-12-31：用户确认词表用 24 词草案（单值英文粗类）；确认「先跑只读映射预览再定」；确认「需要清洗」旧错值；询问 FLAC 测试必要性 → 查证已实证，免测。
- 2026-12-31：流派不采用 Deezer（日文化）；MB 只作回退（覆盖低、限速）；iTunes 为主源但必须整专匹配（文本 top1 会错配，如范特西→依然范特西）。
- 2026-12-31：`Pop\Rock`（反斜杠）等 31 首写法统一归入静态规范；`A Cappella` 6 首（Westlife《Gravity》）与 `Blues` / `Other` / `2013` 一并列重判组（数据源可给更准的粗类）。
- 2026-12-31（P7-3）：用户确认写入范围：high 全写、medium 全写但 `Westlife《What Makes a Man》` 留空 / `Backstreet Boys《We've Got It Goin' On》`→`Pop` / `Pink Floyd《Apples and Oranges》`→`Rock`、low 193 首全写、原声 7 首（Daft Punk TRON 5 + Owl City The Croods 2）人工定 `Soundtrack`、`__test__` 1 首跳过。
- 2026-12-31（P7-4）：写盘方式定稿 —— FLAC 改 Vorbis `GENRE`（padding 够原地写，否则顺序重写+原子替换）；MP3 重建 ID3v2 `TCON` 后拼回 v2 之后全部字节（ID3v1/APEv2/音频不动；原 v2.4 的 3 个文件保持 v2.4，其余 v2.3+UTF-16）；9 个带 ID3v2 前缀的 FLAC 前缀原样保留，其中 3 个前缀有 `TCON` 的静态规范文件同步前缀 `TCON`；备份只存标签区原始字节（音频区重写时逐字节拷贝并事后 ffmpeg PCM 校验），可精确回滚。
- 2026-12-31（P7-4 执行后，20:58）：确认 27 首 FLAC 写盘后音频尾损（19 尾端截断 + 7 末帧损坏 + 1《练习》中段缺帧），标签 1065/1065 正确；用户决定**暂不修复、暂不回滚、暂不重拷**，保持现状并记录在案；有原始文件后再补这 27 首。`_keep_padding` 缺陷与“音频校验滞后到批末”记入 `docs/toolchain.md`。

## 10. P7-3 写入范围与 P7-4 执行说明（2026-12-31）

**写入计划（`out/p7/apply/apply_plan.json`，1065 个文件）**

| 类别 | 文件/首数 | 说明 |
|---|---|---|
| fill（补缺流派） | 903 | 缺流派 927 − `__test__` 1 − 未映射 22 − `What Makes a Man` 跳过 1 |
| cleanup（错值覆盖） | 131 | 15 组全部（含人工 Soundtrack 的 The Croods 1 首） |
| static（写法规范） | 31 | `Pop\Rock`→`Pop/Rock` 20 等 |
| **合计** | **1065** | FLAC 823 + MP3 242 |
| 跳过 | 24 | 未映射（非原声）22 + `__test__` 1 + `What Makes a Man` 1 |

- 写入后预期：缺流派 927 → 24；错值 131 → 0；不规范写法 31 → 0；`keepPaths` 8 首与其余 357 首规范值不动。
- 预览口径拆分：high 696 首（697 减 `__test__` 1）、medium 138 首（139 减 `What Makes a Man` 1，含 2 首人工改判）、low 193 首、人工 Soundtrack 7 首、静态 31 首 → 合计 1065。

**执行命令（用户终端，输出落盘 `out/p7/apply/apply.log`，可断点续跑）**

```bash
cd /Users/chenyang/source/music && python3 out/p7/genre_apply.py --apply >> out/p7/apply/apply.log 2>&1; tail -5 out/p7/apply/apply.log
```

- 预计耗时 1–1.5 小时（824 个 FLAC 中约 80% 无 padding 需整文件顺序重写 26GB + 242 个 MP3 + 全量 ffmpeg PCM 校验），期间不要拔 U 盘。
- 中断后重跑同一命令即可（已完成文件记在 `apply_results.jsonl` 会跳过；写到一半遗留的 `.p7tmp` 会被清掉重写）。
- 回滚：`python3 out/p7/genre_apply.py --rollback >> out/p7/apply/apply.log 2>&1; tail -3 out/p7/apply/apply.log`（按 `backup/*.meta` 恢复标签区原始字节，已本地测试 13/13 逐字节还原；回滚后会清掉旧的 results/report）。
- 仅重跑校验：`python3 out/p7/genre_apply.py --verify >> out/p7/apply/apply.log 2>&1; tail -3 out/p7/apply/apply.log`。
- 写后需用户重扫 MusicPlayer 索引（P7-5）核对：缺流派、错值、`Pop\Rock` 等。

**已知保留项（不在本次写入范围，写后记入 followups）**

- MP3 的 ID3v1 流派字节与 APEv2 `Genre` 原样保留（如 Owl City《Ocean Eyes》MP3 的 ID3v1/APE 仍为 `Blues`）；MusicPlayer / 本库设备读 ID3v2 `TCON`。
- `Cooper PlayList/Owl City - Fireflies.mp3` 的 `TXXX:Genre`（`Electronic/Electropop/Synth-Pop/Pop`）原样保留，只新增/写 `TCON=Electronic`。
- `Daft Punk/2010 - TRON...` 等 9 个带 ID3v2 前缀的 FLAC：前缀里没有 `TCON` 的 6 个前缀完全未动；3 个静态规范文件的前缀 `TCON` 已同步为规范值。

## 11. P7-4 写盘结果与 27 首受损（2026-12-31）

**结果**：`=== apply done: ok=1065/1065 write_fail=0 pcm_bad=27 ===`（20:47:50，总耗时 2h10m）。标签侧全部成功；音频侧 27 首 FLAC 受损，1038 首通过；另有 26 个文件大小比写后记录回缩 2–21 字节（其中 7 个 PCM 完整无影响）。

| 受损分级 | 首数 | 情况 | 影响 |
|---|---|---|---|
| 尾端截断 | 19 | 前面 99.9% 逐采样一致，只缺最后 0.01–0.10s，无中间缺口 | 基本不可感知 |
| 末帧损坏 | 7（周杰伦《最伟大的作品》整专） | 全采样解码，末帧约 0.08s 数据不一致；Apple 原生解码可完整解出 | 结尾可能有轻微异常 |
| 中段缺帧 | 1（孙燕姿《练习》） | 3:59 处坏帧，严格解码停此（少 18.8s），宽容解码跳 0.09s 帧；`afconvert` 报 `bada` | **唯一可感知损失** |

- 27 首全部为 `fill`（`（空）→ Pop` 24、`→ Metal` 1、`→ Rock` 1），流派标签已写对；**不要回滚标签**（回滚只能还原标签，救不回音频）。
- 明细清单、核查方法、原因分析与后续见 [`docs/research/2026-12-31-p7-apply-damage.md`](../research/2026-12-31-p7-apply-damage.md)（原始数据 `out/p7/apply/PCM_BAD.txt`、`apply_results.jsonl`、`verify_results.jsonl`，均 gitignored）。
- 原因（事实）：27 个受损文件全部走了 `in_place` 分支；该分支 `_keep_padding` 未扣掉新增字段长度，814 个 `in_place` FLAC 里 679 个实际增长了 2–21 字节，mutagen 仍走 `insert_bytes` 搬移整段音频（脚本原以为不搬）；`rewrite_prefix` 9 个与 `mp3_splice` 242 个零失败。系统日志未见 I/O 报错。
- **决策（用户 2026-12-31 20:58）**：暂不修复、暂不回滚，U 盘保持现状；27 首清单留在案，日后有原始文件时只重拷这 27 首并补流派（均为 fill，写前需确认无流派）。
- **教训（写入 toolchain）**：U 盘 FLAC 批量写标签不要走会移动音频的“原地插入”（或用 padding 计算真正保持 metadata 区大小），优先临时文件 + `fsync` + `os.replace`；且必须每个文件写完立即做 PCM 校验，不能批末统一验。
