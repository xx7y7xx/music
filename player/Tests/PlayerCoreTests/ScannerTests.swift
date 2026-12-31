import Testing
import Foundation
@testable import PlayerCore

@Suite("曲库扫描与索引缓存")
struct ScannerTests {

    /// 合成曲库：
    /// Artist A/Album 1/01 - Song.flac（六项齐全 + 内嵌封面 + 同名 lrc + 目录 cover.jpg）
    /// Artist A/Album 1/02 - Untagged.flac（无标签）
    /// Artist A/Album 1/._01 - Song.flac（AppleDouble，须跳过）
    /// Artist B/a-song.mp3（ID3v2.3：标题/歌手）
    /// Artist B/broken.flac（截断 → 读取失败）
    /// .hidden/、System Volume Information/、notes.txt（须跳过/忽略）
    private func makeLibrary() throws -> URL {
        let root = try Fixture.makeTempDirectory()
        let album = root.appendingPathComponent("Artist A/Album 1", isDirectory: true)
        let song = Fixture.flacData(
            tags: [
                ("TITLE", "第一首"), ("ARTIST", "歌手甲"), ("ALBUM", "专辑一"),
                ("DATE", "2001"), ("TRACKNUMBER", "1"), ("GENRE", "流行")
            ],
            picture: true
        )
        try Fixture.write(song, to: album.appendingPathComponent("01 - Song.flac"))
        try Fixture.write(Data("[00:01.00]歌词".utf8), to: album.appendingPathComponent("01 - Song.lrc"))
        try Fixture.write(Data([0xFF, 0xD8, 0xFF, 0xD9]), to: album.appendingPathComponent("cover.jpg"))
        try Fixture.write(Fixture.flacData(tags: []), to: album.appendingPathComponent("02 - Untagged.flac"))
        try Fixture.write(Fixture.flacData(tags: [("TITLE", "x")]), to: album.appendingPathComponent("._01 - Song.flac"))

        let artistB = root.appendingPathComponent("Artist B", isDirectory: true)
        let mp3Tag = Fixture.id3Tag(version: 3, frames: [
            ("TIT2", Fixture.textFrame("MP3 歌曲", encoding: 3)),
            ("TPE1", Fixture.textFrame("歌手乙", encoding: 3))
        ])
        try Fixture.write(mp3Tag + Data([0xFF, 0xFB, 0x90, 0x00]), to: artistB.appendingPathComponent("a-song.mp3"))
        try Fixture.write(Data("fLaC".utf8) + Data([0x00, 0x00, 0x00, 0x22]), to: artistB.appendingPathComponent("broken.flac"))
        try Fixture.write(Fixture.flacData(tags: []), to: artistB.appendingPathComponent("._a-song.mp3"))
        try Fixture.write(Data("ignore".utf8), to: artistB.appendingPathComponent("notes.txt"))

        let hidden = root.appendingPathComponent(".hidden", isDirectory: true)
        try Fixture.write(Fixture.flacData(tags: []), to: hidden.appendingPathComponent("hidden.flac"))
        let system = root.appendingPathComponent("System Volume Information", isDirectory: true)
        try Fixture.write(Fixture.flacData(tags: []), to: system.appendingPathComponent("sys.flac"))

        return root
    }

    @Test func scansTreeSkipsAppleDoubleAndCountsProblems() throws {
        let root = try makeLibrary()
        defer { Fixture.delete(root) }

        let index = try LibraryScanner(rootURL: root).scan()

        #expect(index.stats.totalAudioFiles == 4)
        #expect(index.stats.headerReads == 4)
        #expect(index.stats.cacheHits == 0)
        #expect(index.stats.enumerateSeconds >= 0)
        #expect(index.stats.headerSeconds >= 0)
        #expect(index.stats.enumerateSeconds + index.stats.headerSeconds <= index.stats.elapsedSeconds + 1e-6)
        #expect(index.tracks.count == 4)
        #expect(index.tracks.allSatisfy { !$0.fileName.hasPrefix("._") })
        #expect(index.root.children.map(\.name) == ["Artist A", "Artist B"])

        let artistA = index.root.children[0]
        #expect(artistA.children.map(\.name) == ["Album 1"])
        let album = artistA.children[0]
        #expect(album.hasImage)
        #expect(album.tracks.map(\.fileName) == ["01 - Song.flac", "02 - Untagged.flac"])

        let song = album.tracks[0]
        #expect(song.relativePath == "Artist A/Album 1/01 - Song.flac")
        #expect(song.title == "第一首")
        #expect(song.artist == "歌手甲")
        #expect(song.album == "专辑一")
        #expect(song.year == 2001)
        #expect(song.trackNumber == 1)
        #expect(song.genre == "流行")
        #expect(song.hasLRC)
        #expect(song.hasEmbeddedCover)
        #expect(song.hasCover)
        #expect(song.parseIssue == nil)
        #expect(!song.hasProblem)
        #expect(song.problemLabels.isEmpty)

        let untagged = album.tracks[1]
        #expect(untagged.title == nil)
        #expect(untagged.parseIssue == nil)
        // 目录有 cover.jpg 所以不算缺封面；没有同名 lrc 所以缺歌词
        #expect(Set(untagged.problemLabels) == Set(["标题", "歌手", "专辑", "年份", "曲序", "流派", "歌词"]))

        let artistB = index.root.children[1]
        #expect(artistB.tracks.map(\.fileName) == ["a-song.mp3", "broken.flac"])
        let mp3 = artistB.tracks[0]
        #expect(mp3.format == .mp3)
        #expect(mp3.title == "MP3 歌曲")
        #expect(mp3.artist == "歌手乙")
        #expect(Set(mp3.problemLabels).isSuperset(of: ["封面", "歌词"]))
        #expect(!mp3.hasCover)

        let broken = artistB.tracks[1]
        #expect(broken.parseIssue != nil)
        #expect(broken.hasProblem)
        #expect(broken.problemLabels.isEmpty) // 读取失败用单独角标，不进小圆点列表
        #expect(index.parseIssueTracks.map(\.fileName) == ["broken.flac"])
        #expect(index.root.problemTrackCount == 3)
    }

    @Test func reusesCacheAndInvalidatesOnChange() throws {
        let root = try makeLibrary()
        defer { Fixture.delete(root) }
        let scanner = LibraryScanner(rootURL: root)

        let first = try scanner.scan()
        var snapshot = IndexSnapshot(
            schemaVersion: IndexCacheStore.schemaVersion,
            rootPath: root.path,
            generatedAt: Date(),
            tracks: first.tracks
        )

        // 文件大小与修改时间都没变：全部命中缓存
        let second = try scanner.scan(previous: snapshot)
        #expect(second.stats.cacheHits == 4)
        #expect(second.stats.headerReads == 0)
        #expect(second.tracks == first.tracks)

        // 篡改缓存里的标题：结果沿用缓存值，证明没有重新读文件
        if let i = snapshot.tracks.firstIndex(where: { $0.fileName == "01 - Song.flac" }) {
            snapshot.tracks[i].title = "缓存标题"
        }
        let fromCache = try scanner.scan(previous: snapshot)
        #expect(fromCache.tracks.first(where: { $0.fileName == "01 - Song.flac" })?.title == "缓存标题")

        // 改 mtime：只有这一首重读，恢复真实标签
        let songURL = root.appendingPathComponent("Artist A/Album 1/01 - Song.flac")
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(120)], ofItemAtPath: songURL.path)
        let refreshed = try scanner.scan(previous: snapshot)
        #expect(refreshed.stats.headerReads == 1)
        #expect(refreshed.stats.cacheHits == 3)
        #expect(refreshed.tracks.first(where: { $0.fileName == "01 - Song.flac" })?.title == "第一首")
    }

    @Test func reportsMonotonicProgress() throws {
        let root = try makeLibrary()
        defer { Fixture.delete(root) }

        var events: [ScanProgress] = []
        let index = try LibraryScanner(rootURL: root).scan { events.append($0) }

        #expect(index.stats.totalAudioFiles == 4)
        #expect(events.first?.filesProcessed == 0)
        #expect(events.first?.filesFound == 4)
        #expect(events.last?.filesProcessed == 4)
        #expect(events.count == 5)
        #expect(events.last?.currentPath.isEmpty == false)
        for (a, b) in zip(events, events.dropFirst()) {
            #expect(b.filesProcessed >= a.filesProcessed)
        }
    }

    @Test func missingRootThrows() {
        let missing = URL(fileURLWithPath: "/tmp/definitely-not-a-library-\(UUID().uuidString)")
        #expect(throws: ScannerError.self) {
            _ = try LibraryScanner(rootURL: missing).scan()
        }
    }
}

@Suite("索引缓存存取")
struct IndexCacheTests {

    @Test func roundTripAndSafetyGuards() throws {
        let cacheDir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(cacheDir) }
        let library = try Fixture.makeTempDirectory()
        defer { Fixture.delete(library) }
        let album = library.appendingPathComponent("A", isDirectory: true)
        try Fixture.write(Fixture.flacData(tags: [("TITLE", "歌名")]), to: album.appendingPathComponent("a.flac"))

        let index = try LibraryScanner(rootURL: library).scan()
        let store = IndexCacheStore(directoryURL: cacheDir)
        try store.save(rootPath: index.rootPath, generatedAt: index.generatedAt, tracks: index.tracks)

        let loaded = store.load(rootPath: index.rootPath)
        #expect(loaded?.tracks == index.tracks)
        #expect(loaded?.rootPath == index.rootPath)

        // 其他曲库路径（哈希不同）没有缓存
        #expect(store.load(rootPath: "/Volumes/另一个卷") == nil)

        // 损坏的缓存文件：当作没有缓存（返回 nil，不抛错）
        try Data("{not json".utf8).write(to: store.cacheFileURL(forRootPath: index.rootPath))
        #expect(store.load(rootPath: index.rootPath) == nil)

        // schema 版本不匹配：当作没有缓存
        let old = IndexSnapshot(schemaVersion: IndexCacheStore.schemaVersion + 1, rootPath: index.rootPath, generatedAt: Date(), tracks: [])
        try JSONEncoder().encode(old).write(to: store.cacheFileURL(forRootPath: index.rootPath))
        #expect(store.load(rootPath: index.rootPath) == nil)
    }
}
