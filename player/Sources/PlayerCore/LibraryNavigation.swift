import Foundation

/// 资料库主区路由：资料库三视图 / 专辑详情 / 艺术家详情，或原目录视图（.folders）。
/// 默认首屏 = 专辑封面墙（见 docs/plans/2026-12-31-library-views.md）。
/// 原为 AppState 嵌套枚举，2026-12-31 下沉到 PlayerCore（docs/plans/2026-12-31-player-logic-unit-tests.md）。
public enum LibraryRoute: Equatable, Sendable {
    case folders
    case albums
    case artists
    case songs
    case album(String)
    case artist(String)
}

/// 侧栏「资料库」的三个分区。
public enum LibrarySection: Equatable, Sendable {
    case albums
    case artists
    case songs
}

/// 资料库导航的纯判定：侧栏高亮、重扫 / 重挂后的路由校验、问题定位的目录路径。
public enum LibraryNavigation {
    /// 当前应高亮的侧栏「资料库」分区；主区被歌单 / 问题类别 / 搜索 / 歌单编辑占用或停在目录视图时为 nil。
    public static func highlightedSection(
        route: LibraryRoute,
        hasPlaylistDraft: Bool,
        problemCategory: ProblemCategory?,
        selectedPlaylist: String?,
        searchText: String
    ) -> LibrarySection? {
        guard !hasPlaylistDraft, problemCategory == nil, selectedPlaylist == nil,
              searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        switch route {
        case .albums, .album: return .albums
        case .artists, .artist: return .artists
        case .songs: return .songs
        case .folders: return nil
        }
    }

    /// 重扫 / 换库 / 重挂后校验当前资料库路由是否还成立；catalog 为 nil 或对应专辑 / 艺术家不存在 → 回专辑墙。
    public static func validatedRoute(_ route: LibraryRoute, catalog: LibraryCatalog?) -> LibraryRoute {
        guard let catalog else { return .albums }
        switch route {
        case .album(let id):
            return catalog.album(id: id) == nil ? .albums : route
        case .artist(let id):
            return catalog.artist(id: id) == nil ? .albums : route
        case .folders, .albums, .artists, .songs:
            return route
        }
    }

    /// 曲目所在目录路径（问题面板「定位」用）；空路径或目录不存在 → nil。
    public static func folderPath(forTrackAt relativePath: String, root: FolderNode) -> [String]? {
        let components = relativePath.split(separator: "/").map(String.init)
        guard !components.isEmpty else { return nil }
        let folderPath = Array(components.dropLast())
        guard root.folder(at: folderPath) != nil else { return nil }
        return folderPath
    }
}
