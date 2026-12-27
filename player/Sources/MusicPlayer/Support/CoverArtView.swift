import SwiftUI
import AppKit
import PlayerCore

/// 方形封面：优先显示真实封面（异步加载；内存/磁盘缓存由 CoverResolver 负责），没有则显示渐变占位。
/// 播放条小封面与沉浸页大封面都用它，配合 matchedGeometryEffect 做展开 / 收起动画。
/// 切歌 / 首次加载时新封面以「淡入 + 轻微放大 0.96 → 1」出现，旧封面向占位底色淡出（减弱动态效果时只淡入淡出、不缩放）。
struct CoverArtView: View {
    let key: String
    /// 在后台线程调用；返回 nil 表示没有封面（显示占位）。
    let load: @Sendable () -> NSImage?
    let placeholderSeed: String
    let placeholderLabel: String?
    var cornerRadius: CGFloat = 8

    @State private var image: NSImage?
    @State private var imageKey: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var coverTransition: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96))
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // 占位始终垫在底下：旧封面淡出时露出的就是它，新封面淡入时也有底色可压。
                CoverPlaceholder(seed: placeholderSeed, label: placeholderLabel, cornerRadius: 0)
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        // 按 key 区分身份：切歌时旧图移除 + 新图插入，各自的 transition 才成立。
                        .id(imageKey ?? key)
                        .transition(coverTransition)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .overlay(RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(Color.white.opacity(0.08)))
        .task(id: key) {
            let loaded = await Task.detached(priority: .userInitiated) { load() }.value
            // 快速切歌时旧任务可能晚到，丢弃，别覆盖新曲目的封面。
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.3)) {
                image = loaded
                imageKey = key
            }
        }
    }
}
