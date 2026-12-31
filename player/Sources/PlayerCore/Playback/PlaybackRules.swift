import Foundation

/// 播放位置、续播与「上一首」的纯判定（阈值 / 夹取公式与现状逐字一致）。
/// 方案见 docs/plans/2026-12-31-player-logic-unit-tests.md §3.3。
public enum PlaybackRules {
    /// 播放超过该秒数时「上一首」回到本曲开头（严格大于才算）。
    public static let previousRestartThreshold: TimeInterval = 3
    /// 结尾容差：暂停在此范围内再按播放从头开始；同时用作恢复位置的上限余量。
    public static let endRestartTolerance: TimeInterval = 0.05
    /// 播放中每前进该秒数落盘一次续播位置。
    public static let resumePersistStep: TimeInterval = 2

    public enum PreviousAction: Equatable, Sendable {
        case restartCurrent
        case goBack
    }

    /// seek 夹取：`max(0, min(time, max(duration, 0)))`。
    public static func clampedSeekTarget(_ time: TimeInterval, duration: TimeInterval) -> TimeInterval {
        max(0, min(time, max(duration, 0)))
    }

    /// 续播落盘位置：拖动中只保底非负；否则夹到 [0, duration]。
    public static func resumePosition(currentTime: TimeInterval, duration: TimeInterval, isSeeking: Bool) -> TimeInterval {
        if isSeeking {
            return max(0, currentTime)
        }
        return max(0, min(currentTime, max(duration, 0)))
    }

    /// 恢复上次曲目时的位置：`min(max(0, position), max(0, duration - 0.05))`。
    public static func restorePosition(_ position: TimeInterval, duration: TimeInterval) -> TimeInterval {
        min(max(0, position), max(0, duration - endRestartTolerance))
    }

    /// 暂停后按播放：若停在结尾容差内（且时长有效）则从 0 开始。
    public static func shouldRestartFromBeginning(currentTime: TimeInterval, duration: TimeInterval) -> Bool {
        duration > 0 && currentTime >= duration - endRestartTolerance
    }

    /// 「上一首」：播放超过 3 秒回本曲开头，否则切上一曲。
    public static func previousAction(currentTime: TimeInterval) -> PreviousAction {
        currentTime > previousRestartThreshold ? .restartCurrent : .goBack
    }

    /// 播放中每 2 秒落盘一次续播位置。
    public static func shouldPersistResumePosition(currentTime: TimeInterval, lastPersisted: TimeInterval) -> Bool {
        abs(currentTime - lastPersisted) >= resumePersistStep
    }
}
