# 主流播放器首屏放了什么（2026-12-31 调研）

问题来源：U 盘按 `歌手/专辑/曲目` 整理后，MusicPlayer 根目录卡片里「南拳妈妈 / 周杰伦 / 孙燕姿」等显示渐变占位（歌手目录没有直接 jpg、也没有直属曲目）。在决定「保持目录卡片 / 递归回退 / 改首屏」之前，先看业界常见播放器首屏放什么、默认落在哪个视图。

截图快照：`assets/2026-12-31-player-home/`；均为公开网页的产品界面截图，仅作内部设计参考。

## 1. 截图证据

### 1.1 流媒体（首屏 = 推荐 Feed）

| 文件 | 产品 / 来源 | 首屏是什么 |
|---|---|---|
| `spotify-desktop-home.jpg` | Spotify 桌面版（The Verge, 2023 改版）| 左「Your Library」侧栏 + 中间 Home 问候语/快捷卡/「Recently played」/「Your top mixes」横向卡片行 |
| `youtube-music-home.jpg` | YouTube Music 桌面（infoindemand）| 左导航 Home / Explore / Library；Home 为「Listen again」「Albums for you」等横向行 |
| `netease-cloud-music-mac-home.png` | 网易云音乐 Mac 版（天极下载）| 左栏「云音乐精选 / 播客 / 社区 / 我喜欢的音乐 / 最近播放 / 本地音乐」；首屏主体是「精选」推荐（横幅、官方歌单、最新音乐）|

共同点：首屏 = 算法/编辑推荐 Feed（问候语、为你推荐、最近播放、歌单、合辑），**没有歌手列表、也没有专辑列表**；资料库（Library）收在侧栏或次级 tab。前提是有在线曲库与推荐数据。

### 1.2 本地曲库播放器（首屏 = 资料库视图，多为专辑封面墙）

| 文件 | 产品 / 来源 | 首屏是什么 | 侧栏/导航里的库入口 |
|---|---|---|---|
| `apple-music-library-albums.png` | Apple Music macOS「资料库 > 专辑」（Apple Support）| 专辑封面网格，封面下专辑名 + 艺人名 | Library 分区：最近添加 / 艺人 / 专辑 / 歌曲 |
| `doppler-albums-grid.png` `doppler-albums-light.png` | Doppler（macOS 本地文件播放器，Joyk / Buttondown）| 默认落在 Albums 封面网格（封面 + 专辑名 + 艺人）| Library：**Artists / Albums / Songs**；下设 Recently Added / Liked Songs / Playlists |
| `navidrome-album-grid.webp` | Navidrome Web 版（自建曲库，1080p）| 「专辑 - 所有」封面网格 | 侧栏：专辑（所有/收藏/最近添加…）/ 艺术家 / 歌曲 / 电台 / 歌单 |
| `roon-albums-grid.png` | Roon（The Absolute Sound）| Albums 封面网格（按艺人排序，封面下专辑 + 艺人）| 顶部 Albums 等视图切换，封面上有 ABC 索引 |
| `musicbee-album-view.jpg` | MusicBee 3.5（Futura-Sciences）| 封面墙（专辑+艺人一行）| 左库树：艺术家/专辑/年份等；右侧唱片墙 |
| `swinsian-library-3pane.webp` | Swinsian（macOS 本地播放器）| 三栏浏览器：Artists 列表 / Albums 列表 / 曲目表 + 右信息栏 | 左栏 Library / Playlists（老 iTunes 范式）|
| `foobar2000-default-ui.png` | foobar2000 默认界面（ABDNOVA）| 左 Album List 树 + 中 Default 播放列表表格 + 右封面/信息；无封面墙 | 树 + 过滤 + 表格（老派高密度）|

共同点：

1. **本地播放器的「首屏默认视图」几乎都是专辑封面网格**（Doppler / Apple Music / Navidrome / Roon / MusicBee），封面 + 专辑名 + 艺人名三行；Artist 是侧栏里的平级入口，不占首屏。
2. 本地播放器**不做「歌手卡片墙当首屏」**：本地文件没有艺人肖像（artist image），只有专辑封面；所以封面墙的单位天然是「专辑」，不是「人」。
3. 侧栏固定住「资料库」的三种粒度：**Artists / Albums / Songs**（Doppler、Apple Music、Navidrome、Plexamp 的 Library 同构）；Apple Music 另有 Recently Added。
4. 老派播放器（foobar2000、Swinsian 三栏）以列表/表格为主，封面只作辅助；不靠大图。
5. 流媒体把首页做成 Feed 是靠「推荐/算法/在线曲库」；纯本地只读曲库没有这类数据，抄不来也不用抄。

## 2. 对 MusicPlayer 的含义

- 当前实现：根目录 = 一级子目录卡片网格（`docs/plans/2026-12-27-player.md` §6.1），本质是**文件夹浏览器的封面卡片化**；根目录 18 个一级目录恰好多为歌手 → 看起来像「歌手卡片墙」。它既不是主流本地播放器的「专辑墙」，也不是流媒体的「推荐 Feed」。
- 整理成 `歌手/专辑/曲目` 后，矛盾暴露：
  - 卡片封面定义（§5.3）：目录自身 jpg → 该目录直属第一首曲目内嵌封面 → 占位。
  - 歌手目录层既无 jpg 又无直属曲目 → 占位；专辑目录层才有 jpg/直属曲目 → 有图。
- 若要对齐主流本地播放器的首屏（专辑墙），需要按「专辑目录」扁平聚合全库（或至少当前歌手）来铺卡片；歌手/歌曲入口放侧栏。也可以保留目录卡片，只是接受占位或显式放目录图（数据侧）。

## 3. 备选方向（待用户拍板，不改代码）

| 选项 | 做法 | 与业界对照 | 代价 |
|---|---|---|---|
| A. 保持目录卡片 + 显式目录图 | 规则不动；想有图的歌手目录放 `cover.jpg` | Swinsian/三栏类的「按目录看」；简单 | 数据侧手工/脚本放图；整理带 `._*` 问题；歌手卡片依旧是目录语义 |
| B. 目录卡片递归回退 | `coverImage(for: node)` 无本层封面时按自然序进子目录取第一张 | 无直接对标（算自定义） | 改卡片语义（目录 → 聚合代表图），需改 plan §5.3 |
| C. 首屏改「资料库」：专辑墙 + 侧栏 Artists/Albums/Songs | 新视图：按专辑目录（或标签专辑）聚合全库铺封面墙；保留现有目录树为「文件夹」入口 | 对齐 Doppler/Apple Music/Navidrome/Roon | 新里程碑；需定「专辑」的划分（目录 or 标签）、歌曲/艺人列表来源 |
| D. 首屏改推荐首页 | 最近播放/最近添加/常听歌手 | 对齐 Plexamp Home、流媒体 | 需要播放历史、常听统计；本地无推荐数据，价值有限 |

## 4. 待定问题（决定后写 plan 再动）

1. 首屏定位选 A / B / C / D 哪个？
2. 若选 C：专辑单位按「目录」（现状 100% 有封面/曲目）还是按标签 `albumartist + album`（跨目录合并，如 Daft Punk 的散曲）？
3. 若选 A：谁负责往歌手目录放 `cover.jpg`（手动挑图 vs 脚本按第一张专辑封面复制）。
