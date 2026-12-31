import Foundation

/// 音量与静音联动的纯规则（不读写 UserDefaults、不碰音频引擎）。
/// 方案见 docs/plans/2026-12-31-player-logic-unit-tests.md §3.2。
public enum VolumeRules {
    public static let defaultVolume: Double = 0.7

    /// 启动归一：无存档 → defaultVolume；否则夹到 [0, 1]。
    public static func normalized(saved: Double?) -> Double {
        guard let saved else { return defaultVolume }
        return min(1, max(0, saved))
    }

    /// ±步进：夹到 [0, 1] 后保留两位小数（避免浮点累积误差）。
    public static func stepped(from volume: Double, by delta: Double) -> Double {
        let stepped = min(1, max(0, volume + delta))
        return (stepped * 100).rounded() / 100
    }

    /// 静音联动的记忆：记住静音前音量、维护静音态。
    /// 不保存「当前音量」——当前音量仍是 PlaybackController 的 @Published volume。
    public struct MuteMemory: Equatable, Sendable {
        /// 最近一次非零音量；初值恒为 defaultVolume（不持久化）
        public private(set) var volumeBeforeMute: Double
        public private(set) var isMuted: Bool

        /// 启动归一后的音量 → 初始静音态。
        public init(volume: Double) {
            self.volumeBeforeMute = VolumeRules.defaultVolume
            self.isMuted = false
            if volume > 0 {
                self.volumeBeforeMute = volume
            } else {
                self.isMuted = true
            }
        }

        /// 音量被设成 volume 之后的记忆与静音态（与原 didSet 逐字一致；不做夹取）。
        public mutating func volumeChanged(to volume: Double) {
            if volume > 0 {
                volumeBeforeMute = volume
                if isMuted { isMuted = false }
            } else if !isMuted {
                isMuted = true
            }
        }

        /// 静音键要把音量设成的目标值：> 0 → 0；== 0 → volumeBeforeMute。
        public func toggledTarget(currentVolume: Double) -> Double {
            currentVolume > 0 ? 0 : volumeBeforeMute
        }
    }
}
