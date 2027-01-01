# 缺歌词补齐：来源与做法调研

- 日期：2026-12-31
- 状态：**已完成（调研 → 方案 A → 2027-01-01 实施写盘 917 首 + app 验收，见 [`docs/plans/2027-01-01-lyrics-backfill.md`](../plans/2027-01-01-lyrics-backfill.md)）；LRCLIB 已采纳，`runbook.md` §5 已同步。**
- 范围：只评估「同名 `.lrc` sidecar」的歌词补齐来源与做法；不改播放器、不改标签、不写 U 盘。

## 1. 背景与缺口

- 曲库（`/Volumes/NO NAME`）：1445 个 FLAC / MP3 中 **174 首有同名 `.lrc`、1271 首缺**（另有 1 个整轨 APE 不在处理范围）。
- 缺口分布（2026-12-31 只读统计，`probe_lrclib.py --list`）：

| 目录 | 缺歌词 | 目录 | 缺歌词 |
|---|---:|---|---:|
| Avril Lavigne | 376 | Linkin Park | 67 |
| Owl City | 153 | 谢霆锋 | 50 |
| Westlife（西城男孩） | 142 | Daft Punk | 33 |
| Pink Floyd（平克·弗洛伊德） | 103 | 动力火车 | 15 |
| 孙燕姿 | 95 | Cooper PlayList | 2 |
| Backstreet Boys(后街男孩) | 84 | 周杰伦 | 1 |
| 南拳妈妈 | 80 | 许巍 | 70 |

- 播放器口径（`docs/runbook.md` §5、`docs/plans/2026-12-27-player.md` §5.5）：歌词与音频**同名同目录** `.lrc`；编码探测 BOM → UTF-8 → GB18030，建议写 UTF-8（无 BOM）；解析 `[mm:ss.xx]` / `[mm:ss.xxx]` 行级时间轴；`[ti:]` 等元信息忽略；纯文本会显示但标「无时间轴」；**歌词不写进音频文件**。

## 2. 约束溯源（git 核对，2026-12-31）

| 说法 | 出处 | 原文 / 性质 |
|---|---|---|
| 「不联网补歌词」 | 首个提交 `ec3502e`（2026-12-27 20:55，CLI 骨架）的 `README.md`「不做的事」 | 「不联网补歌词（已有 `.lrc` 保留不动，**另议**）」 |
| 同上 | `docs/plans/2026-12-27-initial-decisions.md`「未决 / 不在本轮范围」 | 「**歌词**：本轮不联网补；现有 `.lrc` 保留不动，另议。」→ 属**当轮暂缓**，不是永久禁令 |
| 同上被写成「既定」 | `docs/runbook.md` §5（`261b491`，2026-12-29）、P5 / P6 plan | 「当前策略（截至 2026-12-27，未变更）」「既定：不联网补」——是后续阶段把「本轮暂缓」沿用下来的表述 |
| 「不使用非官方华语音乐接口」 | 首个提交 `ec3502e` 的 `AGENTS.md` 硬约束「数据源」、`README.md`「不使用」 | repo 级硬约束，原文：「不使用非官方华语音乐接口」；范围是**数据源 / 写入依据** |
| 上述约束的理由 | `docs/plans/2026-12-27-initial-decisions.md` D2 | 网易云 / QQ 音乐等非官方接口「ToS 风险、随时失效，不作为写入依据」 |

结论：**「不联网补歌词」是首轮聊天的暂缓项（原文明写「另议」），后续 plan 沿用成了「既定不做」；「不用非官方华语接口」则在 AGENTS.md 硬约束里，是 repo 级规则**。要改前者只需新决策；要改后者须改 AGENTS.md（本轮未改）。

## 3. 业界路线对比

| 路线 | 代表 | 覆盖 / 质量 | 授权与成本 | 对本项目 |
|---|---|---|---|---|
| 正版授权库 | Musixmatch（自述为 Spotify、Apple Music、Google 等供词，约 1200 万首 / 250 语言）、Apple Music 的 TTML 歌词 | 最全；支持逐字（word-level） | Musixmatch Pro API：Basic 500 词/天；Grow $199/月；Scale $499/月；Enterprise $2k/月起（<https://about.musixmatch.com/api-pricing>）；**免费层只返回截断片段**；API 条款限非商业、禁止批量下载与缓存（<https://about.musixmatch.com/apiterms>）。Apple 歌词只随 Apple Music 目录 / MusicKit 交付，需开发者令牌与订阅 | ❌ 个人离线曲库不现实 |
| 开放社区库 | **LRCLIB** + 官方客户端 LRCGET；beets `lyrics` 插件、Navidrome 歌词插件均已接入 | 英文很全；中文老歌参差；有行级时间轴，部分条目有逐字 `lyricsfile` | 免 key、公开 API；ToS 允许接入（含商业）但明言「歌词可能受第三方版权保护，使用者自行负责」（<https://lrclib.net/developers/terms>、<https://lrclib.net/terms>） | ✅ 唯一同时合规、免费、可自动化的候选 |
| 聚合 / 非官方平台接口 | lrcmux（<https://lrcmux.dev>，聚合 Deezer / 酷狗 / YouTube Music 等）、Lyricify（QQ 音乐、网易云音乐、酷狗、Musixmatch、Apple Music） | 中文覆盖最好、时间轴最准（QQ 逐字最好；Lyricify 文档自述网易云部分 LRC 不合规范会解析失败） | 依赖非官方接口、无授权、随时失效；lrcmux 上游含华语平台 | ❌ 触碰 AGENTS.md 硬约束，不采用 |
| 本地生成 / 人工 | 人工放同名 `.lrc`（现状）；ASR 转写 + 对齐 | 兜底，文本与时间轴准确率不够 | 离线免费 | 只作 LRCLIB 无结果曲目的后备 |

补充：Genius 官方 API **不提供歌词正文**（只有元数据与 annotation），网页抓取受 Cloudflare / ToS 限制（<https://docs.genius.com>）；Apple 的 TTML 格式是逐字歌词的业界标准（`begin`/`end` + `ttm:agent`，<https://help.apple.com/itc/videoaudioassetguide/en.lproj/itcd7579a252.html>），但本播放器只解析行级 LRC，本轮不需要。

## 4. 开源生态沉淀出的最佳实践

1. **本地优先、绝不覆盖**：Navidrome 0.63 的 `LyricsPriority` 默认 `.ttml,.yaml,.yml,.elrc,.lrc,.srt,.txt,embedded`（本地文件优先，联网插件只做兜底）；beets `lyrics` 默认 `force: no`、`keep_synced: yes`（已有同步歌词不会被纯文本顶掉）。
2. **匹配 = 标题 + 艺人 + 专辑 + 时长**：LRCLIB `GET /api/get` 要求 `track_name + artist_name`，建议带 `album_name + duration`；文档写明「duration is crucial」，只匹配 **±2 秒**内；beets 也强调只有 LRCLIB 后端按时长匹配。
3. **`/api/get` 404 ≠ 没有**：要去掉 `Remaster / Live` 等修饰、改用 `GET /api/search`（最多 20 条、无分页）重查，并**以艺人一致为门槛**（beets 文档记载过纯文本模糊搜索把艺人配错的案例）。本次实测：孙燕姿《不是真的爱我》按本地艺人名查 `get` 404，LRCLIB 中该条艺人写作 `Stefanie Sun (孙燕姿)`，`search` 能命中。
4. **优先同步歌词**：行级时间轴是底线（已定口径：只收带时间轴的，纯文本不算命中）；纯音乐（`instrumental`）跳过；多候选按「艺人匹配 → 标题匹配 → 时长差 → 有无时间轴」排序，版本对不上的交人工。
5. **落盘形态**：同名同目录 `.lrc`、UTF-8 无 BOM；不写进音频（Navidrome 默认优先级支持 `.lrc`；beets 写标签的做法不采用）。
6. **调用纪律**：带可识别的 `User-Agent`（LRCLIB 文档：通用客户端约 45 次/分钟、带标识约 90 次/分钟、注册客户端约 180 次/分钟），遵守 `Retry-After`，可断点续跑；只记录元数据不落歌词正文（本仓测试纪律）。
7. **人机协同**：先出报告、人工过目再写（LRCGET 内置时间轴编辑器；Lyricify 有「歌词标记」把正确匹配固化到服务端；Navidrome 插件可只写 sidecar 不写标签）。

## 5. 本库小样本实测（8 首，2026-12-31，经网页抓取通道）

| 本地曲目 | 结果 | 备注 |
|---|---|---|
| 花海 — 周杰伦（魔杰座，265s） | ✅ `get` 命中，有行级 + 逐字（`hasWordSync: true`） | 正文**繁体**；时长差 1s |
| You Raise Me Up — Westlife（291s） | ✅ `get` 命中，行级 | 艺人大小写 `WestLife` 不影响 |
| Nobody's Home — Avril Lavigne（212s） | ✅ `get` 命中，行级 | |
| Lose Yourself to Dance — Daft Punk（354s） | ✅ `get` 命中，行级 | |
| 不是真的爱我 — 孙燕姿（风筝，241s） | ✅ `search` 命中（`get` 404） | 艺人名变体 `Stefanie Sun (孙燕姿)`；正文**繁体**；时长差 1s |
| 我不知道 — 动力火车（LIVE暴风现场，256s） | ⚠️ 仅有版本不符候选 | 候选 247–254s、其他专辑 / Live 场次 → 人工 / 不写 |
| 浮躁 — 许巍（166s） | ❌ `search` 空 | 库里没有 |
| 勇者之歌 — 谢霆锋（219s） | ❌ `search` 空 | 库里没有 |

旁证：开源车机项目 caravel-music 文档记录对 298 条缺歌词记录抽 12 条：9/12 有候选、8/12 有同步且时长差 ≤3s（作者强调不能外推）；其结论同样指出「华语歌在网易云最全，LRCLIB 冷门曲目常缺」（<https://github.com/yy36295238/caravel-music/blob/main/docs/lyrics-sources.md>）。

网络备注：agent 沙箱直连 `lrclib.net` 不稳定（curl 超时；Python 单请求实测 16–20s 后断连，脚本内置 3 次退避重试后能通）；冒烟 1 首已跑通（`Avril Lavigne/…/01. Complicated (The Matrix Mix).flac` → `get` 命中、行级、`hasWordSync: true`、时长差 1s）。

## 6. 全库只读探测（已完成，2027-01-01 01:42）

- 脚本：`out/lyrics-probe/probe_lrclib.py`（gitignored，只读 U 盘，只写 `out/lyrics-probe/`）
- 方法：`/api/get`（标题 + 艺人 + 专辑 + 时长）→ 404/400 再 `/api/search`（标题 + 艺人）；不保存歌词正文。
- 判定门控（三条全过才算「可写候选」`synced`）：艺人匹配（去空白 / 标点后包含）+ 标题匹配 + 时长差 ≤3s + 有行级时间轴；只有纯文本记 `plain`（按口径不算命中）；有候选但门控不过记 `unsure`（人工）；无候选记 `none`。
- 产物：`results.jsonl`（1271 行元数据）、`summary.json`、`failures.txt`。
- 过程备注：首轮 00:37 在 Avril《17》处因 exiftool 把纯数字标题返回成 int 而崩溃（已修 `text()` 强转，未丢数据）；重跑续跑 01:42 结束，约 2.2–2.9 秒/首。
- 复跑命令（断点续跑，已完成项自动跳过）：

```sh
cd /Users/chenyang/source/music && python3 out/lyrics-probe/probe_lrclib.py >> out/lyrics-probe/probe.log 2>&1; tail -5 out/lyrics-probe/probe.log
```

### 6.1 结果（1271 首，查询 1270；1 首缺标签未查）

| 分类 | 数量 | 占 1271 | 说明 |
|---|---:|---:|---|
| **synced（严格可写候选）** | **923** | **72.6%** | 艺人 + 标题匹配、时长差 ≤3s、有行级时间轴；其中 **623 首另有逐字 `hasWordSync`**；895 首 `/api/get` 直中，28 首靠 `/api/search` |
| synced 但门控未过 | 1 | — | Avril《Keep Holding On (suggested callout hook)》：本地无时长，不算严格命中 |
| plain（只有纯文本，按口径不算命中） | 50 | 3.9% | |
| instrumental（纯音乐） | 40 | 3.1% | |
| unsure（有候选但版本/时长对不上，交人工） | 14 | 1.1% | 例：《Fireflies》本地 192s vs 候选 228s；《Drowning》272 vs 267；Pink Floyd《Money》163 vs 284（单曲版） |
| none（LRCLIB 无候选） | 242 | 19.0% | |
| no_tags（缺标签未查） | 1 | — | `Linkin Park、Bun B - Roads Untraveled - 混音版.flac` |

严格命中率（strict / 已查询 1270）= **72.7%**；严格命中里时长差：0s 629、1s 189、2s 101、3s 4。

### 6.2 按歌手（英文 / 中文差异是主要发现）

| 目录 | 缺 | synced | 占比 | plain | inst | unsure | none |
|---|---:|---:|---:|---:|---:|---:|---:|
| Avril Lavigne | 376 | 356 | 95% | 11 | 1 | 0 | 8 |
| Westlife（西城男孩） | 142 | 137 | 96% | 1 | 0 | 0 | 4 |
| Owl City | 153 | 125 | 82% | 2 | 19 | 2 | 5 |
| Linkin Park | 67 | 63 | 94% | 0 | 0 | 0 | 3（+1 no_tags） |
| Pink Floyd（平克·弗洛伊德） | 103 | 80 | 78% | 5 | 9 | 4 | 5 |
| Backstreet Boys(后街男孩) | 84 | 76 | 90% | 3 | 0 | 1 | 4 |
| Daft Punk | 33 | 24 | 73% | 0 | 9 | 0 | 0 |
| 孙燕姿 | 95 | 17 | 18% | 2 | 0 | 2 | 74 |
| 南拳妈妈 | 80 | 22 | 28% | 14 | 0 | 0 | 44 |
| 许巍 | 70 | 3 | 4% | 3 | 0 | 1 | 63 |
| 谢霆锋 | 50 | 14 | 28% | 8 | 2 | 3 | 23 |
| 动力火车 | 15 | 6 | 40% | 0 | 0 | 1 | 8 |
| 周杰伦 | 1 | 1 | 100% | 0 | 0 | 0 | 0 |
| Cooper PlayList | 2 | 0 | 0% | 1 | 0 | 0 | 1 |

- **英文 7 组 958 首：严格命中 860（89.9%）**，绝大多数 `get` 一次命中、时长差 ≤2s。
- **中文 7 组 313 首：严格命中 63（20.1%）**；`none` 213 首占中文缺口的 68%。
- 中文命中：孙燕姿 17、南拳妈妈 22、许巍 3、谢霆锋 14、动力火车 6、周杰伦 1。

### 6.3 结论

- **只接 LRCLIB**：可写候选 923 首（缺歌词 1271 → 剩 348 首无可用同步歌词：none 242、plain 50、instrumental 40、unsure 14、no_tags 1、门控未过 1；其中 instrumental 40 本就不需要歌词）。英文基本能补齐；中文只能补 63 首，八成仍缺。
- 中文要再往上只有三条路：放宽「非官方华语接口」（需改 AGENTS.md 硬约束，未改）、人工补、本地 ASR；维持现约束则建议接受现状 + 人工。

## 7. 已确认口径与待定

**用户已确认（2026-12-31）**

- 中文歌词写入前**转简体**（沿用 D5「中文结果繁转简」口径；LRCLIB 中文条目大量为繁体）。
- **只接受带时间轴的 LRC**；纯文本不算命中、不写入。

**待定**

- 来源边界：维持 AGENTS.md「不使用非官方华语音乐接口」→ 只接 LRCLIB；若放宽需改 AGENTS.md 硬约束（本轮未改，等用户决定）。
- 写入策略与分级（是否 L1 自动写 / 全部人工确认）、`runbook.md` §5 改写、是否立 plan：等全库探测数字出来后再议。
