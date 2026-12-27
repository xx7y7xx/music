import Testing
import Foundation
@testable import PlayerCore

@Suite("歌词解析与文本解码")
struct LrcAndTextTests {

    @Test func parsesTimesMultiTimestampMetadataAndSorts() {
        let text = """
        [ti:示例]
        [ar:某人]
        [00:10.50]第二句
        [00:01.00][00:03.000]第一句
        [01:02]无小数
        [00:05.00]
        纯文本无标签
        """
        let lines = LrcParser.parse(text)
        #expect(lines.map(\.time) == [1.0, 3.0, 10.5, 62.0])
        #expect(lines.map(\.text) == ["第一句", "第一句", "第二句", "无小数"])
    }

    @Test func decodesGBKAndUTF8BOMData() {
        let gbk = "[00:01.00]简单爱".data(using: TextDecoding.gb18030)!
        #expect(LrcParser.parse(data: gbk) == [LyricLine(time: 1.0, text: "简单爱")])

        var bom = Data([0xEF, 0xBB, 0xBF])
        bom.append(Data("[00:02.00]你好".utf8))
        #expect(LrcParser.parse(data: bom) == [LyricLine(time: 2.0, text: "你好")])
    }

    @Test func decodesUTF16WithBOM() {
        var data = Data([0xFF, 0xFE])
        data.append("[00:03.50]十六位".data(using: .utf16LittleEndian)!)
        let lines = LrcParser.parse(data: data)
        #expect(lines == [LyricLine(time: 3.5, text: "十六位")])
    }

    @Test func normalizerRules() {
        #expect(TagNormalizer.text("  晴天 ") == "晴天")
        #expect(TagNormalizer.text("None") == nil)
        #expect(TagNormalizer.text(" none ") == nil)
        #expect(TagNormalizer.text("   ") == nil)
        #expect(TagNormalizer.text(nil) == nil)
        #expect(TagNormalizer.year("2001-09-14") == 2001)
        #expect(TagNormalizer.year("2003") == 2003)
        #expect(TagNormalizer.year("None") == nil)
        #expect(TagNormalizer.year("unknown") == nil)
        #expect(TagNormalizer.trackNumber("03/12") == 3)
        #expect(TagNormalizer.trackNumber(" 7 ") == 7)
        #expect(TagNormalizer.trackNumber("x") == nil)
    }
}
