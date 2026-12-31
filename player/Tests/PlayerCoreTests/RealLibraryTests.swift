import Testing
import Foundation
@testable import PlayerCore

/// 可选的实盘集成检查：只有设置环境变量 `MUSIC_TEST_LIBRARY=/Volumes/NO\ NAME` 才会真正扫描；
/// 默认直接返回，不影响常规 `npm run app:test`。只读，不写曲库。
@Suite("真实曲库抽检（需设置 MUSIC_TEST_LIBRARY）")
struct RealLibraryTests {

    @Test func scanRealLibraryIfRequested() throws {
        guard let path = ProcessInfo.processInfo.environment["MUSIC_TEST_LIBRARY"], !path.isEmpty else { return }
        let scanner = LibraryScanner(rootURL: URL(fileURLWithPath: path))
        let index = try scanner.scan()
        let stats = index.stats
        let flac = index.tracks.filter { $0.format == .flac }.count
        let mp3 = index.tracks.filter { $0.format == .mp3 }.count
        let missingLyrics = index.tracks.filter { !$0.hasLRC }.count
        let parseIssues = index.parseIssueTracks
        print("[real-library] total=\(stats.totalAudioFiles) flac=\(flac) mp3=\(mp3) elapsed=\(String(format: "%.2f", stats.elapsedSeconds))s problems=\(index.problemTracks.count) parseIssues=\(parseIssues.count) missingLyrics=\(missingLyrics)")
        for t in parseIssues.prefix(10) {
            print("[real-library] issue: \(t.relativePath) → \(t.parseIssue ?? "")")
        }

        #expect(stats.totalAudioFiles > 0)
        #expect(index.tracks.allSatisfy { !$0.fileName.hasPrefix("._") })
        #expect(index.tracks.allSatisfy { !$0.relativePath.contains(".Trashes") })

        let snapshot = IndexSnapshot(
            schemaVersion: IndexCacheStore.schemaVersion,
            rootPath: index.rootPath,
            generatedAt: index.generatedAt,
            tracks: index.tracks
        )
        let second = try scanner.scan(previous: snapshot)
        print("[real-library] second pass: cacheHits=\(second.stats.cacheHits) headerReads=\(second.stats.headerReads) elapsed=\(String(format: "%.2f", second.stats.elapsedSeconds))s")
        #expect(second.stats.cacheHits == index.tracks.count)
        #expect(second.stats.headerReads == 0)
    }

    /// 只打开不播放（volume=0、不调 play()），验证 AVAudioPlayer 能打开真实样本：
    /// 普通 FLAC、带 ID3 前缀的 FLAC、MP3。
    @Test func avFoundationOpensRealSamples() throws {
        guard let path = ProcessInfo.processInfo.environment["MUSIC_TEST_LIBRARY"], !path.isEmpty else { return }
        let root = URL(fileURLWithPath: path)
        let index = try LibraryScanner(rootURL: root).scan()
        var relPaths: [String] = []
        if let plain = index.tracks.first(where: { $0.relativePath == "新建文件夹/9-One More Light.flac" }) {
            relPaths.append(plain.relativePath)
        }
        if let prefixed = index.tracks.first(where: { $0.relativePath.hasSuffix("LINKIN PARK - From the Inside.flac") }) {
            relPaths.append(prefixed.relativePath)
        }
        if let mp3 = index.tracks.first(where: { $0.format == .mp3 }) {
            relPaths.append(mp3.relativePath)
        }
        #expect(relPaths.count == 3)

        let engine = PlayerEngine()
        engine.volume = 0
        defer { engine.stop() }
        for rel in relPaths {
            let url = root.appendingPathComponent(rel)
            do {
                try engine.load(url: url)
                print("[real-library] engine loaded \(rel) duration=\(String(format: "%.2f", engine.duration))")
                #expect(engine.duration > 0)
            } catch {
                Issue.record("AVAudioPlayer 打不开 \(rel): \(error.localizedDescription)")
            }
        }
    }

    /// 实盘封面抽检：目录 jpg（范特西）、内嵌 FLAC 封面（One More Light）、一个内嵌 MP3 封面；只读，缓存放临时目录。
    @Test func resolverLoadsRealCovers() throws {
        guard let path = ProcessInfo.processInfo.environment["MUSIC_TEST_LIBRARY"], !path.isEmpty else { return }
        let root = URL(fileURLWithPath: path)
        let index = try LibraryScanner(rootURL: root).scan()
        let cache = try Fixture.makeTempDirectory()
        defer { Fixture.delete(cache) }
        let resolver = CoverResolver(rootURL: root, cacheDirectory: cache)

        var picks: [Track] = []
        if let folderJpg = index.tracks.first(where: { $0.relativePath == "周杰伦/2001.09.14发行-范特西/周杰伦-简单爱.flac" }) { picks.append(folderJpg) }
        if let flacCover = index.tracks.first(where: { $0.relativePath == "新建文件夹/9-One More Light.flac" }) { picks.append(flacCover) }
        if let mp3Cover = index.tracks.first(where: { $0.format == .mp3 && $0.hasEmbeddedCover && $0.folderHasImage == false }) { picks.append(mp3Cover) }
        #expect(picks.count >= 2)

        for track in picks {
            let image = resolver.coverImage(for: track)
            let color = resolver.dominantColor(for: track)
            print("[real-library] cover \(track.relativePath): image=\(image != nil ? "\(Int(image!.size.width))x\(Int(image!.size.height))" : "nil") color=\(color != nil)")
            #expect(image != nil, "封面解析失败: \(track.relativePath)")
            #expect(color != nil)
        }
    }

    /// 实盘歌词抽检：《范特西》GBK 歌词与 Cooper PlayList 的 UTF-8 歌词都能解成中文并解析出时间轴。
    @Test func loadsRealLyrics() throws {
        guard let path = ProcessInfo.processInfo.environment["MUSIC_TEST_LIBRARY"], !path.isEmpty else { return }
        let root = URL(fileURLWithPath: path)
        let index = try LibraryScanner(rootURL: root).scan()

        let jayPath = "周杰伦/2001.09.14发行-范特西/周杰伦-简单爱.flac"
        guard let jay = index.tracks.first(where: { $0.relativePath == jayPath }) else {
            Issue.record("未找到 \(jayPath)")
            return
        }
        #expect(jay.hasLRC)
        let jayDoc = LyricsLoader.load(for: jay, rootURL: root)
        guard case .timed(let jayLines) = jayDoc else {
            Issue.record("简单爱歌词应解析为时间轴，实际：\(jayDoc)")
            return
        }
        #expect(jayLines.count > 10)
        let jayText = jayLines.map(\.text).joined(separator: "\n")
        #expect(!jayText.contains("\u{FFFD}"))
        #expect(jayText.contains("简单"))
        print("[real-library] lyrics jay lines=\(jayLines.count) first=\(jayLines.first?.text ?? "")")

        let cooperPath = "Cooper PlayList/Owl City - Fireflies.mp3"
        guard let cooper = index.tracks.first(where: { $0.relativePath == cooperPath }) else {
            Issue.record("未找到 \(cooperPath)")
            return
        }
        #expect(cooper.hasLRC)
        let doc = LyricsLoader.load(for: cooper, rootURL: root)
        guard case .timed(let lines) = doc, !lines.isEmpty else {
            Issue.record("Fireflies 歌词应解析为非空时间轴，实际：\(doc)")
            return
        }
        #expect(!lines.map(\.text).joined().contains("\u{FFFD}"))
        print("[real-library] lyrics cooper lines=\(lines.count) first=\(lines.first?.text ?? "")")
    }

    /// 实盘 MP3 时长：扫描阶段（AudioToolbox 探测）就能拿到时长，不再依赖播放后才补。
    @Test func mp3DurationsAreFilledDuringScan() throws {
        guard let path = ProcessInfo.processInfo.environment["MUSIC_TEST_LIBRARY"], !path.isEmpty else { return }
        let index = try LibraryScanner(rootURL: URL(fileURLWithPath: path)).scan()
        let mp3 = index.tracks.filter { $0.format == .mp3 }
        let missing = mp3.filter { ($0.duration ?? 0) <= 0 }
        print("[real-library] mp3=\(mp3.count) withDuration=\(mp3.count - missing.count) missing=\(missing.count)")
        #expect(mp3.count > 0)
        #expect(missing.isEmpty)

        let fireflies = index.tracks.first { $0.relativePath == "Cooper PlayList/Owl City - Fireflies.mp3" }
        #expect(fireflies != nil)
        if let fireflies {
            #expect(abs((fireflies.duration ?? 0) - 229.49) < 1.0)
        }
        let tryEverything = index.tracks.first { $0.relativePath == "Cooper PlayList/Shakira - Try Everything.mp3" }
        #expect(tryEverything != nil)
        if let tryEverything {
            #expect(abs((tryEverything.duration ?? 0) - 196.75) < 1.0)
        }
    }

    /// 实盘资料库目录（专辑 / 艺术家 / 歌曲）：只读派生，检查不丢曲目、无空标题、id 不重复、多碟合并。
    @Test func libraryCatalogSummary() throws {
        guard let path = ProcessInfo.processInfo.environment["MUSIC_TEST_LIBRARY"], !path.isEmpty else { return }
        let index = try LibraryScanner(rootURL: URL(fileURLWithPath: path)).scan()
        let catalog = LibraryCatalog(tracks: index.tracks)

        print("[real-library] catalog albums=\(catalog.albums.count) artists=\(catalog.artists.count) songs=\(catalog.songs.count)")
        #expect(catalog.songs.count == index.tracks.count)
        #expect(Set(catalog.albums.map(\.id)).count == catalog.albums.count)
        #expect(Set(catalog.artists.map(\.id)).count == catalog.artists.count)
        #expect(!catalog.albums.contains { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        #expect(!catalog.artists.contains { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })

        // 多碟专辑合并成一张
        let moment = catalog.albums.first { $0.imageDirectory == "孙燕姿/2003 - The Moment" }
        #expect(moment != nil)
        if let moment {
            #expect(moment.tracks.count > 0)
            #expect(moment.tracks.allSatisfy { $0.relativePath.contains("孙燕姿/2003 - The Moment/") })
        }

        for artist in catalog.artists {
            print("[real-library] artist: \(artist.name) albums=\(artist.albums.count) tracks=\(artist.trackCount)")
        }
        for album in catalog.albums.prefix(12) {
            print("[real-library] album: \(album.artist) / \(album.title) year=\(album.year.map(String.init) ?? "-") tracks=\(album.trackCount) cover=\(album.coverTrack != nil)")
        }
    }
}
