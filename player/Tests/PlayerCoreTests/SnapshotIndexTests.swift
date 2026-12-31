import Testing
import Foundation
@testable import PlayerCore

@Suite("缓存首屏：从快照重建索引")
struct SnapshotIndexTests {

    /// 合成曲库：
    /// root-song.flac（根目录直属）
    /// Artist A/Album 1/{02 - Song.flac（内嵌封面 + 同名 lrc）, 10 - Song.flac, cover.jpg}
    /// Artist A/Album 2/01 - Song.flac
    /// Artist B/b-song.mp3（ID3v2.3）
    private func makeLibrary() throws -> URL {
        let root = try Fixture.makeTempDirectory()
        try Fixture.write(
            Fixture.flacData(tags: [("TITLE", "根曲目")]),
            to: root.appendingPathComponent("root-song.flac")
        )

        let album1 = root.appendingPathComponent("Artist A/Album 1", isDirectory: true)
        try Fixture.write(
            Fixture.flacData(tags: [("TITLE", "第一首"), ("ARTIST", "歌手甲")], picture: true),
            to: album1.appendingPathComponent("02 - Song.flac")
        )
        try Fixture.write(Data("[00:01.00]歌词".utf8), to: album1.appendingPathComponent("02 - Song.lrc"))
        try Fixture.write(Data([0xFF, 0xD8, 0xFF, 0xD9]), to: album1.appendingPathComponent("cover.jpg"))
        try Fixture.write(
            Fixture.flacData(tags: [("TITLE", "第二首")]),
            to: album1.appendingPathComponent("10 - Song.flac")
        )

        let album2 = root.appendingPathComponent("Artist A/Album 2", isDirectory: true)
        try Fixture.write(Fixture.flacData(tags: []), to: album2.appendingPathComponent("01 - Song.flac"))

        let artistB = root.appendingPathComponent("Artist B", isDirectory: true)
        let mp3Tag = Fixture.id3Tag(version: 3, frames: [
            ("TIT2", Fixture.textFrame("MP3 歌曲", encoding: 3))
        ])
        try Fixture.write(mp3Tag + Data([0xFF, 0xFB, 0x90, 0x00]), to: artistB.appendingPathComponent("b-song.mp3"))

        return root
    }

    private func snapshot(of index: LibraryIndex, generatedAt: Date) -> IndexSnapshot {
        IndexSnapshot(
            schemaVersion: IndexCacheStore.schemaVersion,
            rootPath: index.rootPath,
            generatedAt: generatedAt,
            tracks: index.tracks
        )
    }

    private func shape(_ node: FolderNode) -> [String] {
        var lines = [
            "\(node.relativePath)|hasImage=\(node.hasImage)|tracks=\(node.tracks.map(\.fileName).joined(separator: ","))"
        ]
        for child in node.children {
            lines.append(contentsOf: shape(child))
        }
        return lines
    }

    @Test func rebuildsTreeFromSnapshotSameAsScanner() throws {
        let root = try makeLibrary()
        defer { Fixture.delete(root) }

        let scanned = try LibraryScanner(rootURL: root).scan()
        let generatedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let restored = LibraryIndex.fromSnapshot(snapshot(of: scanned, generatedAt: generatedAt))

        #expect(restored.rootPath == scanned.rootPath)
        #expect(restored.rootName == scanned.rootName)
        #expect(restored.generatedAt == generatedAt)
        #expect(restored.tracks == scanned.tracks)
        #expect(shape(restored.root) == shape(scanned.root))

        #expect(restored.stats.totalAudioFiles == scanned.tracks.count)
        #expect(restored.stats.cacheHits == scanned.tracks.count)
        #expect(restored.stats.headerReads == 0)

        // 逐级查找可达、hasImage / hasLRC 等字段保留
        #expect(restored.root.tracks.map(\.fileName) == ["root-song.flac"])
        let album1 = restored.root.folder(at: ["Artist A", "Album 1"])
        #expect(album1 != nil)
        #expect(album1?.hasImage == true)
        #expect(album1?.tracks.map(\.fileName) == ["02 - Song.flac", "10 - Song.flac"])
        #expect(album1?.tracks.first?.hasLRC == true)
        #expect(album1?.tracks.first?.hasEmbeddedCover == true)
        #expect(restored.root.folder(at: ["Artist A", "Album 2"])?.hasImage == false)
        #expect(restored.root.folder(at: ["Artist B"])?.tracks.map(\.fileName) == ["b-song.mp3"])
    }

    @Test func audioLessDirectoriesAreAbsentFromCachedTree() throws {
        let root = try makeLibrary()
        defer { Fixture.delete(root) }

        // 无音频目录：只有 jpg 的目录、空目录
        try Fixture.write(
            Data([0xFF, 0xD8, 0xFF, 0xD9]),
            to: root.appendingPathComponent("OnlyImage/cover.jpg")
        )
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("EmptyDir", isDirectory: true),
            withIntermediateDirectories: true
        )

        let scanned = try LibraryScanner(rootURL: root).scan()
        #expect(scanned.root.children.map(\.name).contains("OnlyImage"))
        #expect(scanned.root.children.map(\.name).contains("EmptyDir"))

        let restored = LibraryIndex.fromSnapshot(snapshot(of: scanned, generatedAt: Date()))
        // 已知差异：无音频目录不在快照里，重建树里也没有（刷新完成后由真实树补齐）
        #expect(!restored.root.children.map(\.name).contains("OnlyImage"))
        #expect(!restored.root.children.map(\.name).contains("EmptyDir"))
        #expect(restored.root.children.map(\.name) == ["Artist A", "Artist B"])
    }

    @Test func emptySnapshotYieldsEmptyRoot() {
        let snapshot = IndexSnapshot(
            schemaVersion: IndexCacheStore.schemaVersion,
            rootPath: "/Volumes/NO NAME",
            generatedAt: Date(),
            tracks: []
        )
        let restored = LibraryIndex.fromSnapshot(snapshot)
        #expect(restored.rootName == "NO NAME")
        #expect(restored.root.relativePath.isEmpty)
        #expect(restored.tracks.isEmpty)
        #expect(restored.root.tracks.isEmpty)
        #expect(restored.root.children.isEmpty)
    }
}
