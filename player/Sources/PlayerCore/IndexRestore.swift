import Foundation

extension LibraryIndex {
    /// 从缓存快照重建索引（纯计算，不碰盘、不读 U 盘）。
    ///
    /// 目录树由 `tracks[].relativePath` 拼回：中间目录自动补建；目录自然序、目录内曲目自然序与
    /// `LibraryScanner` 一致；扁平 `tracks` 与 `buildNode` 同序（本目录曲目在前、子目录递归在后）。
    ///
    /// 已知差异：没有音频的目录（空目录、只有 jpg 的目录）不会出现在快照里，重建树也没有它们；
    /// `FolderNode.hasImage` 由该目录直属曲目的 `folderHasImage` 还原。
    public static func fromSnapshot(_ snapshot: IndexSnapshot) -> LibraryIndex {
        final class BuilderNode {
            let name: String
            let relativePath: String
            var children: [String: BuilderNode] = [:]
            var tracks: [Track] = []

            init(name: String, relativePath: String) {
                self.name = name
                self.relativePath = relativePath
            }
        }

        let rootName = URL(fileURLWithPath: snapshot.rootPath, isDirectory: true).lastPathComponent
        let rootBuilder = BuilderNode(name: rootName, relativePath: "")

        for track in snapshot.tracks {
            let components = track.relativePath.split(separator: "/").map(String.init)
            var node = rootBuilder
            if components.count > 1 {
                var path = ""
                for name in components.dropLast() {
                    path = path.isEmpty ? name : path + "/" + name
                    if let existing = node.children[name] {
                        node = existing
                    } else {
                        let child = BuilderNode(name: name, relativePath: path)
                        node.children[name] = child
                        node = child
                    }
                }
            }
            node.tracks.append(track)
        }

        var ordered: [Track] = []
        func build(_ node: BuilderNode) -> FolderNode {
            let tracks = node.tracks.sorted {
                $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending
            }
            ordered.append(contentsOf: tracks)
            let children = node.children.values
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                .map(build)
            return FolderNode(
                name: node.name,
                relativePath: node.relativePath,
                children: children,
                tracks: tracks,
                hasImage: tracks.contains(where: \.folderHasImage)
            )
        }
        let root = build(rootBuilder)

        return LibraryIndex(
            rootPath: snapshot.rootPath,
            rootName: rootName,
            generatedAt: snapshot.generatedAt,
            tracks: ordered,
            root: root,
            stats: ScanStats(
                totalAudioFiles: snapshot.tracks.count,
                cacheHits: snapshot.tracks.count,
                headerReads: 0,
                elapsedSeconds: 0
            )
        )
    }
}
