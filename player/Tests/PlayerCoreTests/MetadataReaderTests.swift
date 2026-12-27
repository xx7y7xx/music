import Testing
import Foundation
@testable import PlayerCore

@Suite("FLAC / ID3 元数据解析")
struct MetadataReaderTests {

    // MARK: FLAC

    @Test func flacReadsAllFieldsDurationAndCover() throws {
        let data = Fixture.flacData(
            sampleRate: 44100,
            totalSamples: 44100 * 200,
            tags: [
                ("TITLE", "简单爱"), ("ARTIST", "周杰伦"), ("ALBUM", "范特西"),
                ("DATE", "2001-09-14"), ("TRACKNUMBER", "2/10"), ("GENRE", "流行")
            ],
            picture: true
        )
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("song.flac")
        try Fixture.write(data, to: url)

        let meta = AudioMetadataReader.read(url: url, format: .flac)
        #expect(meta.issue == nil)
        #expect(meta.title == "简单爱")
        #expect(meta.artist == "周杰伦")
        #expect(meta.album == "范特西")
        #expect(meta.year == 2001)
        #expect(meta.trackNumber == 2)
        #expect(meta.genre == "流行")
        #expect(meta.hasEmbeddedCover)
        #expect(abs((meta.duration ?? -1) - 200.0) < 0.01)
    }

    @Test func flacNormalizesBlankAndNoneToMissing() throws {
        let data = Fixture.flacData(tags: [
            ("TITLE", "   "), ("ARTIST", "None"), ("ALBUM", " none "),
            ("DATE", ""), ("GENRE", "None"), ("TRACKNUMBER", "  ")
        ])
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("song.flac")
        try Fixture.write(data, to: url)

        let meta = AudioMetadataReader.read(url: url, format: .flac)
        #expect(meta.issue == nil)
        #expect(meta.title == nil)
        #expect(meta.artist == nil)
        #expect(meta.album == nil)
        #expect(meta.year == nil)
        #expect(meta.genre == nil)
        #expect(meta.trackNumber == nil)
        #expect(!meta.hasEmbeddedCover)
    }

    @Test func flacRejectsBadMagic() throws {
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("fake.flac")
        try Fixture.write(Data("not a flac file".utf8), to: url)

        let meta = AudioMetadataReader.read(url: url, format: .flac)
        #expect(meta.issue == "不是有效的 FLAC 文件（缺少 fLaC 标记）")
        #expect(meta.title == nil)
    }

    @Test func flacReportsTruncatedHeader() throws {
        let full = Fixture.flacData(tags: [("TITLE", "x")], picture: true)
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("cut.flac")
        try Fixture.write(full.dropLast(6), to: url)

        let meta = AudioMetadataReader.read(url: url, format: .flac)
        #expect(meta.issue == "FLAC 元数据被截断")
        // 截断前已经读到的标签仍然保留
        #expect(meta.title == "x")
    }

    @Test func flacReportsVorbisCommentLengthOverflow() throws {
        let data = Fixture.flacData(tags: [("TITLE", "x")], corruptFirstItemLength: true)
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("bad-comment.flac")
        try Fixture.write(data, to: url)

        let meta = AudioMetadataReader.read(url: url, format: .flac)
        #expect(meta.issue == "Vorbis Comment 块长度越界")
        #expect(meta.title == nil)
    }

    // MARK: ID3v2

    @Test func id3v23ReadsUTF16FramesAndAPIC() throws {
        let tag = Fixture.id3Tag(version: 3, frames: [
            ("TIT2", Fixture.textFrame("晴天", encoding: 1)),
            ("TPE1", Fixture.textFrame("周杰伦", encoding: 1)),
            ("TALB", Fixture.textFrame("叶惠美", encoding: 1)),
            ("TYER", Fixture.textFrame("2003", encoding: 0)),
            ("TRCK", Fixture.textFrame("3/11", encoding: 0)),
            ("TCON", Fixture.textFrame("流行", encoding: 1)),
            ("APIC", Data([0x00, 0x00, 0x03, 0x66, 0x72, 0x6F, 0x6E, 0x74, 0x00, 0x00, 0xFF, 0xD8]))
        ])
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("song.mp3")
        try Fixture.write(tag + Data([0xFF, 0xFB, 0x90, 0x00]), to: url)

        let meta = AudioMetadataReader.read(url: url, format: .mp3)
        #expect(meta.issue == nil)
        #expect(meta.title == "晴天")
        #expect(meta.artist == "周杰伦")
        #expect(meta.album == "叶惠美")
        #expect(meta.year == 2003)
        #expect(meta.trackNumber == 3)
        #expect(meta.genre == "流行")
        #expect(meta.hasEmbeddedCover)
    }

    @Test func id3v24ReadsUTF8AndTDRC() throws {
        let tag = Fixture.id3Tag(version: 4, frames: [
            ("TIT2", Fixture.textFrame("Mojito", encoding: 3)),
            ("TDRC", Fixture.textFrame("2020-06-12", encoding: 3)),
            ("TRCK", Fixture.textFrame("1/1", encoding: 3))
        ])
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("mojito.mp3")
        try Fixture.write(tag + Data([0xFF, 0xFB, 0x90, 0x00]), to: url)

        let meta = AudioMetadataReader.read(url: url, format: .mp3)
        #expect(meta.issue == nil)
        #expect(meta.title == "Mojito")
        #expect(meta.year == 2020)
        #expect(meta.trackNumber == 1)
        #expect(!meta.hasEmbeddedCover)
    }

    @Test func id3EncodingZeroFallsBackToGBK() throws {
        let tag = Fixture.id3Tag(version: 3, frames: [
            ("TIT2", Fixture.gbkFrame("青花瓷"))
        ])
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("gbk.mp3")
        try Fixture.write(tag, to: url)

        let meta = AudioMetadataReader.read(url: url, format: .mp3)
        #expect(meta.issue == nil)
        #expect(meta.title == "青花瓷")
    }

    @Test func id3v22IsUnsupportedIssue() throws {
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("old.mp3")
        try Fixture.write(Data([0x49, 0x44, 0x33, 0x02, 0x00, 0x00, 0x00, 0x00, 0x00, 0x0A]), to: url)

        let meta = AudioMetadataReader.read(url: url, format: .mp3)
        #expect(meta.issue == "ID3v2.2 标签版本不支持")
        #expect(meta.title == nil)
    }

    @Test func mp3WithoutID3IsNotAnIssue() throws {
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("plain.mp3")
        try Fixture.write(Data([0xFF, 0xFB, 0x90, 0x00, 0x00, 0x00]), to: url)

        let meta = AudioMetadataReader.read(url: url, format: .mp3)
        #expect(meta.issue == nil)
        #expect(meta.title == nil)
        #expect(!meta.hasEmbeddedCover)
    }

    @Test func id3InvalidSizeByteIsIssue() throws {
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("bad-size.mp3")
        try Fixture.write(Data([0x49, 0x44, 0x33, 0x03, 0x00, 0x00, 0x80, 0x00, 0x00, 0x00]), to: url)

        let meta = AudioMetadataReader.read(url: url, format: .mp3)
        #expect(meta.issue == "ID3 标签长度非法")
    }

    @Test func id3FrameLengthOutOfRangeIsIssue() throws {
        var body = Data()
        body.append(contentsOf: Array("TIT2".utf8))
        Fixture.appendBE32(&body, 500) // 声明 500 字节，实际只有 4 字节
        body.append(0)
        body.append(0)
        body.append(contentsOf: [0x03, 0x41, 0x42, 0x43])
        var tag = Data([0x49, 0x44, 0x33, 0x03, 0x00, 0x00])
        Fixture.appendSyncSafe32(&tag, UInt32(body.count))
        tag.append(body)

        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("bad-frame.mp3")
        try Fixture.write(tag, to: url)

        let meta = AudioMetadataReader.read(url: url, format: .mp3)
        #expect(meta.issue == "ID3 帧长度越界（TIT2）")
        #expect(meta.title == nil)
    }

    @Test func id3TruncatedTagIsIssue() throws {
        let tag = Fixture.id3Tag(version: 3, frames: [
            ("TIT2", Fixture.textFrame("标题", encoding: 1)),
            ("TPE1", Fixture.textFrame("歌手", encoding: 1))
        ])
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("truncated.mp3")
        try Fixture.write(tag.dropLast(4), to: url)

        let meta = AudioMetadataReader.read(url: url, format: .mp3)
        #expect(meta.issue != nil)
        #expect(meta.issue?.contains("截断") == true)
    }

    // MARK: 带 ID3v2 前缀的 FLAC（真实曲库里存在）

    @Test func flacWithLeadingID3PrefixSkipsItAndMergesTags() throws {
        let id3 = Fixture.id3Tag(version: 3, frames: [
            ("TIT2", Fixture.textFrame("ID3 标题", encoding: 3)),
            ("TPE1", Fixture.textFrame("ID3 歌手", encoding: 3)),
            ("APIC", Data([0x00, 0x00, 0x03, 0x00, 0x00]))
        ])
        let flac = Fixture.flacData(tags: [("TITLE", "FLAC 标题")], picture: false)
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("prefixed.flac")
        try Fixture.write(id3 + flac, to: url)

        let meta = AudioMetadataReader.read(url: url, format: .flac)
        #expect(meta.issue == nil)
        // FLAC 自己的标签优先，缺的字段由开头的 ID3 补齐
        #expect(meta.title == "FLAC 标题")
        #expect(meta.artist == "ID3 歌手")
        #expect(meta.hasEmbeddedCover)
        #expect(abs((meta.duration ?? -1) - 200.0) < 0.01)
    }

    @Test func flacWithLeadingID3AndInvalidPrefixLengthIsIssue() throws {
        var data = Data([0x49, 0x44, 0x33, 0x03, 0x00, 0x00, 0x80, 0x00, 0x00, 0x00])
        data.append(Fixture.flacData(tags: []))
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("bad-prefix.flac")
        try Fixture.write(data, to: url)

        let meta = AudioMetadataReader.read(url: url, format: .flac)
        #expect(meta.issue == "开头的 ID3 标签长度非法")
    }
}
