import AppKit

/// 应用级代理（M6）：目前只提供 Dock 图标右键菜单（播放 / 暂停、上一首、下一首）。
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(menuItem("播放 / 暂停", action: #selector(togglePlayPause)))
        menu.addItem(menuItem("上一首", action: #selector(previousTrack)))
        menu.addItem(menuItem("下一首", action: #selector(nextTrack)))
        return menu
    }

    private func menuItem(_ title: String, action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func togglePlayPause() {
        AppState.shared.player.togglePlayPause()
    }

    @objc private func previousTrack() {
        AppState.shared.player.previous()
    }

    @objc private func nextTrack() {
        AppState.shared.player.next()
    }
}
