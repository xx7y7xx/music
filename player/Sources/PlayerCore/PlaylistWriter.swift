import Foundation
import CryptoKit
#if canImport(Darwin)
import Darwin
#endif

// 歌单写盘（方案 B）：唯一允许写卡的范围是 `<root>/_explaylist_data/` 顶层 `.m3u`。
// 写盘契约（docs/plans/2026-12-30-player-playlist-editing.md §2）：
// - UTF-8 无 BOM、CRLF（含末行）、一行一条 `A:\` + 反斜杠路径、无 `#EXTM3U` / `#EXTINF`；
// - 草稿按行保存 rawLine，未改动行原样回写，新增行由相对路径现拼；
// - 改 / 删 / 改名之前先备份到卡外目录；写入走临时文件 + fsync + rename；写后回读逐字节校验；
// - 保存前用 sha256 检测卡上原文件是否被外部改过（mtime 不可信：设备时钟固定在 2020-04-08）。

public enum PlaylistValidationError: Error, Equatable, LocalizedError {
    case emptyName
    case leadingDot
    case illegalCharacters
    case trailingSpaceOrDot
    case tooLong
    case nameConflict
    case caseOnlyRename
    case emptyPlaylist
    case newRowNotInLibrary(String)
    case lineContainsNewline

    public var errorDescription: String? {
        switch self {
        case .emptyName:
            return "歌单名不能为空"
        case .leadingDot:
            return "歌单名不能以「.」开头"
        case .illegalCharacters:
            return "歌单名不能包含 / \\ : * ? \" < > | 或控制字符"
        case .trailingSpaceOrDot:
            return "歌单名不能以空格或「.」结尾"
        case .tooLong:
            return "歌单名过长（文件名总长不能超过 200 字符）"
        case .nameConflict:
            return "已有同名歌单（FAT32 不区分大小写）"
        case .caseOnlyRename:
            return "不支持仅大小写不同的改名（FAT32 不区分大小写）"
        case .emptyPlaylist:
            return "歌单不能为空：至少保留一首曲目"
        case .newRowNotInLibrary(let relativePath):
            return "新增曲目不在曲库中：\(relativePath)"
        case .lineContainsNewline:
            return "曲目行不能包含换行符"
        }
    }
}

public enum PlaylistStoreError: Error, Equatable, LocalizedError {
    case externalChange
    case targetExists(String)
    case fileNotFound(String)
    case invalidFileName(String)
    case backupFailed(String)
    case writeFailed(String)
    case verifyFailed(String)
    case deleteFailed(String)

    public var errorDescription: String? {
        switch self {
        case .externalChange:
            return "卡上歌单文件已被外部修改（可能是设备导出或手动改动），已拒绝保存；请重新扫描后再改"
        case .targetExists(let fileName):
            return "卡上已存在同名文件 \(fileName)，已拒绝覆盖"
        case .fileNotFound(let fileName):
            return "卡上不存在歌单文件 \(fileName)"
        case .invalidFileName(let fileName):
            return "不合法的歌单文件名：\(fileName)"
        case .backupFailed(let reason):
            return "备份原文件失败：\(reason)"
        case .writeFailed(let reason):
            return "写入歌单失败：\(reason)"
        case .verifyFailed(let reason):
            return "写入校验失败：\(reason)"
        case .deleteFailed(let reason):
            return "删除歌单失败：\(reason)"
        }
    }
}

/// 编辑中的歌单草稿：逐行保存 rawLine，未改动的行（含移动后）原样回写。
public struct PlaylistDraft: Equatable, Sendable {
    public struct Row: Equatable, Sendable {
        /// 写回用的原始行（不含行尾换行）
        public var rawLine: String
        /// 卡内相对路径（"/" 分隔）；无法解析行为 nil
        public var relativePath: String?
        /// 本次新增的行：必须命中曲库索引
        public var isNew: Bool

        public init(rawLine: String, relativePath: String?, isNew: Bool) {
            self.rawLine = rawLine
            self.relativePath = relativePath
            self.isNew = isNew
        }
    }

    /// 原文件名（如 "abc.m3u"）；nil = 新建
    public var originalFileName: String?
    public var name: String
    public var rows: [Row]
    /// 打开草稿时原文件的 sha256；新建为 nil
    public var baseHash: String?

    private var originalName: String
    private var originalRawLines: [String]

    /// 新建草稿（0 行）
    public init(name: String) {
        let trimmed = PlaylistWriter.trimmedName(name)
        self.originalFileName = nil
        self.name = trimmed
        self.rows = []
        self.baseHash = nil
        self.originalName = trimmed
        self.originalRawLines = []
    }

    /// 从已读取的歌单建草稿；读失败或含「无法解析」行 → nil（只读锁定，避免写坏）
    public init?(playlist: Playlist, baseHash: String?) {
        guard playlist.readError == nil else { return nil }
        var rows: [Row] = []
        rows.reserveCapacity(playlist.entries.count)
        for entry in playlist.entries {
            switch entry.pathState {
            case .unrecognized:
                return nil
            case .parsed(let relativePath):
                rows.append(Row(rawLine: entry.rawLine, relativePath: relativePath, isNew: false))
            }
        }
        self.originalFileName = playlist.fileName
        self.name = playlist.name
        self.rows = rows
        self.baseHash = baseHash
        self.originalName = playlist.name
        self.originalRawLines = rows.map(\.rawLine)
    }

    /// 与打开草稿时的名称 / 行序 / 原始行相比是否有改动
    public var isDirty: Bool {
        if name != originalName { return true }
        if rows.count != originalRawLines.count { return true }
        for (row, original) in zip(rows, originalRawLines) where row.rawLine != original {
            return true
        }
        return false
    }

    /// 追加一首曲目到末尾（新行，保存时必须命中曲库索引）
    public mutating func append(relativePath: String) throws {
        let line = try PlaylistWriter.line(forRelativePath: relativePath)
        rows.append(Row(rawLine: line, relativePath: relativePath, isNew: true))
    }

    public mutating func remove(at index: Int) {
        guard rows.indices.contains(index) else { return }
        rows.remove(at: index)
    }

    /// 与 SwiftUI `List.onMove` 语义一致：`destination` 是移除前的插入位置
    public mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        let valid = source.filter { rows.indices.contains($0) }.sorted()
        guard !valid.isEmpty else { return }
        let moving = valid.map { rows[$0] }
        let removedBefore = valid.filter { $0 < destination }.count
        var remaining = rows
        for index in valid.sorted(by: >) {
            remaining.remove(at: index)
        }
        let insertAt = max(0, min(remaining.count, destination - removedBefore))
        remaining.insert(contentsOf: moving, at: insertAt)
        rows = remaining
    }
}

public enum PlaylistWriter {
    /// 去除首尾空白后的歌单名
    public static func trimmedName(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 歌单名 → 文件名（如 "abc" → "abc.m3u"）
    public static func fileName(forName name: String) -> String {
        trimmedName(name) + ".m3u"
    }

    /// 校验改名 / 新建：返回去除首尾空白后的合法名称
    public static func validateName(
        _ rawName: String,
        existing: [String],
        originalFileName: String?
    ) throws -> String {
        let name = trimmedName(rawName)
        guard !name.isEmpty else { throw PlaylistValidationError.emptyName }
        guard !name.hasPrefix(".") else { throw PlaylistValidationError.leadingDot }
        let illegal = CharacterSet(charactersIn: "/\\:*?\"<>|")
        if name.unicodeScalars.contains(where: { illegal.contains($0) || $0.value < 0x20 || $0.value == 0x7F }) {
            throw PlaylistValidationError.illegalCharacters
        }
        if name.hasSuffix(" ") || name.hasSuffix(".") {
            throw PlaylistValidationError.trailingSpaceOrDot
        }
        let fileName = name + ".m3u"
        guard fileName.utf16.count <= 200 else { throw PlaylistValidationError.tooLong }

        let lower = fileName.lowercased()
        let existingLower = Set(existing.map { $0.lowercased() })
        if existingLower.contains(lower) {
            if let originalFileName, originalFileName.lowercased() == lower {
                if originalFileName != fileName { throw PlaylistValidationError.caseOnlyRename }
            } else {
                throw PlaylistValidationError.nameConflict
            }
        }
        return name
    }

    /// 卡内相对路径 → m3u 行（`A:\` + 反斜杠）
    public static func line(forRelativePath relativePath: String) throws -> String {
        guard !relativePath.isEmpty, !relativePath.hasPrefix("/") else {
            throw PlaylistValidationError.newRowNotInLibrary(relativePath)
        }
        guard !relativePath.contains("\n"), !relativePath.contains("\r") else {
            throw PlaylistValidationError.lineContainsNewline
        }
        return "A:\\" + relativePath.replacingOccurrences(of: "/", with: "\\")
    }

    /// 行列表 → 文件字节（UTF-8 无 BOM、CRLF、末行带 CRLF）
    public static func render(lines: [String]) -> Data {
        guard !lines.isEmpty else { return Data() }
        return Data((lines.joined(separator: "\r\n") + "\r\n").utf8)
    }

    /// 草稿校验：名称 + 非空 + 行内无换行 + 新增行命中曲库；返回去除首尾空白的名称
    public static func validate(
        draft: PlaylistDraft,
        existingFileNames: [String],
        libraryPaths: Set<String>
    ) throws -> String {
        let name = try validateName(draft.name, existing: existingFileNames, originalFileName: draft.originalFileName)
        guard !draft.rows.isEmpty else { throw PlaylistValidationError.emptyPlaylist }
        for row in draft.rows {
            guard !row.rawLine.contains("\n"), !row.rawLine.contains("\r") else {
                throw PlaylistValidationError.lineContainsNewline
            }
            if row.isNew {
                guard let relative = row.relativePath, !relative.isEmpty else {
                    throw PlaylistValidationError.newRowNotInLibrary(row.rawLine)
                }
                guard libraryPaths.contains(relative) else {
                    throw PlaylistValidationError.newRowNotInLibrary(relative)
                }
                _ = try line(forRelativePath: relative)
            }
        }
        return name
    }

    /// 草稿 → 写回行列表：未改动行原样保留，新增行按当前相对路径重新生成
    static func renderedLines(for draft: PlaylistDraft) throws -> [String] {
        try draft.rows.map { row in
            guard !row.rawLine.contains("\n"), !row.rawLine.contains("\r") else {
                throw PlaylistValidationError.lineContainsNewline
            }
            if row.isNew, let relative = row.relativePath {
                return try line(forRelativePath: relative)
            }
            return row.rawLine
        }
    }
}

public enum PlaylistStore {
    /// 卡根下的歌单目录
    public static func playlistDirectoryURL(rootURL: URL) -> URL {
        rootURL.appendingPathComponent(PlaylistReader.folderName, isDirectory: true)
    }

    /// 卡外备份根目录：`~/Library/Application Support/MusicPlayer/PlaylistBackups`
    public static func defaultBackupRootURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return base
            .appendingPathComponent("MusicPlayer", isDirectory: true)
            .appendingPathComponent("PlaylistBackups", isDirectory: true)
    }

    public static func hash(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// 卡上某歌单文件的 sha256；文件不存在 → nil
    public static func hashOfFile(rootURL: URL, fileName: String) throws -> String? {
        guard isSafeFileName(fileName) else { throw PlaylistStoreError.invalidFileName(fileName) }
        let url = playlistDirectoryURL(rootURL: rootURL).appendingPathComponent(fileName)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let data = try Data(contentsOf: url)
        return hash(of: data)
    }

    /// 把卡上原文件复制到卡外备份目录，校验 sha 一致后返回备份文件 URL
    @discardableResult
    public static func backup(fileName: String, rootURL: URL, backupRoot: URL) throws -> URL {
        guard isSafeFileName(fileName) else { throw PlaylistStoreError.invalidFileName(fileName) }
        let source = playlistDirectoryURL(rootURL: rootURL).appendingPathComponent(fileName)
        guard FileManager.default.fileExists(atPath: source.path) else {
            throw PlaylistStoreError.fileNotFound(fileName)
        }
        let data: Data
        do {
            data = try Data(contentsOf: source)
        } catch {
            throw PlaylistStoreError.backupFailed("读取原文件失败：\(error.localizedDescription)")
        }
        let token = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(4)).lowercased()
        let folder = backupRoot.appendingPathComponent("\(backupTimestamp())-\(token)", isDirectory: true)
        let destination = folder.appendingPathComponent(fileName)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: destination, options: [])
        } catch {
            throw PlaylistStoreError.backupFailed("写入备份失败：\(error.localizedDescription)")
        }
        guard let verify = try? Data(contentsOf: destination), verify == data else {
            throw PlaylistStoreError.backupFailed("备份校验不一致：\(destination.path)")
        }
        return destination
    }

    /// 保存草稿（新建 / 原地改写 / 改名）。返回写入（或改名后）的文件名。
    /// 顺序：校验 → 外部变更检测（sha256）→ 备份原文件 → 临时文件 + fsync + rename → 回读校验 → 改名删旧。
    @discardableResult
    public static func save(
        draft: PlaylistDraft,
        rootURL: URL,
        existingFileNames: [String],
        libraryPaths: Set<String>,
        backupRoot: URL
    ) throws -> String {
        let name = try PlaylistWriter.validate(
            draft: draft,
            existingFileNames: existingFileNames,
            libraryPaths: libraryPaths
        )
        let targetFileName = name + ".m3u"
        let dir = playlistDirectoryURL(rootURL: rootURL)
        let targetURL = dir.appendingPathComponent(targetFileName)

        // 外部变更检测：只信内容 sha256（设备 mtime 固定在 2020-04-08）
        if let original = draft.originalFileName {
            guard isSafeFileName(original) else { throw PlaylistStoreError.externalChange }
            let current = (try? hashOfFile(rootURL: rootURL, fileName: original)) ?? nil
            guard let baseHash = draft.baseHash, let current, current == baseHash else {
                throw PlaylistStoreError.externalChange
            }
        }

        // 覆盖保护：目标文件已存在且不是「原地改同一个文件」
        if targetFileName != draft.originalFileName, FileManager.default.fileExists(atPath: targetURL.path) {
            throw PlaylistStoreError.targetExists(targetFileName)
        }

        // 改 / 改名之前先备份原文件到卡外
        var backupURL: URL?
        if let original = draft.originalFileName {
            backupURL = try backup(fileName: original, rootURL: rootURL, backupRoot: backupRoot)
        }

        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            throw PlaylistStoreError.writeFailed("无法创建歌单目录：\(error.localizedDescription)")
        }

        let lines = try PlaylistWriter.renderedLines(for: draft)
        let data = PlaylistWriter.render(lines: lines)
        try atomicWrite(data, to: targetURL)

        let readBack = try? Data(contentsOf: targetURL)
        guard readBack == data else {
            let hint = backupURL.map { "原文件备份在 \($0.path)" } ?? "（新建文件，无原文件备份）"
            throw PlaylistStoreError.verifyFailed("回读内容与预期不一致；\(hint)")
        }

        // 改名：新文件已写好且校验通过 → 删旧文件
        if let original = draft.originalFileName, original != targetFileName {
            let oldURL = dir.appendingPathComponent(original)
            do {
                try FileManager.default.removeItem(at: oldURL)
            } catch {
                let backupHint = backupURL?.path ?? "—"
                throw PlaylistStoreError.deleteFailed(
                    "新文件 \(targetFileName) 已写入并校验通过，但删除旧文件 \(original) 失败：\(error.localizedDescription)；原文件备份在 \(backupHint)"
                )
            }
            removeSidecarIfPresent(dir: dir, fileName: original)
        }
        removeSidecarIfPresent(dir: dir, fileName: targetFileName)
        return targetFileName
    }

    /// 删除歌单：先备份再删；返回备份文件 URL
    @discardableResult
    public static func delete(fileName: String, rootURL: URL, backupRoot: URL) throws -> URL {
        guard isSafeFileName(fileName) else { throw PlaylistStoreError.invalidFileName(fileName) }
        let dir = playlistDirectoryURL(rootURL: rootURL)
        let url = dir.appendingPathComponent(fileName)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw PlaylistStoreError.fileNotFound(fileName)
        }
        let backupURL = try backup(fileName: fileName, rootURL: rootURL, backupRoot: backupRoot)
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            throw PlaylistStoreError.deleteFailed(
                "删除 \(fileName) 失败：\(error.localizedDescription)；原文件备份在 \(backupURL.path)"
            )
        }
        removeSidecarIfPresent(dir: dir, fileName: fileName)
        return backupURL
    }

    // MARK: - 内部工具

    static func isSafeFileName(_ name: String) -> Bool {
        guard !name.isEmpty, !name.hasPrefix("."), name != ".", name != ".." else { return false }
        guard name.lowercased().hasSuffix(".m3u") else { return false }
        if name.contains("/") || name.contains(":") || name.contains("\\") || name.contains("\0") {
            return false
        }
        return true
    }

    private static func backupTimestamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: Date())
    }

    /// 写临时文件 → fsync → rename 覆盖目标（同目录原子）
    private static func atomicWrite(_ data: Data, to targetURL: URL) throws {
        let dir = targetURL.deletingLastPathComponent()
        let tempURL = dir.appendingPathComponent(".MusicPlayer-\(UUID().uuidString).tmp")
        let fd = open(tempURL.path, O_WRONLY | O_CREAT | O_TRUNC, mode_t(0o644))
        guard fd >= 0 else {
            throw PlaylistStoreError.writeFailed("无法创建临时文件：\(String(cString: strerror(errno)))")
        }
        var failure: String?
        data.withUnsafeBytes { raw in
            guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return }
            var offset = 0
            while offset < data.count {
                let written = write(fd, base + offset, data.count - offset)
                if written <= 0 {
                    failure = String(cString: strerror(errno))
                    break
                }
                offset += written
            }
        }
        if failure == nil, fsync(fd) != 0 {
            failure = "fsync：\(String(cString: strerror(errno)))"
        }
        close(fd)
        if let failure {
            try? FileManager.default.removeItem(at: tempURL)
            throw PlaylistStoreError.writeFailed("写入临时文件失败：\(failure)")
        }
        if rename(tempURL.path, targetURL.path) != 0 {
            let reason = String(cString: strerror(errno))
            try? FileManager.default.removeItem(at: tempURL)
            throw PlaylistStoreError.writeFailed("替换目标文件失败：\(reason)")
        }
    }

    /// 清掉 macOS 可能生成的 `._<fileName>` AppleDouble 侧车（避免设备误扫）
    private static func removeSidecarIfPresent(dir: URL, fileName: String) {
        let sidecar = dir.appendingPathComponent("._" + fileName)
        if FileManager.default.fileExists(atPath: sidecar.path) {
            try? FileManager.default.removeItem(at: sidecar)
        }
    }
}
