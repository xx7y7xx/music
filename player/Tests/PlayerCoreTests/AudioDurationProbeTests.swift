import Testing
import Foundation
@testable import PlayerCore

@Suite("音频时长探测（M7：MP3 扫描阶段补时长）")
struct AudioDurationProbeTests {

    @Test func garbageFileReturnsNil() throws {
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("fake.mp3")
        try Fixture.write(Data("not an mp3".utf8), to: url)
        #expect(AudioDurationProbe.estimatedDuration(url: url) == nil)
    }

    @Test func missingFileReturnsNil() {
        let url = URL(fileURLWithPath: "/tmp/does-not-exist-mp7-\(UUID().uuidString).mp3")
        #expect(AudioDurationProbe.estimatedDuration(url: url) == nil)
    }

    @Test func mp3WithOnlyId3TagStillParsesTagsAndLeavesDurationNil() throws {
        // 只有标签没有音频帧：标签照常解析，duration 为 nil（不崩、不误判为 issue）。
        let data = Fixture.id3Tag(version: 3, frames: [("TIT2", Fixture.textFrame("只有标签", encoding: 3))]) + Data([0x00, 0x00])
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("tag-only.mp3")
        try Fixture.write(data, to: url)
        let meta = AudioMetadataReader.read(url: url, format: .mp3)
        #expect(meta.title == "只有标签")
        #expect(meta.duration == nil)
        #expect(meta.issue == nil)
    }
}
