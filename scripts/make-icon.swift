// 生成 MusicPlayer 应用图标（1024×1024 PNG）：靛蓝→紫渐变圆角方块 + 白色音符。
// 重新生成 AppIcon.icns 的步骤：
//   swift scripts/make-icon.swift /tmp/AppIcon1024.png
//   # 用 sips 生成 AppIcon.iconset 的 10 个尺寸，再：iconutil -c icns /tmp/AppIcon.iconset -o player/Resources/AppIcon.icns

import AppKit

let args = CommandLine.arguments
let outPath = args.count > 1 ? args[1] : "/tmp/AppIcon1024.png"
let S: CGFloat = 1024

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: Int(S), pixelsHigh: Int(S),
    bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

let inset: CGFloat = 84
let rect = NSRect(x: inset, y: inset, width: S - 2 * inset, height: S - 2 * inset)
let radius: CGFloat = 196
let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)

// 背景：靛蓝 → 紫 渐变
let gradient = NSGradient(colors: [
    NSColor(srgbRed: 0.40, green: 0.47, blue: 1.00, alpha: 1),
    NSColor(srgbRed: 0.39, green: 0.27, blue: 0.94, alpha: 1),
    NSColor(srgbRed: 0.58, green: 0.21, blue: 0.86, alpha: 1)
])!
gradient.draw(in: path, angle: -72)

// 顶部高光
NSGraphicsContext.saveGraphicsState()
path.addClip()
let highlight = NSGradient(
    colors: [NSColor.white.withAlphaComponent(0.26), NSColor.white.withAlphaComponent(0.0)]
)!
let hlRect = NSRect(x: rect.minX, y: rect.midY, width: rect.width, height: rect.height / 2)
highlight.draw(in: hlRect, angle: -90)

// 内描边（很淡的白边，增加质感）
NSGraphicsContext.restoreGraphicsState()
NSColor.white.withAlphaComponent(0.14).setStroke()
let innerStroke = NSBezierPath(roundedRect: rect.insetBy(dx: 3, dy: 3), xRadius: radius - 3, yRadius: radius - 3)
innerStroke.lineWidth = 5
innerStroke.stroke()

// 白色音符
let palette = NSImage.SymbolConfiguration(paletteColors: [NSColor.white])
let config = NSImage.SymbolConfiguration(pointSize: 500, weight: .bold).applying(palette)
if let symbol = NSImage(systemSymbolName: "music.note", accessibilityDescription: "MusicPlayer")?.withSymbolConfiguration(config) {
    let sz = symbol.size
    let maxSide: CGFloat = 470
    let scale = min(maxSide / sz.width, maxSide / sz.height)
    let w = sz.width * scale
    let h = sz.height * scale
    let target = NSRect(x: (S - w) / 2, y: (S - h) / 2 + 6, width: w, height: h)
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
    shadow.shadowBlurRadius = 26
    shadow.shadowOffset = NSSize(width: 0, height: -10)
    NSGraphicsContext.saveGraphicsState()
    shadow.set()
    symbol.draw(in: target)
    NSGraphicsContext.restoreGraphicsState()
}

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("png encode failed") }
try png.write(to: URL(fileURLWithPath: outPath))
print("wrote \(outPath)")
