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
