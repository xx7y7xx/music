# 侧栏底色依据（2026-12-31）

问题：MusicPlayer 侧栏此前用 `NSColor.underPageBackgroundColor`，浅色下呈 `#969696`（α0.9），与主区 `#FFFFFF` 反差过大。此文件归档「侧栏应是浅色 / 材质层」的依据与截图。

## 截图证据（同目录 `assets/2026-12-31-sidebar-color/`）

| 文件 | 来源 | 采样主色 | 说明 |
|---|---|---|---|
| `finder-apple-support-sidebar.png` | Apple Support 术语「Finder sidebar」https://support.apple.com/en-mk/guide/mac-help/aside/glos200755a1/26/mac/26 | 侧栏 `#FBFBFB` | 浅色 Finder 侧栏单独截图，近白 |
| `finder-macos11-light-translucent.png` | 优设《macOS 11 核心设计规范》https://www.uisdc.com/macos-14-design | 侧栏 `#F8F0F0`（透出红色壁纸） | Big Sur 起侧栏为半透明 vibrancy 材质，浅色下近白不抢眼 |
| `finder-classic-light-sidebar.jpg` | https://www.crifan.org/how_do_i_make_finder_show_hidden_files_folders_macos/ | 侧栏 `#ECECEC`，内容区 `#FCFCFC` | 经典 Finder：侧栏仅比内容深约 6%，不是中灰 |
| `apple-music-tahoe-light-glass.jpg` | https://core.dpangzi.com/article/read/6a27038ac60667e134c41b4f.html | 侧栏随壁纸透光呈浅灰白 | macOS 26 Tahoe：侧栏是浮在内容上的 Liquid Glass 窗格 |

本机 AppKit 实测（`swift -e`，用语义色取 sRGB）：

| 语义色 | 浅色 Aqua | 深色 DarkAqua |
|---|---|---|
| `windowBackgroundColor` | `#FFFFFF` | `#1E1E1E` |
| `underPageBackgroundColor` | `#969696` α0.90 | `#282828` |
| `controlBackgroundColor` | `#FFFFFF` | `#1E1E1E` |

## 官方文档依据

- `NSVisualEffectView.Material`：`sidebar` = "The material for the background of window sidebars."；`underPageBackground` = "The material for the area behind the pages of a document."（文档纸张背后的画布，不是侧栏）
  https://developer.apple.com/documentation/appkit/nsvisualeffectview/material-swift.enum
- HIG Materials：导航类元素（tab bar、**sidebars**）属于浮在内容层之上的功能层，用材质建立层级；标准材质用于内容层（如 app 背景）。https://developer.apple.com/design/human-interface-guidelines/materials
- HIG Sidebars：macOS 上 sidebars 可浮于 Liquid Glass 层；没有规定具体色值，也未要求不透明灰底。https://developer.apple.com/design/human-interface-guidelines/sidebars
- WWDC25 session 310：Tahoe 中侧栏为一块悬浮玻璃窗格，旧版 `NSVisualEffectView` 侧栏材质不再需要。

## 结论与边界

- 业界（macOS 原生、主流 Web 应用如 `#FAFAFA`/`#F7F7F7` 配 `#FFFFFF` 内容区）的通用做法：侧栏是**比内容区略有区分**的浅色或半透明材质，浅色模式差值通常在 2%–6%。
- 原实现误用了 `underPageBackgroundColor`（浅色 `#969696`，约 40% 灰），属于语义色选错，不是风格选择。
- 先做过一版平面近似（`windowBackgroundColor` + `primary.opacity(0.035)`，约 `#F5F5F5`），方向正确但非原生实现。
- 最终（2026-12-31 用户确认后）改为原生材质：`Support/VisualEffectView.swift` 封装 `NSVisualEffectView(material: .sidebar, blendingMode: .behindWindow)`；`WindowChromeConfigurator` 把窗口设为透明（`isOpaque = false`、`backgroundColor = .clear`），右侧内容区（工具栏 + 主区 + 播放条）自己铺 `windowBackgroundColor`，RootView 仅在非曲库状态铺窗口底色。实测截图侧栏呈原生浅灰 `#E7E9EA`（白底右侧内容区），深浅色自动适配。
