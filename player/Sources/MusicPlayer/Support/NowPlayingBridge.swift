import AppKit
import MediaPlayer
import PlayerCore

/// 系统「正在播放」与媒体键的桥接（M6）：
/// - `MPNowPlayingInfoCenter`：曲名 / 歌手 / 专辑 / 时长 / 当前进度 / 播放速率 / 封面；
/// - `MPRemoteCommandCenter`：播放、暂停、播放暂停切换、上一首、下一首、拖动进度。
/// 只在主线程使用；回调都在主线程触发（AppKit / MediaPlayer 保证）。
final class NowPlayingBridge {
    struct Handlers {
        let play: () -> Bool
        let pause: () -> Bool
        let toggle: () -> Bool
        let next: () -> Bool
        let previous: () -> Bool
        let seek: (TimeInterval) -> Bool
    }

    private let infoCenter = MPNowPlayingInfoCenter.default()
    private let commandCenter = MPRemoteCommandCenter.shared()
    private var tokens: [(command: MPRemoteCommand, token: Any)] = []

    init() {
        let cc = commandCenter
        cc.playCommand.isEnabled = true
        cc.pauseCommand.isEnabled = true
        cc.togglePlayPauseCommand.isEnabled = true
        cc.nextTrackCommand.isEnabled = true
        cc.previousTrackCommand.isEnabled = true
        cc.changePlaybackPositionCommand.isEnabled = true
        // 本播放器没有的功能先关掉，避免控制中心 / 媒体键出现无效按钮。
        cc.skipForwardCommand.isEnabled = false
        cc.skipBackwardCommand.isEnabled = false
        cc.seekForwardCommand.isEnabled = false
        cc.seekBackwardCommand.isEnabled = false
        cc.ratingCommand.isEnabled = false
        cc.likeCommand.isEnabled = false
        cc.dislikeCommand.isEnabled = false
        cc.bookmarkCommand.isEnabled = false
    }

    func setHandlers(_ handlers: Handlers) {
        removeTargets()
        add(commandCenter.playCommand) { handlers.play() }
        add(commandCenter.pauseCommand) { handlers.pause() }
        add(commandCenter.togglePlayPauseCommand) { handlers.toggle() }
        add(commandCenter.nextTrackCommand) { handlers.next() }
        add(commandCenter.previousTrackCommand) { handlers.previous() }

        let seekToken = commandCenter.changePlaybackPositionCommand.addTarget { event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            return handlers.seek(event.positionTime) ? .success : .noSuchContent
        }
        tokens.append((commandCenter.changePlaybackPositionCommand, seekToken))
    }

    private func add(_ command: MPRemoteCommand, _ action: @escaping () -> Bool) {
        let token = command.addTarget { _ in
            action() ? .success : .noSuchContent
        }
        tokens.append((command, token))
    }

    private func removeTargets() {
        for item in tokens {
            item.command.removeTarget(item.token)
        }
        tokens.removeAll()
    }

    /// 发布当前曲目信息给系统（控制中心 / 正在播放磁贴）。
    func update(track: Track?, isPlaying: Bool, currentTime: TimeInterval, duration: TimeInterval, artwork: NSImage?) {
        guard let track else {
            clear()
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title ?? track.fileName,
            MPMediaItemPropertyPlaybackDuration: max(duration, 0),
            MPNowPlayingInfoPropertyElapsedPlaybackTime: max(0, currentTime),
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        if let artist = track.artist, !artist.isEmpty {
            info[MPMediaItemPropertyArtist] = artist
        }
        if let album = track.album, !album.isEmpty {
            info[MPMediaItemPropertyAlbumTitle] = album
        }
        if let artwork {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: artwork.size) { _ in artwork }
        }
        infoCenter.nowPlayingInfo = info
        infoCenter.playbackState = isPlaying ? .playing : .paused
    }

    /// 没有当前曲目：清空系统「正在播放」。
    func clear() {
        infoCenter.nowPlayingInfo = nil
        infoCenter.playbackState = .stopped
    }

    /// 进程退出前解绑命令，防止系统继续把媒体键路由给已退出的应用。
    func tearDown() {
        removeTargets()
        clear()
    }
}
