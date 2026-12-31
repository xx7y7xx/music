# 缺流派 927 首：数据源实测（只读）

> 日期：2026-12-31 04:00–04:10（跨凌晨）
> 状态：**只读探针，未写盘、未改任何规则**。等用户定口径后再立阶段（暂记 P7）。
> 脚本：`out/p6/genre_probe.py`；结果：`out/p6/genre_probe.json`、`out/p6/genre_probe.log`
> 数据快照：播放器缓存 `~/Library/Caches/MusicPlayer/index-3098cc9f44b3ef3b.json`（1,446 首，2026-12-30 23:47 重扫后）

## 1. 现状

- 缺流派 **927 首**（1,446 中占 64%），分布在 **278 张专辑 / 15 个目录**：周杰伦 163、Westlife 127、Pink Floyd 101、孙燕姿 95、Backstreet Boys 83、Owl City 78、许巍 64、谢霆锋 50、Linkin Park 49、南拳妈妈 46、Daft Punk 29、Avril Lavigne 19、动力火车 15、Cooper PlayList 7、`__test__` 1；格式 FLAC 796 / MP3 131。
- 已有流派的 519 首**质量本身很乱**（不能直接当「同专辑传播」的种子）：
  - `Blues` 75 首全在 Owl City（错，应是电子/流行）、南拳妈妈 13 首 `Blues`、21 首 `Other`；
  - `2013` 16 首全在 Avril Lavigne《Avril Lavigne (Japanese Edition)》（实为年份误填进流派）；
  - 写法 20 种中英混杂（`Pop/Rock` 305、`Pop\Rock` 20、`Pop` 26、`Rock` 14、`青少年流行音乐` 1、`A Cappella` 6…）；
  - `docs/plans/2026-12-27-initial-decisions.md` 已记录「流派字段普遍是 None / 空格占位」；按「只补空缺」原则这些既有值不覆盖，清洗属单独决策。
- 既有值里与新增可比的只有：许巍 6 首 `Rock`、Linkin Park 19 首 `Alternative/Rock/Alt. Rock`、Westlife 15 首 `Pop/A Cappella`、Daft Punk 2 首 `Funk`、Pink Floyd 2 首 `Progressive Rock/Rock`。

## 2. 各源实测（15 张缺流派代表专辑，按缺流派最多的专辑挑）

| # | 艺人 — 本地专辑 | MusicBrainz RG genres | iTunes `primaryGenreName`（TW） | Deezer genres |
|---|---|---|---|---|
| 1 | 周杰伦 — 范特西 | mandopop 2、ballad 1、contemporary r&b 1、pop rap 1 | 華語流行樂（但 top1 误配成《依然范特西》，需整专匹配） | 空 |
| 2 | 周杰伦 — 最伟大的作品 | 空 | 華語流行樂 | 无结果 |
| 3 | 孙燕姿 — 自选集 | 无 RG | 華語流行樂 | 无结果 |
| 4 | 许巍 — 此时此刻 | 空 | 華語流行樂 | ポップス、ロック（日文） |
| 5 | 谢霆锋 — 释放 | 空 | 華語流行樂 | 无结果 |
| 6 | 南拳妈妈 — 2号餐 | 空 | 華語流行樂 | 无结果 |
| 7 | Owl City — Ocean Eyes (Deluxe) | 无 RG | 電子音樂 | エレクトロ（日文） |
| 8 | Pink Floyd — The Discovery Boxset | 无 RG | 无结果 | 无结果 |
| 9 | Westlife — Coast to Coast | pop 4、blues 2、ballad 1 | 流行樂 | ポップス（日文） |
| 10 | Backstreet Boys — Unbreakable | pop 2、dance-pop 1、electronic 1、pop rock 1、rock 1、soft rock 1、teen pop 1 | 流行樂 | ポップス（日文） |
| 11 | Linkin Park — Meteora | 空 | 硬搖滾 | オルタナティヴ（日文） |
| 12 | Daft Punk — Random Access Memories | electronic 18、disco 14、funk 10、electro 5、french house 3… | 流行樂 | ダンス、ポップス（日文） |
| 13 | 动力火车 — LIVE暴风现场 | 无 RG | 无结果 | 无结果 |
| 14 | Alan Silvestri — The Croods | 空（tags：film score、soundtrack） | 原聲帶 | 无结果 |
| 15 | Avril Lavigne — Avril Lavigne | rock 4、pop rock 3、alternative rock 1… | 流行樂（top1 误配成《Head Above Water》） | ポップス（日文） |

汇总：**iTunes 13/15 · MusicBrainz release-group genres 5/15 · Deezer 7/15**。

**MusicBrainz 艺人级 genres 抽查 7 位全有**（7/7）：周杰伦 mandopop 4、pop 4、contemporary r&b 2；孙燕姿 mandopop 1、pop 1；许巍 rock 2、pop rock 1、singer-songwriter 1；谢霆锋 cantopop 2、mandopop 2、ballad 1、rock 1；南拳妈妈 mandopop 1；Linkin Park nu metal 43、rock 23、rap rock 18…；Westlife pop 4、ballad 1。

## 3. 各源评价

| 源 | 覆盖（样本） | 粒度/取值 | 坑 | 结论 |
|---|---|---|---|---|
| **iTunes Search API `primaryGenreName`** | 13/15 高 | 整专一个粗标签：華語流行樂 / 流行樂 / 硬搖滾 / 電子音樂 / 原聲帶 | ① 粗、华语全归「華語流行樂」；② TW 返回繁体中文（写入前繁转简）；③ 文本搜索 top1 会错配（范特西→依然范特西、Avril→Head Above Water），**必须走整专匹配（曲目重合≥80%+曲序+时长Δ≤3s，同 S2 门槛）** | **覆盖最高，可作主源（粗口径）** |
| **MusicBrainz release-group `genres`**（`inc=genres`） | 5/15 中低 | 多值细粒度（electronic、disco、funk、mandopop…），count 可排序 | 华语多数专辑空；细粒度多值需归并；同源同一 BM 503 限速（≥2.3s） | 精度好但只覆盖约 1/3，**可作优先/补充** |
| **MusicBrainz artist `genres`** | 7/7 高 | 艺人级整体风格（mandopop、pop、nu metal…） | 只到艺人级，无法区分同艺人不同时期；多值 | 可作专辑级空时的 **fallback** |
| Deezer `album.genres` | 7/15 | 本机出口 IP 日文化（ポップス/ロック/エレクトロ…），华语大多无结果 | 地区本地化严重、无中文 | **不采用** |
| Last.fm tags | 未测 | 众包 tags | 需 API key（免费申请）；华语覆盖一般 | 备选，暂不走 |
| 本地同专辑传播 | 96 首可传 | 复制同专辑已有值 | 既有值有错值（Blues/2013/Other），会把错误扩散 | **不可直接做**；仅在旧值清洗后可用 |

## 4. 待用户决定的口径（影响方案选择）

1. **粒度**：写一个粗流派（iTunes 风格：流行 / 摇滚 / 电子 / 原声带 / 华语流行乐…）还是 MB 多值细风格（electronic, disco, funk）？库内既有 20 种写法混杂，播放器/随身听显示通常只有一个字段，粗口径更整齐。
2. **语言**：既有流派以英文为主（Pop/Rock、Rock、Alternative、Funk），也有 1 条中文；iTunes TW 返回繁体中文（華語流行樂、硬搖滾、電子音樂、原聲帶）→ 繁转简后是写中文（华语流行乐）还是映射为英文（Mandopop / Hard Rock / Electronic / Soundtrack）？两种都需统一规范表。
3. **FLAC 流派读取未测**：`docs/devices.md` 行 40「流派 — 未测 — ✅ 读 TCON」只测过 MP3。缺流派的 927 首里 796 首是 FLAC，写 Vorbis `GENRE` 后 MusicPlayer.app 是否读到、面板数字是否下降**未验证** → 写入前按 devices.md §6 在 `__test__/<设备名>/` 做隔离测试（A/B 副本 + PCM md5 校验）。
4. **旧值清洗**：'2013'（16 首）、'Blues'（Owl City 75 + 南拳妈妈 13）、'Other'（21）等错值是否另立清洗任务；按现行「只补空缺、不覆盖」不动它们。
5. **写入口径**：建议**按专辑一个值**（同专辑所有缺流派曲目写同一值），门限沿用 L2 整专匹配；iTunes 整专匹配需要先解决**专辑名匹配**（样本中 2 处 top1 错配）。

## 5. 建议方案（待用户点头后再动）

- **方案 A（推荐，粗口径）**：iTunes 整专匹配 → `primaryGenreName` → 繁转简 + 规范映射表 → 写。预计覆盖 70–85%（样本 13/15），一个专辑一个值，简单统一。
- **方案 B（细口径）**：MB RG genres（取 count 前 1–2 归并）→ 空则 MB artist genres top1 → 仍空用 iTunes 粗标签兜底。覆盖接近方案 A，但同一字段内会出现细（nu metal）与粗（華語流行樂）并存。
- **方案 C**：只做 MB（RG→artist），覆盖 ~67/278 专辑级 + 全部艺人级；不动 iTunes（避免粗标签）。口径最"音乐学"但不统一、覆盖低。
- 前置：先做 FLAC 流派读取隔离测试；旧值清洗另议。
