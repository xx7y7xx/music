import Foundation
import Combine
import PlayerCore

/// 只含「当前曲目路径 + 是否正在播放」的轻量发布者：列表行只观察它，
/// 避免每次进度 tick（0.2 秒）都重算整个曲目列表。
final class NowPlayingMarker: ObservableObject {
    @Published var currentPath: String?
    @Published var isPlaying: Bool = false
}

/// 播放编排：把 PlayQueue（队列 / 模式）与 PlayerEngine（AVAudioPlayer）接起来，
/// 对外发布 UI 需要的状态。只在主线程使用。
final class PlaybackController: ObservableObject {
    /// 列表行观察的轻量标记（不随进度 tick 变化）。
    let marker = NowPlayingMarker()

    private let engine = PlayerEngine()
    private var queue = PlayQueue()
    private var tracksByPath: [String: Track] = [:]
    private var rootURL: URL?
    private var timer: Timer?

    @Published private(set) var currentTrack: Track? {
        didSet {
            let path = currentTrack?.relativePath
            if marker.currentPath != path { marker.currentPath = path }
        }
    }
    @Published private(set) var isPlaying = false {
        didSet {
            if marker.isPlaying != isPlaying { marker.isPlaying = isPlaying }
        }
    }
    @Published private(set) var currentTime: TimeInterval = 0
    @Published private(set) var duration: TimeInterval = 0
    @Published var volume: Double = 0.7 {
        didSet { engine.volume = Float(volume) }
    }
    @Published private(set) var repeatMode: RepeatMode = .off
    @Published private(set) var isShuffled = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var isSeeking = false
    @Published private(set) var queueCount = 0

    init() {
        engine.volume = Float(volume)
        engine.onFinish = { [weak self] _ in self?.handleNaturalFinish() }
        engine.onError = { [weak self] _, message in self?.handleEngineError(message) }
    }

    deinit {
        timer?.invalidate()
    }

    // MARK: 曲库

    /// 扫描完成后设置曲库；停止当前播放（队列里的旧路径不再可信）。
    func setLibrary(_ index: LibraryIndex) {
        stopTimer()
        engine.stop()
        isPlaying = false
        currentTime = 0
        duration = 0
        errorMessage = nil
        currentTrack = nil
        queue = PlayQueue()
        queueCount = 0
        tracksByPath = Dictionary(uniqueKeysWithValues: index.tracks.map { ($0.relativePath, $0) })
        rootURL = URL(fileURLWithPath: index.rootPath, isDirectory: true)
    }

    // MARK: 播放入口

    /// 播放一批曲目里的第 startAt 首：队列 = 这批曲目（按传入顺序）。
    func play(trackIDs: [String], startAt index: Int) {
        guard let rootURL,
              index >= 0, index < trackIDs.count,
              let track = tracksByPath[trackIDs[index]] else { return }
        queue.repeatMode = repeatMode
        queue.setQueue(trackIDs: trackIDs, startAt: index)
        queueCount = trackIDs.count
        errorMessage = nil
        loadAndPlay(track, rootURL: rootURL)
    }

    func togglePlayPause() {
        guard let track = currentTrack, let rootURL else { return }
        if engine.currentURL == nil {
            // 上一次加载失败：重试
            loadAndPlay(track, rootURL: rootURL)
            return
        }
        if isPlaying {
            engine.pause()
            isPlaying = false
            stopTimer()
        } else {
            if duration > 0, currentTime >= duration - 0.05 {
                engine.currentTime = 0
                currentTime = 0
            }
            errorMessage = nil
            if engine.play() {
                isPlaying = true
                startTimer()
            } else {
                errorMessage = "无法继续播放：\(track.fileName)（播放器拒绝播放）"
            }
        }
    }

    func next() {
        guard let rootURL else { return }
        guard let index = queue.advanceManual(), let track = tracksByPath[queue.trackIDs[index]] else { return }
        errorMessage = nil
        loadAndPlay(track, rootURL: rootURL)
    }

    func previous() {
        guard currentTrack != nil, rootURL != nil else { return }
        // 播放超过 3 秒：回到本曲开头
        if currentTime > 3 {
            seek(to: 0)
            return
        }
        guard let rootURL, let index = queue.goBackManual(),
              let track = tracksByPath[queue.trackIDs[index]] else { return }
        errorMessage = nil
        loadAndPlay(track, rootURL: rootURL)
    }

    // MARK: 进度与音量

    func seek(to time: TimeInterval) {
        guard currentTrack != nil else { return }
        let clamped = max(0, min(time, max(duration, 0)))
        engine.currentTime = clamped
        currentTime = clamped
    }

    func scrub(to time: TimeInterval) {
        if isSeeking {
            currentTime = max(0, min(time, max(duration, 0)))
        } else {
            seek(to: time)
        }
    }

    func scrubBeganOrEnded(_ editing: Bool) {
        isSeeking = editing
        if !editing {
            seek(to: currentTime)
        }
    }

    // MARK: 模式

    func cycleRepeatMode() {
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
        queue.repeatMode = repeatMode
    }

    func toggleShuffle() {
        isShuffled.toggle()
        queue.setShuffled(isShuffled)
    }

    func clearError() {
        errorMessage = nil
    }

    // MARK: 内部

    private func loadAndPlay(_ track: Track, rootURL: URL) {
        stopTimer()
        let url = rootURL.appendingPathComponent(track.relativePath)
        currentTrack = track
        currentTime = 0
        duration = track.duration ?? 0
        do {
            try engine.load(url: url)
            engine.volume = Float(volume)
            let loadedDuration = engine.duration
            if loadedDuration > 0 { duration = loadedDuration }
            let ok = engine.play()
            isPlaying = ok
            if ok {
                startTimer()
            } else {
                errorMessage = "无法播放：\(track.fileName)（播放器拒绝播放）"
            }
        } catch {
            isPlaying = false
            errorMessage = error.localizedDescription
        }
    }

    private func handleNaturalFinish() {
        guard let rootURL else {
            isPlaying = false
            return
        }
        switch queue.advanceAfterEnd() {
        case .replayCurrent:
            engine.currentTime = 0
            currentTime = 0
            errorMessage = nil
            if engine.play() {
                isPlaying = true
                startTimer()
            } else {
                isPlaying = false
                errorMessage = "无法重播：\(currentTrack?.fileName ?? "当前曲目")（播放器拒绝播放）"
            }
        case .play(let index):
            guard queue.trackIDs.indices.contains(index),
                  let track = tracksByPath[queue.trackIDs[index]] else {
                isPlaying = false
                stopTimer()
                return
            }
            errorMessage = nil
            loadAndPlay(track, rootURL: rootURL)
        case .stop:
            isPlaying = false
            stopTimer()
            engine.currentTime = 0
            currentTime = 0
            let loaded = engine.duration
            if loaded > 0 { duration = loaded }
        }
    }

    private func handleEngineError(_ message: String) {
        isPlaying = false
        stopTimer()
        let name = currentTrack?.fileName ?? "当前曲目"
        errorMessage = "播放中断：\(name)（\(message)）"
    }

    private func startTimer() {
        stopTimer()
        // 0.1 秒节拍：进度条刷新足够细腻，歌词高亮（M5）也按这个节拍找当前行。
        let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard isPlaying, !isSeeking else { return }
        let loaded = engine.duration
        if loaded > 0 { duration = loaded }
        currentTime = max(0, min(engine.currentTime, max(duration, 0)))
    }
}
