import Foundation

/// 曲目行右键「添加到歌单」的前置判定结果（纯逻辑；写盘由 PlaylistStore.save 负责）。
public enum QuickAddDecision: Equatable, Sendable {
    /// 可直接写盘：draft 已在末尾追加该曲目
    case append(PlaylistDraft)
    /// 卡上文件哈希与扫描时不一致：重读后再试
    case staleCard
    /// 歌单含无法解析的行 / 读取失败，不能转成可编辑草稿
    case locked(message: String)
    /// 草稿里已有该曲目
    case alreadyInPlaylist(notice: String)
}

/// 歌单编辑保护的纯判定：只读锁因、可快捷添加列表、新歌单默认名、快捷添加前置。
/// 方案见 docs/plans/2026-12-31-player-logic-unit-tests.md §3.4。
public enum PlaylistEditPolicy {
    /// 不可编辑的原因（nil = 可编辑）。
    public static func lockReason(_ resolved: ResolvedPlaylist) -> String? {
        if let readError = resolved.playlist.readError {
            return "歌单无法读取（\(readError)），已锁定为只读"
        }
        if resolved.rows.contains(where: { if case .invalid = $0 { return true }; return false }) {
            return "歌单含无法解析的行，已锁定为只读（避免写回时损坏）；请先在文本编辑器里修好卡上文件"
        }
        return nil
    }

    public static func isEditable(_ resolved: ResolvedPlaylist) -> Bool {
        lockReason(resolved) == nil
    }

    /// 可快捷添加的目标歌单（编辑草稿存在时为空；跳过缺对齐结果或锁定的歌单，保持原顺序）。
    public static func editablePlaylists(
        playlists: [Playlist],
        resolved: [String: ResolvedPlaylist],
        isEditing: Bool
    ) -> [Playlist] {
        guard !isEditing else { return [] }
        return playlists.filter { playlist in
            guard let aligned = resolved[playlist.fileName] else { return false }
            return isEditable(aligned)
        }
    }

    /// 新建歌单的默认名：「新建歌单」「新建歌单 2」…（大小写不敏感查重）。
    public static func defaultNewPlaylistName(existingNames: [String]) -> String {
        let base = "新建歌单"
        let existing = Set(existingNames.map { $0.lowercased() })
        if !existing.contains(base.lowercased()) { return base }
        var n = 2
        while existing.contains("\(base) \(n)".lowercased()) { n += 1 }
        return "\(base) \(n)"
    }

    /// 快捷添加前置判定。顺序与现状一致：
    /// ① 现算哈希与扫描时哈希一致（`currentHash` 非 nil 且相等），否则 `staleCard`；
    /// ② 卡上内容能转成可编辑草稿，否则 `locked`；
    /// ③ 草稿已有该 `relativePath` → `alreadyInPlaylist`；
    /// ④ 追加成功 → `append`（路径不合法时抛出 `PlaylistValidationError`，交调用方提示「添加失败」）。
    public static func quickAddDecision(
        resolved: ResolvedPlaylist,
        currentHash: String?,
        expectedHash: String?,
        track: Track
    ) throws -> QuickAddDecision {
        guard let currentHash, currentHash == expectedHash else { return .staleCard }
        guard var draft = PlaylistDraft(playlist: resolved.playlist, baseHash: currentHash) else {
            return .locked(message: "这个歌单已锁定为只读（含无法解析的行）。")
        }
        if draft.rows.contains(where: { $0.relativePath == track.relativePath }) {
            return .alreadyInPlaylist(notice: "「\(track.title ?? track.fileName)」已在歌单「\(draft.name)」中")
        }
        try draft.append(relativePath: track.relativePath)
        return .append(draft)
    }
}
