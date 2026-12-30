# TODO

## 想法 / 待调研

- [ ] **用 MusicPlayer 管理 M1 Plus 的播放列表（`.m3u`）**（2026-12-29 记）
  - 背景：山灵 M1 Plus 支持导入外部 `.m3u` 歌单——在电脑上导出 `.m3u` 后放到 TF 卡根目录的 `_explaylist_data/` 文件夹，即可在播放器的「播放列表」里导入使用（歌单里的路径须为相对路径）。
  - 想法：在随身听小屏幕上整理歌单很麻烦，考虑改由笔记本上的 MusicPlayer 来管理这些播放列表。
  - 现状约束：MusicPlayer 目前声明「对 U 盘只读」「不做歌单编辑」（见 `README.md`），真要做需先定方案（`.m3u` 写法、相对路径基准、写回范围）。
  - **格式已实测（2026-12-30）**：把 `.m3u` 放进卡根 `_explaylist_data/`，在播放列表菜单「导入歌单」即可；格式为**无 `#EXTM3U`/`#EXTINF`、一行一条 `A:\` + 反斜杠绝对路径、UTF-8 无 BOM、CRLF**；4 首手写样本导入/顺序/播放全过。证据与样本见 `docs/research/2026-12-30-m1plus-m3u-playlist.md`、`docs/devices.md` §5。
  - **方案 A 已实施（2026-12-30，只读）**：MusicPlayer 侧栏顶部列卡上 `_explaylist_data/*.m3u`（只认 `.m3u`、跳过 `._*`），按行序只读播放；缺文件 / 无法解析行显式标灰不加入队列；不写卡、不监听变化。方案与验收见 `docs/plans/2026-12-30-player-readonly-playlists.md`。
  - **方案 B 已实施（2026-12-30，Mac 侧编辑写回）**：歌单新建 / 改名 / 增删曲目 / 拖拽排序 / 曲目右键快捷添加 / 删除；写盘只限 `_explaylist_data/*.m3u`（FAT32 名称校验、非空校验、sha256 外部变更检测、写前备份到 `~/Library/Application Support/MusicPlayer/PlaylistBackups/`、临时文件 + fsync + rename + 回读校验、改名先备份后删旧、清 `._` 侧车、不碰音频）；含无法解析行或读失败歌单只读锁定；未保存离开 / 退出拦截。方案与验收见 `docs/plans/2026-12-30-player-playlist-editing.md`（§12 实施记录）。用户已确认测试通过（2026-12-30）：UI 拖拽换序 + 真机抽检「app 新建/改歌单 → 设备全选删除歌单 → 导入歌单 → 能出现并播放」。
