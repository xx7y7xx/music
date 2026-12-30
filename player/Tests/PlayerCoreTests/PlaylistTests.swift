import Testing
import Foundation
@testable import PlayerCore

@Suite("歌单只读解析（_explaylist_data/*.m3u）")
struct PlaylistTests {

    /// 与卡上 abc.m3u 同构的原文：无头无 EXTINF、`A:\` + 反斜杠、UTF-8、CRLF、末行也带 CRLF。
    private static let abcText = [
        "A:\\孙燕姿\\2005 - 完美的一天\\01 - 完美的一天.flac",
        "A:\\Daft Punk\\2013 - Random Access Memories\\08 - Get Lucky.flac",
        "A:\\Westlife（西城男孩）\\1999 - Swear It Again\\02 - Forever.flac",
        "A:\\孙燕姿\\2005 - 完美的一天\\02 - 另一天.flac",
        "A:\\Daft Punk\\2013 - Random Access Memories\\10 - Motherboard.flac",
        "A:\\Westlife（西城男孩）\\1999 - Swear It Again\\01 - Swear It Again.flac",
    ].joined(separator: "\r\n") + "\r\n"

    @Test func parsesExportedAbcFormat() {
        let entries = PlaylistReader.parse(text: Self.abcText)
        #expect(entries.count == 6)
        #expect(entries.map(\.lineNumber) == [1, 2, 3, 4, 5, 6])
        #expect(entries[0].rawLine == "A:\\孙燕姿\\2005 - 完美的一天\\01 - 完美的一天.flac")
        let paths: [String?] = entries.map { entry in
            if case .parsed(let path) = entry.pathState { return path }
            return nil
        }
        #expect(paths == [
            "孙燕姿/2005 - 完美的一天/01 - 完美的一天.flac",
            "Daft Punk/2013 - Random Access Memories/08 - Get Lucky.flac",
            "Westlife（西城男孩）/1999 - Swear It Again/02 - Forever.flac",
            "孙燕姿/2005 - 完美的一天/02 - 另一天.flac",
            "Daft Punk/2013 - Random Access Memories/10 - Motherboard.flac",
            "Westlife（西城男孩）/1999 - Swear It Again/01 - Swear It Again.flac",
        ])
    }

    @Test func recognizesOnlyDriveLetterPrefix() {
        #expect(PlaylistReader.relativePath(fromLine: "A:\\a\\b.flac") == "a/b.flac")
        #expect(PlaylistReader.relativePath(fromLine: "a:\\a\\b.flac") == "a/b.flac")
        #expect(PlaylistReader.relativePath(fromLine: "A:/a/b.flac") == "a/b.flac")
        #expect(PlaylistReader.relativePath(fromLine: "Z:\\x.flac") == "x.flac")
        // 不认：无盘符 / 相对路径 / 盘符后为空 / 转换后带前导 "/" / 非 ASCII 盘符 / 只有盘符
        #expect(PlaylistReader.relativePath(fromLine: "/a/b.flac") == nil)
        #expect(PlaylistReader.relativePath(fromLine: "a\\b.flac") == nil)
        #expect(PlaylistReader.relativePath(fromLine: "C:") == nil)
        #expect(PlaylistReader.relativePath(fromLine: "C:\\") == nil)
        #expect(PlaylistReader.relativePath(fromLine: "A:\\\\a") == nil)
        #expect(PlaylistReader.relativePath(fromLine: "中:\\a.flac") == nil)
        #expect(PlaylistReader.relativePath(fromLine: "") == nil)
        // 不做 trim：前后空格原样留在路径里
        #expect(PlaylistReader.relativePath(fromLine: "A:\\ a.flac ") == " a.flac ")
    }

    @Test func handlesLineEndingsCommentsBomAndBlankLines() {
        let crlf = "A:\\a\\1.flac\r\nA:\\a\\2.flac\r\n"
        let lf = "A:\\a\\1.flac\nA:\\a\\2.flac\n"
        #expect(PlaylistReader.parse(text: crlf) == PlaylistReader.parse(text: lf))
        #expect(PlaylistReader.parse(text: lf).map(\.lineNumber) == [1, 2])
        // 无末尾换行也要认
        let noTrailing = PlaylistReader.parse(text: "A:\\a\\1.flac\nA:\\a\\2.flac")
        #expect(noTrailing.count == 2)
        #expect(noTrailing[1].lineNumber == 2)

        let noisy = "\u{FEFF}#EXTM3U\r\n#EXTINF:123,Artist - Title\r\n\r\n   \r\nA:\\a\\1.flac\r\n/tmp/x.flac\r\n"
        let entries = PlaylistReader.parse(text: noisy)
        #expect(entries.count == 2)
        // 行号保留被忽略行的位置
        #expect(entries[0].lineNumber == 5)
        #expect(entries[0].rawLine == "A:\\a\\1.flac")
        #expect(entries[0].pathState == .parsed(relativePath: "a/1.flac"))
        #expect(entries[1].lineNumber == 6)
        #expect(entries[1].pathState == .unrecognized)
        #expect(entries[1].rawLine == "/tmp/x.flac")
    }

    @Test func invalidUTF8BecomesReadErrorNotDropped() throws {
        let root = try Fixture.makeTempDirectory()
        defer { Fixture.delete(root) }
        let dir = root.appendingPathComponent(PlaylistReader.folderName, isDirectory: true)
        // GBK 字节（"孙燕姿"）不是合法 UTF-8
        let gbk: [UInt8] = [0xCB, 0xEF, 0xD1, 0xE0, 0xD7, 0xCB]
        try Fixture.write(Data(gbk), to: dir.appendingPathComponent("gbk.m3u"))

        let playlists = PlaylistReader.load(rootURL: root)
        #expect(playlists.count == 1)
        #expect(playlists[0].fileName == "gbk.m3u")
        #expect(playlists[0].name == "gbk")
        #expect(playlists[0].entries.isEmpty)
        #expect(playlists[0].readError != nil)
    }

    @Test func loadListsOnlyM3uFilesSortedAndToleratesMissingFolder() throws {
        let root = try Fixture.makeTempDirectory()
        defer { Fixture.delete(root) }
        // 没有 _explaylist_data → 空，不抛错
        #expect(PlaylistReader.load(rootURL: root).isEmpty)

        let dir = root.appendingPathComponent(PlaylistReader.folderName, isDirectory: true)
        try Fixture.write(Data("A:\\a.flac\r\n".utf8), to: dir.appendingPathComponent("b.m3u"))
        try Fixture.write(Data("A:\\a.flac\r\n".utf8), to: dir.appendingPathComponent("A.m3u"))
        try Fixture.write(Data("A:\\a.flac\r\n".utf8), to: dir.appendingPathComponent("._x.m3u"))
        try Fixture.write(Data("x".utf8), to: dir.appendingPathComponent(".DS_Store"))
        try Fixture.write(Data("note".utf8), to: dir.appendingPathComponent("note.txt"))
        try Fixture.write(Data("A:\\a.flac\r\n".utf8), to: dir.appendingPathComponent("list.m3u8"))
        try Fixture.write(Data("A:\\a.flac\r\n".utf8), to: dir.appendingPathComponent("nested.m3u/x.m3u"))

        let playlists = PlaylistReader.load(rootURL: root)
        #expect(playlists.map(\.fileName) == ["A.m3u", "b.m3u"])
        #expect(playlists.map(\.name) == ["A", "b"])
        #expect(playlists.allSatisfy { $0.readError == nil && $0.entries.count == 1 })
    }

    @Test func resolverKeepsOrderDuplicatesAndMapsPlayableIndex() {
        func track(_ path: String) -> Track {
            Track(
                relativePath: path,
                fileName: (path as NSString).lastPathComponent,
                format: .flac,
                title: (path as NSString).lastPathComponent,
                artist: nil,
                album: nil,
                year: nil,
                trackNumber: nil,
                genre: nil,
                duration: 1,
                fileSize: 1,
                modifiedAt: 0,
                hasEmbeddedCover: false,
                parseIssue: nil,
                hasLRC: false,
                folderHasImage: false
            )
        }
        let tracksByPath = [
            "a/1.flac": track("a/1.flac"),
            "b/2.flac": track("b/2.flac"),
        ]
        let playlist = Playlist(
            fileName: "mix.m3u",
            name: "mix",
            entries: PlaylistReader.parse(text: [
                "A:\\a\\1.flac",          // 命中
                "A:\\gone\\x.flac",       // 缺文件
                "/no/drive.flac",         // 无法解析
                "A:\\b\\2.flac",          // 命中
                "A:\\a\\1.flac",          // 重复命中
            ].joined(separator: "\n"))
        )
        let resolved = PlaylistResolver.resolve(playlist, tracksByPath: tracksByPath)
        #expect(resolved.rows.count == 5)
        guard case .track(let t0, let n0) = resolved.rows[0] else { Issue.record("row0 应为 track"); return }
        #expect(t0.relativePath == "a/1.flac")
        #expect(n0 == 1)
        #expect(resolved.rows[1] == .missing(relativePath: "gone/x.flac", number: 2))
        #expect(resolved.rows[2] == .invalid(rawLine: "/no/drive.flac", number: 3))
        guard case .track(let t3, let n3) = resolved.rows[3] else { Issue.record("row3 应为 track"); return }
        #expect(t3.relativePath == "b/2.flac")
        #expect(n3 == 4)
        guard case .track(let t4, let n4) = resolved.rows[4] else { Issue.record("row4 应为 track"); return }
        #expect(t4.relativePath == "a/1.flac")
        #expect(n4 == 5)

        #expect(resolved.playableTrackIDs == ["a/1.flac", "b/2.flac", "a/1.flac"])
        #expect(resolved.playableCount == 3)
        #expect(resolved.issueCount == 2)
        // 行下标 → 可播下标；失效行返回 nil
        #expect(resolved.playableIndex(ofRowAt: 0) == 0)
        #expect(resolved.playableIndex(ofRowAt: 1) == nil)
        #expect(resolved.playableIndex(ofRowAt: 2) == nil)
        #expect(resolved.playableIndex(ofRowAt: 3) == 1)
        #expect(resolved.playableIndex(ofRowAt: 4) == 2)
        #expect(resolved.playableIndex(ofRowAt: 5) == nil)
        #expect(resolved.playableIndex(ofRowAt: -1) == nil)
    }

    @Test func scannerHidesTopLevelPlaylistFolderOnly() throws {
        let root = try Fixture.makeTempDirectory()
        defer { Fixture.delete(root) }
        try Fixture.write(Fixture.flacData(tags: [("TITLE", "x")]), to: root.appendingPathComponent("Artist/Album/01 - Song.flac"))
        // 根级歌单目录：含一个音频（不应计入）＋ 一个 m3u
        let playlists = root.appendingPathComponent(PlaylistReader.folderName, isDirectory: true)
        try Fixture.write(Fixture.flacData(tags: [("TITLE", "y")]), to: playlists.appendingPathComponent("hidden.flac"))
        try Fixture.write(Data("A:\\Artist\\Album\\01 - Song.flac\r\n".utf8), to: playlists.appendingPathComponent("list.m3u"))
        // 深层同名目录：照旧出现在目录树里
        try Fixture.write(Fixture.flacData(tags: [("TITLE", "z")]), to: root.appendingPathComponent("Artist/_explaylist_data/deep.flac"))

        let index = try LibraryScanner(rootURL: root).scan()
        #expect(index.root.children.map(\.name) == ["Artist"])
        #expect(!index.root.children.contains { $0.name == PlaylistReader.folderName })
        // 只有根级那个目录里的音频被跳过
        #expect(index.stats.totalAudioFiles == 2)
        #expect(index.tracks.map(\.relativePath).sorted() == [
            "Artist/Album/01 - Song.flac",
            "Artist/_explaylist_data/deep.flac",
        ])
        // 歌单解析仍能对上曲库曲目
        let loaded = PlaylistReader.load(rootURL: root)
        #expect(loaded.count == 1)
        let tracksByPath = Dictionary(uniqueKeysWithValues: index.tracks.map { ($0.relativePath, $0) })
        let resolved = PlaylistResolver.resolve(loaded[0], tracksByPath: tracksByPath)
        #expect(resolved.playableTrackIDs == ["Artist/Album/01 - Song.flac"])
        #expect(resolved.issueCount == 0)
    }
}
