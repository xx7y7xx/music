import SwiftUI
import PlayerCore

@main
struct MusicPlayerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup("MusicPlayer") {
            RootView()
                .frame(minWidth: 1000, minHeight: 640)
        }
        .commands {
            PlaybackCommands()
        }
    }
}

/// 菜单栏「播放」：带 ⌘/⌥ 的快捷键挂在这里（菜单里自动显示快捷键符号，也能用鼠标点）。
/// 空格 / M 不在这里 —— 无修饰的菜单快捷键会在文本输入之前被主菜单截走，
/// 它们由 `KeyboardShortcutHandler` 的本地监听处理
/// （docs/plans/2026-12-29-player-keyboard-shortcuts.md §4.3）。
struct PlaybackCommands: Commands {
    var body: some Commands {
        CommandMenu("播放") {
            Button("上一首") { AppState.shared.player.previous() }
                .keyboardShortcut(.leftArrow, modifiers: .command)
            Button("下一首") { AppState.shared.player.next() }
                .keyboardShortcut(.rightArrow, modifiers: .command)
            Divider()
            Button("快退 5 秒") { AppState.shared.player.seek(by: -ShortcutRouter.seekSmallStep) }
                .keyboardShortcut(.leftArrow, modifiers: .option)
            Button("快进 5 秒") { AppState.shared.player.seek(by: ShortcutRouter.seekSmallStep) }
                .keyboardShortcut(.rightArrow, modifiers: .option)
            Divider()
            Button("音量调高") { AppState.shared.player.stepVolume(by: ShortcutRouter.volumeStep) }
                .keyboardShortcut(.upArrow, modifiers: .command)
            Button("音量调低") { AppState.shared.player.stepVolume(by: -ShortcutRouter.volumeStep) }
                .keyboardShortcut(.downArrow, modifiers: .command)
            Divider()
            Button("播放 / 暂停") { AppState.shared.player.togglePlayPause() }
            Button("静音 / 取消静音") { AppState.shared.player.toggleMute() }
        }
    }
}
