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
