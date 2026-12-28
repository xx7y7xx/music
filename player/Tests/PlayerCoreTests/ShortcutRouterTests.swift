import Testing
import Foundation
@testable import PlayerCore

@Suite("键盘快捷键映射")
struct ShortcutRouterTests {

    private let plain = ShortcutContext(isImmersive: false, arrowsBlockedByOverlay: false)
    private let immersive = ShortcutContext(isImmersive: true, arrowsBlockedByOverlay: false)
    private let immersiveBlocked = ShortcutContext(isImmersive: true, arrowsBlockedByOverlay: true)

    private func resolve(
        _ keyCode: UInt16,
        _ context: ShortcutContext,
        modifiers: ShortcutModifiers = [],
        isRepeat: Bool = false
    ) -> ShortcutResolution {
        ShortcutRouter.resolve(keyCode: keyCode, modifiers: modifiers, isRepeat: isRepeat, context: context)
    }

    @Test func spaceTogglesPlayPauseAndIgnoresRepeat() {
        #expect(resolve(ShortcutRouter.Key.space, plain) == .perform(.togglePlayPause))
        #expect(resolve(ShortcutRouter.Key.space, immersive) == .perform(.togglePlayPause))
        // 覆盖层打开时空格仍生效
        #expect(resolve(ShortcutRouter.Key.space, immersiveBlocked) == .perform(.togglePlayPause))
        // 长按连发：吞掉但不重复切换
        #expect(resolve(ShortcutRouter.Key.space, plain, isRepeat: true) == .consume)
    }

    @Test func spaceWithModifiersPassesThrough() {
        #expect(resolve(ShortcutRouter.Key.space, plain, modifiers: [.command]) == .pass)  // ⌘Space 留给 Spotlight
        #expect(resolve(ShortcutRouter.Key.space, plain, modifiers: [.option]) == .pass)
        #expect(resolve(ShortcutRouter.Key.space, plain, modifiers: [.shift]) == .pass)
        #expect(resolve(ShortcutRouter.Key.space, plain, modifiers: [.control]) == .pass)
    }

    @Test func mTogglesMuteAndIgnoresRepeat() {
        #expect(resolve(ShortcutRouter.Key.m, plain) == .perform(.mute))
        #expect(resolve(ShortcutRouter.Key.m, immersive) == .perform(.mute))
        #expect(resolve(ShortcutRouter.Key.m, plain, isRepeat: true) == .consume)
        #expect(resolve(ShortcutRouter.Key.m, plain, modifiers: [.command]) == .pass)
        #expect(resolve(ShortcutRouter.Key.m, plain, modifiers: [.option]) == .pass)
    }

    @Test func arrowsPassOutsideImmersive() {
        for key in [
            ShortcutRouter.Key.leftArrow,
            ShortcutRouter.Key.rightArrow,
            ShortcutRouter.Key.upArrow,
            ShortcutRouter.Key.downArrow
        ] {
            #expect(resolve(key, plain) == .pass)
        }
        #expect(resolve(ShortcutRouter.Key.leftArrow, plain, modifiers: [.shift]) == .pass)
    }

    @Test func immersiveArrowsSeekAndStepVolume() {
        #expect(resolve(ShortcutRouter.Key.leftArrow, immersive) == .perform(.seekBackward(5)))
        #expect(resolve(ShortcutRouter.Key.rightArrow, immersive) == .perform(.seekForward(5)))
        #expect(resolve(ShortcutRouter.Key.leftArrow, immersive, modifiers: [.shift]) == .perform(.seekBackward(30)))
        #expect(resolve(ShortcutRouter.Key.rightArrow, immersive, modifiers: [.shift]) == .perform(.seekForward(30)))
        #expect(resolve(ShortcutRouter.Key.upArrow, immersive) == .perform(.volumeUp))
        #expect(resolve(ShortcutRouter.Key.downArrow, immersive) == .perform(.volumeDown))
        // 长按连发允许（跳转型）
        #expect(resolve(ShortcutRouter.Key.leftArrow, immersive, isRepeat: true) == .perform(.seekBackward(5)))
    }

    @Test func overlayBlocksImmersiveArrowsButNotSpaceOrM() {
        #expect(resolve(ShortcutRouter.Key.leftArrow, immersiveBlocked) == .pass)
        #expect(resolve(ShortcutRouter.Key.rightArrow, immersiveBlocked, modifiers: [.shift]) == .pass)
        #expect(resolve(ShortcutRouter.Key.upArrow, immersiveBlocked) == .pass)
        #expect(resolve(ShortcutRouter.Key.downArrow, immersiveBlocked) == .pass)
        #expect(resolve(ShortcutRouter.Key.space, immersiveBlocked) == .perform(.togglePlayPause))
        #expect(resolve(ShortcutRouter.Key.m, immersiveBlocked) == .perform(.mute))
    }

    @Test func modifiedArrowsPassToMenu() {
        // 带 ⌘/⌥ 的方向键交给菜单栏「播放」菜单（切歌 / 快进快退 / 音量）
        #expect(resolve(ShortcutRouter.Key.leftArrow, immersive, modifiers: [.command]) == .pass)
        #expect(resolve(ShortcutRouter.Key.rightArrow, immersive, modifiers: [.command]) == .pass)
        #expect(resolve(ShortcutRouter.Key.leftArrow, immersive, modifiers: [.option]) == .pass)
        #expect(resolve(ShortcutRouter.Key.rightArrow, immersive, modifiers: [.option]) == .pass)
        #expect(resolve(ShortcutRouter.Key.upArrow, immersive, modifiers: [.command]) == .pass)
        #expect(resolve(ShortcutRouter.Key.downArrow, immersive, modifiers: [.command]) == .pass)
        #expect(resolve(ShortcutRouter.Key.leftArrow, immersive, modifiers: [.control]) == .pass)
        #expect(resolve(ShortcutRouter.Key.leftArrow, immersive, modifiers: [.shift, .command]) == .pass)
    }

    @Test func unrelatedKeysPassThrough() {
        #expect(resolve(0, plain) == .pass)   // A
        #expect(resolve(48, plain) == .pass)  // Tab
        #expect(resolve(36, plain) == .pass)  // Return
        #expect(resolve(53, plain) == .pass)  // Esc（仍由 EscapeKeyHandler 处理）
        #expect(resolve(53, immersive) == .pass)
    }
}
