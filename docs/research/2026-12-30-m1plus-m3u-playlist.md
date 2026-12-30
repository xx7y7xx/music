# M1 Plus 播放列表（`.m3u`）格式调研（2026-12-30）

## 问题

山灵 M1 Plus 的播放列表能否由电脑侧生成 `.m3u` 导入管理（TODO.md「用 MusicPlayer 管理 M1 Plus 的播放列表」）。
先摸清官方支持的导入方式与 `.m3u` 的实际格式。

## 官方口径（文字证据）

- 山灵官网 M1 Plus 规格页（shanling.com/products/shanling-m1-plus）格式列表包含 `m3u / m3u8`。
- 山灵固件更新说明（en.shanling.com/article/101342，M0 V3.2 / M2X V2.5 / M5s V3.4；Q2 系用户文档口径相同）：
  - 播放列表菜单的「…」里有 **Import / Export playlist**；
  - 导出写到 **TF 卡根目录 `_explaylist_data/`**；
  - 用户自建歌单：把 `.m3u` 放进 `_explaylist_data/`，再到播放列表菜单点 **Import playlists**；
  - 「We recommend to export one playlist from your device and follow its formatting」。
- M1 Plus 没有逐字的格式文档，以实机导出为准（见下）。

## 实机导出证据（2026-12-30 20:47，用户操作）

卡上原来没有 `_explaylist_data/`。用户先在 M1 Plus 上建了歌单 `abc`（6 首，含中文/英文/空格/全角括号路径），
再在播放列表菜单导出；`_explaylist_data/` 下出现机器自己写的 3 个文件：`abc.m3u`、`west life.m3u`、`对比.m3u`
（后两个是机内旧歌单，文件名 `west life` 含空格）。mtime 均显示 `2020-04-08 11:23`（设备时钟/FAT 时间戳如此，非实际写入时间）。

### `abc.m3u` 原始字节特征（414 字节，6 条）

| 项 | 实测 |
|---|---|
| 头 / 指令 | **无 `#EXTM3U`、无 `#EXTINF`**，纯路径一行一条 |
| 路径基准 | **`A:\` 开头的卡根绝对路径**（`A:` 是设备自己的盘符；`A:\` 后即卡根） |
| 分隔符 | **反斜杠 `\`** |
| 编码 | **UTF-8，无 BOM**（中文、全角括号 `（）`、`、`、空格原样） |
| 换行 | **CRLF（`\r\n`）**，每条末尾都有；文件以 CRLF 结束，无空行 |

`abc.m3u` 6 条（`A:\` → 卡上 `/Volumes/NO NAME/`，6 条全部对应到卡上真实存在的文件）：

```
A:\动力火车\迪克牛仔、动力火车 - 让我一次爱个够 (Live).flac
A:\梁静茹.-.[丝路].专辑.(APE)\梁静茹 - 丝路.ape
A:\谢霆锋\谢霆锋-爱.flac
A:\Avril Lavigne\2002.-.Complicated.(CD.Single).[BVCA-29601.Japan]\01. Complicated (The Matrix Mix).flac
A:\Owl City\2007-Of June\01. Hello Seattle(Version 2009).mp3
A:\Westlife（西城男孩）\1999 - Swear It Again\02 - Forever.flac
```

`对比.m3u`（120 字节，2 条）同格式，含 `A:\__test__\周杰伦 – 爱在西元前.flac`（中文 + 空格 + en dash）。

## 首轮自制样本（已被 T5 取代）

导入前自建过 `T1-slash / T2-noslash / T3-backslash / T4-dotdot` 四份「猜格式」样本（带 `#EXTM3U`/`#EXTINF`、
`/` 或 `\` 或 `../` 路径、LF、UTF-8），**未在机上导入测试**；拿到机器导出格式后已删除。

## 实测结果（`T5-exportfmt.m3u`，2026-12-30 20:54 用户回报）

用户插卡重测，**三项全部通过**：

1. 「播放列表 → 导入歌单」能识别并导入 `T5-exportfmt`；
2. 曲目数 4 首、顺序与文件内行序一致（完美的一天 → Get Lucky → Motherboard → Forever）；
3. 4 首均可播放——含中文路径（第 1 首）、同目录连续条目（第 2/3 首）、全角括号 `（西城男孩）` 路径（第 4 首）。

## 结论

- M1 Plus 的 `.m3u` 可完全由电脑侧生成：**照导出格式写（无头无 `#EXTINF`、`A:\` + 反斜杠、UTF-8 无 BOM、CRLF、末尾 CRLF）**
  放进卡根 `_explaylist_data/`，在播放列表菜单「导入歌单」即可；行序即歌单顺序；中文 / 空格 / 全角括号路径无碍。
- 未经实测的不要当结论：首轮「猜格式」的 `#EXTM3U` + `/` 等写法没上机验证，**不要用**；以机器导出为准（`abc.m3u` 为格式样本）。
- 对后续「MusicPlayer 管理歌单」的含义：写回范围可以收窄为只写 `_explaylist_data/` 下的 `.m3u`（不碰音频文件），
  但 `A:` 盘符是设备侧命名；导出的是设备盘符、手写同格式即被接受（本样本即手写），说明写死 `A:\` 可行，换盘符/设备的兼容性未测。
