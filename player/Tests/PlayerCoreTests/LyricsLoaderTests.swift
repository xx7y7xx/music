import Testing
import Foundation
@testable import PlayerCore

@Suite("歌词加载（M5：定位、解码、时间轴与状态）")
struct LyricsLoaderTests {

    // MARK: - 时间轴与当前行

    @Test func decodeTimedLyricsAndCurrentLineIndexBoundaries() {
        let doc = LyricsLoader.decode(text: """
        [ti:示例]
        [ar:某人]
        [00:01.00]第一句
        [00:05.50]第二句
        [00:10]第三句
        """)
        #expect(doc == .timed([
            LyricLine(time: 1.0, text: "第一句"),
            LyricLine(time: 5.5, text: "第二句"),
            LyricLine(time: 10.0, text: "第三句")
        ]))
        // 早于第一行不高亮；到点即该行；行间保持上一行；之后保持最后一行。
        #expect(doc.currentLineIndex(at: -1) == nil)
        #expect(doc.currentLineIndex(at: 0.99) == nil)
        #expect(doc.currentLineIndex(at: 1.0) == 0)
        #expect(doc.currentLineIndex(at: 5.49) == 0)
        #expect(doc.currentLineIndex(at: 5.5) == 1)
        #expect(doc.currentLineIndex(at: 9.99) == 1)
        #expect(doc.currentLineIndex(at: 10.0) == 2)
        #expect(doc.currentLineIndex(at: 3600) == 2)
    }

    @Test func nonTimedDocumentsNeverHighlight() {
        #expect(LyricsDocument.missing.currentLineIndex(at: 10) == nil)
        #expect(LyricsDocument.unreadable(reason: "x").currentLineIndex(at: 10) == nil)
        #expect(LyricsDocument.plainText(lines: ["第一行"]).currentLineIndex(at: 10) == nil)
    }

    // MARK: - 无时间轴 / 空 / 坏数据

    @Test func plainTextFallsBackToStaticLinesWithoutMetadata() {
        let doc = LyricsLoader.decode(text: """
        [ti:没有时间轴的歌词]
        [ar:某人]

        第一行文字
          第二行文字  
        [by:抓取者]
        """)
        #expect(doc == .plainText(lines: ["第一行文字", "第二行文字"]))
    }

    @Test func emptyOrWhitespaceOnlyLyricsIsUnreadableWithReason() {
        let doc = LyricsLoader.decode(text: "  \n\n[ti:只有标签]\n")
        guard case .unreadable(let reason) = doc else {
            Issue.record("应返回 unreadable，实际：\(doc)")
            return
        }
        #expect(reason.contains("没有可显示的内容"))
    }

    @Test func invalidEncodedBytesIsUnreadableNotMojibake() {
        // UTF-8 BOM 之后跟非法字节：解码失败，必须报错而不是给出乱码。
        let doc = LyricsLoader.decode(data: Data([0xEF, 0xBB, 0xBF, 0xFF, 0xFE]))
        guard case .unreadable(let reason) = doc else {
            Issue.record("应返回 unreadable，实际：\(doc)")
            return
        }
        #expect(reason.contains("编码"))
    }

    @Test func decodeGBKDataIntoProperChinese() {
        let gbkText = "[00:01.00]简单爱\n[00:04.00]说不上为什么"
        let doc = LyricsLoader.decode(data: gbkText.data(using: TextDecoding.gb18030)!)
        #expect(doc == .timed([
            LyricLine(time: 1.0, text: "简单爱"),
            LyricLine(time: 4.0, text: "说不上为什么")
        ]))
    }

    // MARK: - 文件定位与状态

    @Test func loadFindsUppercaseLRCExtensionAndDecodesGBK() throws {
        let root = try Fixture.makeTempDirectory()
        defer { Fixture.delete(root) }
        let folder = root.appendingPathComponent("歌手/专辑", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let audio = folder.appendingPathComponent("歌曲.flac")
        try Fixture.write(Data([0x66, 0x4C, 0x61, 0x43]), to: audio)
        let lrc = folder.appendingPathComponent("歌曲.LRC")
        try Fixture.write("[00:01.00]第一句\n[00:03.00]第二句".data(using: TextDecoding.gb18030)!, to: lrc)

        let track = makeTrack(relativePath: "歌手/专辑/歌曲.flac", hasLRC: true)
        // 大小写不敏感的文件系统上 direct 候选（.lrc）就能命中；大小写敏感的文件系统走目录扫描回退。
        let located = LyricsLoader.locateLRC(for: track, rootURL: root)
        #expect(located != nil)
        #expect(located?.lastPathComponent.lowercased() == "歌曲.lrc")

        let doc = LyricsLoader.load(for: track, rootURL: root)
        #expect(doc == .timed([
            LyricLine(time: 1.0, text: "第一句"),
            LyricLine(time: 3.0, text: "第二句")
        ]))
    }

    @Test func loadFindsLowercaseLRCNextToAudio() throws {
        let root = try Fixture.makeTempDirectory()
        defer { Fixture.delete(root) }
        let folder = root.appendingPathComponent("新建文件夹", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Fixture.write(Data(), to: folder.appendingPathComponent("9-One More Light.flac"))
        try Fixture.write(Data("[00:02.00]Hello".utf8), to: folder.appendingPathComponent("9-One More Light.lrc"))

        let track = makeTrack(relativePath: "新建文件夹/9-One More Light.flac", hasLRC: true)
        let doc = LyricsLoader.load(for: track, rootURL: root)
        #expect(doc == .timed([LyricLine(time: 2.0, text: "Hello")]))
    }

    @Test func missingWhenTrackHasNoLRC() throws {
        let root = try Fixture.makeTempDirectory()
        defer { Fixture.delete(root) }
        let track = makeTrack(relativePath: "Linkin Park/Numb.flac", hasLRC: false)
        #expect(LyricsLoader.locateLRC(for: track, rootURL: root) == nil)
        #expect(LyricsLoader.load(for: track, rootURL: root) == .missing)
    }

    @Test func unreadableWhenLRCWasRemovedAfterScan() throws {
        let root = try Fixture.makeTempDirectory()
        defer { Fixture.delete(root) }
        let folder = root.appendingPathComponent("周杰伦/专辑", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Fixture.write(Data(), to: folder.appendingPathComponent("歌.flac"))
        // 扫描时 hasLRC = true，但文件现在不存在。
        let track = makeTrack(relativePath: "周杰伦/专辑/歌.flac", hasLRC: true)
        let doc = LyricsLoader.load(for: track, rootURL: root)
        guard case .unreadable(let reason) = doc else {
            Issue.record("应返回 unreadable，实际：\(doc)")
            return
        }
        #expect(reason.contains("找不到"))
    }

    // MARK: - 辅助

    private func makeTrack(relativePath: String, hasLRC: Bool) -> Track {
        Track(
            relativePath: relativePath,
            fileName: (relativePath as NSString).lastPathComponent,
            format: .flac,
            title: nil,
            artist: nil,
            album: nil,
            year: nil,
            trackNumber: nil,
            genre: nil,
            duration: nil,
            fileSize: 0,
            modifiedAt: 0,
            hasEmbeddedCover: false,
            parseIssue: nil,
            hasLRC: hasLRC,
            folderHasImage: false
        )
    }
}
