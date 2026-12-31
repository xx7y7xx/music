import Foundation

/// 资料库视图（专辑 / 艺术家 / 歌曲）用的派生目录，从曲目索引纯计算得出；不写盘、不改标签。
/// 规则见 docs/plans/2026-12-31-library-views.md：专辑以目录为主、标签为辅。
public struct LibraryAlbum: Identifiable, Equatable, Sendable {
    /// 稳定标识：`dir:<专辑目录>`（整目录一张）或 `dir:<专辑目录>#<albumTag>`（松散目录按标签拆出的组，缺标签组 tag 为空串）。
    public let id: String
    public let title: String
    /// 艺术家分组键（小写归一）。
    public let artistID: String
    /// 艺术家展示名（该专辑内出现最多的 artist 写法；缺标签时回退目录名）。
    public let artist: String
    public let year: Int?
    /// 已按曲序规则排好。
    public let tracks: [Track]
    /// 目录 jpg 的查找目录（多碟专辑为上级专辑目录）。
    public let imageDirectory: String
    /// 第一首带内嵌封面的曲目（目录 jpg 缺失时用）。
    public let coverTrack: Track?

    public var trackCount: Int { tracks.count }
    public var problemTrackCount: Int { tracks.reduce(0) { $0 + ($1.hasProblem ? 1 : 0) } }
    public var hasProblem: Bool { tracks.contains(where: \.hasProblem) }
    public var totalDuration: Double { tracks.reduce(0) { $0 + ($1.duration ?? 0) } }
}

public struct LibraryArtist: Identifiable, Equatable, Sendable {
    /// 归一后的艺术家键。
    public let id: String
    /// 展示名：该艺术家曲目里出现最多的 artist 写法。
    public let name: String
    /// 按 年份升序（无年份最后）→ 标题。
    public let albums: [LibraryAlbum]

    public var trackCount: Int { albums.reduce(0) { $0 + $1.trackCount } }
    public var problemTrackCount: Int { albums.reduce(0) { $0 + $1.problemTrackCount } }
    public var hasProblem: Bool { albums.contains(where: \.hasProblem) }

    /// 圆形拼贴头像用的前 4 张专辑（已有顺序：年份升序）。
    public var mosaicAlbums: [LibraryAlbum] { Array(albums.prefix(4)) }
}

public struct LibraryCatalog: Equatable, Sendable {
    public enum AlbumSort: String, CaseIterable, Identifiable, Sendable {
        case artistYear
        case yearDesc
        case title

        public var id: String { rawValue }

        public var displayName: String {
            switch self {
            case .artistYear: return "艺术家、年份"
            case .yearDesc: return "年份（新 → 旧）"
            case .title: return "专辑名"
            }
        }
    }

    /// 全部专辑（默认顺序：艺术家、年份）。
    public let albums: [LibraryAlbum]
    /// 艺术家（按展示名自然序）。
    public let artists: [LibraryArtist]
    /// 全库曲目（艺术家 → 专辑 → 曲序）。
    public let songs: [Track]

    public init(tracks: [Track]) {
        // 1. 按「专辑目录」分组（保持扫描顺序）。
        var directoryOrder: [String] = []
        var tracksByDirectory: [String: [Track]] = [:]
        for track in tracks {
            let directory = Self.effectiveAlbumDirectory(of: track.relativePath)
            if tracksByDirectory[directory] == nil { directoryOrder.append(directory) }
            tracksByDirectory[directory, default: []].append(track)
        }

        // 2. 每个目录决定拆不拆：非空 album 标签 ≤ 1 种 → 整目录一张；≥ 2 种 → 按标签拆。
        struct RawAlbum {
            let id: String
            let title: String
            let imageDirectory: String
            let tracks: [Track]
        }
        var rawAlbums: [RawAlbum] = []
        for directory in directoryOrder {
            let directoryTracks = tracksByDirectory[directory] ?? []
            let distinctTags = Self.orderedDistinct(Self.albumTags(in: directoryTracks))
            if distinctTags.count <= 1 {
                let title = distinctTags.first ?? Self.fallbackTitle(forDirectory: directory)
                rawAlbums.append(RawAlbum(
                    id: "dir:\(directory)",
                    title: title,
                    imageDirectory: directory,
                    tracks: directoryTracks
                ))
            } else {
                var groupOrder: [String] = []
                var groups: [String: [Track]] = [:]
                for track in directoryTracks {
                    let key = TagNormalizer.text(track.album) ?? ""
                    if groups[key] == nil { groupOrder.append(key) }
                    groups[key, default: []].append(track)
                }
                for key in groupOrder {
                    let groupTracks = groups[key] ?? []
                    let title = key.isEmpty ? Self.fallbackTitle(forDirectory: directory) : key
                    rawAlbums.append(RawAlbum(
                        id: "dir:\(directory)#\(key)",
                        title: title,
                        imageDirectory: directory,
                        tracks: groupTracks
                    ))
                }
            }
        }

        // 3. 组装专辑字段：艺术家（组内多数标签，缺则回退一级目录）、年份（众数，平票取早）、曲序、封面线索。
        var builtAlbums: [LibraryAlbum] = []
        for raw in rawAlbums {
            let ordered = Self.orderTracks(raw.tracks)
            let artistLabel = Self.majorityArtistLabel(in: ordered) ?? Self.fallbackArtist(forAlbumDirectory: raw.imageDirectory)
            builtAlbums.append(LibraryAlbum(
                id: raw.id,
                title: raw.title,
                artistID: Self.normalizedArtistKey(artistLabel),
                artist: artistLabel,
                year: Self.majorityYear(in: ordered),
                tracks: ordered,
                imageDirectory: raw.imageDirectory,
                coverTrack: ordered.first(where: \.hasEmbeddedCover)
            ))
        }

        // 4. 按艺术家键聚合；展示名取组内曲目数最多的写法（平票取先出现的）。
        var artistOrder: [String] = []
        var albumsByArtist: [String: [LibraryAlbum]] = [:]
        for album in builtAlbums {
            if albumsByArtist[album.artistID] == nil { artistOrder.append(album.artistID) }
            albumsByArtist[album.artistID, default: []].append(album)
        }

        var artists: [LibraryArtist] = []
        for key in artistOrder {
            let group = (albumsByArtist[key] ?? []).sorted { lhs, rhs in
                switch (lhs.year, rhs.year) {
                case let (l?, r?):
                    if l != r { return l < r }
                case (nil, _?):
                    return false
                case (_?, nil):
                    return true
                default:
                    break
                }
                if lhs.title != rhs.title { return Self.naturalLess(lhs.title, rhs.title) }
                return lhs.id < rhs.id
            }
            let name = Self.displayArtistName(for: key, albums: group)
            // 同一艺术家的专辑统一显示艺术家展示名（避免 Westlife / WestLife 混排）。
            let canonicalAlbums = group.map { album in
                LibraryAlbum(
                    id: album.id,
                    title: album.title,
                    artistID: key,
                    artist: name,
                    year: album.year,
                    tracks: album.tracks,
                    imageDirectory: album.imageDirectory,
                    coverTrack: album.coverTrack
                )
            }
            artists.append(LibraryArtist(id: key, name: name, albums: canonicalAlbums))
        }
        artists.sort { lhs, rhs in
            if lhs.name != rhs.name { return Self.naturalLess(lhs.name, rhs.name) }
            return lhs.id < rhs.id
        }

        // 5. 全部专辑默认 = 艺术家、年份；歌曲 = 艺术家 → 专辑 → 曲序。
        let defaultAlbums = artists.flatMap(\.albums)
        self.albums = defaultAlbums
        self.artists = artists
        self.songs = defaultAlbums.flatMap(\.tracks)
    }

    public func album(id: String) -> LibraryAlbum? {
        albums.first { $0.id == id }
    }

    public func artist(id: String) -> LibraryArtist? {
        artists.first { $0.id == id }
    }

    public func sortedAlbums(_ sort: AlbumSort) -> [LibraryAlbum] {
        switch sort {
        case .artistYear:
            return albums
        case .yearDesc:
            return albums.sorted { lhs, rhs in
                switch (lhs.year, rhs.year) {
                case let (l?, r?):
                    if l != r { return l > r }
                case (nil, _?):
                    return false
                case (_?, nil):
                    return true
                default:
                    break
                }
                if lhs.artist != rhs.artist { return Self.naturalLess(lhs.artist, rhs.artist) }
                if lhs.title != rhs.title { return Self.naturalLess(lhs.title, rhs.title) }
                return lhs.id < rhs.id
            }
        case .title:
            return albums.sorted { lhs, rhs in
                if lhs.title != rhs.title { return Self.naturalLess(lhs.title, rhs.title) }
                if lhs.artist != rhs.artist { return Self.naturalLess(lhs.artist, rhs.artist) }
                return lhs.id < rhs.id
            }
        }
    }

    // MARK: - 规则辅助（internal 供单测）

    /// 曲目所属的「专辑目录」：默认所在目录；目录末段是 CD1 / Disc 2 / Disk 3 这类多碟子目录时上提到上级专辑目录。
    static func effectiveAlbumDirectory(of relativePath: String) -> String {
        let components = relativePath.split(separator: "/").map(String.init)
        guard components.count >= 2 else { return "" }
        var directoryComponents = Array(components.dropLast())
        while let last = directoryComponents.last, isDiscDirectoryName(last) {
            directoryComponents.removeLast()
        }
        return directoryComponents.joined(separator: "/")
    }

    static func isDiscDirectoryName(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let lower = trimmed.lowercased()
        for prefix in ["disc", "disk", "cd"] {
            guard lower.hasPrefix(prefix) else { continue }
            let rest = lower.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
            if !rest.isEmpty, rest.allSatisfy(\.isNumber) { return true }
        }
        return false
    }

    static func albumTags(in tracks: [Track]) -> [String] {
        tracks.compactMap { TagNormalizer.text($0.album) }
    }

    private static func orderedDistinct(_ values: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for value in values where seen.insert(value).inserted {
            result.append(value)
        }
        return result
    }

    /// 艺术家分组键：去首尾空白、小写、连续空白压成一个空格。
    static func normalizedArtistKey(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    /// 组内出现最多的非空 artist 标签写法（按原始写法计数；平票取先出现的写法）。
    static func majorityArtistLabel(in tracks: [Track]) -> String? {
        var order: [String] = []
        var counts: [String: Int] = [:]
        for track in tracks {
            guard let raw = TagNormalizer.text(track.artist) else { continue }
            guard !normalizedArtistKey(raw).isEmpty else { continue }
            if counts[raw] == nil { order.append(raw) }
            counts[raw, default: 0] += 1
        }
        guard !order.isEmpty else { return nil }
        var best = order[0]
        var bestCount = counts[best] ?? 0
        for label in order.dropFirst() {
            let count = counts[label] ?? 0
            if count > bestCount {
                best = label
                bestCount = count
            }
        }
        return best
    }

    /// 艺术家展示名：该艺术家全部曲目里出现最多的 tag 写法；全是回退名时取先出现的。
    private static func displayArtistName(for key: String, albums: [LibraryAlbum]) -> String {
        let tracks = albums.flatMap(\.tracks)
        if let tagMajority = majorityArtistLabel(in: tracks) {
            return tagMajority
        }
        return albums.first?.artist ?? key
    }

    /// 缺 artist 标签时的回退：一级目录名；根目录直属用「未知艺术家」。
    static func fallbackArtist(forAlbumDirectory directory: String) -> String {
        let components = directory.split(separator: "/").map(String.init)
        if let top = components.first, !top.isEmpty { return top }
        return "未知艺术家"
    }

    /// 组内年份众数；平票取较早年份。
    static func majorityYear(in tracks: [Track]) -> Int? {
        var counts: [Int: Int] = [:]
        for track in tracks {
            if let year = track.year { counts[year, default: 0] += 1 }
        }
        guard !counts.isEmpty else { return nil }
        return counts.max { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value < rhs.value }
            return lhs.key > rhs.key
        }?.key
    }

    /// 曲序：全部有 trackNumber 且互不重复时按序号排；否则保持扫描顺序（多碟同号不会交错）。
    static func orderTracks(_ tracks: [Track]) -> [Track] {
        let numbers = tracks.compactMap(\.trackNumber)
        guard numbers.count == tracks.count, Set(numbers).count == numbers.count else { return tracks }
        return zip(tracks, numbers)
            .sorted { lhs, rhs in
                if lhs.1 != rhs.1 { return lhs.1 < rhs.1 }
                return lhs.0.relativePath < rhs.0.relativePath
            }
            .map(\.0)
    }

    /// 缺 album 标签时的标题回退：目录名去掉 `2000 - ` / `2000.11.13发行-` / `2002.-.` 这类年份前缀。
    static func fallbackTitle(forDirectory directory: String) -> String {
        guard let last = directory.split(separator: "/").last.map(String.init), !last.isEmpty else {
            return "未分类曲目"
        }
        let cleaned = cleanDirectoryTitle(last)
        return cleaned.isEmpty ? last : cleaned
    }

    static func cleanDirectoryTitle(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let regex = try? NSRegularExpression(
            pattern: #"^\d{4}(?:[.\-\s]+\d{1,2}){0,2}[.\-\s]*(?:发行)?[.\-\s]*"#
        ) else { return value }
        let range = NSRange(value.startIndex..., in: value)
        value = regex.stringByReplacingMatches(in: value, range: range, withTemplate: "")
        value = value.trimmingCharacters(in: CharacterSet(charactersIn: ".-—－ \u{3000}"))
        return value
    }

    static func naturalLess(_ lhs: String, _ rhs: String) -> Bool {
        let result = lhs.localizedStandardCompare(rhs)
        if result == .orderedSame { return lhs < rhs }
        return result == .orderedAscending
    }
}
