# Phase 1 小样试跑：指纹命中率（2026-12-27）

## 目的

在投入全量 1405 首之前，用 30 首代表样本实测 AcoustID 指纹匹配的命中率与歧义情况，回答「指纹路线是否可行、自动写入能覆盖多少」。

## 样本（`out/p1/samples.tsv`，不随仓库提交）

| 组 | 类型 | 样本 |
|---|---|---|
| A | 英文、标签较完整 | Avril Lavigne《Let Go (Limited Edition)》CD.1，曲目 01–10 |
| B | 中文、只有歌名/歌手/专辑 | 周杰伦《范特西》全部 10 首 |
| C | 完全无标签 FLAC | Linkin Park 目录下按文件名排序前 10 首（跨多张专辑的散曲） |

流程：`fpcalc -json -length 120` 计算指纹（30/30 成功）→ AcoustID `/v2/lookup`（`meta=recordings+releasegroups+releases+compress`，client = Application API key）→ 取分数与时长差（|候选时长 − 本地时长|）筛选候选。

## 结果

| 组 | 有结果 | 最高分 min / 中位 | 时长差 max | 最佳候选歌名与本地一致* |
|---|---|---|---|---|
| A 英文完整 | 10/10 | 0.970 / 0.985 | 0.93 s | 10/10 |
| B 中文基础 | 10/10 | 0.970 / 0.973 | 0.004 s | 10/10（5 首繁体差异） |
| C 无标签 | 10/10 | 0.935 / 0.977 | 0.70 s | 10/10（2 首需文本消歧，见下） |

\* 「一致」为人工核对语义后判定；A/B/C 共 30 首全部对得上正确的歌名与歌手。粗粒度字符串比对报告 21/30 OK、5 首繁简差异、2 首平票、2 首括号/简称差异，均为可比对语义等价。

## 关键发现

1. **指纹命中率高且分数稳定**：30/30 命中，score 0.935–1.000，时长差全部 < 1s。L1 这一环可行。
2. **「命中指纹」≠「可直接写入」——多候选是常态**：
   - 同名不同版本共存：instrumental、live、remaster 等会同时命中（如 A 组每首都有 instrumental 候选）。
   - 多 releasegroup 共存：同一 recording 出现在原专辑、精选集、纪念版里。
   - 例：周杰伦《简单爱》最高分候选是合辑《80后的青春回忆》，次候选才是《范特西》(2001)。
   - 例：Linkin Park《Faint》最高分候选是《Greatest Hits》(2011)，母专辑《Meteora》(2002) 也在候选中。
   - 例：`Krwlng.flac` 与 `Crawling (Extreme version)` 平票（0.945，340s）。
   - ⇒ **专辑、曲序、年份必须靠 L2 整专匹配 / 首个发行年等约束来选**，不能拿最高分候选直接写。
3. **中文曲目 MusicBrainz 返回繁体**：周杰倫、雙截棍、安靜、對不起、開不了口、愛在西元前、爸我回來了、簡單愛。本地已有标签是简体——只补空缺策略下这些已有值不动；写入空字段时按 D5 决定做繁转简。
4. **目录未必是「一张专辑」**：Linkin Park 目录是跨专辑散曲（Hybrid Theory / Meteora / Reanimation / A Thousand Suns / Minutes to Midnight），整专匹配只适用于确实按专辑组织的目录（Avril、周杰伦多数目录）；散曲目录只能用 L1 + 文本消歧，专辑/曲序大概率留空。
5. **年份是 release 级不是 releasegroup 级**：同一专辑有 2002/2005/2022 等多个发行版；取「首个发行年」需额外查 releasegroup 的 `first-release-date`（`compress` meta 不返回）。
6. `meta` 参数的 `+` 不能被 URL 编码成 `%2B`，否则响应里 `recordings` 为空。
7. AcoustID API 在 curl 下收完响应后连接不关闭会等到超时；Node `fetch` 加超时即可（不影响使用）。

## 结论

- 指纹路线通过：命中 30/30，误差可忽略。**可进入全量**。
- 下一步（Phase 2）：
  1. 全量 `scan`（只读）导出标签快照，按目录分组；
  2. 全量指纹 + AcoustID 查询；
  3. 对「确实是一张专辑」的目录做 L2 整专匹配（曲目集合重合 + 曲序）；
  4. 输出逐文件候选表，再定哪些字段可自动写（L1/L2）、哪些进「待确认」、哪些留空。

## 原始产物（本地，不提交）

`out/p1/`：`samples.tsv`、`fingerprints.json`、`acoustid_raw.json`、`p1_summary.json`。
