import Foundation

/// 歌单（卡根 `_explaylist_data/*.m3u`，山灵 M1 Plus 导出格式）只读解析与曲库对齐。
/// 格式依据：docs/research/2026-12-30-m1plus-m3u-playlist.md、docs/devices.md §5：
/// 无 `#EXTM3U` / `#EXTINF`，一行一条 `A:\` + 反斜杠卡根绝对路径，UTF-8 无 BOM，CRLF。
/// 只读：不提供任何写 / 创建 / 删除接口。

public struct PlaylistEntry: Equatable, Sendable {
    public enum PathState: Equatable, Sendable {
        /// 卡内相对路径，用 "/" 分隔（如 `孙燕姿/2005 - 完美的一天/01 - 完美的一天.flac`）
        case parsed(relativePath: String)
        case unrecognized
    }

    /// 原文件行号（1 起，含被忽略的注释 / 空行，仅供排查）
    public let lineNumber: Int
    /// 原始行（已去行尾 `\r`，不做 trim）
    public let rawLine: String
    public let pathState: PathState

    public init(lineNumber: Int, rawLine: String, pathState: PathState) {
        self.lineNumber = lineNumber
        self.rawLine = rawLine
        self.pathState = pathState
    }
}

public struct Playlist: Equatable, Sendable {
    /// 如 "abc.m3u"（视图标识 / id）
    public let fileName: String
    /// 去 `.m3u` 扩展名，显示用
    public let name: String
    public let entries: [PlaylistEntry]
    /// 非 nil 时 entries 为空（读失败 / 非合法 UTF-8）
    public let readError: String?

    public init(fileName: String, name: String, entries: [PlaylistEntry], readError: String? = nil) {
        self.fileName = fileName
        self.name = name
        self.entries = entries
        self.readError = readError
    }
}

public struct ResolvedPlaylist: Equatable, Sendable {
    public enum Row: Equatable, Sendable {
        case track(Track, number: Int)
        case missing(relativePath: String, number: Int)
        case invalid(rawLine: String, number: Int)
    }

    public let playlist: Playlist
    public let rows: [Row]

    public init(playlist: Playlist, rows: [Row]) {
        self.playlist = playlist
        self.rows = rows
    }

    /// 只含 `.track` 的 relativePath，按歌单行序
    public var playableTrackIDs: [String] {
        rows.compactMap { row in
            if case .track(let track, _) = row { return track.relativePath }
            return nil
        }
    }

    public var playableCount: Int {
        rows.reduce(0) { count, row in
            if case .track = row { return count + 1 }
            return count
        }
    }

    /// missing + invalid
    public var issueCount: Int {
        rows.reduce(0) { count, row in
            if case .track = row { return count }
            return count + 1
        }
    }

    /// 行下标 → playableTrackIDs 下标；失效行返回 nil。
    public func playableIndex(ofRowAt index: Int) -> Int? {
        guard index >= 0, index < rows.count, case .track = rows[index] else { return nil }
        var playable = 0
        for i in 0..<index {
            if case .track = rows[i] { playable += 1 }
        }
        return playable
    }
}

public enum PlaylistReader {
    /// 卡根下的歌单目录名（只认根级这一层，不递归子目录）
    public static let folderName = "_explaylist_data"

    /// 单行 → 卡内相对路径（"/" 分隔）。只认 `^[A-Za-z]:[\\/]` 盘符前缀；不做 trim / Unicode 归一化 / 改大小写。
    public static func relativePath(fromLine line: String) -> String? {
        let chars = Array(line)
        guard chars.count >= 3 else { return nil }
        let drive = chars[0]
        guard drive.isASCII, drive.isLetter, chars[1] == ":" else { return nil }
        let separator = chars[2]
        guard separator == "\\" || separator == "/" else { return nil }
        let rest = String(chars.dropFirst(3))
        guard !rest.isEmpty else { return nil }
        let path = rest.replacingOccurrences(of: "\\", with: "/")
        // 转换后带前导 "/" 的（如 `A:\\/a`）不认
        guard !path.hasPrefix("/") else { return nil }
        return path
    }

    /// 文本 → 条目列表（跳过空行、纯空白行、`#` 开头行；不解析 `#EXTM3U` / `#EXTINF`）。
    public static func parse(text: String) -> [PlaylistEntry] {
        var body = text
        if body.hasPrefix("\u{FEFF}") {
            body.removeFirst()
        }
        var parts = body.components(separatedBy: "\n")
        // 末尾换行产生的空片段不算一行
        if parts.last == "" {
            parts.removeLast()
        }
        var entries: [PlaylistEntry] = []
        for (index, rawPart) in parts.enumerated() {
            var line = rawPart
            if line.hasSuffix("\r") {
                line.removeLast()
            }
            if line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                continue
            }
            if line.hasPrefix("#") {
                continue
            }
            let state: PlaylistEntry.PathState
            if let relative = relativePath(fromLine: line) {
                state = .parsed(relativePath: relative)
            } else {
                state = .unrecognized
            }
            entries.append(PlaylistEntry(lineNumber: index + 1, rawLine: line, pathState: state))
        }
        return entries
    }

    /// 读取 `<rootURL>/_explaylist_data/*.m3u`（跳过 `.` 开头文件；只收 `.m3u` 普通文件）。
    /// 目录不存在 → 空数组。文件读失败 / 非合法 UTF-8 → 仍返回该歌单，`readError` 说明原因。
    public static func load(rootURL: URL) -> [Playlist] {
        let fm = FileManager.default
        let dir = rootURL.appendingPathComponent(folderName, isDirectory: true)
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: dir.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return []
        }
        guard let urls = try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: []
        ) else {
            return []
        }
        var files: [URL] = []
        for url in urls {
            let name = url.lastPathComponent
            if name.hasPrefix(".") { continue }
            guard url.pathExtension.lowercased() == "m3u" else { continue }
            let isRegular = (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) ?? false
            if isRegular { files.append(url) }
        }
        files.sort { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }

        return files.map { url in
            let fileName = url.lastPathComponent
            let name = (fileName as NSString).deletingPathExtension
            do {
                let data = try Data(contentsOf: url)
                guard let text = String(data: data, encoding: .utf8) else {
                    return Playlist(fileName: fileName, name: name, entries: [], readError: "不是合法的 UTF-8 文本")
                }
                return Playlist(fileName: fileName, name: name, entries: parse(text: text))
            } catch {
                return Playlist(fileName: fileName, name: name, entries: [], readError: error.localizedDescription)
            }
        }
    }
}

public enum PlaylistResolver {
    /// 与曲库索引对齐：相对路径精确命中 → track；索引里没有 → missing；无法解析 → invalid。
    /// 顺序 / 重复条目原样保留。
    public static func resolve(_ playlist: Playlist, tracksByPath: [String: Track]) -> ResolvedPlaylist {
        var rows: [ResolvedPlaylist.Row] = []
        rows.reserveCapacity(playlist.entries.count)
        for (index, entry) in playlist.entries.enumerated() {
            let number = index + 1
            switch entry.pathState {
            case .parsed(let relative):
                if let track = tracksByPath[relative] {
                    rows.append(.track(track, number: number))
                } else {
                    rows.append(.missing(relativePath: relative, number: number))
                }
            case .unrecognized:
                rows.append(.invalid(rawLine: entry.rawLine, number: number))
            }
        }
        return ResolvedPlaylist(playlist: playlist, rows: rows)
    }
}
