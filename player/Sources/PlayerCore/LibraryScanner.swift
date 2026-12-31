import Foundation

/// 曲库扫描：遍历目录 + 读取文件头（或复用缓存）→ 构建目录树与曲目索引。
/// 只读；不写曲库目录里的任何内容。
public final class LibraryScanner {
    private let rootURL: URL
    private let fm = FileManager.default

    /// 除 `.` 开头项外要额外跳过的系统目录。
    private static let skippedDirectoryNames: Set<String> = ["System Volume Information"]

    public init(rootURL: URL) {
        self.rootURL = rootURL
    }

    public func scan(
        previous: IndexSnapshot? = nil,
        progress: ((ScanProgress) -> Void)? = nil
    ) throws -> LibraryIndex {
        let started = Date()

        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: rootURL.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw ScannerError.rootNotFound(rootURL.path)
        }

        // 阶段 1：只遍历目录、看文件名，不读文件内容（拿到总数与每首的属性）。
        let enumerateStarted = Date()
        let collected = try collectDirectory(at: rootURL, relativePath: "")
        let enumerateSeconds = Date().timeIntervalSince(enumerateStarted)
        let pending = collected.allPendingTracks
        let total = pending.count
        progress?(ScanProgress(filesFound: total, filesProcessed: 0, currentPath: ""))

        // 阶段 2：逐首取元数据——命中缓存直接用，否则读文件头。
        var previousByPath: [String: Track] = [:]
        if let previous, previous.rootPath == rootURL.path {
            for track in previous.tracks {
                previousByPath[track.relativePath] = track
            }
        }

        var cacheHits = 0
        var headerReads = 0
        var tracksByPath: [String: Track] = [:]

        let headerStarted = Date()
        for (index, item) in pending.enumerated() {
            let track: Track
            if let cached = previousByPath[item.relativePath],
               cached.fileSize == item.fileSize,
               abs(cached.modifiedAt - item.modifiedAt) < 0.001 {
                var reused = cached
                reused.hasLRC = item.hasLRC
                reused.folderHasImage = item.folderHasImage
                track = reused
                cacheHits += 1
            } else {
                let meta = AudioMetadataReader.read(url: item.url, format: item.format)
                track = Track(
                    relativePath: item.relativePath,
                    fileName: item.fileName,
                    format: item.format,
                    title: meta.title,
                    artist: meta.artist,
                    album: meta.album,
                    year: meta.year,
                    trackNumber: meta.trackNumber,
                    genre: meta.genre,
                    duration: meta.duration,
                    fileSize: item.fileSize,
                    modifiedAt: item.modifiedAt,
                    hasEmbeddedCover: meta.hasEmbeddedCover,
                    parseIssue: meta.issue,
                    hasLRC: item.hasLRC,
                    folderHasImage: item.folderHasImage
                )
                headerReads += 1
            }
            tracksByPath[item.relativePath] = track
            progress?(ScanProgress(filesFound: total, filesProcessed: index + 1, currentPath: item.relativePath))
        }
        let headerSeconds = Date().timeIntervalSince(headerStarted)

        // 阶段 3：组装目录树（目录自然排序、曲目按文件名自然排序）。
        var orderedTracks: [Track] = []
        let rootNode = buildNode(from: collected.node, tracksByPath: &tracksByPath, ordered: &orderedTracks)

        let elapsed = Date().timeIntervalSince(started)
        return LibraryIndex(
            rootPath: rootURL.path,
            rootName: rootURL.lastPathComponent,
            generatedAt: Date(),
            tracks: orderedTracks,
            root: rootNode,
            stats: ScanStats(
                totalAudioFiles: total,
                cacheHits: cacheHits,
                headerReads: headerReads,
                elapsedSeconds: elapsed,
                enumerateSeconds: enumerateSeconds,
                headerSeconds: headerSeconds
            )
        )
    }

    // MARK: - 目录遍历

    private final class CollectedNode {
        let name: String
        let relativePath: String
        var subdirectories: [CollectedNode] = []
        var trackItems: [PendingTrack] = []
        var hasImage = false

        init(name: String, relativePath: String) {
            self.name = name
            self.relativePath = relativePath
        }
    }

    private struct PendingTrack {
        let relativePath: String
        let fileName: String
        let url: URL
        let format: MediaFormat
        let fileSize: Int64
        let modifiedAt: Double
        let hasLRC: Bool
        let folderHasImage: Bool
    }

    private struct Collector {
        let node: CollectedNode
        let allPendingTracks: [PendingTrack]
    }

    private func collectDirectory(at dirURL: URL, relativePath: String) throws -> Collector {
        let node = CollectedNode(name: dirURL.lastPathComponent, relativePath: relativePath)
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
        let entries = try fm.contentsOfDirectory(at: dirURL, includingPropertiesForKeys: keys, options: [])

        var audioEntries: [(url: URL, name: String)] = []
        var subdirectoryEntries: [(url: URL, name: String)] = []
        var lrcBases = Set<String>()

        for url in entries {
            let name = url.lastPathComponent
            // 跳过隐藏项（.DS_Store、FAT32 的 ._* AppleDouble 伴生文件、.Trashes 等）
            if name.hasPrefix(".") { continue }
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDir {
                // 根级 `_explaylist_data/` 是设备歌单目录（不是音乐目录）：不进目录树，由歌单功能只读接管；深层同名目录照旧显示。
                if relativePath.isEmpty && name == PlaylistReader.folderName { continue }
                if LibraryScanner.skippedDirectoryNames.contains(name) { continue }
                subdirectoryEntries.append((url, name))
                continue
            }
            let ext = url.pathExtension.lowercased()
            if ext == "jpg" || ext == "jpeg" {
                node.hasImage = true
            } else if ext == "lrc" {
                lrcBases.insert((name as NSString).deletingPathExtension.lowercased())
            } else if MediaFormat(fileExtension: ext) != nil {
                audioEntries.append((url, name))
            }
        }

        var pending: [PendingTrack] = []
        for (url, name) in audioEntries {
            let ext = url.pathExtension.lowercased()
            guard let format = MediaFormat(fileExtension: ext) else { continue }
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            let size = Int64(values?.fileSize ?? 0)
            let modified = values?.contentModificationDate?.timeIntervalSince1970 ?? 0
            let base = (name as NSString).deletingPathExtension.lowercased()
            let relative = relativePath.isEmpty ? name : relativePath + "/" + name
            pending.append(PendingTrack(
                relativePath: relative,
                fileName: name,
                url: url,
                format: format,
                fileSize: size,
                modifiedAt: modified,
                hasLRC: lrcBases.contains(base),
                folderHasImage: node.hasImage
            ))
        }
        pending.sort { $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending }
        node.trackItems = pending

        var all = pending
        subdirectoryEntries.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        for (url, name) in subdirectoryEntries {
            let childRelative = relativePath.isEmpty ? name : relativePath + "/" + name
            let child = try collectDirectory(at: url, relativePath: childRelative)
            node.subdirectories.append(child.node)
            all.append(contentsOf: child.allPendingTracks)
        }
        return Collector(node: node, allPendingTracks: all)
    }

    private func buildNode(
        from collected: CollectedNode,
        tracksByPath: inout [String: Track],
        ordered: inout [Track]
    ) -> FolderNode {
        let tracks = collected.trackItems.compactMap { tracksByPath[$0.relativePath] }
        ordered.append(contentsOf: tracks)
        var children: [FolderNode] = []
        for sub in collected.subdirectories {
            children.append(buildNode(from: sub, tracksByPath: &tracksByPath, ordered: &ordered))
        }
        return FolderNode(
            name: collected.name,
            relativePath: collected.relativePath,
            children: children,
            tracks: tracks,
            hasImage: collected.hasImage
        )
    }
}
