# 工具链坑点

只记与「本机工具链 / 环境」有关的坑；每条给出表现与处理方式。

## SwiftPM（播放器 `player/`，macOS / Command Line Tools）

- **manifest 编译报 `sandbox_apply: Operation not permitted`**
  - 表现：`swift build` 编译 `Package.swift` 时子进程套 `sandbox-exec` 被拒。
  - 处理：构建与测试都加 `--disable-sandbox`（`scripts/build-app.sh`、`scripts/test-app.sh` 已内置）。
- **仅装 Command Line Tools（`xcode-select -p` 指向 `/Library/Developer/CommandLineTools`）时，`swift test` 找不到 `XCTest` / `Testing` 模块**
  - 表现：`no such module 'XCTest'` 或 `no such module 'Testing'`；即使显式 `-F` 编译过了，运行时还会缺 `@rpath/Testing.framework`、`lib_TestingInterop.dylib`。
  - 处理：测试代码用 Swift Testing（`import Testing`），并在 `swift test` 时显式传 `-Xswiftc -F <dev>/Library/Developer/Frameworks`、`-Xlinker -rpath` 两个目录（`<dev>/Library/Developer/Frameworks` 与 `<dev>/Library/Developer/usr/lib`）。`scripts/test-app.sh` 已封装。
- **本地 `.app` 组装**
  - `swift build -c release --show-bin-path` 取可执行文件 → 拷进 `Contents/MacOS/` + `Resources/Info.plist` → `codesign --force --sign -`（ad-hoc）。脚本：`scripts/build-app.sh`（`npm run app:build`）。

## macOS 统计类命令（踩过的坑，跨项目通用）

- **`find -iname` 对中文文件名会漏文件**：周杰伦目录 163 个音频用 `find -iname '*.flac'` 只报 150。统计中文名文件用 `find -name`（区分大小写）或 Node `fs.readdirSync` / Swift `FileManager`。
- **FAT32 的 `._*` AppleDouble 伴生文件**：每个真实文件旁有一个 4KB 的 `._同名` 文件（音频/歌词/图片都有），统计前必须排除（`-not -name '._*'` 或跳过 `.` 开头项），否则数量翻倍。隐藏目录 `.Trashes` 里还有已删音频，扫描时一并跳过。

## SwiftUI（播放器 UI；M4 实测踩坑后补）

- **大图不得参与全屏覆盖层的布局**：`Image(nsImage:).resizable().scaledToFill()` 有固有尺寸，放进无固定尺寸的 `ZStack` 会把 ZStack 理想高度撑大；`.clipped()` 只裁显示、不约束布局；`ignoresSafeArea()` 会放大这个问题。表现：真实封面时沉浸页顶/底控件被挤出窗口。
  - 写法：全屏覆盖层用 `GeometryReader { geo in ZStack { ... }.frame(width: geo.size.width, height: geo.size.height).clipped() }`；背景图按传入 `size` 显式 `.frame(width:height:)`（模糊图外扩一圈防边缘露底），不依赖 `maxWidth/maxHeight: .infinity` + `ignoresSafeArea`。
- **窗口级快捷键（Esc 等）不能只靠 `.onExitCommand`**：它依赖焦点/命令路由，覆盖层通常拿不到焦点，按了没反应。
  - 写法：`onAppear` 时 `NSEvent.addLocalMonitorForEvents(matching: .keyDown)` 监听 `keyCode == 53` 调关闭并 `return nil` 吞掉事件，`onDisappear` 里 `removeMonitor`。统一封装在 `player/Sources/MusicPlayer/Support/EscapeKeyHandler.swift` 的 `.onEscapeKey { ... }`，沉浸页与问题面板共用（2026-12-28 实测问题面板原来用 `.onExitCommand` 同样按 Esc 无效，已一并换成它）。
- **交付 UI 前的自查矩阵**：每个交互覆盖层按「状态 × 操作」列全（如 封面来源 {目录 jpg, 内嵌, 占位} × {展开, 返回按钮, Esc, 切歌, 拖动进度, 收起}），并用窗口坐标确认按钮确实落在窗口框内（harness 的辅助功能坐标检查）。单测只能覆盖 PlayerCore 纯逻辑，覆盖不到布局与焦点/键盘路由。

## 系统集成（M6 实测后补）

- **MediaPlayer / 媒体键**：SwiftPM 直接 `import MediaPlayer` 自动链接，无需额外 entitlement；本地 ad-hoc 签名的 `.app` 上 `MPNowPlayingInfoCenter` 与 `MPRemoteCommandCenter` 生效。发布「正在播放」时除 `nowPlayingInfo` 外还要设置 `playbackState`（`.playing/.paused/.stopped`）；`addTarget(handler:)` 的闭包会被 command 持有，闭包里别再强引用控制器（用 `[weak self]`）；退出前 `removeTarget` + 清空 `nowPlayingInfo`。实测控制中心「正在播放」卡片的暂停键能驱动 app；物理键盘媒体键走同一通道，需用户按键确认。
- **U 盘拔插测试**：不要拿真实 U 盘试卸载。用 `hdiutil create -volname MPTEST -srcfolder <目录> -ov -format UDRW /tmp/x.dmg` + `hdiutil attach` 造一个迷你测试卷，改 `defaults write io.github.xx7y7xx.music.player libraryPath` 指向它后启动 app；`hdiutil detach` 会因播放器持有音频文件句柄报 `Resource busy`，改用 `hdiutil detach -force` 模拟拔出；测完 `hdiutil detach`、删除 `~/Library/Caches/MusicPlayer/index-<hash>.json`、恢复 `libraryPath` 并清掉 `last*` / `volume` 等测试键。
- **U 盘被外部进程改写会让缓存失效、扫描变慢**：M6 验证时发现 U 盘上 30+ 个 MP3 的 mtime / 体积被别的进程持续改动（不是播放器写的——播放器只读 U 盘），`LibraryScanner` 按 size+mtime 判定缓存失效，于是每次启动重读这些文件，且 `ls /Volumes/NO NAME` 单次就要 12 秒、整次扫描拖到数分钟。排查缓存「没生效」时先对比缓存 JSON 里的 `fileSize` / `modifiedAt` 与磁盘现状，别先怀疑扫描器。

## M7 收尾（2026-12-28）

- **MP3 时长必须在扫描阶段补**：ID3 标签里没有时长，M1–M6 只在播放时由 `AVAudioPlayer` 得到，曲库列表里 MP3 一直显示「–:–」。M7 用 AudioToolbox：`AudioFileOpenURL` → `AudioFileGetProperty(kAudioFilePropertyEstimatedDuration)`（只读头部；实测 246/246 首有值，Fireflies 229.49s / Try Everything 196.75s 与 `afinfo` 一致；单次探测 0.1–18ms，全量首扫约 14.6s）。改 `Track.duration` 的填充时机后把 `IndexCacheStore.schemaVersion` 从 1 升到 2，让旧缓存自动失效重读一次。
- **应用图标**：`scripts/make-icon.swift`（AppKit 绘制 1024 PNG：紫蓝渐变圆角块 + SF Symbol `music.note` 白色）→ `sips -z` 生成 `AppIcon.iconset` 的 10 个尺寸 → `iconutil -c icns` 得 `player/Resources/AppIcon.icns`；`Info.plist` 写 `CFBundleIconFile=AppIcon`，`build-app.sh` 拷进 `Contents/Resources/`。注意 zsh 不按空格切分未加引号的变量：`for spec in "16 icon_16x16" ...; set -- $spec` 这种循环要用 `bash -c '...'` 跑，否则文件名会错、`iconutil` 报 `Failed to generate ICNS`。
- **宽窗口沉浸页**：1470 宽的窗口下歌词列若 `maxWidth: .infinity` 会左贴、右侧大片留白；M7 给歌词列 `.frame(maxWidth: 620)`、整组 `HStack` `.frame(maxWidth: 1040, alignment: .center)`，宽窗口居中、1000 宽仍能收缩。

## 标签工具（exiftool / mutagen，P6 踩坑后补）

- **FLAC 可能是「Vorbis Comment + 前置 ID3v2.3」双标签**：个别老 FLAC 在 `fLaC` 之前带一段 ID3v2.3（例：`Linkin Park/Linkin Park - Leave out All the Rest (Live).flac`，Vorbis album=`Leave Out All the Rest disc2` 无 year/track，ID3 里却是 `Leave out All the Rest` / 2008 / track 02）。播放器读 Vorbis（缓存显示 disc2 那套），`exiftool` 默认显示的是另一套，`mutagen.flac.FLAC()` 的 `metadata_blocks` 也看不到 ID3 块。用 P4 writer（mutagen）嵌 `PICTURE` 实测会保留前置 ID3 与 Vorbis 两套标签、STREAMINFO md5 与 PCM md5 不变（2026-12-31 在 /tmp 副本验证）。比对「磁盘标签 vs 播放器缓存」不一致时先查是否双标签。
