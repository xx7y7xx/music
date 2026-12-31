# P6 S2：封面 mb_error 25 组（33 首）MusicBrainz 慢速重试 + CAA/iTunes 兜底

> 日期：2026-12-30 23:49 – 2026-12-31 02:55（跨午夜）；**2026-12-31 03:36–03:56 联网复核（§5）；03:55–03:56 写盘（§6）**
> 状态：**4 首封面已写入并校验通过**（2026-12-31 03:55–03:56；等待用户重扫播放器核对：缺封面预期 58 → 54、硬缺陷 92 → 88）。
> 输入：S2 = P5 §13 遗留的 25 组 mb_error（33 首），来自 `docs/research/2026-12-30-p6-remaining-worklist.json`。
> 原始记录：`out/p6/s2/s2_probe.json`（第一轮）、`out/p6/s2/s2_probe2.json`（第二轮，变体检索）、`out/p6/s2/s2_fallback.json`（iTunes/Deezer）、候选图 `out/p6/s2/covers/`。

## 1. 结论

1. **MusicBrainz 重试（严格标题匹配，02:55）：25 组全部跑通，0 张封面**——24 组 `no_mb_match`，1 组 `caa_404`（谢霆锋《释放》RG `8ef465c5`，release-group + 3 个 edition 的 CAA 全 404）。**⚠ 事后更正（03:56，§5）**：24 组里有 2 组是**标题严格相等（sim≥1）造成的假阴性**——《无形的他全精选》其实有 RG `f4fd3f91`（CAA 有图）、《Leave Out All the Rest disc2》其实有 RG `688a6e98`（CAA 有图）；放宽匹配复查后结果为 **4 组 caa_ok（含另 2 组 Various Artists 合辑）/ 4 组 matched_no_cover / 17 组 no_mb_match**。
2. **iTunes → Deezer 兜底（runbook §4 顺位）：3 张专辑 / 4 首有封面候选**（§3），联网复核后 **4/4 高置信**（§5）。Deezer 0 命中。
3. 其余 22 组无可用来源：非正式合集 / 论坛资源 / 自建精选 / 游戏原声 / 巡演 bootleg；放宽 MB 匹配后新增 2 组表面命中（FIFA 11、Magic Ballads）经核对均不写入（§5.4），其余仍留空。

## 2. MusicBrainz 重试过程（25 组）

### 2.1 503 的真实形态

- 首轮（`s2_probe.py`，23:49–00:13，MB 请求间隔 2.3s、503 固定退避 5/10/15s）跑了 21 组：**16 no_mb_match、5 mb_error**，20 多分钟仍在 503。
- 响应头显示 503 是 **MB 全局忙**，不是本机配额：`x-ratelimit-zone: global`、`x-ratelimit-who: global`、`retry-after: 2`，正文 `The MusicBrainz web server is currently busy.`。
- 改为按 `Retry-After` 退避（≥2.5s，最多 6 次）并加**断点续跑**后，第二轮 6 分钟跑完剩余组并复跑全部 25 组。

### 2.2 第一轮 `no_mb_match` 的假阴性（重要教训）

第一轮只查「本地简体专辑名 + 完整 artist 字符串」，有 3 类假阴性：

| 情况 | 例子 | 原因 |
|---|---|---|
| 专辑名简繁不一致 | 动力火车《LIVE暴风现场》 | MB 检索不做简繁转换；且该 RG 的 **MB 题名是英文** `Power Station and Speed (LIVE)`（RG `a8ba25f8`，artist 動力火車，1998-08），按中文名永远搜不到 |
| 艺人写成合作串 | 谢霆锋&蔡卓妍《释放》 | `artist:"谢霆锋&蔡卓妍"` 不命中；拆成「谢霆锋」后命中 RG `8ef465c5`（释放 / 謝霆鋒 / 2005-11-25） |
| MB 艺人署名为 Various Artists | 谢霆锋《魔霆痴狂》 | MB 有 RG `3a818930`（魔霆痴狂 / Various Artists），被艺人过滤挡掉（本地艺人 谢霆锋） |

第二轮（`s2_probe2.py`）用专辑名三变体（去修饰 / 原样 / 繁体）+ 只按 `releasegroup:"…"` 查、再用 artist credit 对原艺人及拆分艺人过滤，结果：**1 组命中 RG 但 CAA 404（释放），其余 24 组仍为 MB 无匹配**。

### 2.3 命中但无图（CAA 404）

| 组 | RG | 说明 |
|---|---|---|
| 谢霆锋&蔡卓妍《释放》（1 首：爱） | `8ef465c5-e132-3231-9c7a-7dfa91f8738e` 释放 / 謝霆鋒 / 2005-11-25 | CAA release-group front-500 404；该 RG 的 edition 前 3 个 release 的 front-500 也全 404。→ 走 iTunes，命中（§3） |

另核实：动力火车《LIVE暴风现场》的 MB RG `a8ba25f8` 在 S1 已确认 CAA 404（RG 与 release `6107afad` 均 404），即使搜到也无图。

## 3. iTunes / Deezer 兜底（runbook §4 第 3、4 顺位）

> 说明：这 25 组在 P5 只撞了 MB 503，没进入 P5 的 iTunes 轮（P5 T1 的 143 首不含它们；`cover_candidates.json` 里只有 2 组有记录且判 none）。本轮是**首次**对这批做 iTunes/Deezer 查询。
> 检索词做了变体：艺人原串 + 拆分（`&` 等）、专辑名原样 / 去修饰 / 去笼统后缀（`全精选`、`精选`、`国语专辑`、` disc2` 等）。**iTunes 检索串里的艺人含 `&` 会 0 命中**（谢霆锋&蔡卓妍 → 拆成 谢霆锋 才命中）。
> 匹配规则沿用 P5：专辑名 sim≥1、艺人对上；再拉 `lookup?entity=song` 曲目表，用本地组内 title 对候选曲目（sim≥1）算重合数。

### 3.1 候选（写入计划 `out/p6/s2/s2_apply_plan.json`）

| # | 本地文件 | 本地时长 | 候选专辑（iTunes） | 发行日 | 重合 | 封面 | 置信 |
|---|---|---|---|---|---|---|---|
| 1 | `谢霆锋/谢霆锋-因为爱所以爱.flac` | 263.1s | 無形的他 (國) · 謝霆鋒 · `545067545` · 16 首 | 2002-08-29 | 2/2（因为爱所以爱 265.4 Δ2.3；要我怎么忘了他 300.8 Δ2.1） | `it_19_1.jpg` 600×600 md5 `2ebfdca6…`（图面印「謝霆鋒 全精選 無形的他 [invisible]」） | 高 |
| 2 | `谢霆锋/谢霆锋-要我怎么忘了他.flac` | 298.7s | 同上 | 同上 | 同上 | 同上 | 高 |
| 3 | `谢霆锋/谢霆锋-爱.flac` | 204.6s | 釋放 (國) · 謝霆鋒 · `544140883` · 12 首 | 2005-11-25 | 1/1（愛 謝霆鋒 & 蔡卓妍 t12 204.6 Δ0.0） | `it_22_1.jpg` 440×600 md5 `5e473bd2…` | 高 |
| 4 | `Linkin Park/Linkin Park - Leave out All the Rest (Live).flac` | 208.2s | Leave Out All the Rest - EP · LINKIN PARK · `284531486` · 3 首 | 2008-01-01 | 1/1（EP t3 Leave Out All the Rest (Live, Detroit) 206.7 Δ1.5） | `it_06_1.jpg` 600×584 md5 `65c6a74d…` | 高（03:56 复核由「中」升级，§5.3） |

> 置信度列为 03:56 复核后的最终值（复核前为：3 高 + LP 中）。复核依据见 §5。

- 候选图已目视确认是封套正面（不是碟面）：`it_19_1.jpg`、`it_22_1.jpg`、`it_06_1.jpg`。
- **《无形的他全精选》的匹配**：专辑名去掉「全精选」得「无形的他」，对上 iTunes `無形的他 (國)`，16 首曲目表含本组两首（t8 / t9）→ 2/2 重合；iTunes 封面图面文字就是「謝霆鋒 全精選 無形的他」。本地 album 标签保留「无形的他全精选」不动（本轮只写封面）。
- **《释放》的冲突**：本地 `tracknumber=11`，iTunes 专辑 12 首里「愛」是 duet（謝霆鋒 & 蔡卓妍）在 **#12**，`#11` 是「愛（獨唱版）」207.5s；本地 204.6s 与 #12 完全一致。既有非空 tracknumber 按约束不覆盖，记冲突表（若用户要改，另列）。
- **LP 这首的两个特殊情况**：
  1. album 标签：Vorbis Comment = `Leave Out All the Rest disc2`（播放器缓存按这个显示，无 year/track），前置 ID3v2.3 = `Leave out All the Rest` / year 2008 / track `02/04`；**同一文件双标签**。iTunes EP 名为 `Leave Out All the Rest - EP`，去掉「 disc2」后 sim 命中；探测时因专辑题名并非严格同名先标中置信，**03:56 复核后升为高置信**（MB 单曲 RG `688a6e98` + CAA 同图 + JP 版 t2 208.2s 精确，§5.2）。
  2. 已在 `/tmp` 副本上验证：用 P4 writer 嵌图后，前置 ID3v2.3 与 Vorbis Comment 都保留、STREAMINFO md5 与 PCM md5 不变、PICTURE 为 600×584 JPEG。
- **拒绝的候选**：`100 Greatest Rock Guitar Solos` → iTunes `Guitar Solos`（Various Artists，2018，11 首）曲目重合 0/1 → 不采用。
- **Deezer**：25 组全部 0 命中。

### 3.2 留空（22 组）

- 非正式合集 / 论坛资源：后街男孩精选集（6 首）、RollingStone The 500 Greatest Songs…、100 Greatest Rock Guitar Solos、磨坊高品质音乐论坛-MOOFEEL.COM、音乐天堂 世界上最动听的歌、1999-2003非专辑发行歌曲全集、Magic Ballads、真爱无敌、全纪录 武侠经典主题曲
- 游戏 / 影视原声拼盘：CS音乐 (CS Movies Cool)、FIFA 11、劲舞团歌曲5、2HOT、穿越火线
- 演唱会 / bootleg：Pink Floyd Oakland Colliseum 9-5-77、容祖儿 新城主力唱好霆锋弦烧音乐Live、LIVE暴风现场（MB RG 英文题名，CAA 404；iTunes/Deezer 无此专辑）
- 标签笼统或错配：谢霆锋「国语专辑」（实际曲目 谢谢你的爱1999，应属《謝謝你的愛1999》1999/2000）、「爱你想你 2030」（曲目 非走不可）、「魔霆痴狂」（MB 只有 Various Artists 版，iTunes 无）、「百万全纪录」（迪克牛仔，iTunes/Deezer 无）、「礼物(纪念张炬)」（合辑）、「Leave Out All the Rest disc2」已在候选、容祖儿 怯、谢霆锋 我们这里还有鱼（= 魔霆痴狂）等
- 这些组多数还缺 year / trackNumber；封面无来源 → 留空（S3 收尾时可考虑是否按冲突表同步修正 album 标签，另议）。

## 4. 下一步（待用户确认）

- 用户回「写」：按 `out/p6/s2/s2_apply_plan.json` 写 4 首内嵌封面（复核后 4 首全为高置信）；写前 exiftool 快照、STREAMINFO+PCM 基线，写后双回读 + 流校验。
- 写入后用户重扫播放器核对：缺封面 58 → 54（4 首），硬缺陷 92 → 88；其中 S2 的 33 首中 4 首解决，其余 29 首留空。
- 复核新增的 2 组表面命中（FIFA 11 游戏原声合辑、Magic Ballads 合辑）**不进写入计划**，理由见 §5.4；是否处理由用户定。

## 5. 2026-12-31 03:36–03:56 联网复核（置信度复查）

> 用户要求「跟互联网上的信息再检查检查，能不能提高置信度」。只读：脚本 `out/p6/s2_recheck_mb.py`，结果 `out/p6/s2/s2_recheck.json`、日志 `out/p6/s2/s2_recheck.log`，图 `out/p6/s2/recheck/`。

### 5.1 放宽 MB 匹配复查（25 组）

`probe2` 的候选门槛是 `sim(title, 本地专辑变体) >= 1`（归一后**完全相等**），MB 题名比本地 album 标签多/少修饰时就漏。本轮改为：专辑查询词加「去笼统后缀（全精选 / 精选 / 国语专辑 / disc2…）+ 繁体」、标题接受 **sim≥1 或归一后互相包含**、艺人接受互相包含并单独标出 Various Artists；先查 CAA 有图才拉曲目表算重合。

| 组 | 结果 | 说明 |
|---|---|---|
| 19 谢霆锋《无形的他全精选》 | **caa_ok** | RG `f4fd3f91`「無形的他 Invisible」（謝霆鋒，2002-08-29）；TW `57266113` / HK `6b7ff9e4` 均 CD+附碟 22 轨；CAA front-500 有图（449×500，实物翻拍） |
| 6 Linkin Park《Leave Out All the Rest disc2》 | **caa_ok** | RG `688a6e98`「Leave Out All the Rest」（Single，2008-06-24，13 版）；CAA front 有图（US 3 首数字版 `fc6d8b1f`，500×486） |
| 4 Linkin Park《FIFA 11》 | caa_ok（不采用） | RG `b837a8f2`「FIFA 11 Soundtrack」（Various Artists，2010-07-01，33 首数字合辑）；CAA 图是 EA SPORTS FIFA 11 游戏盒封面（§5.4） |
| 14 WestLife《Magic Ballads》 | caa_ok（不采用） | RG `5460e711`「Magic Ballads」（Various Artists，UK 2×CD 38 首，2009）；CAA 图是合辑封面；曲目时长不符（§5.4） |
| 21 谢霆锋《魔霆痴狂》 | matched_no_cover | RG `3a818930`（Various Artists，1999-11）CAA 404 |
| 17 光明之门《礼物(纪念张炬)》 | matched_no_cover | RG `07fe9492`「礼物」（Various Artists，2005-05-17）CAA 404 |
| 22 谢霆锋&蔡卓妍《释放》 | matched_no_cover | RG `8ef465c5` CAA 仍 404（封面走 iTunes + 网页图核对，§5.2） |
| 3 Backstreet Boys《2HOT》 | matched_no_cover | 只命中 Various Artists 同名合辑（Hits 2Hot to Handle 等），与 BSB 无关，CAA 404 |
| 其余 17 组 | no_mb_match | 与 probe2 结论一致 |

### 5.2 4 首候选的独立佐证（对照本地播放器缓存时长）

本地时长取自缓存：因为爱所以爱 263.09s、要我怎么忘了他 298.73s、爱 204.56s、Leave out All the Rest (Live) 208.23s。

| 候选 | MB 曲目 & 时长 | 本地 Δ | 封面独立核对 |
|---|---|---|---|
| 谢霆锋《无形的他全精选》2 首 | RG `f4fd3f91`：t8 要我怎麼忘了他 **298.7s** / t9 因為愛所以愛 **263.3s**（TW `57266113`、HK `6b7ff9e4`，2002-08-29） | 0.03s / 0.2s | CAA front-500（`caa_wuxing_rg.jpg`，实物翻拍，图面「謝霆鋒 全精選 無形的他 [invisible]」）与 iTunes `it_19_1.jpg` 同图；另雅虎拍卖实物封面照同图。**写入仍用 iTunes 600×600 干净数字图**（CAA 是翻拍、带塑封反光/促销条） |
| 谢霆锋&蔡卓妍《释放》1 首 | RG `8ef465c5` / release `0b353a8a`（CN CD 12 首）：t11 爱(独唱版) **207.5s**、t12 爱(合唱版) **204.6s** | 0.04s（命中 t12） | CAA RG 及 2 个 release 均 404；百度百科（536×732）、B 站（630×760）、新浪（700×700）三张网页图与 iTunes `it_22_1.jpg`（440×600）同为「岸边蹲姿倒影」设计。**并证实本地 tracknumber=11 与专辑 t12 冲突**（本地 artist 谢霆锋&蔡卓妍 + 204.56s = 合唱版 t12；既有非空值不覆盖，记冲突表） |
| Linkin Park《Leave out All the Rest》(Live) | RG `688a6e98`（Single 2008-06-24，13 版）：JP Enhanced CD WPCR-13283（`7a028896`，2008-11-26）t2 live Detroit（2007-08-22）**208.2s**；US 数字 3 首 `fc6d8b1f` = iTunes EP 曲目 t1 199.4 / t2 227.4 / t3 206.7 | 0.03s（JP t2）；iTunes t3 Δ1.5 | CAA front（US 3 首数字版 `mb_06_688a6e98.jpg`，500×486）与 iTunes `it_06_1.jpg`（600×584）同图同比例；单曲封面设计跨版本一致。**置信度 中 → 高** |

### 5.3 仍存的未解点（不影响写入）

- LP 那首前置 ID3 写 `track 02/04`（总轨数 4），各已知版本对不上：DE Maxi-Single `9362-49816-9` 是「4 轨」但 live 在 t3（t2 是 In Pieces live）；JP WPCR-13283 是 3 音频 + 2 视频；Discogs 无「4 轨且 t2 为 live」的版本。曲目名（Leave Out All the Rest (Live)）、曲序 02、时长 208.2s 与 JP 版 t2 吻合，单曲身份不受影响。
- 《无形的他》发行日各源有出入：维基 / Discogs / MB 记 2002-08-29，百度百科 2002-08-10，2002-08-20 南方都市报报道称 8/20 台湾、8/25 香港推出。本轮只写封面，不写年份，暂不处理。

### 5.4 复核新浮现的 2 组：不写入（留空）

| 组 | 表面命中 | 为什么不写 |
|---|---|---|
| 4 Linkin Park《FIFA 11》（Blackout，本地 279.45s = 4:39） | MB RG `b837a8f2`「FIFA 11 Soundtrack」33 首，t18 Blackout / Linkin Park（RYM 记 4:39，与本地一致）；CAA 200 | MB 条目是游戏曲目清单拼的合辑（RYM 标 Bootleg / Unauthorized），iTunes / Deezer 均无此专辑，EA 未发过官方原声专辑；CAA 图是 EA SPORTS FIFA 11 游戏盒封面（卡卡 / 鲁尼），不是正式发行专辑封面 → 按「宁可留空，不写错值」不采用，交用户定 |
| 14 WestLife《Magic Ballads》（The Rose，本地 219.16s = 3:39） | MB RG `5460e711`（Various Artists，UK 2×CD，Discogs r2015266，2009-11-09），2.18 The Rose / Westlife；CAA 200（合辑封面） | MB 该轨时长 **236.8s（3:57）**，本地 219.16s（3:39）差 **17.6s**（>3s 门槛）；MB 录音 `4dd7034b` 首版 2009 仅见于此合辑，而同碟其余曲目时长与真实单曲一致（如 True Colours 226.1、Red 233.3），说明合辑里确为另一个 3:57 版本；本地 3:39 对应 2006 单曲 3:40（Discogs / hitparade）→ 时长不符，不采用 |


## 6. 写入记录（2026-12-31 03:55–03:56，用户确认「写」）

### 6.1 结果

| # | 文件 | 封面来源 | 写入图 | 文件大小 前→后 | 写后校验 |
|---|---|---|---|---|---|
| 1 | `谢霆锋/谢霆锋-因为爱所以爱.flac` | iTunes 545067545 | `it_19_1.jpg` 600×600 · 63009 B · md5 `2ebfdca6…` | 29,624,221 → 29,679,163 | OK |
| 2 | `谢霆锋/谢霆锋-要我怎么忘了他.flac` | iTunes 545067545 | `it_19_1.jpg`（同上） | 33,374,236 → 33,429,181 | OK |
| 3 | `谢霆锋/谢霆锋-爱.flac` | iTunes 544140883 | `it_22_1.jpg` 440×600 · 91928 B · md5 `5e473bd2…` | 21,872,244 → 21,956,151 | OK |
| 4 | `Linkin Park/Linkin Park - Leave out All the Rest (Live).flac` | iTunes 284531486 | `it_06_1.jpg` 600×584 · 113678 B · md5 `65c6a74d…` | 26,943,026 → 26,986,268 | OK |

- 脚本：`out/p6/s2_apply.py`（`--rollback` 可从 `out/p6/s2/backup/` 原样恢复并校验 md5）；日志 `out/p6/s2/apply.log`；逐条结果 `out/p6/s2/apply_results.jsonl`；报告 `out/p6/s2/apply_report.json`（ok=4 fail=0 stream_bad=0）。
- **写盘过程说明**：首跑（03:55:17–03:55:45）4 个文件均已写入成功，但校验函数里键名写错（`exif_tags` 应为 `before`），回读阶段抛 `KeyError`，结果被记为 FAIL。修正脚本后重跑（03:55:54–03:56:00）：检测到文件已含计划中的同一张图（md5 一致）→ 不重写，只做完整校验 → 4/4 OK、stream_bad=0。`apply_results.jsonl` 里同一文件有前后两条记录，以最后一条（ok=true、`mode=verify_only`、`previously_written=true`）为准；实际写入路径为 flac 直写 ×3、ID3 前缀拆装（`id3_prefix+flac_rewrite`）×1。
- 写前保护：`out/p6/s2/tags_before.json`（exiftool `-j -a -G1` 全量快照 + Vorbis 标签 + ID3 帧 + 原 md5）、`out/p6/s2/backup/0{1..4}_*.flac.bak`（4 个原文件完整备份，共约 107 MB）、`out/p6/s2/baseline.json`（FLAC STREAMINFO `md5_signature` + ffmpeg PCM md5）。
- 只补空缺：写前 4 首 mutagen `pictures` 均为 0（无内嵌图），符合「只补空缺」。

### 6.2 写后校验（脚本内 + 独立复核两道）

1. **图片**（mutagen 回读）：4 首各 1 张，`type=3`（Front Cover）、`mime=image/jpeg`、data md5 与字节数与计划一致、宽高符合（600×600 / 600×600 / 440×600 / 600×584）。
2. **标签零变化**：写前快照 vs 写后 exiftool `-G1` 全量字段逐键比对 —— 4 首**唯一变化**是新增 `FLAC:Picture*`（Picture / PictureLength / PictureMIMEType / PictureType / PictureWidth / PictureHeight / PictureDescription / BitsPerPixel / IndexedColors），Vorbis 标签与（LP 的）`ID3v2_3:*` 帧全部原值不变；LP 文件头仍为 `ID3\x03`（前置 ID3v2.3 + FLAC 双标签保留），文件仍可被 mutagen/ffmpeg/exiftool 正常读取。
3. **音频流**：4 首 FLAC STREAMINFO `md5_signature` 与 ffmpeg 解码 PCM md5 写前 = 写后；独立复核再对比备份原文件 PCM md5，4/4 相同（`928aa8586737…`、`338c0a9b4987…`、`a9247d2478ff…`、`b8f6db8f90f1…`）。
4. 未改文件名、未动目录结构、未改任何既有标签值。

### 6.3 冲突/留档（不写）

- 谢霆锋《爱》：本地 `tracknumber=11`，但按 artist（谢霆锋&蔡卓妍）+ 时长 204.56s 对应专辑 t12 合唱版 → **冲突表：应为 12**；按「只补空缺、不覆盖」保持 11，交人工。
- 其余 29 首（含复核新浮现的 FIFA 11、Magic Ballads 两组）维持留空，见 §5.4 与 `out/p6/s2/s2_apply_plan.json` 的 `remainEmpty`。
