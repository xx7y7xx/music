# 播放器启动扫描慢：业界常见做法调研（2026-12-31）

问题来源：MusicPlayer 启动卡在「正在扫描曲库… / 正在枚举目录…」（1446 首，卷 `/Volumes/NO NAME`，FAT32/msdos 走 fskit）。直接诱因是 P7 流派写盘任务占满 U 盘 IO；但即便无并发写入，MusicPlayer 也是**启动即丢弃缓存索引、全量枚举目录、逐首校验 size+mtime、失效则重读文件头、扫描没结束不显示界面**。

本调研回答：主流本地播放器 / 媒体服务器遇到「大曲库、慢存储（U 盘 / 外置盘 / NAS）、启动要等」时，一般怎么处理。只采信官方文档、Wiki、开发者在论坛/issue 里的说明；闭源产品（Apple Music、Roon）无公开实现资料，不列入。

## 1. 各产品的实际做法

| 产品 | 启动时做什么 | 索引与增量依据 | 变更检测 | 扫描与界面的关系 |
|---|---|---|---|---|
| **foobar2000** | 按文件夹设置决定是否「Rescan on startup」（默认开）；可关掉只手动 `Library › Rescan folders` | 本地 Media Library 索引；每个文件夹单独设「Rescan on startup」「Monitor for changes while running」| 运行中由 OS 通知监控（`Rescan on startup` 与监控是两项独立开关）| 界面**立即可用**，曲库初始化在后台跑（52k 首 HDD 约 40–100 s）|
| **MusicBee** | 3.6 起把「on startup check for updated or missing files」与「Continuously monitor」拆成两个独立开关 | 自有数据库；启动检查要逐个文件核对（作者 Steven 原话未改）| 持续监控靠 OS 目录变更通知（Windows），外置 USB 盘也有效；启动检查走后台 | 启动检查在后台跑（10 万首外置盘约 5 分钟出结果），不挡操作 |
| **JRiver Media Center** | Auto-Import 默认开启；首次空库有 45 s 倒计时自动扫描，可取消 | 库数据库 + 已导入记录；「Ignore files previously removed from library」避免反复导入 | 监视目录及其子目录的新增/修改；可勾选「Run auto-import in background」或改为手动 Run Auto-Import Now | 官方定位「在后台监视，不拖慢磁盘/网络访问」；可完全关后台改手动 |
| **Kodi** | 设置项「Update library on startup」控制是否每次启动检查新内容 | 自己的库数据库 | 无 watcher，靠启动扫描 / 手动更新；有 Clean library 处理移动删除 | 提示：内容不常变就保持关闭，以免每次启动白扫；可「Hide progress of library updates」|
| **Swinsian**（macOS） | 启动不重扫；Folder watching 负责导入新文件 | 自有曲库数据库 | 本地卷用 OS 文件事件；**网络卷**做不到 OS 通知，退回「按可配置间隔定期重扫」| 后台导入 |
| **Doppler**（macOS） | 不重扫：用户指定一个 Media Folder | 库记录对文件的引用；文件在同盘改名/移动仍能找到 | 往 Media Folder 加文件时自动导入（事件驱动）| 后台自动加入库 |
| **Clementine / Strawberry** | 2010 年代曾「每次启动全库扫」，后重构为增量扫描 | SQLite（`strawberry.db`：songs 带 mtime/filesize，subdirectories 带 path+mtime）；启动重扫目标「<1 秒」| 文件变化只重扫该文件所在目录；Strawberry 另有 `strawberry-tagreader` **子进程 worker 池并行读标签**| 扫描器跑在后台线程，并**降低 IO 优先级**（Linux r393）；早期 issue 里开发者明确：单靠「文件 mtime 变了才读标签」仍须逐文件 stat，且**不能按目录 mtime 跳过**（改文件标签不会动父目录 mtime）→ 最终采用目录粒度 + 只重扫受影响目录 |
| **Plex Media Server** | 设置组 Library：`Scan my library automatically`（OS 文件事件）、`Run a partial scan when changes are detected`（只扫变化文件夹）、`Scan my library periodically`（网络共享收不到事件时的兜底，按间隔轮询）| 库数据库；partial scan 利用「文件夹改动时间戳」判断只扫哪一块 | 优先 OS 事件（本地文件系统可靠，SMB/NFS/AFP 一般收不到 → 用定期扫描兜底）| 有隐藏项 `ScannerLowPriority`（扫描任务降优先级）；文档说明驱动器活动结束后等 60 s 再触发 |
| **Jellyfin** | 启动不自动全库扫；每个库可开「Enable real time monitoring」 | 库数据库；定时任务「Scan Media Library」默认每 12 小时 | 实时监控依赖 OS（Linux 用 inotify，有 watch 数量上限；NFS/rclone 不支持）；不支持的环境退回定时扫描 + 手动「Scan Library」| 重活（trickplay 等）默认排到凌晨 3 点定时任务，不占启动 |
| **Navidrome** | 有 `ScanOnStartup` 配置项，可关；默认走 quick scan | 数据库 + 文件夹 mtime：**quick scan 跳过未修改的文件夹**，`--full` 才「check all folders and ignore modification times」| 文件系统 watcher：文件夹级去重 + 定时 debounce，合并成**选择性文件夹重扫**（`navidrome scan -t 1:Music/Rock`）；溢出或全量事件才扩到整库 | 多阶段流水线（Phase 1/2 串行、3/4 并行）；Phase 2 用持久 PID 跟踪移动/改名曲目；扫描可外置子进程跑 |
| **LRCGET**（歌词工具，2025 PR）| 应用启动时做**可跳过**的增量刷新（incremental refresh），全量重建改名「rebuild」放按钮 | SQLite 存 media/lrc 的 mtime；mtime 未变不取文件内容；失败文件连 mtime 一起记录，未变不重试 | 增量比对 mtime（新增/修改/删除）| 同一 5500 首 NAS 曲库：全量 **32 分钟** → 增量 **32 秒** |

补充案例（不是播放器但问题同构）：

- **Auxio**（Android 播放器，4.0 优化复盘）：SAF 递归查询让 8400 首 FLAC 从 5–10 s 涨到 40 s，二次加载靠文件树缓存降到 <3 s。结论：初始加载 + 后台增量更新、渐进式加载 UI、扫描与播放分离、可配置加载策略。
- **Luminous**（Tauri 播放器，issue #1481「大曲库 + 网络盘慢」）：把常见反模式列得很全——每次扫描重走整棵树再逐个 stat、mtime 命中仍付 `is_file()/exists()` 多次网络往返、**任一目录事件触发全库重扫**、watcher 溢出即全库重扫、启动时同步串行等 refresh 完才开始、每次扫描重试解析封面且不记结果。改进方向：复用 walkdir 的 metadata、按受影响目录限定范围、合并/节流刷新事件、给封面缓存记 mtime/outcome、输出分阶段耗时。

## 2. 归纳：常见方案清单（按出现频率与效果排序）

### A. 启动不扫描，先显示库、后台刷新（最普遍）
- UI 立刻用落在磁盘上的数据库/索引渲染，启动后再在后台做增量刷新（foobar2000、MusicBee、Plex/Jellyfin 的客户端、Luminous 的反例结论）。
- 关键点：**扫描永远不阻塞首屏**；进度放状态栏/可隐藏（Kodi `Hide progress`）。
- 对应到我们：`AppState.startScan` 现在 `index = nil` 并进入全屏 scanning 页，正是反例。

### B. 增量扫描：索引 + `path + size + mtime` 校验
- 缓存未变文件不重读标签/文件头（Clementine/Strawberry、LRCGET、Auxio、Navidrome quick scan）。
- 进阶是**目录粒度**：未修改的文件夹整棵子树跳过（Navidrome quick scan、Plex partial scan 按文件夹时间戳）。注意 Clementine 开发者的坑：改标签不会更新父目录 mtime，所以「文件改动」仍需对所在目录重来；目录 mtime 只能用于「整块没动过」的场景。
- 注意 mtime 粒度：FAT32 修改时间分辨率 2 秒；短时间同尺寸改写的极端情况会漏检，必要时手动「重新扫描」兜底。

### C. 事件驱动 + 定时/手动兜底（watcher 优先，轮询兜底）
- 本地卷：FSEvents（macOS）/ inotify（Linux）/ ReadDirectoryChangesW（Windows）；网络共享或系统不支持时退回「定期扫描 + 手动扫描」（Swinsian 网络卷、Plex periodic、Jellyfin 定时任务）。
- 工程细节同样重要：watcher 事件要**去重 + debounce**，只重扫受影响文件夹；要设**溢出上限**，溢出时别直接全库重扫；要**忽略自己写出的文件**（我们写 `_explaylist_data/*.m3u` 就是这种）。
- macOS 的 FSEvents 支持**持久事件**：记下 last event ID，下次启动可查「自上次以来变了什么」（Apple FSEvents Programming Guide「Persistent Events」/「Building a Directory Hierarchy Snapshot」）；文档同时提醒先开监控再扫描、扫描期间被改的目录重扫。Apple DTS 建议：监控整棵目录树用 FSEvents，只监控单层目录用更轻的 DispatchSource。U 盘（FAT32）上有 `.fseventsd`，但可靠性未实测，需保留 stat 兜底。

### D. 把「启动是否扫描」做成开关
- foobar2000 每个文件夹可关 `Rescan on startup` 只留 `Monitor`；Kodi 明确建议内容不常变就关掉启动扫描；JRiver 可关后台改手动；MusicBee 3.6 拆成两个开关；Jellyfin 实时监控每库开关；Navidrome `ScanOnStartup` 可配。
- 共识：**没有一种策略适合所有存储**——本机 SSD、NAS、外置 U 盘要能选。

### E. 低优先级、可被打断、不抢前台 IO
- Clementine 把扫描线程降到低 IO 优先级（2010）；Plex 有 `ScannerLowPriority`；Jellyfin 把重活排到凌晨定时任务。
- macOS 对应 API：`setiopolicy_np` 的 `IOPOL_THROTTLE`（文档定义就是给备份、索引、同步这类长时 IO 密集后台工作用的节流策略；`IOPOL_UTILITY` 给短时后台活；对外置盘同样生效）。

### F. 可移除介质与移动/改名的健壮性
- 盘不在时不要把曲目当「已删除」清掉：JRiver「Fix broken links / protect network files」对可移动/网络盘默认不清，Kodi Clean library 盘不在时会询问保留。
- 文件移动/改名继承旧记录：Navidrome 用持久 PID + 三级匹配；Doppler 库存文件引用；Luminous/Auxio 用「大小 + 文件名」指纹兜底。
- 读标签并行：Strawberry 的 `strawberry-tagreader` 是独立子进程 worker 池。**但并行只对本地快盘/多核解析有益**；慢盘 + 已被占满时并发随机读只会更糟（Luminous 的教训：每次 IO 都是往返成本）。

## 3. 同行踩过的坑（值得直接避开的）

1. **「mtime 命中」不等于「不碰盘」**：Luminous 每次扫描仍对每个文件做 `is_file()/walkdir stat/get_mtime()/exists()` 串行 stat，网络盘上每文件数次往返；我们的阶段 1 也是全量枚举 + 资源值读取。
2. **任一事件触发全库重扫**：Luminous watcher 收到任何目录事件或溢出都 `scan_all`；Navidrome 为此专门做了文件夹级去重 + 选择性扫描 PR。
3. **没有排除目录/垃圾数据**：MusicBee 论坛案例，NAS 快照目录多出 15 万文件，扫描从 5 分钟拖到 6 小时；MusicBee 还有「Exclude folders」。
4. **启动时同步等刷新完才初始化别的**：Luminous `Startup awaits refreshStats and refreshLibrary sequentially`。
5. **每次扫描重做昂贵且注定失败的工作**：Luminous 对无封面专辑每次扫描重试解析并 re-read dir；LRCGET 专门记录失败文件的 mtime。
6. **单靠目录 mtime 跳过子目录**：Clementine 开发者 2010 年指出改标签不动父目录 mtime；Navidrome quick scan 按文件夹 mtime 跳过时也配合 full scan 兜底。
7. **启动全量扫用全屏阻塞页**：foobar2000 / MusicBee 即便启动检查要跑几分钟也是后台跑，界面可立即使用；Kodi 干脆默认劝你别开。

## 4. 对 MusicPlayer 的含义（供拍板，未改代码）

按「收益 / 改动面」从高到低：

1. **首屏不被扫描阻塞**（方案 A）：启动先从 `IndexCacheStore` 加载快照渲染资料库（1446 首 586 KB，本地读毫秒级），后台增量刷新，完成后再原子替换 `index/catalog`；保留手动「重新扫描」。这条单独就能解决「打开慢」的观感。
2. **扫描线程降 IO 优先级**（方案 E）：`LibraryScanner.scan` 所在线程设 `IOPOL_THROTTLE`（或 QoS `.utility`），不和前台/写盘任务抢带宽；同时给每阶段计时（枚举耗时、读头数）便于定位。
3. **启动策略可配**（方案 D）：`启动时检查更新`（默认开/关可讨论）+ 已有手动重扫；U 盘场景若选「关」，靠打开时的卷插拔事件 + 手动按钮。
4. **事件驱动**（方案 C）：macOS 用 FSEvents（先做一次实测：FAT32 U 盘拔出重插后事件是否可靠），只重扫变更目录；我们写 `_explaylist_data` 时忽略自身事件。
5. **目录粒度增量**（方案 B）：对未变目录跳过整棵子树统计；注意 P7 这类批量改标签会让缓存大面积失效，这是正常的——由 1+2+3 吸收，而不是靠缓存「不失效」。
6. 暂不建议：并行读头（慢盘上意义有限）、换 SQLite（586 KB JSON 当前够用）。

## 5. 来源

- foobar2000 媒体库文件夹选项与后台初始化：<https://hydrogenaudio.org/index.php/topic,102249.0.html>；<http://www.hydrogenaud.io/forums/index.php?showtopic=107098>；<https://hydrogenaudio.org/index.php?topic=106137.0>
- MusicBee 启动检查/持续监控拆分与案例：<https://getmusicbee.com/forum/index.php?topic=39111.0>；<https://getmusicbee.com/forum/index.php?action=printpage;topic=32242.0>；<https://getmusicbee.com/forum/index.php?action=printpage;topic=42899.0>
- JRiver Auto-Import / Library Settings：<https://wiki.jriver.com/index.php?title=Auto-Import>；<https://wiki.jriver.com/index.php/Library_Settings>
- Kodi Library 设置：<https://kodi.wiki/view/Settings/Media/Library>
- Swinsian 功能与网络卷定期重扫：<https://swinsian.com/>；<https://www.swinsian.com/blog/posts>
- Doppler Media Folder：<https://brushedtype.co/docs/doppler/media-folder-explainer/>；<https://brushedtype.co/docs/doppler/custom-folder-structure/>
- Clementine 扫描行为 issue（2010）：<https://code.google.com/p/clementine-player/issues/detail?id=45>
- Strawberry 数据库/子进程 tagreader：<https://wiki.strawberrymusicplayer.org/index.php?title=Accessing_the_database>；<https://forum.strawberrymusicplayer.org/topic/80/strawberry-is-not-scanning-my-collection>；<https://github.com/abika/strawberry/blob/master/src/core/tagreaderclient.cpp>
- Plex Library 设置项与部分扫描：<https://github.com/WebTools-NG/WebTools-NG/wiki/Library>；<https://support.plex.tv/articles/200289306-scanning-vs-refreshing-a-library/>；<https://forums.plex.tv/t/need-help-updating-large-library/139322/8>
- Jellyfin 实时监控/定时任务：<https://jellyfin.org/docs/general/administration/troubleshooting>；<https://forum.jellyfin.org/printthread.php?tid=10396>
- Navidrome 扫描器：<https://www.navidrome.org/docs/usage/admin/cli/scan/>；<https://github.com/jingyu7002/navidrome/blob/master/scanner/README.md>；<https://github.com/navidrome/navidrome/pull/4674>
- LRCGET 增量扫描：<https://www.gitmemories.com/tranxuanthang/lrcget/issues/280>
- Auxio 库加载优化：<https://blog.gitcode.com/139a94675967a43954eda490338734e0.html>
- Luminous 大库/网络盘慢 issue：<https://github.com/esoltys/luminous/issues/1481>
- Apple FSEvents 持久事件与快照：<https://leopard-adc.pepas.com/documentation/Darwin/Conceptual/FSEvents_ProgGuide/FSEvents_ProgGuide.pdf>；DTS 回复（整树用 FSEvents、单层用 DispatchSource）：<https://forums.developer.apple.com/message/356115>
- macOS IO 策略 `setiopolicy_np` / `IOPOL_THROTTLE`：<https://newosxbook.com/src.php?file=/bsd/man/man3/getiopolicy_np.3&tree=xnu>；<https://developer.apple.com/library/ios/documentation/System/Conceptual/ManPages_iPhoneOS/man3/getiopolicy_np.3.html>
