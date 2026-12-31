import Foundation
import AppKit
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
    private let nowPlaying = NowPlayingBridge()
    /// 封面提供者（AppState 在扫描完成后注入）：给系统「正在播放」提供封面。
    var artworkProvider: ((Track) -> NSImage?)?
    private var currentArtwork: NSImage?
    private var artworkTrackKey: String?
    private var lastPersistedPosition: TimeInterval = 0
    private var terminateObserver: NSObjectProtocol?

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
    /// 默认音量：初始值与静音恢复共用同一个常量。
    static let defaultVolume: Double = VolumeRules.defaultVolume

    @Published var volume: Double = PlaybackController.defaultVolume {
        didSet {
            // 静音联动：音量 > 0 记下可恢复的音量并解除静音；拖到 0 视为静音。
            muteMemory.volumeChanged(to: volume)
            if isMuted != muteMemory.isMuted { isMuted = muteMemory.isMuted }
            engine.volume = Float(volume)
            UserDefaults.standard.set(volume, forKey: PlayerDefaults.volume)
        }
    }
    /// 静音（= 音量调到 0）；M 再按回到 `volumeBeforeMute`。
    @Published private(set) var isMuted = false
    /// 静音联动的记忆（静音前音量 + 静音态）；不持久化，初值见 `init()`。
    private var muteMemory = VolumeRules.MuteMemory(volume: VolumeRules.defaultVolume)
    @Published private(set) var repeatMode: RepeatMode = .off
    @Published private(set) var isShuffled = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var isSeeking = false
    @Published private(set) var queueCount = 0

    init() {
        let defaults = UserDefaults.standard
        let savedVolume: Double? = defaults.object(forKey: PlayerDefaults.volume) != nil
            ? defaults.double(forKey: PlayerDefaults.volume)
            : nil
        let initialVolume = VolumeRules.normalized(saved: savedVolume)
        volume = initialVolume
        // 静音状态不持久化：按保存的音量还原；上次静音退出（volume == 0）时，M 恢复到默认音量。
        muteMemory = VolumeRules.MuteMemory(volume: initialVolume)
        isMuted = muteMemory.isMuted
        if let raw = defaults.string(forKey: PlayerDefaults.repeatMode), let mode = RepeatMode(rawValue: raw) {
            repeatMode = mode
        }
        isShuffled = defaults.bool(forKey: PlayerDefaults.isShuffled)

        engine.volume = Float(volume)
        queue.repeatMode = repeatMode
        queue.setShuffled(isShuffled)
        engine.onFinish = { [weak self] _ in self?.handleNaturalFinish() }
        engine.onError = { [weak self] _, message in self?.handleEngineError(message) }
        configureNowPlaying()
        terminateObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.saveResumeState()
        }
    }

    deinit {
        timer?.invalidate()
        if let terminateObserver { NotificationCenter.default.removeObserver(terminateObserver) }
        nowPlaying.tearDown()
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
        queue.repeatMode = repeatMode
        queue.setShuffled(isShuffled)
        queueCount = 0
        tracksByPath = Dictionary(uniqueKeysWithValues: index.tracks.map { ($0.relativePath, $0) })
        rootURL = URL(fileURLWithPath: index.rootPath, isDirectory: true)
        currentArtwork = nil
        artworkTrackKey = nil
        publishNowPlaying()
    }

    /// 后台刷新完成：只替换曲目映射与根 URL；不停播、不动队列与当前曲目（与 setLibrary 区分）。
    func updateLibrary(_ index: LibraryIndex) {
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
            saveResumeState()
        } else {
            if PlaybackRules.shouldRestartFromBeginning(currentTime: currentTime, duration: duration) {
                engine.currentTime = 0
                currentTime = 0
            }
            errorMessage = nil
            if engine.play() {
                isPlaying = true
                startTimer()
                lastPersistedPosition = currentTime
            } else {
                errorMessage = "无法继续播放：\(track.fileName)（播放器拒绝播放）"
            }
        }
        publishNowPlaying()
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
        if PlaybackRules.previousAction(currentTime: currentTime) == .restartCurrent {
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
        let clamped = PlaybackRules.clampedSeekTarget(time, duration: duration)
        engine.currentTime = clamped
        currentTime = clamped
        saveResumeState()
        publishNowPlaying()
    }

    func scrub(to time: TimeInterval) {
        if isSeeking {
            currentTime = PlaybackRules.clampedSeekTarget(time, duration: duration)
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

    /// 相对跳转（快退 / 快进），复用 `seek(to:)` 的边界夹取、续播保存与 Now Playing 刷新。
    func seek(by delta: TimeInterval) {
        guard currentTrack != nil else { return }
        seek(to: currentTime + delta)
    }

    /// 音量步进（±0.05）：夹在 [0, 1]，保留两位小数避免浮点累积误差。
    func stepVolume(by delta: Double) {
        volume = VolumeRules.stepped(from: volume, by: delta)
    }

    /// 静音 / 恢复：把音量调到 0（didSet 记下可恢复的音量并置 isMuted）；再按回到静音前的音量。
    func toggleMute() {
        volume = muteMemory.toggledTarget(currentVolume: volume)
    }

    // MARK: 模式

    func cycleRepeatMode() {
        repeatMode = repeatMode.next
        queue.repeatMode = repeatMode
        UserDefaults.standard.set(repeatMode.rawValue, forKey: PlayerDefaults.repeatMode)
    }

    func toggleShuffle() {
        isShuffled.toggle()
        queue.setShuffled(isShuffled)
        UserDefaults.standard.set(isShuffled, forKey: PlayerDefaults.isShuffled)
    }

    func clearError() {
        errorMessage = nil
    }

    // MARK: 系统集成与续播（M6）

    /// U 盘拔出等系统事件：若在播则暂停，并把续播位置落盘。
    func pauseForSystemEvent() {
        if isPlaying {
            engine.pause()
            isPlaying = false
            stopTimer()
        }
        saveResumeState()
        publishNowPlaying()
    }

    /// 保存续播位置（切歌、暂停、退出、每 2 秒各调一次）。
    func saveResumeState() {
        guard let track = currentTrack else { return }
        let position = PlaybackRules.resumePosition(currentTime: currentTime, duration: duration, isSeeking: isSeeking)
        let defaults = UserDefaults.standard
        defaults.set(track.relativePath, forKey: PlayerDefaults.lastTrackPath)
        defaults.set(position, forKey: PlayerDefaults.lastPosition)
        lastPersistedPosition = position
    }

    /// 启动 / U 盘重新挂载后恢复上次曲目与进度：加载但不播放，按播放键从该秒继续。
    func restore(track: Track, position: TimeInterval, queueTrackIDs: [String], startAt index: Int) {
        guard let rootURL, queueTrackIDs.indices.contains(index) else { return }
        stopTimer()
        errorMessage = nil
        queue.repeatMode = repeatMode
        queue.setQueue(trackIDs: queueTrackIDs, startAt: index)
        queueCount = queueTrackIDs.count
        currentTrack = track
        currentArtwork = nil
        artworkTrackKey = nil
        do {
            try engine.load(url: rootURL.appendingPathComponent(track.relativePath))
            engine.volume = Float(volume)
            let loaded = engine.duration
            duration = loaded > 0 ? loaded : (track.duration ?? 0)
            let clamped = PlaybackRules.restorePosition(position, duration: duration)
            engine.currentTime = clamped
            currentTime = clamped
            isPlaying = false
        } catch {
            isPlaying = false
            currentTime = 0
            duration = track.duration ?? 0
            errorMessage = "无法恢复上次曲目：\(track.fileName)（\(error.localizedDescription)）"
        }
        saveResumeState()
        publishNowPlaying()
    }

    private func configureNowPlaying() {
        nowPlaying.setHandlers(NowPlayingBridge.Handlers(
            play: { [weak self] in
                guard let self, self.currentTrack != nil else { return false }
                if !self.isPlaying { self.togglePlayPause() }
                return true
            },
            pause: { [weak self] in
                guard let self, self.isPlaying else { return false }
                self.togglePlayPause()
                return true
            },
            toggle: { [weak self] in
                guard let self, self.currentTrack != nil else { return false }
                self.togglePlayPause()
                return true
            },
            next: { [weak self] in
                guard let self, self.currentTrack != nil else { return false }
                self.next()
                return true
            },
            previous: { [weak self] in
                guard let self, self.currentTrack != nil else { return false }
                self.previous()
                return true
            },
            seek: { [weak self] time in
                guard let self, self.currentTrack != nil else { return false }
                self.seek(to: time)
                return true
            }
        ))
    }

    private func trackKey(_ track: Track) -> String {
        "\(track.relativePath)|\(track.fileSize)|\(track.modifiedAt)"
    }

    private func publishNowPlaying() {
        guard let track = currentTrack else {
            artworkTrackKey = nil
            currentArtwork = nil
            nowPlaying.update(track: nil, isPlaying: false, currentTime: 0, duration: 0, artwork: nil)
            return
        }
        let key = trackKey(track)
        if artworkTrackKey != key {
            artworkTrackKey = key
            currentArtwork = nil
            if let provider = artworkProvider {
                Task.detached(priority: .utility) {
                    let image = provider(track)
                    DispatchQueue.main.async { [weak self] in
                        guard let self, let current = self.currentTrack, self.trackKey(current) == key else { return }
                        self.currentArtwork = image
                        self.pushNowPlayingInfo()
                    }
                }
            }
        }
        pushNowPlayingInfo()
    }

    private func pushNowPlayingInfo() {
        nowPlaying.update(
            track: currentTrack,
            isPlaying: isPlaying,
            currentTime: currentTime,
            duration: max(duration, 0),
            artwork: currentArtwork
        )
    }

    // MARK: 内部

    private func loadAndPlay(_ track: Track, rootURL: URL) {
        stopTimer()
        let url = rootURL.appendingPathComponent(track.relativePath)
        currentTrack = track
        currentTime = 0
        duration = track.duration ?? 0
        currentArtwork = nil
        artworkTrackKey = nil
        do {
            try engine.load(url: url)
            engine.volume = Float(volume)
            let loadedDuration = engine.duration
            if loadedDuration > 0 { duration = loadedDuration }
            let ok = engine.play()
            isPlaying = ok
            if ok {
                startTimer()
                lastPersistedPosition = 0
                saveResumeState()
            } else {
                errorMessage = "无法播放：\(track.fileName)（播放器拒绝播放）"
            }
        } catch {
            isPlaying = false
            errorMessage = error.localizedDescription
        }
        publishNowPlaying()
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
                saveResumeState()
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
            saveResumeState()
        }
        publishNowPlaying()
    }

    private func handleEngineError(_ message: String) {
        isPlaying = false
        stopTimer()
        let name = currentTrack?.fileName ?? "当前曲目"
        errorMessage = "播放中断：\(name)（\(message)）"
        saveResumeState()
        publishNowPlaying()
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
        // 播放中每 2 秒落盘一次续播位置（切歌 / 暂停 / 退出另有即时写入）。
        if PlaybackRules.shouldPersistResumePosition(currentTime: currentTime, lastPersisted: lastPersistedPosition) {
            saveResumeState()
        }
    }
}
