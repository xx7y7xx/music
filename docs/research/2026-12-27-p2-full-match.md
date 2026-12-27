# Phase 2 全量匹配结果（2026-12-27）

## 口径修正（重要）

初次 `find` 生成的清单只有 1405 个音频，后续用 Python `os.walk` 对照发现**实际有 1446 个 FLAC/MP3（1200 FLAC + 246 MP3），另 1 个整轨 APE**。`find` 漏掉了 41 个文件（约 3%：周杰伦 13、孙燕姿 9、南拳妈妈 6、谢霆锋 6、许巍 4、动力火车 2、Cooper 1、另有 2 首《范特西》），前后两轮 `find` 结果一致地漏，原因未定位。**权威清单以 `os.walk` 为准**；此前 P1/初步扫描里的 1405 等数字已作废。

- 41 首漏网文件已补做标签快照、指纹、AcoustID 查询并并入全量结果。
- 基线（1446 首）：歌名 1294、歌手 1282、专辑 1244、年份 543、曲序 776、有效流派 520、内嵌封面 261；六项齐全 404（28%）、七项齐全 35；完全无标签 152。

## 全量流程数据

| 步骤 | 结果 |
|---|---|
| fpcalc 指纹 | 1446/1446 有指纹（`周杰伦-Intro.flac` 退出码 3 但产出了 29.8s 指纹；`梁静茹-丝路.ape` 整轨未处理） |
| AcoustID 查询 | 1446/1446，0 错误；3 首无任何结果；6 并发 @≤3 req/s（实测 ~1.5/s，约 10 分钟） |
| 候选过滤 | score ≥ 0.80 且 \|Δ时长\| ≤ 12s（MusicBrainz 时长常与本地差 3–10s，放宽带回 46 首） |

## 匹配结果

| 状态 | 文件数 | 说明 |
|---|---|---|
| **L2** 整专匹配 | 730 | 所在目录的整专匹配被接受，且该文件在选中 release 上 |
| **L2-dir-nofile** | 1 | 目录被接受但该文件不在选中 release（`Best of Owl City/03. Shooting Star.mp3`） |
| **L1** 单曲候选 | 677 | 未走 L2 的目录（按艺人平铺的 10 个大目录 + 零散小目录），只有录音级候选 |
| **MISS** | 38 | 无可用候选 |

- 命中率（≥1 个候选）：**1408 / 1446 = 97.4%**
- L2 接受目录 71 个（731 首），其中 **clean（整专干净对齐）55 个**；16 个非 clean 均为多碟/特别版目录（Avril 为主），这些目录里的文件**原本就带曲序标签**，不受影响，仅清单备查。
- 未通过 L2 的 10 个多曲目录（677 首 L1 的主要来源）：Westlife 142、Pink Floyd 103、孙燕姿 95、Backstreet Boys 84、许巍 70、Linkin Park 67、谢霆锋 50、Daft Punk 33、动力火车 15、Cooper PlayList 13。
- MISS 38 首：谢霆锋 13、动力火车 10、许巍 10、Cooper 3、Backstreet Boys 1、Pink Floyd 1。原因：35 首 AcoustID 指纹有分（多为 1.0）但没有关联到 MusicBrainz recording（`recordings` 为空，多为 Live/小众/提交时未关联）；3 首完全无结果。

## 「只补空缺」可补的量

| 字段 | 可补 | 来源 |
|---|---|---|
| 歌名 title | 137 | L1（均为无标签 FLAC，文件名解析校验通过） |
| 歌手 artist | 149 | L1 137 + L2 12 |
| 专辑 album | 45 | L2（南拳妈妈 MP3 目录） |
| 年份 year | 393 | L2（取候选 release 的最早年份） |
| 曲序 track | 207 | L2（周杰伦 162 + 南拳妈妈 45） |
| 碟号 disc | 8 | L2（仅多碟目录） |

共涉及 **530 个文件、939 个字段**；曲序/碟号仅在「选中 release 覆盖全目录 + 多碟感知对齐 + track_count == 目录曲目数」时给出（clean）。

## 仍缺（本轮无建议，留空）

| 字段 | 仍缺数量 | 说明 |
|---|---|---|
| 年份 | 510 | 主要来自 10 个平铺目录（473）+ MISS 36 + 1 |
| 曲序 | 463 | 平铺目录 426 + MISS 37 |
| 专辑 | 157 | 平铺目录 143 + MISS 14 |
| 歌名 / 歌手 | 各 15 | 1 首 L1 不符 + 14 首 MISS |
| 流派 genre | 926 | 按既定策略留空（不硬凑） |
| 封面 cover | 1185 | 本轮不处理，待 Phase 3 定方案 |

## 冲突（已有值 ≠ 候选，不覆盖，仅记录）

title 222、album 253、artist 63、year 61、track 53、disc 13。典型原因：本地是混音/单曲版而 MB 指向原版（`Complicated (The Matrix Mix)` vs `Complicated`）、promo CD 的曲序与正式专不同、繁简/标点差异、个别候选为错误录音（如 `I'm With You (Album Version)` 命中 Chicago 的同名录音）。

## 本轮发现与修正

1. **`find` 漏扫 41 个文件**：两轮 `find` 都漏、原因未定位；改用 `os.walk` 重建清单并补全流程。教训：清单生成后要用独立方法核对总数。
2. **不能用过紧的时长差筛候选**：MusicBrainz 时长常差 3–10s，±2.5s 筛掉 73 首（多数 score 仍为 0.93–1.0），放宽到 12s 后恢复。
3. **RG 选择必须用目录名/年份提示**：v1 用“最早年份”打平，把 Avril 的 `Smile (promo CD-r)` 目录选成了 2004 年《Lizzie McGuire Total Party!》原声；加入目录名 token 匹配 + 年份匹配 + type 惩罚后正确选到《Smile》(Single, 2011)。仍留在 L2 的 71 个目录中低 hint（≤0）的只有 1 个（`Let Go (Limited Edition)/CD.2`，是同一专辑的第二碟）。
4. **曲序只在 clean release 给建议**：如 `The Croods` 目录 24 首但 MB release 只有 23 首，clean=False 后不再给第 24 首建议错误的 track 1。
5. **多碟对齐要看 (碟号, 曲序) 二元组**，只看曲序会把两碟的 track 1 当重复。
6. AcoustID `tracks` meta 只返回**匹配到的这一首**在 release 中的 (medium position, track position)，足够取曲序，拿不到整张曲目表。
7. AcoustID `meta` 参数的 `+` 不能被 URL 编码成 `%2B`（否则 `recordings` 为空）。
8. AcoustID 单请求约 4s；6 并发、限速约 3 req/s 内即可跑满。

## 产物（本地，`out/p2/`，不提交）

`tags.json`（1446 标签快照）、`fingerprints.jsonl`、`acoustid.jsonl`、`candidates.json`、`candidates.csv`（逐文件 现有/建议/来源/分数/冲突/候选专辑）、`l2_dirs.tsv`（71 个 L2 目录的选择与依据）、`review.json`（待确认/未命中清单）、`summary.json`。

## 下一步（Phase 3 前待定）

- **平铺目录的 143 首缺专辑**：`candidates.csv` 已附每首的 `album_options`（最多 4 个候选专辑）。选项：逐首人工确认（L3）/ 整目录不动 / 直接留空。
- **封面 1185 首**：方案待定（本地目录 jpg / Cover Art Archive by release-group / iTunes）。
- **写盘设计**：dry-run HTML 报告 → 确认 → 快照 → `exiftool` 写入（MP3 ID3v2.3+UTF-16，FLAC Vorbis UTF-8，繁转简）→ 写后校验。
- 边缘：`梁静茹-丝路.ape` 整轨（+cue/log）未处理；`__test__` 重复副本、`新建文件夹` 单曲、80 个百度网盘 `.cfg` 残留仍在原地。
