import Foundation

/// 启动 / U 盘重挂后的恢复计划（纯决策，不读写 UserDefaults）。
/// 方案见 docs/plans/2026-12-31-player-logic-unit-tests.md §3.1。
public struct ResumePlan: Equatable, Sendable {
    public struct Restore: Equatable, Sendable {
        public var track: Track
        /// 保存的位置（已把负值夹到 0；不按曲目时长夹取，夹取由 PlaybackController.restore 负责）
        public var position: TimeInterval
        /// 队列 = 曲目所在目录的自然序曲目（relativePath）
        public var queueTrackIDs: [String]
        public var startIndex: Int

        public init(track: Track, position: TimeInterval, queueTrackIDs: [String], startIndex: Int) {
            self.track = track
            self.position = position
            self.queueTrackIDs = queueTrackIDs
            self.startIndex = startIndex
        }
    }

    /// 恢复到哪个目录（校验后；不成立为 []）
    public var directory: [String]
    /// 非 nil = 要恢复的曲目与队列
    public var restore: Restore?
    /// 非 nil 时调用方清掉 lastTrackPath / lastPosition 并显示该提示
    public var staleTrackNotice: String?

    public init(directory: [String], restore: Restore? = nil, staleTrackNotice: String? = nil) {
        self.directory = directory
        self.restore = restore
        self.staleTrackNotice = staleTrackNotice
    }
}

public enum ResumePlanner {
    public static let staleTrackNoticeText = "上次播放的曲目已不存在"

    /// 启动恢复（传上次保存的目录）与 U 盘重挂（传当前目录）共用同一套计划：
    /// - 目录：保存的目录在目录树里存在才恢复，否则回 `[]`；
    /// - 曲目：`savedTrackPath` 为空 → 不恢复；曲目不在索引 → 清记录并提示（`staleTrackNotice`）；
    ///   所在目录不在树里 / 路径不在该目录曲目里 → 静默不恢复；
    /// - 正常：队列 = 该目录 `folder.tracks` 自然序，位置 = `max(0, savedPosition)`。
    public static func plan(
        savedDirectory: [String],
        savedTrackPath: String?,
        savedPosition: TimeInterval,
        index: LibraryIndex
    ) -> ResumePlan {
        let directory = index.root.folder(at: savedDirectory) != nil ? savedDirectory : []
        guard let path = savedTrackPath, !path.isEmpty else {
            return ResumePlan(directory: directory)
        }
        guard let track = index.tracks.first(where: { $0.relativePath == path }) else {
            // 上次曲目已不在曲库里：清掉记录（由调用方执行），只保留上次目录，并提示。
            return ResumePlan(directory: directory, staleTrackNotice: staleTrackNoticeText)
        }
        let components = path.split(separator: "/").map(String.init)
        let folderPath = Array(components.dropLast())
        guard let folder = index.root.folder(at: folderPath) else {
            return ResumePlan(directory: directory)
        }
        let queue = folder.tracks.map(\.relativePath)
        guard let start = queue.firstIndex(of: path) else {
            return ResumePlan(directory: directory)
        }
        return ResumePlan(
            directory: directory,
            restore: ResumePlan.Restore(
                track: track,
                position: max(0, savedPosition),
                queueTrackIDs: queue,
                startIndex: start
            )
        )
    }
}
