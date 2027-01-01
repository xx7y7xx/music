# 2027-01-01 歌词补齐（方案 A：LRCLIB 只补空缺）计划

> 状态：**已完成（2027-01-01 08:02 写盘 + 08:15 app 验收通过）**：fetch ok 917（L1 889 / L2 28，ts_overrun 6 不写）→ apply 917/917（14 秒、0 失败）→ verify 0 失败；磁盘 `.lrc` 174→1091（新增 = manifest 集合）、旧 174 sha 未变、917 个 UTF-8 无 BOM + CRLF + 可解析、音频 size/mtime 未变；app 重扫缺歌词 **1272 → 355**；3 首沉浸页抽检通过（英文×2 行高亮跟随；孙燕姿《不是真的爱我》简体 + 高亮）；`rollback --dry-run` 列 917。文档：runbook §5、README、research、devices.md §7 已回流。未提交。
> 前置调研：[`docs/research/2026-12-31-lyrics-sources-research.md`](../research/2026-12-31-lyrics-sources-research.md)（§6 全库探测；§7 已确认口径）
> 相关规则：[`AGENTS.md`](../../AGENTS.md)（只补空缺、显式失败、写前快照、文档回流）、[`docs/runbook.md`](../runbook.md) §5
> 口径（用户 2026-12-31 确认）：只走 **LRCLIB**（维持「不使用非官方华语接口」）；中文写入前**繁转简**；**只接受带时间轴**的 LRC（纯文本不算命中、不写）

## 1. 一句话

对全库探测得到的 **923 首严格命中**，按记录的 LRCLIB `id` 用 `GET /api/get/{id}` 逐条重取行级 `syncedLyrics` → 只对歌词正文繁转简 → 写成与音频**同名同目录**的 `.lrc` sidecar（UTF-8 无 BOM、CRLF）。**只新建**：不动音频、标签、文件名，不动已有 174 个 `.lrc`；先出报告，用户确认后才写盘；写后校验、可回滚。

## 2. 输入与范围（来自 2026-12-31 全库探测，1271 首缺歌词）

| 探测分类 | 数量 | 本轮处理 |
|---|---:|---|
| **L1**：`via=get` + 严格门控（艺人匹配 + 标题匹配 + 时长差 ≤3s + 行级时间轴） | **895** | ✅ 可写 |
| **L2**：`via=search` + 同一门控 | **28** | ✅ 可写，报告单列抽查 |
| synced 但门控未过（Avril《Keep Holding On (callout hook)》无时长） | 1 | ❌ 不写 |
| plain（只有纯文本） | 50 | ❌ 不写（口径：只收带时间轴） |
| instrumental（纯音乐） | 40 | ❌ 不写 |
| unsure（有候选、版本/时长对不上） | 14 | ❌ 不写，列清单交人工 |
| none（LRCLIB 无候选） | 242 | ❌ 不写 |
| no_tags（缺标题/歌手，未查） | 1 | ❌ 不写 |

- 输入文件：`out/lyrics-probe/results.jsonl`（gitignored，1271 行，只含元数据不含歌词）。缺失 → 脚本显式报错「先跑探测」。
- 923 条严格命中全部带 `id`（895 get + 28 search）与本地时长，满足取词前提。
- 写盘后预期：缺歌词 1271 → **348**（含 instrumental 40 本就不需要词）。

## 3. 取词与校验（`fetch`，联网，只写本地 `out/lyrics-apply/`）

- **按 ID 取**：逐条 `GET https://lrclib.net/api/get/{id}`（不再重新搜索，避免结果漂移；探针快照里的 `id` 是稳定主键）。
- 逐条校验，任一不过 → 记 `drift` / `invalid`，**不写**、不换候选、不重新搜索（不兜底），列进报告：
  1. 返回 `id` 与快照相同；`trackName / artistName / albumName` 去首尾空白后与快照一致；
  2. 返回 `duration` 与快照 `cand_dur` 差 ≤1s；
  3. `instrumental == false`；`syncedLyrics` 非空；
  4. 解析后（复刻 `LrcParser` 规则）至少 1 行「有时间戳且有非空正文」；出现行内逐字标签（`<mm:ss.xx>` 形式）→ `invalid` 交人工（播放器不解析逐字，不写进去当字面文本）。
- 请求纪律（同探测脚本）：`User-Agent: music-lyrics-apply/0.1 ( https://github.com/xx7y7xx/music )`；间隔 0.8–1.0s + 抖动；429 按 `Retry-After`、5xx/断连退避重试；**断点续跑**（`staged.jsonl` 已有且非 error 的跳过）；连续 3 次错误中止并提示重跑。
- 耗时：923 个请求 ≈ **15–20 分钟** → 按「>30–60 秒交用户终端」规则，由用户跑（命令见 §8）。
- 产物 `out/lyrics-apply/staged.jsonl`（gitignored）：每条 = 探针元数据 + LRCLIB 原 `syncedLyrics` 的 sha256 + 转换后文本（本地暂存，**不进 git**）。

## 4. 文本处理（繁转简 + 规范化）

- **只对歌词正文做 `zhconv.convert(s, 'zh-hans')`**（沿用 P3 / P7 的 `out/p2/pylib/zhconv`；模块缺失 → 显式报错并给 `python3 -m pip install --target out/p2/pylib zhconv`）。
  - 行首连续时间标签 `[mm:ss.xx]`（可多个）原样保留，只转换标签之后的正文；`[ti:] / [ar:] / [al:]` 等元信息若有，只转其值。
  - 不改写、不删行：作词/作曲行、空行、`[offset:]` 等保持原样（播放器会自动忽略无时间轴/元信息行）。
- **不做**：不翻译、不改标点、不删 credit 行、不重排/校正时间轴、不补 `[ti:]`/`[ar:]` 等元信息、不写 `[by:]` 来源标记（来源只记在 manifest / 报告，不污染歌词）。逐字（`hasWordSync` 623 首）**不用**，只写行级 `syncedLyrics`。
- 输出字节：**UTF-8 无 BOM**（runbook 建议）；换行统一 **CRLF**（磁盘现有 174 个 `.lrc` 中 166 个是 CRLF；播放器 `isNewline` 两种都认）；文件以单个 CRLF 结尾。
- **M1 Plus 兼容性（已实测通过，2027-01-01 02:13）**：实测样本 `__test__/m1plus-lyrics/` 四组全部正常——A UTF-8 无 BOM、B UTF-8 带 BOM、C GBK（均 CRLF）都能正常显示歌词与高亮，D 中文 + 空格 + 全角括号长文件名同名匹配 OK；M1 Plus 只读外置同名 `.lrc`、不读内嵌歌词（社区证据，未实测）。**默认配方确认：UTF-8 无 BOM + CRLF**，对 MusicPlayer.app 与 M1 Plus 双端兼容，不改参数。详见 `docs/devices.md` §7。
- 统计进报告：涉及繁转简的曲目数、改动行数 / 字数、样例。

## 5. 写盘门槛（`apply` 前逐条再校验，全过才写）

1. 目标 `.lrc` 不存在（写前一刻再查一次；已存在 → `exists` 跳过，**绝不覆盖**）；
2. 音频文件仍存在，`size + mtime` 与写前快照一致（防探测/取词期间 U 盘内容变了）；
3. `staged` 文本的 sha256 与记录一致（防本地缓存被动过）；UTF-8 严格可解码；
4. 解析检查：≥1 行「时间戳 + 非空正文」；无控制字符（除 CRLF）；
5. 最晚时间戳 ≤ 本地时长 + 5s（超了 → `ts_overrun`，不写、交人工）。

任何一条不过：该条跳过并记入失败清单，其余继续；不允许静默跳过（日志 + 报告都有计数与明细）。

## 6. 落盘、校验与回滚

- **写前快照** `manifest-before.json`：923 首音频的 `size + mtime`、目标 `.lrc` 是否已存在、全库既有 174 个 `.lrc` 的 sha256。
- **只新建**：同目录写临时文件 `.lrc.tmp-<pid>` → flush + fsync → 再确认目标不存在 → `os.replace` 到目标 → 尽力 fsync 目录。
- **写入清单** `manifest.json`：目标相对路径、LRCLIB id、级别（L1/L2）、写前快照字段、`sha256(syncedLyrics 原文)`、`sha256(写入字节)`、字节数、行数、最晚时间戳、时长差、繁转简改动数、时间戳。
- **`verify`**：目标数 = 预期；每个文件 sha256 与 manifest 一致；UTF-8 严格解码 + 解析通过；音频 `size + mtime` 与 before 一致；原有 174 个 `.lrc` 的 sha256 未变；输出核对摘要。
- **`rollback`**：按 manifest 逆序删除 `.lrc`——**仅当**文件仍存在且 sha256 等于 manifest 里的写入字节 sha256 才删；被改过的列 `modified` 不动；不碰音频。支持 `--dry-run` 只列不删。

## 7. 工具布局（gitignored，沿用 `out/` 先例；不动 `src/` CLI 骨架）

- 脚本：`out/lyrics-apply/lyrics_apply.py`（Python 标准库 + `out/p2/pylib/zhconv`）
- 子命令：`fetch`（联网取词+转换+校验 → staged）、`report`（本地出 HTML/JSON）、`apply`（写盘）、`verify`、`rollback`
- 产物（全在 `out/lyrics-apply/`）：`staged.jsonl`、`report.html`、`report.json`、`manifest-before.json`、`manifest.json`、`failures.txt`、`fetch.log`、`apply.log`

## 8. 执行步骤与命令

```sh
# 1) 取词 + 繁转简 + 校验（约 15–20 分钟；可中断续跑）
cd /Users/chenyang/source/music && python3 out/lyrics-apply/lyrics_apply.py fetch >> out/lyrics-apply/fetch.log 2>&1; tail -3 out/lyrics-apply/fetch.log

# 2) 出报告（本地，秒级）→ 打开 out/lyrics-apply/report.html 看
python3 out/lyrics-apply/lyrics_apply.py report

# 3) 用户看过报告并明确说「写」之后：写盘 + 校验（约 1–2 分钟）
python3 out/lyrics-apply/lyrics_apply.py apply >> out/lyrics-apply/apply.log 2>&1 && python3 out/lyrics-apply/lyrics_apply.py verify >> out/lyrics-apply/apply.log 2>&1; tail -3 out/lyrics-apply/apply.log
```

## 9. 报告里给你看什么（`report.html`，本地）

- 汇总：可写 923（L1 895 / L2 28）；排除 348 的分类计数
- 按歌手：可写 vs 排除（英文 / 中文一眼可见）
- 繁转简：影响条数、改动字数、10 条「原 → 简」样例
- 随机 20 首（固定 seed）首尾对照（前 3 行 / 后 3 行）
- 异常清单：`drift` / `invalid` / `ts_overrun`；人工清单：unsure 14 逐条（标题 - 艺人 - 候选 - 本地/候选时长差）
- 全量明细 `report.json`

## 10. 不做 / 边界

- 不改音频、标签、文件名、目录结构；不碰已有 174 个 `.lrc`（GBK / UTF-8 原样保留）
- 不写 plain 50、unsure 14、none 242、instrumental 40、no_tags 1、门控未过 1
- 不接非官方华语接口（AGENTS.md 硬约束未改）；中文八成仍缺是已知，另议
- 不写逐字歌词、不翻译、不校正时间轴
- 歌词正文不进 git（staged / 报告只在 gitignored 的 `out/lyrics-apply/`）

## 11. 验收清单

- [x] M1 Plus 上机验证（A/B/C/D 样本，2027-01-01 02:13 全部正常）→ 配方确认 UTF-8 无 BOM + CRLF（`docs/devices.md` §7）
- [x] `fetch`：917 ok（L1 889 / L2 28）、ts_overrun 6、drift/invalid/error 0（2027-01-01 02:58）
- [x] `report`：`report.html` 已生成（07:57），含随机 20 首、繁简「原→简」对照、异常/排除清单
- [x] `apply`：written 917 / already 0 / exists 0 / failed 0（14 秒）
- [x] `verify`：fails 0（manifest 917 / audio 917 / old_lrc 174 / new_lrc 917）；另独立只读复核通过
- [x] app 重扫：缺歌词 **1272 → 355**（1272 − 917）；抽检 3 首沉浸页：Westlife《You Raise Me Up》高亮 2→4 行、Linkin Park《Numb》0:15 无高亮（首句 21.58s）→ 0:30 高亮第 2 行、孙燕姿《不是真的爱我》简体 + 0:29 高亮第 1 行；问题面板读数一致
- [x] `rollback --dry-run`：would_delete 917 / modified 0 / missing 0（未实际删除）
- [x] 文档回流：runbook §5、README「不做的事」、research 状态、devices.md §7、本 plan 已更新（未提交）

## 12. 待你拍板的小项（都有默认值，可只回「按默认」）

| 项 | 默认 |
|---|---|
| L2（28 首 `search` 命中） | 与 L1 同批可写，报告单列抽查（与 AGENTS「L2 可写、进报告抽查」一致） |
| 换行 | CRLF（磁盘 166/174 现状） |
| 编码 | UTF-8 无 BOM |
| 元信息标签 `[ti:]` / `[ar:]` | 不写，只保留 LRCLIB 原内容（转简体） |
| 最晚时间戳容差 | > 本地时长 +5s → 不写，交人工 |
| 时间轴偏移修正 | 不做（与 LRCLIB 原时间轴一致） |

## 13. 收尾（2027-01-01 08:15）

- 已写入 **917 首**同名 `.lrc`（UTF-8 无 BOM + CRLF，正文繁转简）；app 重扫缺歌词 **1272 → 355**；中间产物与证据在 `out/lyrics-probe/`、`out/lyrics-apply/`（gitignored，含 `manifest.json`、`report.html`、`staged.jsonl`，不入 git）。
- 遗留 / 人工项：
  - **6 首 `ts_overrun`** 不写、待人工（`out/lyrics-apply/fetch_failures.txt`）：Daft Punk《Around The World》《Technologic》《One More Time (Short Radio Edit)》、Linkin Park《New Divide》、Pink Floyd《In the Flesh?》（2011 Remaster / Live）。
  - **355 首仍缺歌词**：none 242、plain 50（口径不收纯文本）、instrumental 40（本不需词）、unsure 14、ts_overrun 6、no_tags 1、门控未过 1、`__test__` 1；中文占多数（孙燕姿 78、许巍 67、南拳妈妈 58、谢霆锋 36…）。要再提高仅剩：人工补、改 `AGENTS.md` 约束引入非官方华语接口（另议）、本地 ASR。
  - 逐字歌词（`lyricsfile` / 623 首带 `hasWordSync`）未用：播放器只解析行级。
- 文档回流：`docs/runbook.md` §5、`README.md`、`docs/research/2026-12-31-lyrics-sources-research.md`、`docs/devices.md` §7、本 plan；**未提交**（等用户 commit）。
