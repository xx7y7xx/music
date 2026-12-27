import Testing
import Foundation
import AppKit
@testable import PlayerCore

@Suite("封面的抽取、解析与缓存")
struct CoverTests {

    // MARK: 内嵌封面抽取

    @Test func flacExtractsEmbeddedPicture() throws {
        let png = Fixture.solidImageData(red: 1, green: 0, blue: 0, type: .png)
        let data = Fixture.flacData(tags: [("TITLE", "带封面")], embeddedCoverImage: png)
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("cover.flac")
        try Fixture.write(data, to: url)

        #expect(EmbeddedCoverReader.read(url: url, format: .flac) == png)
        #expect(AudioMetadataReader.read(url: url, format: .flac).hasEmbeddedCover)
    }

    @Test func flacPrefersFrontCoverOverOtherPictures() throws {
        let back = Fixture.solidImageData(red: 0, green: 0, blue: 1, type: .jpeg)
        let front = Fixture.solidImageData(red: 1, green: 0, blue: 0, type: .jpeg)
        let data = Fixture.flacData(tags: [("TITLE", "两张图")], extraPictures: [(type: 4, data: back), (type: 3, data: front)])
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("two.flac")
        try Fixture.write(data, to: url)

        #expect(EmbeddedCoverReader.read(url: url, format: .flac) == front)
    }

    @Test func flacFallsBackToFirstPictureWhenNoFrontCover() throws {
        let back = Fixture.solidImageData(red: 0, green: 1, blue: 0, type: .jpeg)
        let data = Fixture.flacData(tags: [("TITLE", "只有背面")], extraPictures: [(type: 4, data: back)])
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("back.flac")
        try Fixture.write(data, to: url)

        #expect(EmbeddedCoverReader.read(url: url, format: .flac) == back)
    }

    @Test func flacWithID3PrefixFallsBackToID3APIC() throws {
        let jpg = Fixture.solidImageData(red: 1, green: 0, blue: 0, type: .jpeg)
        let tag = Fixture.id3Tag(version: 3, frames: [
            ("TIT2", Fixture.textFrame("前缀", encoding: 3)),
            ("APIC", Fixture.apicFrame(imageData: jpg, pictureType: 3))
        ])
        let data = tag + Fixture.flacData(tags: [("TITLE", "前缀")])
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("prefixed.flac")
        try Fixture.write(data, to: url)

        #expect(EmbeddedCoverReader.read(url: url, format: .flac) == jpg)
    }

    @Test func id3ExtractsAPICFrame() throws {
        let jpg = Fixture.solidImageData(red: 0, green: 0, blue: 1, type: .jpeg)
        let tag = Fixture.id3Tag(version: 3, frames: [
            ("TIT2", Fixture.textFrame("封面", encoding: 3)),
            ("APIC", Fixture.apicFrame(imageData: jpg, pictureType: 3, mime: "image/jpeg", description: "front"))
        ])
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("song.mp3")
        try Fixture.write(tag + Data([0xFF, 0xFB, 0x90, 0x00]), to: url)

        #expect(EmbeddedCoverReader.read(url: url, format: .mp3) == jpg)
    }

    @Test func id3PrefersFrontCoverAndHandlesUTF16Description() throws {
        let other = Fixture.solidImageData(red: 0, green: 1, blue: 0, type: .jpeg)
        let front = Fixture.solidImageData(red: 1, green: 0, blue: 0, type: .jpeg)
        let tag = Fixture.id3Tag(version: 3, frames: [
            ("APIC", Fixture.apicFrame(imageData: other, pictureType: 4, description: "back")),
            ("APIC", Fixture.apicFrame(imageData: front, pictureType: 3, description: "封面", encoding: 1))
        ])
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("two.mp3")
        try Fixture.write(tag, to: url)

        #expect(EmbeddedCoverReader.read(url: url, format: .mp3) == front)
    }

    @Test func id3v24APICIsExtracted() throws {
        let jpg = Fixture.solidImageData(red: 1, green: 1, blue: 0, type: .jpeg)
        let tag = Fixture.id3Tag(version: 4, frames: [
            ("APIC", Fixture.apicFrame(imageData: jpg, pictureType: 3, description: "x", encoding: 3))
        ])
        let dir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(dir) }
        let url = dir.appendingPathComponent("v24.mp3")
        try Fixture.write(tag, to: url)

        #expect(EmbeddedCoverReader.read(url: url, format: .mp3) == jpg)
    }

    // MARK: 取色与缩放

    @Test func averageColorOfSolidRedImageIsRed() throws {
        let png = Fixture.solidImageData(red: 1, green: 0, blue: 0, type: .png, side: 16)
        let image = try #require(NSImage(data: png))
        let color = try #require(CoverResolver.averageColor(of: image))
        let srgb = try #require(color.usingColorSpace(.sRGB))
        #expect(srgb.redComponent > 0.9)
        #expect(srgb.greenComponent < 0.1)
        #expect(srgb.blueComponent < 0.1)
    }

    @Test func downscaleCapsLongestSide() throws {
        let png = Fixture.solidImageData(red: 0.2, green: 0.4, blue: 0.8, type: .png, side: 1200)
        let image = try #require(NSImage(data: png))
        let scaled = CoverResolver.downscaled(image, maxDimension: 900)
        let cg = try #require(scaled.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(cg.width == 900)
        #expect(cg.height == 900)
    }

    // MARK: CoverResolver 顺序与磁盘缓存

    @Test func resolverPrefersFolderImageThenEmbeddedAndCachesEmbeddedToDisk() throws {
        let library = try Fixture.makeTempDirectory()
        defer { Fixture.delete(library) }
        let cacheDir = try Fixture.makeTempDirectory()
        defer { Fixture.delete(cacheDir) }

        // 专辑一：目录有 red jpg + 曲目内嵌 blue → 应优先用目录图（红）
        let redJpg = Fixture.solidImageData(red: 1, green: 0, blue: 0, type: .jpeg)
        let blueJpg = Fixture.solidImageData(red: 0, green: 0, blue: 1, type: .jpeg)
        let album1 = library.appendingPathComponent("Album 1", isDirectory: true)
        try Fixture.write(Fixture.flacData(tags: [("TITLE", "曲一")], embeddedCoverImage: blueJpg), to: album1.appendingPathComponent("a.flac"))
        try Fixture.write(redJpg, to: album1.appendingPathComponent("cover.jpg"))

        // 专辑二：目录没有 jpg，曲目内嵌 blue → 用内嵌并写磁盘缓存
        let album2 = library.appendingPathComponent("Album 2", isDirectory: true)
        try Fixture.write(Fixture.flacData(tags: [("TITLE", "曲二")], embeddedCoverImage: blueJpg), to: album2.appendingPathComponent("b.flac"))

        let index = try LibraryScanner(rootURL: library).scan()
        let resolver = CoverResolver(rootURL: library, cacheDirectory: cacheDir)
        let track1 = try #require(index.tracks.first { $0.fileName == "a.flac" })
        let track2 = try #require(index.tracks.first { $0.fileName == "b.flac" })

        #expect(resolver.coverImage(for: track1) != nil)
        let color1 = try #require(resolver.dominantColor(for: track1)?.usingColorSpace(.sRGB))
        #expect(color1.redComponent > 0.8)
        #expect(color1.blueComponent < 0.2) // 目录图（红）优先于内嵌（蓝）

        #expect(resolver.coverImage(for: track2) != nil)
        let color2 = try #require(resolver.dominantColor(for: track2)?.usingColorSpace(.sRGB))
        #expect(color2.blueComponent > 0.8)
        #expect(color2.redComponent < 0.2)

        // 内嵌封面写出了磁盘缓存（.jpg）
        let cacheFile = resolver.cacheFileURL(for: track2)
        #expect(FileManager.default.fileExists(atPath: cacheFile.path))
        #expect(cacheFile.pathExtension == "jpg")

        // 目录卡片：Album 2 没有 jpg，回退到第一首曲目的内嵌封面
        let album2Node = try #require(index.root.children.first { $0.name == "Album 2" })
        #expect(resolver.coverImage(for: album2Node) != nil)

        // 无封面目录（空目录/纯音频无内嵌）返回 nil
        let album3 = library.appendingPathComponent("Album 3", isDirectory: true)
        try Fixture.write(Fixture.flacData(tags: [("TITLE", "曲三")]), to: album3.appendingPathComponent("c.flac"))
        let index3 = try LibraryScanner(rootURL: library).scan()
        let resolver3 = CoverResolver(rootURL: library, cacheDirectory: cacheDir)
        let track3 = try #require(index3.tracks.first { $0.fileName == "c.flac" })
        #expect(resolver3.coverImage(for: track3) == nil)
        #expect(resolver3.dominantColor(for: track3) == nil)
    }
}
