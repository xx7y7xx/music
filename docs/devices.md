# 设备标签兼容性记录

本仓库写标签的**目标设备**清单，以及各设备实测遵守的标签标准。写新字段 / 换设备前先对照本表；表里没有的设备，先按 §6 测一遍再写。

- 测试方法与证据：`docs/plans/2026-12-28-p5-remaining-fixes.md` 的 T4 小节（A/B/C 三副本法）
- 记录约定：✅ 实测显示/读取 · ❌ 实测不显示/不读 · — 未测或不适用；每条附日期

## 1. 设备清单

| 设备 | 品牌 / 型号 | 类型 | 读取方式 | 备注 |
|---|---|---|---|---|
| 随身听 | **Shanling（山灵）M1 Plus**（用户确认 2026-12-28） | 便携 MP3 播放器 | TF 卡在播放器内，经播放器 USB 大容量存储模式挂载为 `/Volumes/NO NAME`（FAT32） | 主要目标设备之一；USB 识别信息见 §4 |
| MusicPlayer.app | 本仓库 `player/`（自制） | macOS 应用 | 只读扫描 U 盘 | 代码即证据 |

## 2. 年份字段兼容性（2026-12-28 实测）

| 设备 | ID3v2.3 `TYER` | ID3v2.4 `TDRC` | `TXXX:Year` | ID3v1 `Year` | 结论 |
|---|---|---|---|---|---|
| 随身听 | ✅ 显示 2009 | — 未测 | ❌ 显示「年代未知」 | — 未单独测（B 已显示即够用；C 与 B 结果相同） | **只认标准 `TYER`** |
| MusicPlayer.app | ✅ 读（`player/Sources/PlayerCore/ID3Reader.swift:99`） | ✅ 读（同处） | ❌ 不读（同文件第 85 行白名单不含 TXXX） | ❌ 不读 | 读 v2.3 `TYER` 与 v2.4 `TDRC`；不读 TXXX |

测试样本（2026-12-28 22:05 用户实测随身听；U 盘 `__test__/t4-year/` 三副本，校验记录 `out/p5/t4-verify.json`）：

| 副本 | 年份写法 | 随身听显示 |
|---|---|---|
| A 原样（Fireflies 原文件） | 仅 `TXXX:Year=2009`（无 TYER / TDRC，ID3v1 Year 空） | 年代未知 |
| B | + `TYER=2009`（保留 TXXX:Year；ID3v1 Year 仍空） | 2009 |
| C | `TYER=2009` + 删 `TXXX:Year` + `ID3v1 Year=2009` | 2009 |

基线对照：`南拳妈妈-香草吧唧`（`TYER`）→ 随身听显示 2004。

**写入规则**：年份一律写标准帧（ID3v2.3 `TYER`；v2.4 文件写 `TDRC`），**不要只写 `TXXX:Year`**。P4 之后全库 246 个 MP3 里，232 首 `TYER` + 3 首 `TDRC` 在标准帧，8 首只在 `TXXX:Year`（2026-12-28 Phase 5 T4 已写回 `TYER`），3 首完全没有年份帧。

## 3. 其他字段兼容性

| 字段 | 随身听 | MusicPlayer.app | 备注 |
|---|---|---|---|
| 标题 / 歌手 / 专辑 / 曲序 | — 未系统测 | ✅ 读 v2.3 / v2.4 | — |
| 封面 | — 待实测 | ✅ FLAC PICTURE / MP3 APIC | 老设备对大封面可能不显示或卡顿，见 `docs/research/2026-12-28-p4-apply.md` 遗留风险 |
| 流派 | — 未测 | ✅ 读 TCON | 空串 / 纯空白 / 字面 `None` 算缺失（`TagNormalizer`） |
| 歌词 `.lrc` | — 不适用 | ✅ 同名 `.lrc`（UTF-8 / UTF-16 / GBK 探测） | 不是标签字段 |

## 4. 怎么查随身听品牌 / 型号

- 机身背面 / 底部铭牌、设备设置里的「关于 / 系统信息」、包装盒。
- 插到 Mac 上（若是 USB 读卡器 / 大容量存储模式）：
  - `ioreg -p IOUSB -l -w 0 | grep -iE "USB Product Name|USB Vendor Name|USB Serial Number"`
  - `diskutil list external` / `diskutil info /Volumes/<卷名>`
  - 注意：USB 描述符常只报主控名（如 Actions / ATJ / Rockchip），不能替代铭牌。

**随身听 USB 识别信息（2026-12-28 22:16 本机读取）**

| 项 | 值 |
|---|---|
| 厂商字符串（USB Vendor Name） | `shanling` |
| 产品字符串（USB Product Name） | `composite-storage` |
| 序列号字符串 | `shanling-storage` |
| VID / PID | `1317` / `42149`（0x0525 / 0xA4A5） |
| bcdDevice | `256`（0x0100，1.00） |
| 速率 / 类 | USB 2.0 高速 480 Mb/s；`bDeviceClass 0` |
| 媒体名（diskutil） | `File-Stor Gadget` |
| 卷 | FAT32，卷名 `NO NAME`，63.8 GB（挂载 `/Volumes/NO NAME`，即曲库所在 TF 卡） |

- PID 0xA4A5 + `composite-storage` 是 Linux USB gadget 大容量存储的通用标识，**不含具体型号**；型号 **M1 Plus** 由用户确认（2026-12-28）。

## 5. 播放列表 `.m3u`（2026-12-30 实测）

| 项 | 随身听（Shanling M1 Plus） |
|---|---|
| 存放位置 | TF 卡根目录 `_explaylist_data/` |
| 启用方式 | 播放列表菜单「导入歌单」（导入后出现在机内歌单列表；导出也写回此目录） |
| 文件内容 | **无 `#EXTM3U` / `#EXTINF`**，一行一条纯路径；行序即歌单顺序 |
| 路径写法 | `A:\` + 卡根相对路径，反斜杠 `\` 分隔（`A:` 为设备盘符；手写同样格式可直接导入） |
| 编码 / 换行 | UTF-8 无 BOM；CRLF，含末行 |
| 已验证 | 中文 / 空格 / 全角括号 `（）` 路径、多级目录、同目录连续条目、顺序保持（4 首样本全过） |

- 证据与原始字节：`docs/research/2026-12-30-m1plus-m3u-playlist.md`（机器导出样本 `abc.m3u` + 手写样本 `T5-exportfmt.m3u`）。
- 未测：`#EXTM3U` / `#EXTINF` / 正斜杠 / `../` 相对路径等写法（别用）；换设备/盘符差异。

## 6. 新设备验证流程

1. **零写入基线**：拿「年份在 `TYER`」和「年份只在 `TXXX:Year`」各一首，插设备看显示（前者应显示年份、后者应「年代未知」；若反过来，说明设备读 TXXX）。
2. **隔离测试**：在 U 盘 `__test__/<设备名>/` 放同一首 A/B/C 三副本（原样 / `+TYER` / `TYER` + 删 TXXX + `ID3v1 Year`），校验 PCM MD5 写前后一致。
3. 把设备上读到的结果填进 §2（带日期），再决定写入配方。
4. 正式写盘按 AGENTS.md 纪律：快照 → 写 → PCM 校验 → exiftool 读回。
