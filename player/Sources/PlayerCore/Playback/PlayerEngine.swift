import Foundation
import AVFoundation

public enum PlayerEngineError: Error, LocalizedError, Equatable {
    case cannotOpen(fileName: String, reason: String)

    public var errorDescription: String? {
        switch self {
        case .cannotOpen(let fileName, let reason):
            return "无法播放：\(fileName)（\(reason)）"
        }
    }
}

/// AVAudioPlayer 的薄封装：只负责打开 / 播放 / 暂停 / 停止 / 定位 / 音量，以及把 delegate 回调转成闭包。
/// 队列、模式、UI 状态由上层（PlaybackController）管理。
public final class PlayerEngine: NSObject, AVAudioPlayerDelegate {
    private var player: AVAudioPlayer?
    public private(set) var currentURL: URL?
    public private(set) var isPlaying: Bool = false

    public var volume: Float = 0.7 {
        didSet { player?.volume = volume }
    }

    /// 自然播完。
    public var onFinish: ((PlayerEngine) -> Void)?
    /// 播放中途解码 / 音频错误。
    public var onError: ((PlayerEngine, String) -> Void)?

    public override init() {
        super.init()
    }

    public var duration: TimeInterval {
        player?.duration ?? 0
    }

    public var currentTime: TimeInterval {
        get { player?.currentTime ?? 0 }
        set {
            guard let player else { return }
            player.currentTime = max(0, min(newValue, player.duration))
        }
    }

    public func load(url: URL) throws {
        stop()
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw PlayerEngineError.cannotOpen(fileName: url.lastPathComponent, reason: "文件不存在")
        }
        do {
            let audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer.delegate = self
            audioPlayer.volume = volume
            audioPlayer.prepareToPlay()
            player = audioPlayer
            currentURL = url
            isPlaying = false
        } catch {
            player = nil
            currentURL = nil
            throw PlayerEngineError.cannotOpen(fileName: url.lastPathComponent, reason: error.localizedDescription)
        }
    }

    @discardableResult
    public func play() -> Bool {
        guard let player else { return false }
        let ok = player.play()
        isPlaying = ok
        return ok
    }

    public func pause() {
        player?.pause()
        isPlaying = false
    }

    /// 停止并释放当前音频（currentURL 变 nil）。
    public func stop() {
        player?.stop()
        player = nil
        currentURL = nil
        isPlaying = false
    }

    // MARK: AVAudioPlayerDelegate

    public func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        guard player === self.player else { return }
        isPlaying = false
        onFinish?(self)
    }

    public func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        guard player === self.player else { return }
        isPlaying = false
        onError?(self, error?.localizedDescription ?? "解码失败")
    }
}
