# Phase 3 准备：L3 人工确认候选 + 封面来源映射（2026-12-27）

## 一、L3 候选（平铺目录 L1，677 首）

### A 组：已有 album 标签 → 在指纹候选里找同名 release-group

- L1 有 album 标签：534 首 / 196 组。其中 **477 首 / 160 组**在候选 RG 里找到同名专辑（全等 365 首、包含 110 首、多 RG 并列 17 首）；36 组 / 57 首未匹配。
- 在「专辑分组」内做 release 共识（与 L2 同一套规则，只是分组键从目录换成 album 标签）：
  - `strong` 20 组（release 曲数 = 本地曲数、曲序无冲突、单一 RG）≈ clean
  - `medium` 133 组（专辑名匹配、曲序不冲突，但本地只是整张专辑的子集，release 曲数 ≠ 本地曲数）
  - `weak` 7 组（只匹配到专辑名，曲序有冲突，只给年份建议，不给曲序）
- 可补：**year +287、track +233**（仅补现有为空的值）。

### B 组：缺 album 标签 143 首（全部有候选专辑选项）

- Backstreet Boys 51、Westlife 27、Pink Floyd 22、许巍 19、Linkin Park 14、Daft Punk 6、动力火车 2、孙燕姿 1、谢霆锋 1。
- 每首给出最多 4 个候选专辑（来自指纹最佳候选的 release-group），并按「非合辑/原声 → Album/EP/Single → 年份早」排序给一个推荐项；需人工逐首确认。

### 确认方式

`out/p3/review.html`（自包含页面）：A 组按专辑一行勾选（可一键选 strong / strong+medium），B 组每首单选候选专辑（可一键采用推荐），点「生成确认 JSON」复制回传即可。未勾选 = 不采用、保持现状。

## 二、封面来源映射（缺封面的 1185 首）

| 来源 | 文件数 | 说明 |
|---|---|---|
| 本地 jpg | 193 | 同目录已有 jpg（周杰伦 14 张专辑、Avril 8 张、梁静茹 3 张） |
| CAA（L2 整专的 release-group） | 340 | `coverartarchive.org/release-group/<mbid>/front-500` |
| CAA（L3-A 匹配到的 release-group） | 368 | 同上；L3-A 确认后生效 |
| iTunes（album 搜索） | 33 | 13 组命中（含 谢霆锋 live、孙燕姿《自选集》、许巍 live 等），标为低置信候选 |
| 无图（CAA 404 / 网络失败） | 94 | |
| 缺专辑信息（B 组 143 + MISS 14） | 157 | 待 L3-B 确认后再补 |

- CAA 探测 127 个唯一 release-group：**117 有图**（8 个 404 无图、2 个网络错误）。
- iTunes 52 个 (artist, album) 键中 13 个有可靠匹配；残留的 album 标签很多是「劲舞团歌曲5」「磨砂高品质论坛」这类非正式合集，本来就无封面可找。
- 应用后内嵌封面：261 已有 + 934 = **1195 / 1446（83%）**；余 251 首留空或后续再议。

### 接口要点

- Cover Art Archive 的 `front-500` 会 302 到 archive.org 节点；偶发 502/超时，重试即可；404 = 该 release-group 无正面图。
- iTunes Search API 带 `country=cn` **返回空**；用默认（US）或 `country=TW`（中文专辑）。`artworkUrl100` 把 `100x100bb` 换成 `600x600bb` 得 600px。
- 写封面时的格式（Phase 4 实施）：FLAC 嵌入 PICTURE block、MP3 写 APIC（Front Cover）—— 先在小样本上验证 exiftool 写法与音频流不变。

## 产物（`out/p3/`，不提交）

`l3_candidates.json`（A/B 组候选与逐文件建议）、`review.html`（人工确认页）、`cover_inputs.json`、`caa_status.json`、`cover_map.json`（逐文件封面来源）、`covers/caa/*.jpg`（117 张）、`covers/itunes/*.jpg`（13 张）。

## 下一步

1. 你在 `review.html` 里勾选并回传确认 JSON。
2. Phase 4：生成 dry-run 补齐报告 → 导出标签快照 → 写入（含确认后的 L3 与封面）→ 写后校验音频流。
