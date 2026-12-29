# 曲目列表「#」列调研（2026-12-29）

## 问题

MusicPlayer 的曲目列表表头第一列写 `#`，但行里这一列只在当前播放行显示喇叭图标、其余行为空（`TrackRowView.swift:22-29, 127`）。
调研其他播放器怎么处理这一列：里面放什么、当前播放行怎么标。

## 方法

- 用 image 搜索拿到真实产品截图，**逐张打开看过**，关键行局部放大核对（两张 `zoom-*.{png,jpg}` 就是放大图）。
- 文字来源只认官方公告 / 官方帮助 / 厂商论坛 / 维基。
- 没截到图、只有印象的结论一律不下；上一轮口头回答里凭记忆写的内容已撤掉（见「未证实」）。
- 截图都在 `assets/2026-12-29-track-list-number-column/`：顶层是引用到的 9 张（含 2 张放大图）；
  `raw/` 是搜索工具自动下载的全部原图（37 张，含重复与未引用图，原样保留、未删）。
  顶层文件名与原始下载名的对应关系见文末附录。

## 截图证据

| 截图 | 来源页 | 看到了什么 |
|---|---|---|
| `spotify-desktop-playing-row.png` + `zoom-spotify-playing-row.png` | CSDN《如何通过 Spicetify 主题定制 Spotify 界面》（Spicetify 教程，图为 Spotify 桌面端实拍） | 表头 `# / TITLE / ALBUM / DATE ADDED / ⏱`；行 `1`…`11`；当前播放第 7 行（Angel's Share）：**`#` 格里的数字 7 消失，换成绿色跳动音柱**，标题变绿；上一行是 6、下一行是 8 |
| `spotify-desktop-heart-column-no-number.jpg` | XDA《Spicetify is the best way…》 | 另一版本 Spotify 桌面端：表头 `TITLE / ARTIST / ALBUM / 日期 / 时长`，左侧第一列是空心爱心图标而非序号；当前行显示暂停样式。→ `#` 序号列并非所有版本都有 |
| `musicbee-playing-row.jpg` + `zoom-musicbee-playing-row.jpg` | MakeUseOf《MusicBee: Your Powerful…》（MusicBee 实拍） | 表头 `# / Title / Artist / Time`；行 `1.` `2.` `3.`…；当前播放第 3 行：**序号保留（`3.`），前面加一个喇叭图标，整行灰底高亮** |
| `foobar2000-playing-column.webp` | FileEagle《foobar2000 2.0》（实拍 v0.9.6） | 表头 `P... / Tr... / Title / Track Artist / Duration`；第一列 `P...` 是独立的 Playing 列，当前行放 `⏸`；序号列 `01` 保留 |
| `apple-music-ios-album-numbered-list.jpg` | Actusduweb（iOS 16.4 功能汇总） | iOS 音乐 App 专辑曲目页：`1`–`12` 数字列。**未处于播放状态**，看不到播放中行的样子 |
| `youtube-music-web-list-thumbnails.jpg` | TechRadar（YouTube Premium 评测） | YouTube Music 网页/桌面播放列表：左列是**专辑封面缩略图**，不是数字，页面上没有 `#` 列 |

## 文字证据

- **YouTube Music 官方**（support.google.com/youtubemusic/thread/266600929，2024-03-30 更新汇总里的 11-27 条目）：
  移动端 now playing indicator 改为 "sleek, modern equalizer graphic"，动态、随歌曲节奏动。未说明是否替换数字。
- **Apple**（discussions.apple.com/thread/2472445、252354009、255752466）：iTunes / Apple Music 的 **Track Number** 是标签列（`View Options` 里可开关）；
  播放列表左侧的序号是**列表内位置**，不是标签曲序。两项是两回事。
- **MusicBee 论坛**（getmusicbee.com/forum topic 44706、40651、39209）：`#` 是 **playlist number / 手动顺序**（默认加入顺序，可拖拽、可点表头排序），
  与标签曲序 `Track#` / `Disc-Track#` 是分列的两个字段（"there are two fields with that name, I choose the first one. The second one is the number of the track within its album"）。
- **Hydrogenaudio wiki — foobar2000 Playlist View**：内置列 `Playing` 带图标（用户不可改）；自定义列可用
  `$if(%isplaying%,♫ )[%discnumber% | ][%tracknumber%]` 把播放标记叠在曲序前。
- **Winamp 官方帮助**（support.winamp.com）：Playlist Editor 的 item numbers 可开关、可补零；当前曲目用 `pledit.txt` 的 `Current` 颜色区分（颜色说明来自 2005 年论坛老帖）。**无截图**。
- **Spotify 社区**（community.spotify.com，2021-05、2021-06 两帖）：桌面端新版把播放中那行的数字换成动画音柱，有人专门吐槽想关掉；2024-12 帖讨论某些情况下只剩数字没有动画（官方回复：从列表内播放才会出现）。只有文字，无可用截图。

## 未证实 / 不下结论

- **Apple Music 当前播放行是不是把数字换成音柱**：没截到图。上一轮口头回答里的这条撤回。
- **YouTube Music 移动端音柱是替换数字还是另占一格**：官方只描述图形；找不到能看清的截图。网页最新版左列是缩略图，本来就没有 `#` 列。
- **Spotify 鼠标悬停时数字变成 ▶**：只在第三方仿写教程（dev.to）里出现，无实拍，不采信。
- **Winamp**：只有文字资料，无截图。

## 结论

1. `#` 列在实拍到的三个桌面播放器里**都放列表序号**（`1.`、`1`、`01`）；Apple 的专辑页也是数字列。
   YouTube Music 新版网页反过来把这一列换成了封面缩略图。没有一家把这一格当纯状态列。
2. 当前播放的叠加方式只有三种，都已实拍：
   - **替换数字**：Spotify（数字消失，原位变音柱）；
   - **数字保留 + 前置喇叭 + 整行高亮**：MusicBee；
   - **另开一列**：foobar2000（Playing 列）。
3. `#` 的序号是**当前列表里的位置**（播放列表序号），不是标签曲序；标签曲序是另一个字段（MusicBee 的 `Track#`、iTunes 的 Track Number）。
4. 据此，MusicPlayer 现状「`#` 列头下只在播放行有喇叭、其余空」与任何一家实拍都对不上。

## 附录：顶层截图与原始下载名

| 顶层文件 | 原始文件名 |
|---|---|
| `spotify-desktop-playing-row.png` | `Spotify_playlist_track_list_sc_2026-12-29T15-39-08_b20bc304_4.png` |
| `zoom-spotify-playing-row.png` | 上图的局部放大（本机 sips 裁剪，620,800 起 1800×420 → 放大 2×） |
| `spotify-desktop-heart-column-no-number.jpg` | `Spotify_playlist_track_list_sc_2026-12-29T15-39-08_865e245f_2.jpg` |
| `musicbee-playing-row.jpg` | `MusicBee_track_list_playing_in_2026-12-29T15-37-46_0aa5b953_1.jpg` |
| `zoom-musicbee-playing-row.jpg` | 上图的局部放大（本机 sips 裁剪并放大） |
| `foobar2000-playing-column.webp` | `foobar2000_playlist_screenshot_2026-12-29T15-38-20_27f95d8f_4.webp` |
| `apple-music-ios-album-numbered-list.jpg` | `Apple_Music_library_songs_list_2026-12-29T15-39-51_32a132ed_4.jpg` |
| `youtube-music-web-list-thumbnails.jpg` | `YouTube_Music_album_list_playi_2026-12-29T15-38-41_6b37561b_2.jpg` |

`raw/` 中其余 37 张为搜索过程中的全部下载件（含与上表重复的副本、未引用的无关图），原样保留。
