# 2026-12-30 Phase 6 计划：P5 之后的剩余硬缺陷（98 首）

> 状态：**进行中**（2026-12-30 23:10 立档；S1 已于 23:38–23:44 写盘 14 首 + 6 首封面、23:47 重扫复核通过；**S2 已于 12-31 02:55 完成探测、03:36–03:56 完成联网复核（4/4 高置信）、03:55–03:56 写盘 4 首封面并校验通过**，等待用户重扫播放器复核：预期缺封面 58 → 54、硬缺陷 92 → 88，见 §9 / research `2026-12-30-p6-s2-cover-retry.md` §5–§6）。
> 工作单（机器可读、含 98 首逐条路径）：[`docs/research/2026-12-30-p6-remaining-worklist.json`](../research/2026-12-30-p6-remaining-worklist.json)（生成脚本 `out/p6/build_worklist.py`，只读、幂等、带断言）
> 数据快照：播放器索引缓存 `~/Library/Caches/MusicPlayer/index-3098cc9f44b3ef3b.json`（schema 2，2026-12-30 22:59:31 生成，rootPath `/Volumes/NO NAME`，1446 首）+ 问题面板截图（2026-12-30 23:06）
> 上一阶段：[`2026-12-28-p5-remaining-fixes.md`](./2026-12-28-p5-remaining-fixes.md)（已完成，结束于 §13；**12-28 工作单的 300 首口径已作废**，本轮以本文件的工作单为准）

## 1. 一句话

P5 结束时面板仍有 1,440 首问题，其中缺歌词 1,272、缺流派 927 按既定决定「不做」；扣掉这两类后真正的**硬缺陷去重只有 98 首**。本轮只处理这 98 首：能自动 / 半自动推进的是 **S1 无标签 14 首**（根因；P5 T3b 原默认留空，本轮改为核实）与 **S2 封面 mb_error 33 首**（P5 §13 没跑完的 MB 503 尾巴）；S3 / S4 暂缓，S5 为 1 首零星个案。

## 2. 现状（面板口径，n=1446；2026-12-30 23:06 截图 / 22:59 缓存）

| 类别 | 首数 | 归属 |
|---|---|---|
| 缺歌词 | 1,272 | **不做**（既定：不联网补，只允许人工 `.lrc`；runbook §5） |
| 缺流派 | 927 | **不做**（既定：不硬凑；runbook §3「单一明确风格可填」属新阶段待定口径） |
| 缺封面 | 64 | S1 14 + S2 33 + S3 17 |
| 缺年份 | 81 | S1 14 + S4 中 67 首 |
| 缺曲序 | 87 | S1 14 + S4 中 73 首（S4 内：缺年份+曲序 66 · 仅缺曲序 7 · 仅缺年份 1） |
| 缺标题 / 歌手 | 15 / 15 | S1 14 + S5 1 |
| 缺专辑 | 14 | S1 14 |
| 完全没有标签 | 14 | S1（许巍 7 + 动力火车 7） |
| 读取失败 | 0 | — |

硬缺陷 98 首 = S1 14 ∪ S2 33 ∪ S3 17 ∪ S4 74 ∪ S5 1（重叠：S2∩S4 = 27、S3∩S4 = 14、S4 独占 33）。
逐项构成（工作单 `hardDefects.composition`）：缺封面+曲序+年份 41 ｜ 缺曲序+年份 25 ｜ 六项全缺 14 ｜ 仅缺封面 9 ｜ 仅缺曲序 7 ｜ 缺标题+歌手 1 ｜ 仅缺年份 1。

> 与 P5 起点的对照（工作单 `progressSinceP5Start`）：缺封面 284 → 64、缺年份 89 → 81（T4 写回 `TYER`）；其余不变。P5 结束（§13）时即已到当前值，本轮开始前无变化。
> 对回 P5 probe：S2 / S3 来自 `out/p5/mbcaa_probe.json` 的 `mb_error` / `no_mb_match` / `caa_404`；其中 5 首在 P5 后的目录整理里改过名（`01 - Incomplete.flac` 等），按歌名归一匹配并逐条核过（mb_error 2：2HOT/Incomplete、礼物(纪念张炬)/光明之门；caa_404 3：Bigger、Lies Greed Misery、Reason for Living）。

## 3. 任务清单

| id | 任务 | 首数 | 性质 | 优先级 | 输入 | 产出 |
|---|---|---|---|---|---|---|
| **S1** | 无标签 14 首（P5 T3b，原默认留空） | 14 | 半自动（只读核实 → 用户确认 → 写） | 1 | `tasks[id=S1].tracks` | 逐首身份对照表 + dry-run |
| **S2** | 封面 mb_error 33 首（25 组，P5 §13 遗留） | 33 | 自动查图 + 人工确认（P5 §13 同流程） | 2 | `tasks[id=S2].groups` + `out/p5/mbcaa_probe.json` | CAA 候选 + review 页 + 写入 |
| **S3** | 封面无图：no_mb_match 13 + caa_404 4 | 17 | 暂缓：先抽样评估 | 3 | `tasks[id=S3].groups`（13 组） | 评估结论（做 / 认） |
| **S4** | 缺年份 / 曲序（不含无标签 14） | 74 | 登记暂缓，视 S1–S3 结果再定 | 4 | `tasks[id=S4].groups`（54 组） | 无 |
| **S5** | 零星个案：Linkin Park《Roads Untraveled》混音版缺 title+artist | 1 | 半自动（AcoustID → L3） | 3 | `tasks[id=S5].tracks` | 对照表 |

### S1 · 无标签 14 首（许巍 7 + 动力火车 7）
- **证据现状**：`out/p2/acoustid.jsonl` 里 13 / 14 首已有 AcoustID 指纹分 0.95–1.00 并给出 recording id（当时 `results[].recordings` 为空判 MISS，没跟进）；《南无观世音菩萨》无指纹结果。
- **做法（先只读核实）**：
  1. 拿 13 个 recording id 查 MusicBrainz recording / release（`inc=releases+artist-credits`），或 AcoustID `meta=recordings` 复查；
  2. 每首给候选：title / artist / album / year / track —— 以 release 曲目表 + 时长核对；6 首 Live 版归属哪张现场专辑**不能凭歌名猜**（本地已有许巍《此时此刻演唱会》《留声十年》等、动力火车《LIVE暴风现场》，要用曲目表对）；
  3. 封面同批走 P5 的 CAA → iTunes → Deezer 核对口径（无候选留空）；
  4. 出对照表交用户确认 → 按 P4 writer 写（只补空缺、写前快照、写后 PCM / STREAMINFO 校验）。
- **预期（全成功）**：缺标题 / 歌手 15→1、缺专辑 14→0、缺年份 81→67、缺曲序 87→73、缺封面 64→50。

### S2 · 封面 mb_error 33 首（25 组）
- **为什么当时没写**：P5 §13 探测时 MB 间歇 503，`mb_error` 单列（不是无匹配，不能并入「无图」）。
- **做法**：沿用 `out/p5/mbcaa_probe.py` / `mbcaa_finalize.py` 口径（≥2.2s 间隔 + 503 退避；release 曲目表 / 目录号核对）→ 出 review 页 → 用户确认 → `mbcaa_apply.py` 同款写入。
- **预期**：25 组里多为精选 / 论坛资源 / 演唱会 / 游戏原声（后街男孩精选集、RollingStone 500、100 Greatest Rock Guitar Solos、磨坊论坛、Oakland 现场…），估计只有正式发行那几组能落地（上限 33 首，现实 5–15）。

### S3 · 封面无图 17 首（13 组）
- 已确认无图：no_mb_match 9 组 13 首、caa_404 4 组 4 首（BSB 1999 Calendar、Westlife iTunes Essentials、Linkin Park 精选、谢霆锋日本精选、Twins 新城 Live、王杰&谢霆锋英皇三周年、Bigger、Lies Greed Misery、Reason for Living、许巍《一时》…）。
- 本轮暂缓：先抽样看哪几组确有正式发行再人工核对，其余留空不硬凑。

### S4 · 缺年份 / 曲序 74 首（54 组）
- 集中在 live / 精选 / 单曲 / 游戏原声（谢霆锋 20 余组、Westlife、动力火车《LIVE暴风现场》、BSB 精选集、Daft Punk《Musique Vol 1》…），与 S2 / S3 重叠 41 首。默认留空，不凭歌名 / 目录猜。

### S5 · 零星个案 1 首
- `Linkin Park/Linkin Park、Bun B - Roads Untraveled - 混音版.flac`：album=Recharged、year=2013、track=7、有封面，仅缺 title + artist。先查 AcoustID / MB recording，L3 确认后写。

## 4. 本轮不做（范围外 / 待政策）

| 项 | 数量 | 依据 |
|---|---|---|
| 缺歌词 | 1,272 | 既定不联网补（`2026-12-27-initial-decisions.md`「未决」；runbook §5）；要做须先立项来源 |
| 缺流派 | 927 | 既定不硬凑；`docs/runbook.md` §3 留了口子「仅当候选指向单一明确风格时填」，P4 没查过流派；属新阶段，口径待用户定 |
| S3 封面无图 | 17 | 本轮暂缓（非不做） |
| S4 缺年份 / 曲序 | 74 | 本轮登记暂缓（非不做） |

## 5. 工作单 JSON 用法

`docs/research/2026-12-30-p6-remaining-worklist.json`（schemaVersion 1）：顶层含 `source`、`panelCounts`、`progressSinceP5Start`、`hardDefects`（`uniqueTracks` / `composition` / `taskUnion`）、`legend`、`tasks[{id,title,count,priority,how,accept,tracks[]}]`、`outOfScope`；S2 / S3 / S4 另带 `groups[]`；每条 track 有 `path`（相对 libraryRoot）、`format`、`title/artist/album/year/trackNumber`（缺则 null）、`missing`（播放器口径待补项，不含 lyrics / genre）、`probeResult`、`probeGroup`。

```sh
# 任务计数
jq -r '.tasks[] | "\(.id)\t\(.count)"' docs/research/2026-12-30-p6-remaining-worklist.json
# S1 曲目路径
jq -r '.tasks[] | select(.id=="S1") | .tracks[].path' docs/research/2026-12-30-p6-remaining-worklist.json
# S2 专辑组
jq -r '.tasks[] | select(.id=="S2") | .groups[] | "\(.count)\t\(.artist) — \(.album)"' docs/research/2026-12-30-p6-remaining-worklist.json
```

重新生成：`python3 out/p6/build_worklist.py`（只读缓存 + probe，幂等；面板数字对不上会断言失败，提示快照过期）。

## 6. 待用户决定

1. **S1 写盘确认**（取值已定稿，见 §9 / research §6；回「写」即写盘）。
2. 是否同批跑 **S2** 的 MB 慢速重试（只读查询，25 组按 ≥2.2s 间隔，约数分钟）。
3. **S3** 是否现在就抽样评估；**S4** 是否维持留空。
4. **流派 / 歌词**是否另立阶段（需先改政策与来源规则，runbook §3 / §5）。

> 已决：MB 不可用时的回退源规则（§10，2026-12-30 用户批准，runbook 已同步）。

## 7. 验收口径（重扫播放器后对照）

| 指标 | 当前 | S1 全成功 | 再加 S2 全命中（上限） | 再加 S3 全命中（上限） |
|---|---|---|---|---|
| 缺标题 | 15 | 1 | 1 | 1 |
| 缺歌手 | 15 | 1 | 1 | 1 |
| 缺专辑 | 14 | 0 | 0 | 0 |
| 缺年份 | 81 | 67 | 67 | 67 |
| 缺曲序 | 87 | 73 | 73 | 73 |
| 缺封面 | 64 | 50 | 17 | 0 |
| 硬缺陷曲目（去重） | 98 | 84 | 51 | 34 |
| 面板问题曲目 | 约 1,440 | 约 1,440 | 约 1,440 | 约 1,440 |

说明：面板总数受缺歌词 1,272 / 缺流派 927 支配，不碰这两项就几乎不变；**「硬缺陷曲目」才反映本轮实际进度**。S5 单独完成后硬缺陷 34 → 33。

> 2026-12-30 23:47 **重扫复核通过**（记录 `docs/research/2026-12-30-p6-after-s1-verify.json`，脚本 `out/p6/verify_after_s1.py`）：缺标题 **1**、缺歌手 **1**、缺专辑 **0**、缺年份 **67**、缺曲序 **73**、缺封面 **58**、缺歌词 1,272、缺流派 927——全部与预期一致。
> **更正**：上表「S1 全成功」列的硬缺陷 84 与缺封面 50 是错的。S1 的 14 首里 8 首没有可用的正面封面（LIVE暴风现场 7 + 红星一号 1），cover 计入硬缺陷，所以实际是 **缺封面 58、硬缺陷 98 → 92**（= S2 33 ∪ S3 25 [原 17 + S1 余 8] ∪ S4 独占 33 ∪ S5 1）。
> 2026-12-31 03:55–03:56：S2 4 首封面已写入（3 张专辑）→ 待用户重扫复核，预期 缺封面 58 → 54、硬缺陷 92 → 88（S2 的 33 首里 4 首解决、29 首留空）。

## 8. 约束（沿用 AGENTS.md）

- 只补空缺，不覆盖；已有值不同单列冲突表交人工。
- 依据分级：L1 / L2 可自动写；L3 必须人工确认；多候选或只能靠文件名猜的一律留空。
- 原始文件只读（scan / match / report 阶段不写盘）；只有用户确认 dry-run 报告后的 apply 才写。
- 每次写盘：写前快照 → 写 → 校验音频流 / STREAMINFO `md5_signature` → 重扫播放器复验（`…` → 重新扫描）。
- 显式失败，不兜底：缺 `exiftool` / `fpcalc`、网络不可达、匹配不唯一 → 报错停住，不静默跳过。
- 范围外问题只记录，不动代码；`src/cli.ts` 仍是占位骨架，修复脚本放 `out/p6/`（gitignored），复用 `out/p4` / `out/p5` 的写入库。

## 9. 执行记录

- **S1（2026-12-30 23:35，只读核实完成，未写盘）**：逐首对照见 [`docs/research/2026-12-30-p6-s1-identity-review.md`](../research/2026-12-30-p6-s1-identity-review.md)，机器可读提案 `out/p6/s1/s1_proposal.json`。
  - 许巍 5 首 Live → 《此时此刻 演唱会 LIVE纪录辑》(2014) CD1 #9/#10/#11、CD2 #2/#6（MB release `1ce729d4`，时长 Δ0.0–2.7s，高置信）；
  - 许巍《南无观世音菩萨》→ 2006 同名单曲（MB release `c3e7a009` #1，Δ0.0；不在《每一刻都是崭新的》里，高置信）；
  - 动力火车 5 首 Live → 《LIVE暴风现场》CD2（= MB `6107afad` "Power Station and Speed 暴風現場 - Blue" 8 首，Δ0.0 全精确，高置信）；
  - 动力火车 2 首（单程车票 / Happy By Your Side）→ 《LIVE暴风现场》CD1 #2/#3（酷我曲目表 + 同目录 3 首既有标签，**无独立时长佐证，中置信**；iTunes/Deezer 无此专辑，MB 只有 1 个 1997 演唱会版 单程车票 225.0）；
  - **冲突 1 首** → 已定稿：`许巍/许巍 - 童话梦.flac`（310.0s）按石头乐队《红星一号》#3 写（网页多源一致 + MB + iTunes 310.0s 精确，research §6.3）。
  - **独立交叉核对（23:36，iTunes TW/HK/US + Deezer，只读）**：`此时此刻演唱会 LIVE纪录辑` iTunes `1876765727` 题名与库内写法完全一致，5 首时长 Δ2.0–3.5s、数字版单碟 #13/#17 = MB CD2 #2/#6 曲序互证；《南无观世音菩萨》iTunes 263.2s Δ0.0（再版年 2010/2015 不作首发年）；《红星一号》iTunes 童話夢 石頭樂隊 310.0s Δ0.0（数字版 #4，实体取 MB #3）；《LIVE暴风现场》iTunes/Deezer 无此专辑，2 首曲序靠酷我 19 首总表 + 本地 3 个 MB 锚点锁定。
  - **取值定稿**（research §6 / `out/p6/s1/s1_final.json`）：title 取纯歌名（不带 (Live)/站次，与库内既有及 P4 写法一致）；album 取库内既有 = 官方数字版题名（`此时此刻演唱会 LIVE纪录辑` / `LIVE暴风现场` / `南无观世音菩萨` / `红星一号`）；year 取 MB 首版年；disc/track 按 MB 2CD 版。
  - **写盘（23:38–23:44，用户「写」确认后执行；`out/p6/s1_apply.py`，日志 `out/p6/s1/apply.log`）**：标签 **ok 14 / fail 0**，mutagen + exiftool 双回读一致；STREAMINFO md5 与 PCM md5 **14/14 写前后一致**；写前快照 `out/p6/s1/tags_before.json`（写前 6 字段全空）。
  - 封面（6/14 写入）：此时此刻 5 首复用 P5 T2 已写入同专辑 2 首的同一张图（md5 `882f40e5…`，600×600）；南无观世音菩萨 1 首用 CAA `0e9c2d18` front-500（500×500）。**8 首留空**：LIVE暴风现场 7 首（CAA 404、iTunes/Deezer 无此专辑）、红星一号 1 首（CAA 404；iTunes 图是 CD 碟面不是封套正面，不写）→ 详见 research §7.2。
  - **验收口径修正**：S1 写完后缺封面 64→**58**（不是 50）；其余按预期 缺标题 15→1、缺歌手 15→1、缺专辑 14→0、缺年份 81→67、缺曲序 87→73。
  - **重扫复核（23:47，用户重扫后核对缓存 `index-3098cc9f44b3ef3b.json`，mtime 23:47:29，1446 首）**：缺标题 1 / 缺歌手 1 / 缺专辑 0 / 缺年份 67 / 缺曲序 73 / 缺封面 58 / 缺歌词 1,272 / 缺流派 927，**全部命中预期**；14 首读回 title/artist/album/year/track 与 §6.4 定稿一致，6 首有内嵌封面、8 首无封面。**硬缺陷 98 → 92**（此前误写 84：8 首仍缺封面算硬缺陷）；剩余 = S2 33 ∪ S3 25（原 17 + 这 8 首）∪ S4 独占 33 ∪ S5 1。
  - **碟号说明**：磁盘 `discnumber` 已写入（exiftool 读回：此时此刻 1/2、LIVE暴风现场 1/2），但播放器缓存 schema 没有 `discNumber` 字段（1446 首中 0 首带该键），所以面板/缓存里看不到碟号，并非没写。
- **S2（2026-12-30 23:49 – 12-31 03:56，探测 + 复核 + 写盘完成）**：详见 [`docs/research/2026-12-30-p6-s2-cover-retry.md`](../research/2026-12-30-p6-s2-cover-retry.md) §5–§6，脚本 `out/p6/s2_probe.py` / `s2_probe2.py` / `s2_fallback.py` / `s2_recheck_mb.py` / `s2_apply.py`，结果 `out/p6/s2/` 下 `s2_probe2.json`、`s2_fallback.json`、`s2_recheck.json`、`s2_apply_plan.json`、`apply_report.json`。
  - **MB 503 形态**：全局忙（`x-ratelimit-zone: global`、`Retry-After: 2`），不是本机配额。首轮固定退避 5/10/15s，20 分钟只跑 21/25（16 no_mb_match + 5 mb_error）；改按 `Retry-After`（≥2.5s 重试 6 次）+ 断点续跑后 6 分钟跑完全部。
  - **MB/CAA 重试结果**：25 组 **0 张封面** —— 24 `no_mb_match` + 1 `caa_404`（谢霆锋《释放》RG `8ef465c5`，RG 与前 3 个 edition 的 CAA 全 404）。第一轮的 3 类假阴性已修（简繁不转换；MB RG 题名英文 `Power Station and Speed (LIVE)`；`artist:"谢霆锋&蔡卓妍"` 拆开命中；`Various Artists` 署名）。动力火车《LIVE暴风现场》RG `a8ba25f8` 本身 CAA 404，搜到也无图。
  - **iTunes/Deezer 兜底**（这批 25 组此前没进过 P5 的 iTunes 轮）：3 张专辑 4 首候选，3 高 + 1 中——
    1. 谢霆锋《无形的他全精选》2 首（因为爱所以爱 / 要我怎么忘了他）→ iTunes `無形的他 (國)` 545067545（2002-08-29，16 首，重合 2/2，Δ2.3 / 2.1s）图 `it_19_1.jpg` 600×600（图面「謝霆鋒 全精選 無形的他」），高；
    2. 谢霆锋&蔡卓妍《释放》1 首（爱）→ iTunes `釋放 (國)` 544140883（2005-11-25，12 首，愛 duet t12 204.6 = 本地 Δ0.0），图 `it_22_1.jpg` 440×600，高；注意本地 tracknumber=11 与 iTunes #12 冲突（既有值不覆盖，记冲突）；
    3. Linkin Park《Leave out All the Rest》（Live）→ iTunes `Leave Out All the Rest - EP` 284531486（2008-01-01，3 首，EP t3 live 206.7 vs 本地 208.2 Δ1.5），图 `it_06_1.jpg` 600×584，中；该文件 Vorbis album=`Leave Out All the Rest disc2`（无 year/track）+ 前置 ID3v2.3（2008/track 02）双标签；临时副本验证嵌图保留双标签、STREAMINFO/PCM 不变。
    4. 拒绝：`100 Greatest Rock Guitar Solos` → iTunes `Guitar Solos` 重合 0/1。Deezer 25 组 0 命中。其余 22 组留空（非正式合集 / 游戏原声 / bootleg / 标签笼统）。
  - **联网复核（03:36–03:56，只读；脚本 `out/p6/s2_recheck_mb.py`，结果 `out/p6/s2/s2_recheck.json`）**：用户要求「跟互联网上的信息再检查检查，能不能提高置信度」。放宽 MB 匹配（去后缀 + 繁体 + 包含匹配）复查 25 组 → 4 组 caa_ok（19 無形的他、6 LP 单曲、4 FIFA 11、14 Magic Ballads）/ 4 matched_no_cover（21 魔霆痴狂、17 礼物、22 释放、3 2HOT）/ 17 no_mb_match。
    - **更正 02:55「MB 0 张封面」**：probe2 要求标题完全相等（sim≥1），漏了《无形的他全精选》→ RG `f4fd3f91`「無形的他 Invisible」（2002-08-29，TW `57266113`/HK `6b7ff9e4`，CAA front 有图）与《Leave Out All the Rest disc2》→ RG `688a6e98`（Single 2008-06-24，CAA front 有图）。
    - **4 首候选复核后全高置信**：① 《無形的他》MB t8 298.7 / t9 263.3 vs 本地 298.73 / 263.09（Δ0.03 / 0.2），CAA front 与 iTunes 图同图，写入仍用 iTunes 600×600 干净数字图；② 《释放》MB release `0b353a8a` t11 独唱 207.5 / t12 合唱 204.6，本地 204.56 + artist 谢霆锋&蔡卓妍 → 是 t12 合唱版，**证实 tracknumber=11 冲突**（不覆盖、记冲突）；封面 CAA 404，百度百科 / B 站 / 新浪三张网页图与 iTunes 图同设计；③ LP：MB JP Enhanced CD WPCR-13283（`7a028896`）t2 live Detroit **208.2s** = 本地 208.23，CAA（US 3 首数字版 `fc6d8b1f`）与 iTunes 图同图同比例 → **中 → 高**；`02/04` 总轨数仍对不上已知版本（Discogs 无 4 轨且 t2 live 版），不影响单曲身份。
    - **复核新浮现 2 组不写入**：FIFA 11（MB RG `b837a8f2` 游戏曲目清单拼的合辑，CAA 图是游戏盒封面，RYM 标 bootleg，iTunes/Deezer 无）→ 留空交用户定；Magic Ballads（MB RG `5460e711`，2.18 The Rose / Westlife 但 MB 时长 236.8s vs 本地 219.16s Δ17.6s，合辑用的是 3:57 版本）→ 时长不符留空。
    - 写入计划 `out/p6/s2/s2_apply_plan.json` 已更新（4 首全 high + `recheck` 证据块）。
  - **写盘（12-31 03:55–03:56，用户「写」确认后执行；`out/p6/s2_apply.py`，日志 `out/p6/s2/apply.log`、逐条 `apply_results.jsonl`、报告 `apply_report.json`）**：4 首封面 **ok 4 / fail 0 / stream_bad 0**——① 因为爱所以爱、② 要我怎么忘了他 → `it_19_1.jpg` 600×600；③ 爱 → `it_22_1.jpg` 440×600；④ Leave out All the Rest (Live) → `it_06_1.jpg` 600×584。
    - 写前保护：`out/p6/s2/tags_before.json`（exiftool `-G1` 全量快照 + Vorbis 标签 + ID3 帧）、`out/p6/s2/backup/0{1..4}_*.flac.bak`（完整备份，`s2_apply.py --rollback` 可恢复）、`baseline.json`（STREAMINFO + PCM md5）。写前 4 首 `pictures=0`（只补空缺通过）。
    - 写后校验：mutagen 回读 4 首各 1 张 Front Cover（mime jpeg、md5/字节/宽高与计划一致）；exiftool 写前→写后字段差异**仅新增 `FLAC:Picture*`**，Vorbis 标签与 LP 的 `ID3v2_3:*` 帧零变化（LP 仍为 ID3 前缀 + FLAC 双标签）；STREAMINFO md5 与 PCM md5 4/4 前后一致（独立对比备份文件 PCM md5 亦一致）。
    - 过程小插曲：首跑 4 个文件已写入成功，但校验函数键名写错（`exif_tags`→`before`）致结果误记 FAIL；修正后重跑为「已含计划图 → 只验证不重写」（`mode=verify_only`，结果文件同路径以最后一条 ok=true 为准），实际写入路径 flac 直写 ×3 + ID3 前缀拆装 ×1。
    - 冲突留档：谢霆锋《爱》本地 `tracknumber=11` vs 专辑 t12 合唱版（204.56s + artist 谢霆锋&蔡卓妍）→ 记冲突表「应为 12」，按只补空缺原则不覆盖。
  - **待用户**：重扫播放器复核，预期 缺封面 **58 → 54**、硬缺陷 **92 → 88**；S2 其余 29 首留空（含 FIFA 11 / Magic Ballads 两组）。
- S3 / S4 / S5：


## 10. 决策记录 · 2026-12-30 23:32–23:45

1. **MB 不可用时增加标签回退源（用户批准，已写入 runbook §2 / §3）**
   - 触发：MB 降速（≥2.2s）+ 退避重试 3 次仍失败（503/超时/不可达）→ 标 `mb_unavailable` 才转回退源；**MB 正常返回但无匹配不得转回退源硬凑**。
   - 顺位：① iTunes Search API（`lookup?entity=song` 取 trackName/artistName/collectionName/discNumber/trackNumber/trackTimeMillis/releaseDate，country US→TW→HK）② Deezer（`album/<id>/tracks`；华语弱、艺人名可能日文化）。
   - 门槛：必须整专匹配（曲名重合 ≥80% + 曲序对齐 + 单曲时长 Δ≤3s）才按 L2 写；只有文字命中算 L3 或留空。iTunes/Deezer 的 releaseDate 常是再版年，不作首发年。酷我/百度仍只作核对、不作写入来源；Discogs 不引入。
   - 出处：本轮 S1 实情是 MB 503 经重试后均成功，未真正丢数据；规则是为以后（如 S2 的 25 组 mb_error）准备。
2. **S1 取值口径定稿（不再逐条问用户）**：title 用纯歌名（歌名唯一，Live 信息由 album+disc/track 表达，且与库内既有「Opening / 除了爱你还能爱谁 / 我不知道 / 热情的沙漠」一致）；album 用库内既有值 = 官方数字版题名（不是多写法之争，是有些库写错：酷我「记录辑」= 错字、MB 多空格）；year 用 MB 首版年。详见 research §6。
3. **《童话梦》按石头乐队写**：网页多源（百度百科/抖音百科/太合/索尼精选/LINE Music）+ MB + iTunes 时长 310.0s 完全一致；旧 AcoustID 指纹记录 404 不作依据。
4. **动力火车 2 首中置信照写**：曲序由酷我 album 2729 的 19 首总表 + 本地 3 个 MB 已标锚点锁定（#2/#3 = CD1 #2/#3），缺独立时长。
