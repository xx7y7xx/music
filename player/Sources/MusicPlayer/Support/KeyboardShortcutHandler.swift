import SwiftUI
import AppKit
import PlayerCore

/// App 级键盘快捷键监听：空格（播放/暂停）、M（静音）、沉浸页方向键（快退/快进、音量）。
/// 纯映射在 PlayerCore.ShortcutRouter；这里只做 NSEvent 胶水与守卫：
/// 只接受主窗口的事件、焦点在文本输入（含输入法组字）时放行、修饰键过滤后再比对。
/// 带 ⌘/⌥ 的组合键不在这里 —— 它们挂在菜单栏「播放」菜单（`MusicPlayerApp.swift`）：
/// 无修饰的菜单快捷键会在文本输入之前被主菜单截走，所以空格 / M 只能走本地监听。
struct KeyboardShortcutHandler: ViewModifier {
    let state: AppState
    @State private var monitor: Any?

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard monitor == nil else { return }
                let box = ShortcutKeyBox(state: state)
                monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                    box.handle(event)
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

/// 监听闭包持有的是这份对象，而不是 ViewModifier 结构体本身（同 EscapeKeyHandler 的写法）。
private final class ShortcutKeyBox {
    let state: AppState
    init(state: AppState) { self.state = state }

    /// 返回 nil = 吞掉事件；返回 event = 放行。
    func handle(_ event: NSEvent) -> NSEvent? {
        // 1. 只在主窗口里接管（NSOpenPanel 等模态面板、sheet 一律放行）。
        guard let window = event.window, window === NSApp.mainWindow else { return event }
        // 2. 文本输入放行：SwiftUI TextField 聚焦时 firstResponder 是 field editor（NSTextView），
        //    中文输入法组字也在其中 —— 空格是选字键，不能抢。
        if window.firstResponder is NSTextView { return event }

        let context = ShortcutContext(
            isImmersive: state.isImmersive,
            arrowsBlockedByOverlay: state.showProblemPanel
        )
        let resolution = ShortcutRouter.resolve(
            keyCode: event.keyCode,
            modifiers: Self.modifiers(from: event.modifierFlags),
            isRepeat: event.isARepeat,
            context: context
        )
        switch resolution {
        case .pass:
            return event
        case .consume:
            return nil
        case .perform(let action):
            perform(action)
            return nil
        }
    }

    /// 只取 command / option / shift / control；方向键自带的 .function 等其它位必须丢掉再比对。
    private static func modifiers(from flags: NSEvent.ModifierFlags) -> ShortcutModifiers {
        var result: ShortcutModifiers = []
        if flags.contains(.command) { result.insert(.command) }
        if flags.contains(.option) { result.insert(.option) }
        if flags.contains(.shift) { result.insert(.shift) }
        if flags.contains(.control) { result.insert(.control) }
        return result
    }

    private func perform(_ action: ShortcutAction) {
        let player = state.player
        switch action {
        case .togglePlayPause: player.togglePlayPause()
        case .mute: player.toggleMute()
        case .previousTrack: player.previous()
        case .nextTrack: player.next()
        case .seekBackward(let seconds): player.seek(by: -seconds)
        case .seekForward(let seconds): player.seek(by: seconds)
        case .volumeUp: player.stepVolume(by: ShortcutRouter.volumeStep)
        case .volumeDown: player.stepVolume(by: -ShortcutRouter.volumeStep)
        }
    }
}

extension View {
    /// 装上 App 级键盘快捷键监听；离开视图树（扫描中 / 未选曲库 / U 盘拔出）时自动拆掉。
    func onKeyboardShortcuts(state: AppState) -> some View {
        modifier(KeyboardShortcutHandler(state: state))
    }
}
