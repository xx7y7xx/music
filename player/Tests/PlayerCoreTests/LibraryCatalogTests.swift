import Testing
import Foundation
@testable import PlayerCore

@Suite("资料库目录（专辑 / 艺术家 / 歌曲）")
struct LibraryCatalogTests {

    private func track(
        _ path: String,
        title: String = "T",
        artist: String? = nil,
        album: String? = nil,
        year: Int? = nil,
        trackNumber: Int? = nil,
        duration: Double = 200,
        genre: String? = "流行",
        embeddedCover: Bool = false,
        hasLRC: Bool = true,
        folderHasImage: Bool = false
    ) -> Track {
        Track(
            relativePath: path,
            fileName: (path as NSString).lastPathComponent,
            format: .flac,
            title: title,
            artist: artist,
            album: album,
            year: year,
            trackNumber: trackNumber,
            genre: genre,
            duration: duration,
            fileSize: 1000,
            modifiedAt: 1,
            hasEmbeddedCover: embeddedCover,
            parseIssue: nil,
            hasLRC: hasLRC,
            folderHasImage: folderHasImage
        )
    }

    // MARK: 专辑分组

    @Test func organizedDirectoryBecomesSingleAlbum() {
        let tracks = [
            track("周杰伦/2001 - 范特西/02 - 简单爱.flac", title: "简单爱", artist: "周杰伦", album: "范特西", year: 2001, trackNumber: 2, embeddedCover: true, folderHasImage: true),
            track("周杰伦/2001 - 范特西/01 - 爱在西元前.flac", title: "爱在西元前", artist: "周杰伦", album: "范特西", year: 2001, trackNumber: 1, folderHasImage: true),
            track("周杰伦/2001 - 范特西/03 - 双截棍.flac", title: "双截棍", artist: "周杰伦", album: "范特西", year: 2001, trackNumber: 3, folderHasImage: true),
        ]
        let catalog = LibraryCatalog(tracks: tracks)

        #expect(catalog.albums.count == 1)
        let album = catalog.albums[0]
        #expect(album.id == "dir:周杰伦/2001 - 范特西")
        #expect(album.title == "范特西")
        #expect(album.artist == "周杰伦")
        #expect(album.year == 2001)
        // 全部有 trackNumber 且不重复 → 按曲序排
        #expect(album.tracks.map(\.title) == ["爱在西元前", "简单爱", "双截棍"])
        #expect(album.trackCount == 3)
        #expect(album.totalDuration == 600)
        #expect(album.imageDirectory == "周杰伦/2001 - 范特西")
        #expect(album.coverTrack?.title == "简单爱")
        #expect(!album.hasProblem)
    }

    @Test func directoryWithOnlyOneAlbumTagAllowsSomeMissingTag() {
        let tracks = [
            track("A/2001 - X/01.flac", artist: "歌手甲", album: "X专辑"),
            track("A/2001 - X/02.flac", artist: "歌手甲", album: nil),
        ]
        let catalog = LibraryCatalog(tracks: tracks)
        #expect(catalog.albums.count == 1)
        #expect(catalog.albums[0].title == "X专辑")
    }

    @Test func albumTitleFallsBackToCleanedDirectoryName() {
        let tracks = [
            track("孙燕姿/2000.11.13发行-Jay/01.flac", artist: nil, album: nil),
        ]
        let catalog = LibraryCatalog(tracks: tracks)
        #expect(catalog.albums.count == 1)
        #expect(catalog.albums[0].title == "Jay")
        // 缺 artist 标签 → 回退一级目录名
        #expect(catalog.albums[0].artist == "孙燕姿")
        #expect(catalog.artists.map(\.name) == ["孙燕姿"])
    }

    @Test func discSubdirectoriesMergeIntoOneAlbumAndKeepFolderOrder() {
        // 扫描顺序：目录自然序（CD1 → CD2）+ 文件名自然序
        let tracks = [
            track("孙燕姿/2003 - The Moment/CD1/01 - 一.flac", title: "一", artist: "孙燕姿", album: "The Moment", year: 2003, trackNumber: 1),
            track("孙燕姿/2003 - The Moment/CD1/02 - 二.flac", title: "二", artist: "孙燕姿", album: "The Moment", year: 2003, trackNumber: 2),
            track("孙燕姿/2003 - The Moment/CD2/01 - 三.flac", title: "三", artist: "孙燕姿", album: "The Moment", year: 2003, trackNumber: 1, embeddedCover: true),
        ]
        let catalog = LibraryCatalog(tracks: tracks)
        #expect(catalog.albums.count == 1)
        let album = catalog.albums[0]
        #expect(album.id == "dir:孙燕姿/2003 - The Moment")
        #expect(album.imageDirectory == "孙燕姿/2003 - The Moment")
        // 两碟曲序都从 1 起：不按曲序硬排，保持扫描顺序（CD1 → CD2）
        #expect(album.tracks.map(\.title) == ["一", "二", "三"])
        #expect(album.coverTrack?.title == "三")
    }

    @Test func discDirectoryNameDetection() {
        #expect(LibraryCatalog.isDiscDirectoryName("CD1"))
        #expect(LibraryCatalog.isDiscDirectoryName("CD 2"))
        #expect(LibraryCatalog.isDiscDirectoryName("cd03"))
        #expect(LibraryCatalog.isDiscDirectoryName("Disc 1"))
        #expect(LibraryCatalog.isDiscDirectoryName("Disk 2"))
        #expect(!LibraryCatalog.isDiscDirectoryName("CD"))
        #expect(!LibraryCatalog.isDiscDirectoryName("CD1 Deluxe"))
        #expect(!LibraryCatalog.isDiscDirectoryName("Discovery"))
        #expect(!LibraryCatalog.isDiscDirectoryName("2001 - Discovery"))
    }

    @Test func looseDirectorySplitsByAlbumTag() {
        let tracks = [
            track("动力火车/01.flac", title: "忠1", artist: "动力火车", album: "忠孝东路", year: 2001, trackNumber: 1),
            track("动力火车/02.flac", title: "别1", artist: "迪克牛仔", album: "别港", year: 2002, trackNumber: 2),
            track("动力火车/03.flac", title: "忠2", artist: "动力火车", album: "忠孝东路", year: 2001, trackNumber: 3),
            track("动力火车/04.flac", title: "无专辑", artist: "动力火车", album: nil, year: nil),
        ]
        let catalog = LibraryCatalog(tracks: tracks)
        #expect(catalog.albums.count == 3)
        let byID = Dictionary(uniqueKeysWithValues: catalog.albums.map { ($0.id, $0) })

        #expect(byID["dir:动力火车#忠孝东路"]?.title == "忠孝东路")
        #expect(byID["dir:动力火车#忠孝东路"]?.tracks.map(\.title) == ["忠1", "忠2"])
        #expect(byID["dir:动力火车#别港"]?.title == "别港")
        #expect(byID["dir:动力火车#别港"]?.artist == "迪克牛仔")
        // 缺专辑标签的一组用目录名当标题，id 末尾 # 空串
        #expect(byID["dir:动力火车#"]?.title == "动力火车")
        #expect(byID["dir:动力火车#"]?.tracks.map(\.title) == ["无专辑"])

        #expect(catalog.artists.map(\.name) == ["动力火车", "迪克牛仔"])
        #expect(catalog.artist(id: "动力火车")?.albums.count == 2)
    }

    @Test func rootLevelLooseTracksUseFallbacks() {
        let tracks = [
            track("a.flac", title: "A曲", artist: nil, album: nil),
            track("b.flac", title: "B曲", artist: "歌手乙", album: "B专辑"),
            track("c.flac", title: "C曲", artist: "歌手乙", album: "C专辑"),
        ]
        let catalog = LibraryCatalog(tracks: tracks)
        let byID = Dictionary(uniqueKeysWithValues: catalog.albums.map { ($0.id, $0) })
        #expect(byID["dir:#"]?.title == "未分类曲目")
        #expect(byID["dir:#"]?.artist == "未知艺术家")
        #expect(byID["dir:#B专辑"]?.title == "B专辑")
        #expect(byID["dir:#B专辑"]?.artist == "歌手乙")
        #expect(Set(catalog.artists.map(\.name)) == ["歌手乙", "未知艺术家"])
        #expect(catalog.artists.first { $0.name == "未知艺术家" }?.trackCount == 1)
    }

    @Test func sameTitleAlbumsInDifferentDirectoriesStaySeparate() {
        let tracks = [
            track("A/Greatest Hits/01.flac", artist: "A", album: "Greatest Hits"),
            track("B/Greatest Hits/01.flac", artist: "B", album: "Greatest Hits"),
        ]
        let catalog = LibraryCatalog(tracks: tracks)
        #expect(catalog.albums.count == 2)
        #expect(Set(catalog.albums.map(\.id)) == ["dir:A/Greatest Hits", "dir:B/Greatest Hits"])
        #expect(catalog.artists.count == 2)
    }

    // MARK: 艺术家

    @Test func artistNamesMergeCaseVariantsAndUseMajoritySpelling() {
        let tracks = [
            track("Westlife（西城男孩）/1999 - Westlife/01.flac", title: "Swear It Again", artist: "WestLife", album: "Westlife", year: 1999),
            track("Westlife（西城男孩）/2000 - Coast to Coast/01.flac", title: "My Love", artist: "Westlife", album: "Coast to Coast", year: 2000),
            track("Westlife（西城男孩）/2000 - Coast to Coast/02.flac", title: "What Makes a Man", artist: "Westlife", album: "Coast to Coast", year: 2000),
        ]
        let catalog = LibraryCatalog(tracks: tracks)
        #expect(catalog.artists.count == 1)
        let artist = catalog.artists[0]
        #expect(artist.id == "westlife")
        #expect(artist.name == "Westlife")
        #expect(artist.albums.map(\.title) == ["Westlife", "Coast to Coast"])
        #expect(artist.trackCount == 3)
        // 同一艺术家的专辑统一用展示名
        #expect(artist.albums.allSatisfy { $0.artist == "Westlife" })
    }

    @Test func albumArtistUsesMajorityWithinAlbum() {
        let tracks = [
            track("周杰伦/2010 - 跨时代/01.flac", artist: "周杰伦", album: "跨时代"),
            track("周杰伦/2010 - 跨时代/02.flac", artist: "周杰伦&杨瑞代", album: "跨时代"),
            track("周杰伦/2010 - 跨时代/03.flac", artist: "周杰伦", album: "跨时代"),
        ]
        let catalog = LibraryCatalog(tracks: tracks)
        #expect(catalog.albums.count == 1)
        #expect(catalog.albums[0].artist == "周杰伦")
        #expect(catalog.artists.map(\.name) == ["周杰伦"])
    }

    // MARK: 年份 / 排序 / 曲序

    @Test func yearUsesMajorityAndTieTakesEarlier() {
        let majority = LibraryCatalog.majorityYear(in: [
            track("a/1.flac", year: 2001),
            track("a/2.flac", year: 2001),
            track("a/3.flac", year: 2002),
        ])
        #expect(majority == 2001)

        let tie = LibraryCatalog.majorityYear(in: [
            track("a/1.flac", year: 2001),
            track("a/2.flac", year: 2000),
        ])
        #expect(tie == 2000)

        #expect(LibraryCatalog.majorityYear(in: [track("a/1.flac", year: nil)]) == nil)
    }

    @Test func trackOrderSortsByNumberOnlyWhenAllPresentAndUnique() {
        let byNumber = LibraryCatalog.orderTracks([
            track("a/03.flac", title: "三", trackNumber: 3),
            track("a/01.flac", title: "一", trackNumber: 1),
            track("a/02.flac", title: "二", trackNumber: 2),
        ])
        #expect(byNumber.map(\.title) == ["一", "二", "三"])

        let missingNumber = LibraryCatalog.orderTracks([
            track("a/03.flac", title: "三", trackNumber: 3),
            track("a/01.flac", title: "一", trackNumber: nil),
            track("a/02.flac", title: "二", trackNumber: 2),
        ])
        #expect(missingNumber.map(\.title) == ["三", "一", "二"])

        let duplicates = LibraryCatalog.orderTracks([
            track("a/02.flac", title: "二", trackNumber: 2),
            track("a/01.flac", title: "一", trackNumber: 1),
            track("a/01b.flac", title: "又一", trackNumber: 1),
        ])
        #expect(duplicates.map(\.title) == ["二", "一", "又一"])
    }

    @Test func albumSorts() {
        let tracks = [
            track("A/2001 - B专辑/01.flac", artist: "Artist A", album: "B专辑", year: 2001),
            track("A/2000 - A专辑/01.flac", artist: "Artist A", album: "A专辑", year: 2000),
            track("B/2002 - C专辑/01.flac", artist: "Artist B", album: "C专辑", year: 2002),
            track("C/01.flac", artist: "Artist C", album: "D专辑", year: nil),
        ]
        let catalog = LibraryCatalog(tracks: tracks)

        // 默认：艺术家、年份（无年份最后）
        #expect(catalog.sortedAlbums(.artistYear).map(\.title) == ["A专辑", "B专辑", "C专辑", "D专辑"])
        // 年份新→旧（无年份最后）
        #expect(catalog.sortedAlbums(.yearDesc).map(\.title) == ["C专辑", "B专辑", "A专辑", "D专辑"])
        // 专辑名
        #expect(catalog.sortedAlbums(.title).map(\.title) == ["A专辑", "B专辑", "C专辑", "D专辑"])
        // songs 展开顺序 = 默认专辑顺序 → 曲目
        #expect(catalog.songs.map(\.relativePath) == catalog.albums.flatMap { $0.tracks.map(\.relativePath) })
    }

    // MARK: 封面线索 / 待补项 / 目录名清洗

    @Test func albumCoverTrackAndProblemCounts() {
        let clean = track("A/2001 - X/01.flac", title: "干净", artist: "A", album: "X", year: 2001, trackNumber: 1, embeddedCover: true, hasLRC: true)
        let missingCoverAndLyric = track("A/2001 - X/02.flac", title: "缺项", artist: "A", album: "X", year: 2001, trackNumber: 2, embeddedCover: false, hasLRC: false)
        let catalog = LibraryCatalog(tracks: [clean, missingCoverAndLyric])
        let album = catalog.albums[0]
        #expect(album.coverTrack?.title == "干净")
        #expect(album.problemTrackCount == 1)
        #expect(album.hasProblem)
        #expect(!clean.hasProblem)
        #expect(missingCoverAndLyric.hasProblem)
    }

    @Test func cleanDirectoryTitleStripsYearPrefixes() {
        #expect(LibraryCatalog.cleanDirectoryTitle("2000 - 孙燕姿") == "孙燕姿")
        #expect(LibraryCatalog.cleanDirectoryTitle("2000.11.13发行-Jay") == "Jay")
        #expect(LibraryCatalog.cleanDirectoryTitle("2004-南拳妈妈的夏天") == "南拳妈妈的夏天")
        #expect(LibraryCatalog.cleanDirectoryTitle("2002.-.Let.Go.(Special.Edition)") == "Let.Go.(Special.Edition)")
        #expect(LibraryCatalog.cleanDirectoryTitle("1997 - 在别处") == "在别处")
        #expect(LibraryCatalog.fallbackTitle(forDirectory: "A/2001") == "2001")
        #expect(LibraryCatalog.fallbackTitle(forDirectory: "") == "未分类曲目")
    }
}
