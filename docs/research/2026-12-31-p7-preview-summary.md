# 2026-12-31 P7 流派预览结果汇总（P7-2）

> 来源：`out/p7/preview.json`（只读预览，未写盘）；运行 `python3 out/p7/genre_preview.py`，282/282 组完成，`errors=0`，耗时 10492s（2h54m52s），完成于 2026-12-31 15:04。
> 口径与流程见 [`docs/plans/2026-12-31-p7-genre-backfill.md`](../plans/2026-12-31-p7-genre-backfill.md)。本文件是 P7-3 写入决定前的依据快照。

## 1. 总览（n=1,058 首 = 缺流派 927 + 错值清洗 131）

| 结果 | 组数 | 首数 | 其中缺流派 | 其中清洗 | 可写性（按计划 §4） |
|---|---|---|---|---|---|
| high：iTunes 整专匹配，已映射 | 125 | 697 | 595 | 102 | 可自动写 |
| medium：MusicBrainz release-group | 50 | 139 | 123 | 16 | 抽查后可写 |
| low：MusicBrainz artist | 87 | 193 | 181 | 12 | 仅建议，需用户确认 |
| 未映射：无来源 | 18 | 24 | 23 | 1 | 留空 |
| 未映射：iTunes 返回 `原創音樂`（不在映射表） | 2 | 5 | 5 | 0 | 留空 / 待定 |
| **合计** | **282** | **1,058** | **927** | **131** | — |

- 另有 8 首（5 组内）已有规范流派，记在 `keepPaths`，不动。
- 静态规范（`staticNorm`）：388 首，其中 **31 首写法变更**、357 首不变。
- `__test__/周杰伦 – 爱在西元前.flac` 落在 周杰伦《范特西》组（iTunes high → `Pop`）。

## 2. 映射结果分布（已映射 1,029 首）

| 粗类 | 首数 |
|---|---|
| Pop | 723 |
| Rock | 146 |
| Electronic | 87 |
| Soundtrack | 24 |
| Hard Rock | 21 |
| Metal | 12 |
| Alternative | 9 |
| Punk | 4 |
| Hip-Hop/Rap | 1 |
| Blues | 1 |
| Folk | 1 |

## 3. 清洗组结果（131 首，15 组）

| 组 | 首数 | 旧值 | 新值 | 来源 / 置信度 |
|---|---|---|---|---|
| 南拳妈妈《优の良曲 南搞小孩》 | 25 | `Blues` / `Other` | Pop | iTunes high |
| 南拳妈妈《决斗巴哈》 | 9 | `Blues` / `Other` | Pop | iTunes high |
| Avril Lavigne《Avril Lavigne》 | 16 | `2013` | Rock | MB RG medium |
| Owl City《All Things Bright And Beautiful》 | 13 | `Blues` | Electronic | iTunes high |
| Owl City《Cinematic》 | 13 | `Blues` | Pop | iTunes high |
| Owl City《Maybe I'm Dreaming》 | 12 | `Blues` | Electronic | iTunes high |
| Owl City《Ocean Eyes》 | 7 | `Blues` | Electronic | iTunes high |
| Owl City《Of June》 | 7 | `Blues` | Electronic | iTunes high |
| Owl City《The Midsummer Station (Acoustic) - EP》 | 4 | `Blues` | Pop | iTunes high |
| Owl City《Ocean Eyes (Deluxe Edition)》 | 3 | `Blues` | Electronic | iTunes high |
| Owl City《The Midsummer Station》 | 3 | `Blues` | Pop | iTunes high |
| Westlife《Gravity》 | 6 | `A Cappella` | Pop | iTunes high |
| Owl City《Mobile Orchestra(Track By Track Commentary)》 | 10 | `Blues` | Pop | MB artist low |
| Owl City《The Best of Owl City》 | 2 | `Blues` | Pop | MB artist low |
| Owl City《The Croods (Music from the Motion Picture)》 | 1 | `Blues` | （未映射，留旧值） | none |

- 旧值 4 类（`Blues` 88、`Other` 21、`2013` 16、`A Cappella` 6）全部进组；最终口径（high+medium+low 全写 + 原声人工 `Soundtrack`）下 131/131 首全部改正（《The Croods》1 首按人工 `Soundtrack` 清洗）。
- Owl City 同艺人跨专辑不一致（iTunes 结果）：《Ocean Eyes》系 ↔ Electronic，《Cinematic》《The Midsummer Station》系 ↔ Pop；属不同发行版的实际流派差异，不阻写。

## 4. low 置信度分布（87 组 / 193 首，MB artist 整体风格）

| 艺人 | 组 | 首 | 映射 |
|---|---|---|---|
| Pink Floyd | 16 | 41 | progressive rock → Rock |
| Owl City | 2 | 24 | pop → Pop（含上表清洗 12 首） |
| 孙燕姿 | 5 | 22 | mandopop → Pop |
| 许巍 | 5 | 17 | rock → Rock |
| Backstreet Boys | 6 | 11 | pop → Pop |
| 动力火车 | 2 | 11 | ballad → Pop |
| 谢霆锋 | 10 | 11 | cantopop → Pop |
| Westlife / WestLife | 8 | 17 | pop → Pop |
| Linkin Park（7 组 + 4 个合作组） | 11 | 13 | nu metal → Metal 12 首；hip hop → Hip-Hop/Rap 1 首 |
| Avril Lavigne | 1 | 4 | pop punk → Punk |
| 迪克牛仔 | 4 | 4 | mandopop → Pop |
| 周杰伦合作曲（6 个署名） | 8 | 8 | mandopop → Pop |
| 谢霆锋合作曲（蔡卓妍 / 欧豪 / 容祖儿 / 王杰） | 4 | 4 | cantopop → Pop |
| Twins / 容祖儿 / 韩红 | 3 | 4 | cantopop / ballad → Pop |
| Daft Punk | 2 | 2 | electronic → Electronic |

说明：low 是艺人级流派，不是专辑级；方向均合理（如 Pink Floyd → Rock、Linkin Park → Metal）。

## 5. 未映射清单（20 组 / 29 首，建议留空）

| 艺人 / 专辑 | 首数 | 说明 |
|---|---|---|
| Daft Punk《TRON: Legacy (Original Motion Picture Soundtrack)》+《TRON : Legacy》 | 4 + 1 | iTunes 返回 `原創音樂`（不在 `RAW_MAP`）；实际是电影原声 → 用户确认写 `Soundtrack` |
| Owl City《The Croods (Music from the Motion Picture)》 | 1 缺 + 1 清洗 | 无来源；同为电影原声 → 用户确认写 `Soundtrack`（同专辑另 22 首 Alan Silvestri 组已是 iTunes high `Soundtrack`） |
| Backstreet Boys《This Is Us(Deluxe Version)》 | 3 | 无来源（同专辑非 Deluxe 组 medium 已有） |
| WestLife / Westlife 相关 6 组（Turnaround、真爱无敌、Magic Ballads、Swear It Again EP、Hits 58、B-Sides…） | 9 | 无来源（多为 EP/精选/拼盘；同艺人其它专辑已有值） |
| Various Artists 合辑 ×2、游戏原声《CS音乐》、公主日记、日韩游戏《劲舞团歌曲5》、Linkin Park《Reanimation》合作曲、Roary、狼戈、石头乐队《红星一号》、光明之门 | 13 | 无来源，按计划留空 |

## 6. medium 中的薄弱证据组（供抽查，共 6 组 12 首）

| 组 | 首数 | 映射 | MB RG genres | 备注 |
|---|---|---|---|---|
| Westlife《What Makes a Man》 | 1 | `Blues` | `[blues:1]` | 单曲，仅 1 票，明显偏离；若写 medium 建议此首改判/留空 |
| Backstreet Boys《We've Got It Goin' On》 | 1 | `Electronic` | `[europop:3, electronic:2, pop:2, house:1]` | `europop` 未入表，electronic 与 pop 同票按顺序取 electronic；按流派更近 Pop |
| Backstreet Boys《Bigger》 | 1 | `Electronic` | `[electronic:1, house:1, pop:1, synth-pop:1]` | 各 1 票，可接受 |
| Pink Floyd《Apples and Oranges》 | 1 | `Pop` | `[pop:1, psychedelic rock:1, rock:1]` | 单曲，三票并列取 pop；更近 Rock |
| Backstreet Boys《Inconsolable》《Drowning》等 | 1 | `Pop` | 单票 | 可接受 |
| Owl City《When Can I See You Again》 | 1 | `Pop` | `[j-pop:2, ...]` | 可接受 |

其余 medium 为整专（Avril《Avril Lavigne》29 首 Rock、周杰伦《Jay》10 首 Pop、孙燕姿《逆光》11 首 Pop、Pink Floyd 各专辑共 29 首 Rock、Westlife / WestLife 单曲与专辑共 21 首 Pop、Linkin Park 10 组 13 首等），证据与方向均合理。

## 7. P7-3 用户确认结果（2026-12-31）

1. **medium 139 首**：写入并修正 3 首异常 —— `Westlife《What Makes a Man》` **跳过留空**、`Backstreet Boys《We've Got It Goin' On》`→`Pop`、`Pink Floyd《Apples and Oranges》`→`Rock`（`Backstreet Boys《Bigger》` 保留 `Electronic`）；实际写入 138 首。
2. **low 193 首**：全部写入。
3. **原声 7 首**：`TRON: Legacy` 5 首 + `The Croods` 2 首人工定 `Soundtrack`。
4. **`__test__` 1 首**：跳过。

→ 写入计划 **1065 个文件**：fill 903 + cleanup 131 + static 31（FLAC 823 / MP3 242）；跳过 24 首（未映射非原声 22 + `__test__` 1 + `What Makes a Man` 1）。计划文件 `out/p7/apply/apply_plan.json`，写盘脚本 `out/p7/genre_apply.py`，执行与回滚命令见计划文档 §10。
