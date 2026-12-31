# 流派字段的行业规范与最佳实践（联网调研）

> 日期：2026-12-31 11:30–11:45
> 状态：只读调研，未写盘、未改规则。配套：`docs/research/2026-12-31-genre-sources-probe.md`（三源实测）。
> 方法：WebSearch 查 ID3 规范、DDEX 标准、Apple Music API、MusicBrainz / Picard 文档、Spotify 实践。

## 1. 一句话结论

**流派没有全球统一的受控词表，但业界在「填什么维度」上有清晰共识：每首歌 / 每张专辑填一个粗粒度主流派（single primary genre），子流派是可选的第二层，多值对老设备不友好。**
依据分层：

## 2. 标签层：ID3 标准怎么说

- **ID3v2.3 `TCON`（§4.2.1）**：官方原文说分类表「无法维护、不可能准确」，允许**自定义自由文本**；可以括号引用 ID3v1 编号做粗类：`(21)` = Ska、`(4)Eurodisco` 带细化、多个 `(51)(39)`；`RX`=Remix、`CR`=Cover。
- **ID3v2.4 `TCON`（§4.2.3）**：多值用 NUL 分隔（`"21"\0"Eurodisco"\0`），不再用括号。
- **ID3v1 流派码表**：1 字节索引，标准 0–79 共 80 项（Blues、Classic Rock、Pop、Rock、Electronic 不在其中、Soundtrack、Jazz、Metal…），80–125 是 Winamp/Nullsoft 扩展（含 Electronic 52、Folk 80、Progressive Rock 92、A cappella 123 等）。**id3.org FAQ 明确说 ID3v1 genre list "obsolete and inconsistent"**。
- **多值实测坑**（id3.org iTunes 页）：ID3v2.4 的 NUL 多值在 iTunes 里，ISO-8859-1 编码只显示第一个，UTF-8 编码则把多个流派**拼接成一个字符串**（`RockElectronicGoth`）。→ **单一纯文本流派最兼容**。
- **写标签的最佳实践**（Picard 文档）：Vorbis Comment（FLAC）原生支持多值（无分隔符）；ID3v2.3 不支持多值，Picard 会按 `; ` 展平成单字符串。

## 3. 发行层：DDEX（唱片业数据交换标准）

- `GenreText`（主流派，必填、自由文本）+ `SubGenre`（可选、自由文本）是行业发行消息的标准结构（ERN / MEAD）。
- DDEX 最佳实践明确：**流派不可能全球标准化**（因地区、语言、粒度而异）；同一作品在不同发行版可以标不同流派；**多个 Genre 复合之间「无顺序、无层级」**；并建议**不要用流派信息驱动业务逻辑**。
- ERN 里传的是 **"marketing genre"**（唱片公司/发行商认为最适合营销该发行的流派）；ERN 4.3.1 把 `Genre` 改名 `DisplayGenre` 以强调它是展示用途。
- 唯一的粗粒度受控集是 AVS `ClassifiedGenre`：**17 个顶层值**——Blues、ClassicalMusic、CountryMusic、ElectronicMusic、Folk、Gospel、HipHop、Jazz、Latin、Pop、R'n'B、Reggae、Rock、Spoken、Traditional、UserDefined、WorldMusic。其 `SubGenre` 受控表里有更细的词并带父类（如 `MandoPop` parent = Pop）。

## 4. 平台层：主流音乐平台怎么填

| 平台 | 做法 | 对单曲/专辑的维度 |
|---|---|---|
| **Apple Music / iTunes** | 数值**层级** genre 树（`GET /v1/catalog/{storefront}/genres`）：2 位主类（14 Pop、20 Alternative、21 Rock、7 Electronic、16 Soundtrack、15 R&B/Soul…）+ 4 位子类（1004 Indie Rock、1132 Britpop、1133 Pop/Rock、1250 C-Pop…），storefront 相关；iTunes Search API 每专/每首只返回一个 `primaryGenreName` | **单一主类名**（TW 区本地化为華語流行樂、流行樂、硬搖滾、電子音樂、原聲帶） |
| **MusicBrainz** | 流派是 folksonomy 标签的子集（官方 genre list 里的标签才算 genres），**多值**、可投票；既有粗类（rock、pop、metal）也有细分（mandopop、nu metal，且有 subgenre-of 关系） | 多值、粒度不固定；**Picard 默认不写 genre**，要手动勾选 "Use genres from MusicBrainz"；默认 `Minimal genre usage 90%`（只留票数 ≥ 最高票 90% 的）+ 最多 5 个 → 实际常常只剩 **1 个**最集中的流派 |
| **Spotify** | 无固定受控表：历史 ~6,000+ 细标签（Every Noise），API 的 126 个 genre seeds 已弃用，2025 起改为 ML 关键词标签 | 平台自定，不供发行方填写 |
| **Deezer** | `album.genres` 少量粗类，本地化（本机出口日文） | 粗类，不可靠 |

## 5. 业界共识（回答「一般填写什么维度」）

1. **一个粗类主流派是主流**：Apple/iTunes 每首一个 `primaryGenreName`；DDEX 的 marketing/display genre 是一个主类；Picard 90% 阈值默认把多值收敛到 1 个。
2. **子流派是可选的细化层**，不是必填；细粒度（nu metal、mandopop、pop punk）只在支持多值的平台/MB 上有，跨平台不一致。
3. **多值不是推荐做法**：ID3v2.3 不支持多值，iTunes 对多值 TCON 处理差；老随身听只认单值纯文本 / ID3v1 数字码。
4. **华语没有全球通行的粗类名**：DDEX 只有 MandoPop 作为 Pop 的子类；Apple 在 TW 区把它叫「華語流行樂」；ID3v1 80 码表没有 Mandopop/C-Pop，只能归到 Pop。

## 6. 对照本库的现状与建议

- 本库已有 519 首流派值的写法（Pop/Rock 305、Pop 26、Rock 14、Alternative 9、Blues 88、Funk 2、Progressive Rock 1、A Cappella 6、青少年流行音乐 1…）**正是 Apple/iTunes 风格的粗类名**（Pop/Rock 就是 Apple 子类名），不是 MB 细流派，也不是 ID3v1 编号。
- 目标设备：MusicPlayer.app 读 TCON 文本（`docs/devices.md`）；随身听 MP3 老设备只认 ID3v1 索引或纯文本，**短英文粗类名兼容性最好**；**FLAC 的 Vorbis GENRE 读取尚未实测**。

### 建议口径（推荐）：单一粗类主流派 + 英文 + 自有受控表（约 24 词，Apple 主类/常用子类风格）

- 每个专辑（= 每首缺流派曲目）写 **1 个**粗类值，取自下表；不写多值、不写中文、不写编号。
- 映射：iTunes `primaryGenreName`（TW 繁中）→ 词表；MB genres（mandopop / nu metal / electronic…）→ 词表；两源冲突时取 iTunes 整专匹配值（它本身就是 Apple 体系，和既有值同风格）。

草案词表（24 个）：

| 粗类 | 典型来源（iTunes TW / MB 例子） |
|---|---|
| Pop | 華語流行樂、流行樂、mandopop、c-pop、cantopop |
| Pop/Rock | Pop/Rock（与既有值一致） |
| Rock | 搖滾樂、rock、classic rock |
| Alternative | 另類音樂、alternative、indie rock |
| Hard Rock | 硬搖滾、hard rock |
| Metal | 重金屬、heavy metal、nu metal、metal |
| Punk | 龐克、punk、pop punk |
| Electronic | 電子音樂、electronic、electropop、synthpop、electro、house、techno、trance、dance |
| Funk | funk、disco（Daft Punk 类） |
| R&B/Soul | R&B、soul、contemporary r&b |
| Hip-Hop/Rap | 嘻哈/饒舌、hip-hop、rap、pop rap |
| Jazz | 爵士、jazz、acid jazz |
| Blues | 藍調、blues |
| Country | 鄉村、country |
| Folk | 民謠、folk、singer-songwriter、acoustic |
| Classical | 古典、classical |
| Soundtrack | 原聲帶、soundtrack、film score、trailer |
| Reggae | 雷鬼、reggae |
| Latin | 拉丁、latin |
| World | 世界音樂、world、ethnic |
| Easy Listening | 輕音樂、easy listening、instrumental、new age、ambient |
| Vocal | 人聲、vocal、a cappella |
| Gospel | 福音、gospel |
| Comedy | 喜劇、comedy |

（括号里是映射依据；`Other`、`2013`、`Blues`(Owl City) 等既有错值不在词表内，清洗另议。）

### 不推荐的做法

- 写 MB 细流派多值（nu metal、mandopop、pop punk）→ 老设备/ID3v2.3 展平后变长串，跨平台不一致；且本库既有值不是这个风格。
- 写 iTunes TW 的繁中名（華語流行樂）→ 与既有英文值不一致，且 ID3v1 装不下。
- 写 ID3v1 编号（`(13)`）→ 虽规范允许，但 80 码表过时、无 Electronic/Pop/Rock 细化，工具/播放器支持参差。

### 仍待决定 / 待做

1. 用户确认词表与口径（上面 24 词草案？或改 DDEX 17 类 / 或要 MB 细流派）。
2. **FLAC Vorbis `GENRE` 读取隔离测试**（`__test__/`，A/B 副本 + PCM 校验）——796 首 FLAC 缺流派，写前必须测。
3. 旧错值清洗另议（只补空缺原则下不动）。
4. 按 `docs/runbook.md` 文档回流要求：口径获批后同批更新 runbook §3（来源/规则）与本文件 / probe 文档。
