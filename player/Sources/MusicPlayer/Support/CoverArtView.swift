import SwiftUI
import AppKit
import PlayerCore

/// 方形封面：优先显示真实封面（异步加载；内存/磁盘缓存由 CoverResolver 负责），没有则显示渐变占位。
/// 播放条小封面与沉浸页大封面都用它，配合 matchedGeometryEffect 做展开 / 收起动画。
struct CoverArtView: View {
    let key: String
    /// 在后台线程调用；返回 nil 表示没有封面（显示占位）。
    let load: @Sendable () -> NSImage?
    let placeholderSeed: String
    let placeholderLabel: String?
    var cornerRadius: CGFloat = 8

    @State private var image: NSImage?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                } else {
                    CoverPlaceholder(seed: placeholderSeed, label: placeholderLabel, cornerRadius: 0)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .overlay(RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(Color.white.opacity(0.08)))
        .task(id: key) {
            let loaded = await Task.detached(priority: .userInitiated) { load() }.value
            withAnimation(.easeInOut(duration: 0.25)) {
                image = loaded
            }
        }
    }
}
