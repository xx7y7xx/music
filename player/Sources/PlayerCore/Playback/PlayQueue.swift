import Foundation

public enum RepeatMode: String, Codable, Sendable, Equatable {
    case off
    case all
    case one

    /// 循环模式轮换：off → all → one → off。
    public var next: RepeatMode {
        switch self {
        case .off: return .all
        case .all: return .one
        case .one: return .off
        }
    }
}

public enum AdvanceDecision: Equatable, Sendable {
    case play(Int)
    case replayCurrent
    case stop
}

/// 播放队列与播放模式（纯逻辑，不碰音频输出，便于单测）。
/// - 队列 = 一组曲目（trackID = 相对路径）的自然顺序；`order` 是实际播放顺序（随机时是洗牌排列）。
/// - 手动上一首 / 下一首：到头 / 到底后回绕；上一首在播放超过 3 秒时由上层改为「回到本曲开头」。
/// - 自然播完：单曲循环重播当前；列表循环到底回开头；关闭循环则停。
public struct PlayQueue: Equatable {
    public private(set) var trackIDs: [String]
    public private(set) var currentIndex: Int?
    public var repeatMode: RepeatMode
    /// 播放顺序（trackIDs 的下标）。未随机时是自然顺序；随机时当前曲目固定排在首位，其余为洗牌结果。
    public private(set) var order: [Int]
    private var shuffled: Bool = false

    public var isShuffled: Bool { shuffled }

    public var currentTrackID: String? {
        guard let currentIndex, trackIDs.indices.contains(currentIndex) else { return nil }
        return trackIDs[currentIndex]
    }

    public init(trackIDs: [String] = [], startAt index: Int? = nil, repeatMode: RepeatMode = .off) {
        self.trackIDs = trackIDs
        self.repeatMode = repeatMode
        self.order = Array(trackIDs.indices)
        if let index, trackIDs.indices.contains(index) {
            self.currentIndex = index
        } else {
            self.currentIndex = nil
        }
    }

    /// 设置新队列并从 startAt 开始；保留当前随机开关（开启时把 startAt 排在新顺序最前）。
    public mutating func setQueue(trackIDs: [String], startAt index: Int, shuffle: (([Int]) -> [Int])? = nil) {
        self.trackIDs = trackIDs
        self.order = Array(trackIDs.indices)
        self.currentIndex = trackIDs.indices.contains(index) ? index : nil
        if shuffled {
            rebuildShuffledOrder(keepingCurrent: true, shuffle: shuffle)
        }
    }

    /// 开关随机。开启时当前曲目排在新顺序最前；关闭时恢复自然顺序（当前曲目不变）。
    public mutating func setShuffled(_ on: Bool, shuffle: (([Int]) -> [Int])? = nil) {
        guard on != shuffled else { return }
        shuffled = on
        if on {
            rebuildShuffledOrder(keepingCurrent: true, shuffle: shuffle)
        } else {
            order = Array(trackIDs.indices)
        }
    }

    private mutating func rebuildShuffledOrder(keepingCurrent: Bool, shuffle: (([Int]) -> [Int])? = nil) {
        let all = Array(trackIDs.indices)
        var reordered = (shuffle ?? { $0.shuffled() })(all)
        if keepingCurrent, let current = currentIndex, let pos = reordered.firstIndex(of: current) {
            reordered.remove(at: pos)
            reordered.insert(current, at: 0)
        }
        order = reordered
    }

    /// 手动「下一首」：到底后回开头。
    public mutating func advanceManual() -> Int? {
        guard let current = currentIndex,
              let pos = order.firstIndex(of: current) else { return nil }
        let next = pos + 1 < order.count ? order[pos + 1] : order[0]
        currentIndex = next
        return next
    }

    /// 手动「上一首」：到头后回末尾。
    public mutating func goBackManual() -> Int? {
        guard let current = currentIndex,
              let pos = order.firstIndex(of: current) else { return nil }
        let prev = pos > 0 ? order[pos - 1] : order[order.count - 1]
        currentIndex = prev
        return prev
    }

    /// 自然播完后的决定。
    public mutating func advanceAfterEnd() -> AdvanceDecision {
        guard let current = currentIndex,
              let pos = order.firstIndex(of: current) else { return .stop }
        switch repeatMode {
        case .one:
            return .replayCurrent
        case .all:
            let next = pos + 1 < order.count ? order[pos + 1] : order[0]
            currentIndex = next
            return .play(next)
        case .off:
            guard pos + 1 < order.count else { return .stop }
            let next = order[pos + 1]
            currentIndex = next
            return .play(next)
        }
    }
}
