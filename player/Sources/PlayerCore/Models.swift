import Foundation

public enum MediaFormat: String, Codable, Sendable {
    case flac
    case mp3

    public init?(fileExtension: String) {
        switch fileExtension.lowercased() {
        case "flac": self = .flac
        case "mp3": self = .mp3
        default: return nil
        }
    }
}

/// 标签六项。展示名同时用于问题面板与曲目行的缺失提示。
public enum TagField: String, CaseIterable, Codable, Sendable {
    case title, artist, album, year, trackNumber, genre

    public var displayName: String {
        switch self {
        case .title: return "标题"
        case .artist: return "歌手"
        case .album: return "专辑"
        case .year: return "年份"
        case .trackNumber: return "曲序"
        case .genre: return "流派"
        }
    }
}

/// 缺失判定口径（已定）：空串、纯空白、字面值 None（不区分大小写）都算缺失。
public enum TagNormalizer {
    public static func text(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        if trimmed.lowercased() == "none" { return nil }
        return trimmed
    }

    /// 从 "2001" / "2001-09-14" 这类字符串取前 4 位连续数字。
    public static func year(_ raw: String?) -> Int? {
        guard let s = text(raw) else { return nil }
        var digits = ""
        for ch in s {
            if ch.isNumber {
                digits.append(ch)
                if digits.count == 4 { break }
            } else if !digits.isEmpty {
                break
            }
        }
        return digits.count == 4 ? Int(digits) : nil
    }

    /// 从 "3/12" 这类字符串取开头数字。
    public static func trackNumber(_ raw: String?) -> Int? {
        guard let s = text(raw) else { return nil }
        var digits = ""
        for ch in s {
            if ch.isNumber { digits.append(ch) } else { break }
        }
        return digits.isEmpty ? nil : Int(digits)
    }
}

public struct Track: Codable, Equatable, Sendable {
    public var relativePath: String
    public var fileName: String
    public var format: MediaFormat
    public var title: String?
    public var artist: String?
    public var album: String?
    public var year: Int?
    public var trackNumber: Int?
    public var genre: String?
    /// FLAC 由 STREAMINFO 得出；MP3 在 M2 播放时补。
    public var duration: Double?
    public var fileSize: Int64
    /// 修改时间（timeIntervalSince1970）。
    public var modifiedAt: Double
    public var hasEmbeddedCover: Bool
    /// 仅记录「文件里有标签/封面结构，但读不出来」；完全没有标签不算。
    public var parseIssue: String?
    /// 同目录存在同名 .lrc。
    public var hasLRC: Bool
    /// 同目录存在 jpg/jpeg。
    public var folderHasImage: Bool

    public var hasCover: Bool { hasEmbeddedCover || folderHasImage }

    public var missingFields: [TagField] {
        var result: [TagField] = []
        if title == nil { result.append(.title) }
        if artist == nil { result.append(.artist) }
        if album == nil { result.append(.album) }
        if year == nil { result.append(.year) }
        if trackNumber == nil { result.append(.trackNumber) }
        if genre == nil { result.append(.genre) }
        return result
    }

    /// 问题 = 待补项（合并口径）：读取失败、缺字段、缺封面、缺歌词，任一即是。
    public var hasProblem: Bool {
        parseIssue != nil || !missingFields.isEmpty || !hasCover || !hasLRC
    }

    /// 曲目行小圆点 / 悬停提示用；读取失败不算在 labels 里（单独用红色角标）。
    public var problemLabels: [String] {
        if parseIssue != nil { return [] }
        var labels = missingFields.map(\.displayName)
        if !hasCover { labels.append("封面") }
        if !hasLRC { labels.append("歌词") }
        return labels
    }
}

public final class FolderNode {
    public let name: String
    public let relativePath: String
    public var children: [FolderNode]
    public var tracks: [Track]
    public var hasImage: Bool

    init(name: String, relativePath: String, children: [FolderNode] = [], tracks: [Track] = [], hasImage: Bool = false) {
        self.name = name
        self.relativePath = relativePath
        self.children = children
        self.tracks = tracks
        self.hasImage = hasImage
    }

    public var totalTrackCount: Int {
        tracks.count + children.reduce(0) { $0 + $1.totalTrackCount }
    }

    public var problemTrackCount: Int {
        tracks.reduce(0) { $0 + ($1.hasProblem ? 1 : 0) } + children.reduce(0) { $0 + $1.problemTrackCount }
    }
}

extension FolderNode {
    /// 沿目录名逐级向下查找（空路径 = 本节点）；任一层不存在返回 nil。
    public func folder(at path: [String]) -> FolderNode? {
        var node = self
        for name in path {
            guard let next = node.children.first(where: { $0.name == name }) else { return nil }
            node = next
        }
        return node
    }
}

public struct ScanStats: Equatable, Sendable {
    public var totalAudioFiles: Int
    public var cacheHits: Int
    public var headerReads: Int
    public var elapsedSeconds: Double
    /// 阶段 1（目录枚举）耗时（秒）。
    public var enumerateSeconds: Double
    /// 阶段 2（逐首取元数据）耗时（秒）。
    public var headerSeconds: Double

    public init(
        totalAudioFiles: Int,
        cacheHits: Int,
        headerReads: Int,
        elapsedSeconds: Double,
        enumerateSeconds: Double = 0,
        headerSeconds: Double = 0
    ) {
        self.totalAudioFiles = totalAudioFiles
        self.cacheHits = cacheHits
        self.headerReads = headerReads
        self.elapsedSeconds = elapsedSeconds
        self.enumerateSeconds = enumerateSeconds
        self.headerSeconds = headerSeconds
    }
}

public struct LibraryIndex {
    public var rootPath: String
    public var rootName: String
    public var generatedAt: Date
    /// 扁平的全部曲目（按树内顺序：目录自然排序后深度优先）。
    public var tracks: [Track]
    public var root: FolderNode
    public var stats: ScanStats

    public var problemTracks: [Track] { tracks.filter(\.hasProblem) }
    public var parseIssueTracks: [Track] { tracks.filter { $0.parseIssue != nil } }
}

public struct ScanProgress: Equatable, Sendable {
    public let filesFound: Int
    public let filesProcessed: Int
    public let currentPath: String

    public init(filesFound: Int, filesProcessed: Int, currentPath: String) {
        self.filesFound = filesFound
        self.filesProcessed = filesProcessed
        self.currentPath = currentPath
    }
}

public enum ScannerError: Error, LocalizedError {
    case rootNotFound(String)

    public var errorDescription: String? {
        switch self {
        case .rootNotFound(let path): return "曲库目录不存在：\(path)"
        }
    }
}

/// 缓存快照（可 JSON 序列化；目录树每次重扫重建，不进缓存）。
public struct IndexSnapshot: Codable, Equatable {
    public var schemaVersion: Int
    public var rootPath: String
    public var generatedAt: Date
    public var tracks: [Track]

    public init(schemaVersion: Int, rootPath: String, generatedAt: Date, tracks: [Track]) {
        self.schemaVersion = schemaVersion
        self.rootPath = rootPath
        self.generatedAt = generatedAt
        self.tracks = tracks
    }
}
