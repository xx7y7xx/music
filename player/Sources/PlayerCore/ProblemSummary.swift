import Foundation

/// 问题（待补项）的类别。合并口径：读取失败、缺字段、缺封面、缺歌词都算问题；
/// 读取失败的文件无法得知字段与封面，所以只计入「读取失败」一类，不重复计入其它类别。
public enum ProblemCategory: String, CaseIterable, Codable, Sendable {
    case title
    case artist
    case album
    case year
    case trackNumber
    case genre
    case cover
    case lyrics
    case untagged
    case parseIssue

    /// 问题面板「按类别」的 8 个计数块（含缺歌词、缺封面）。
    public static let tileCategories: [ProblemCategory] = [
        .title, .artist, .album, .year, .trackNumber, .genre, .cover, .lyrics
    ]

    public var displayName: String {
        switch self {
        case .title: return "缺标题"
        case .artist: return "缺歌手"
        case .album: return "缺专辑"
        case .year: return "缺年份"
        case .trackNumber: return "缺曲序"
        case .genre: return "缺流派"
        case .cover: return "缺封面"
        case .lyrics: return "缺歌词"
        case .untagged: return "完全没有标签"
        case .parseIssue: return "读取失败"
        }
    }

    public func matches(_ track: Track) -> Bool {
        if self == .parseIssue { return track.parseIssue != nil }
        if track.parseIssue != nil { return false }
        switch self {
        case .parseIssue:
            return true
        case .untagged:
            return track.missingFields.count == TagField.allCases.count
        case .title:
            return track.missingFields.contains(.title)
        case .artist:
            return track.missingFields.contains(.artist)
        case .album:
            return track.missingFields.contains(.album)
        case .year:
            return track.missingFields.contains(.year)
        case .trackNumber:
            return track.missingFields.contains(.trackNumber)
        case .genre:
            return track.missingFields.contains(.genre)
        case .cover:
            return !track.hasCover
        case .lyrics:
            return !track.hasLRC
        }
    }
}

/// 问题统计（扫描结果算出；不依赖播放）。
public struct ProblemSummary: Sendable {
    public let totalTracks: Int
    /// 有任意待补项的曲目数（按曲目去重）。
    public let problemTrackCount: Int
    private let counts: [ProblemCategory: Int]

    public init(tracks: [Track]) {
        totalTracks = tracks.count
        var tally: [ProblemCategory: Int] = [:]
        var problems = 0
        for track in tracks {
            if track.hasProblem { problems += 1 }
            for category in ProblemCategory.allCases where category.matches(track) {
                tally[category, default: 0] += 1
            }
        }
        problemTrackCount = problems
        counts = tally
    }

    public init(index: LibraryIndex) {
        self.init(tracks: index.tracks)
    }

    public func count(_ category: ProblemCategory) -> Int {
        counts[category] ?? 0
    }
}
