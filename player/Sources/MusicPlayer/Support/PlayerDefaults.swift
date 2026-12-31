import Foundation

/// 播放器在 UserDefaults 里用的键（只落在 App 自己的 defaults 域里）。
/// 对应方案 §10：音量、循环/随机模式、上次目录、上次曲目与秒数。
enum PlayerDefaults {
    static let volume = "volume"
    static let repeatMode = "repeatMode"
    static let isShuffled = "isShuffled"
    static let lastTrackPath = "lastTrackPath"
    static let lastPosition = "lastPosition"
    static let lastDirectory = "lastDirectory"
    /// 资料库专辑墙的排序方式（LibraryCatalog.AlbumSort.rawValue）。
    static let albumSort = "libraryAlbumSort"
    /// 启动时是否在后台检查更新（缺省视为开；只影响启动，不影响 U 盘重插与手动重新扫描）。
    static let startupCheckUpdates = "startupCheckUpdates"

    /// 读取「启动时检查更新」开关：没写过该 key 时视为开。
    static var isStartupCheckUpdatesEnabled: Bool {
        UserDefaults.standard.object(forKey: startupCheckUpdates) as? Bool ?? true
    }
}
