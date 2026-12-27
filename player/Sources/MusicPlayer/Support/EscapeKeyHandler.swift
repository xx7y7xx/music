import SwiftUI
import AppKit

/// 给全屏覆盖层（沉浸页、问题面板）装一个 App 级 Esc 监听。
/// `.onExitCommand` 依赖视图拿到焦点 / 进入命令链，覆盖层通常拿不到焦点（M4 实测无效），
/// 所以统一用 `NSEvent.addLocalMonitorForEvents`：onAppear 装、onDisappear 拆，按 Esc 时回调并吞掉事件。
struct EscapeKeyHandler: ViewModifier {
    let action: () -> Void
    @State private var monitor: Any?

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard monitor == nil else { return }
                let box = EscapeActionBox(action)
                monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                    guard event.keyCode == 53, // Esc
                          event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty
                    else { return event }
                    box.action()
                    return nil
                }
            }
            .onDisappear {
                if let monitor {
                    NSEvent.removeMonitor(monitor)
                    self.monitor = nil
                }
            }
    }
}

/// 监听闭包持有的是这份对象，而不是 ViewModifier 结构体本身。
private final class EscapeActionBox {
    let action: () -> Void
    init(_ action: @escaping () -> Void) { self.action = action }
}

extension View {
    /// 按 Esc 执行 `action`（App 级监听，不依赖焦点）。
    func onEscapeKey(_ action: @escaping () -> Void) -> some View {
        modifier(EscapeKeyHandler(action: action))
    }
}
