import Foundation

/// 键盘快捷键的纯逻辑映射：把「键码 + 修饰键 + 上下文」解析成语义动作。
/// 不 import AppKit —— NSEvent 的胶水与窗口 / 输入状态守卫在
/// MusicPlayer/Support/KeyboardShortcutHandler.swift。
/// 方案见 docs/plans/2026-12-29-player-keyboard-shortcuts.md。
public enum ShortcutAction: Equatable, Sendable {
    case togglePlayPause
    case mute
    case previousTrack
    case nextTrack
    case seekBackward(TimeInterval)
    case seekForward(TimeInterval)
    case volumeUp
    case volumeDown
}

/// 只取 command / option / shift / control 四个修饰键。
/// NSEvent 的 modifierFlags 还带 .function（方向键自带）等其它位，App 层映射时必须先过滤。
public struct ShortcutModifiers: OptionSet, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let command = ShortcutModifiers(rawValue: 0b0001)
    public static let option = ShortcutModifiers(rawValue: 0b0010)
    public static let shift = ShortcutModifiers(rawValue: 0b0100)
    public static let control = ShortcutModifiers(rawValue: 0b1000)
}

/// 解析时依赖的界面上下文。
public struct ShortcutContext: Equatable, Sendable {
    /// 沉浸播放页是否展开（展开时方向键才接管为 seek / 音量）。
    public var isImmersive: Bool
    /// 覆盖层（问题面板）是否打开：打开时沉浸页方向键放行给覆盖层滚动。
    public var arrowsBlockedByOverlay: Bool

    public init(isImmersive: Bool = false, arrowsBlockedByOverlay: Bool = false) {
        self.isImmersive = isImmersive
        self.arrowsBlockedByOverlay = arrowsBlockedByOverlay
    }
}

public enum ShortcutResolution: Equatable, Sendable {
    /// 执行动作并吞掉事件。
    case perform(ShortcutAction)
    /// 吞掉事件但不做事（切换型按键的长按连发）。
    case consume
    /// 放行，交给系统 / 菜单栏。
    case pass
}

public enum ShortcutRouter {
    /// 物理键位（ANSI 虚拟键码），不依赖当前键盘布局字符。
    public enum Key {
        public static let space: UInt16 = 49
        public static let m: UInt16 = 46
        public static let leftArrow: UInt16 = 123
        public static let rightArrow: UInt16 = 124
        public static let downArrow: UInt16 = 125
        public static let upArrow: UInt16 = 126
    }

    public static let seekSmallStep: TimeInterval = 5
    public static let seekLargeStep: TimeInterval = 30
    public static let volumeStep: Double = 0.05

    /// 判定顺序：
    /// 1. 无修饰的 Space / M：全局生效（不看上下文）；切换型按键忽略长按连发。
    /// 2. 其余键仅在沉浸页、且覆盖层未打开时，未修饰（或 ⇧ 修饰）的方向键才接管。
    /// 3. 带 ⌘/⌥/⌃ 的组合键一律放行 —— 走菜单栏「播放」菜单。
    public static func resolve(
        keyCode: UInt16,
        modifiers: ShortcutModifiers,
        isRepeat: Bool,
        context: ShortcutContext
    ) -> ShortcutResolution {
        let none: ShortcutModifiers = []
        if modifiers == none {
            switch keyCode {
            case Key.space:
                return isRepeat ? .consume : .perform(.togglePlayPause)
            case Key.m:
                return isRepeat ? .consume : .perform(.mute)
            default:
                break
            }
        }

        guard context.isImmersive, !context.arrowsBlockedByOverlay else { return .pass }

        if modifiers == none {
            switch keyCode {
            case Key.leftArrow: return .perform(.seekBackward(seekSmallStep))
            case Key.rightArrow: return .perform(.seekForward(seekSmallStep))
            case Key.upArrow: return .perform(.volumeUp)
            case Key.downArrow: return .perform(.volumeDown)
            default: return .pass
            }
        }
        if modifiers == [.shift] {
            switch keyCode {
            case Key.leftArrow: return .perform(.seekBackward(seekLargeStep))
            case Key.rightArrow: return .perform(.seekForward(seekLargeStep))
            default: return .pass
            }
        }
        return .pass
    }
}
