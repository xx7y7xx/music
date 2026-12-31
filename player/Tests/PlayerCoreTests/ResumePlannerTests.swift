import Testing
import Foundation
@testable import PlayerCore

@Suite("恢复计划（启动 / U 盘重挂）")
struct ResumePlannerTests {

    private func track(_ path: String, title: String = "T") -> Track {
        Track(
            relativePath: path,
            fileName: (path as NSString).lastPathComponent,
            format: .flac,
            title: title,
            artist: nil,
            album: nil,
            year: nil,
            trackNumber: nil,
            genre: nil,
            duration: 200,
            fileSize: 1000,
            modifiedAt: 1,
            hasEmbeddedCover: false,
            parseIssue: nil,
            hasLRC: true,
            folderHasImage: false
        )
    }

    private func folder(_ name: String, path: String, children: [FolderNode] = [], tracks: [Track] = []) -> FolderNode {
        FolderNode(name: name, relativePath: path, children: children, tracks: tracks)
    }

    private func index(root: FolderNode, tracks: [Track]) -> LibraryIndex {
        LibraryIndex(
            rootPath: "/Volumes/TEST",
            rootName: "TEST",
            generatedAt: Date(timeIntervalSince1970: 0),
            tracks: tracks,
            root: root,
            stats: ScanStats(totalAudioFiles: tracks.count, cacheHits: 0, headerReads: 0, elapsedSeconds: 0)
        )
    }

    /// 根 / A（两首）/ B（一首）
    private func library() -> (index: LibraryIndex, a1: Track, a2: Track, b1: Track) {
        let a1 = track("A/1.flac", title: "一")
        let a2 = track("A/2.flac", title: "二")
        let b1 = track("B/1.flac", title: "三")
        let a = folder("A", path: "A", tracks: [a1, a2])
        let b = folder("B", path: "B", tracks: [b1])
        let root = folder("TEST", path: "", children: [a, b])
        return (index(root: root, tracks: [a1, a2, b1]), a1, a2, b1)
    }

    @Test func restoresDirectoryAndTrack() {
        let lib = library()
        let plan = ResumePlanner.plan(
            savedDirectory: ["A"],
            savedTrackPath: "A/2.flac",
            savedPosition: 42,
            index: lib.index
        )
        #expect(plan.directory == ["A"])
        #expect(plan.staleTrackNotice == nil)
        #expect(plan.restore == ResumePlan.Restore(
            track: lib.a2,
            position: 42,
            queueTrackIDs: ["A/1.flac", "A/2.flac"],
            startIndex: 1
        ))
    }

    @Test func invalidSavedDirectoryFallsBackToRoot() {
        let lib = library()
        let plan = ResumePlanner.plan(
            savedDirectory: ["Nope"],
            savedTrackPath: "A/1.flac",
            savedPosition: 3,
            index: lib.index
        )
        #expect(plan.directory == [])
        #expect(plan.restore?.track == lib.a1) // 目录回根不影响曲目恢复
    }

    @Test func missingSavedTrackRestoresNothing() {
        let lib = library()
        let plan = ResumePlanner.plan(
            savedDirectory: ["B"],
            savedTrackPath: nil,
            savedPosition: 30,
            index: lib.index
        )
        #expect(plan.directory == ["B"])
        #expect(plan.restore == nil)
        #expect(plan.staleTrackNotice == nil)
    }

    @Test func emptySavedTrackRestoresNothing() {
        let lib = library()
        let plan = ResumePlanner.plan(
            savedDirectory: ["B"],
            savedTrackPath: "",
            savedPosition: 30,
            index: lib.index
        )
        #expect(plan.directory == ["B"])
        #expect(plan.restore == nil)
        #expect(plan.staleTrackNotice == nil)
    }

    @Test func staleTrackAsksForCleanup() {
        let lib = library()
        let plan = ResumePlanner.plan(
            savedDirectory: ["A"],
            savedTrackPath: "A/gone.flac",
            savedPosition: 10,
            index: lib.index
        )
        #expect(plan.directory == ["A"])
        #expect(plan.restore == nil)
        #expect(plan.staleTrackNotice == "上次播放的曲目已不存在")
    }

    @Test func trackWhoseFolderIsMissingInTreeIsSilent() {
        let ghost = track("Ghost/x.flac")
        let root = folder("TEST", path: "")
        let idx = index(root: root, tracks: [ghost])
        let plan = ResumePlanner.plan(
            savedDirectory: [],
            savedTrackPath: "Ghost/x.flac",
            savedPosition: 10,
            index: idx
        )
        #expect(plan.restore == nil)
        #expect(plan.staleTrackNotice == nil)
    }

    @Test func trackNotInFolderTracksIsSilent() {
        let a1 = track("A/1.flac")
        let stray = track("A/stray.flac")
        let root = folder("TEST", path: "", children: [folder("A", path: "A", tracks: [a1])])
        let idx = index(root: root, tracks: [a1, stray])
        let plan = ResumePlanner.plan(
            savedDirectory: ["A"],
            savedTrackPath: "A/stray.flac",
            savedPosition: 10,
            index: idx
        )
        #expect(plan.restore == nil)
        #expect(plan.staleTrackNotice == nil)
    }

    @Test func queueFollowsFolderNaturalOrderNotIndexOrder() {
        // 索引扁平的顺序与目录内顺序不同时，队列仍按 folder.tracks 的自然序
        let a1 = track("A/1.flac")
        let a2 = track("A/2.flac")
        let root = folder("TEST", path: "", children: [folder("A", path: "A", tracks: [a1, a2])])
        let idx = index(root: root, tracks: [a2, a1])
        let plan = ResumePlanner.plan(
            savedDirectory: ["A"],
            savedTrackPath: "A/1.flac",
            savedPosition: 0,
            index: idx
        )
        #expect(plan.restore?.track == a1)
        #expect(plan.restore?.queueTrackIDs == ["A/1.flac", "A/2.flac"])
        #expect(plan.restore?.startIndex == 0)
    }

    @Test func negativePositionClampedToZero() {
        let lib = library()
        let plan = ResumePlanner.plan(
            savedDirectory: ["A"],
            savedTrackPath: "A/1.flac",
            savedPosition: -5,
            index: lib.index
        )
        #expect(plan.restore?.position == 0)
    }

    @Test func positionBeyondDurationPassesThrough() {
        // 不按时长夹取：夹取由 PlaybackController.restore 负责
        let lib = library()
        let plan = ResumePlanner.plan(
            savedDirectory: ["A"],
            savedTrackPath: "A/1.flac",
            savedPosition: 9999,
            index: lib.index
        )
        #expect(plan.restore?.position == 9999)
    }

    @Test func missingPositionDefaultsToZero() {
        let lib = library()
        let plan = ResumePlanner.plan(
            savedDirectory: [],
            savedTrackPath: "B/1.flac",
            savedPosition: 0,
            index: lib.index
        )
        #expect(plan.restore?.position == 0)
    }

    @Test func rootLevelTrackUsesRootFolder() {
        let r1 = track("1.flac")
        let r2 = track("2.flac")
        let root = folder("TEST", path: "", tracks: [r1, r2])
        let idx = index(root: root, tracks: [r1, r2])
        let plan = ResumePlanner.plan(
            savedDirectory: [],
            savedTrackPath: "2.flac",
            savedPosition: 5,
            index: idx
        )
        #expect(plan.restore?.track == r2)
        #expect(plan.restore?.queueTrackIDs == ["1.flac", "2.flac"])
        #expect(plan.restore?.startIndex == 1)
    }

    @Test func nestedFolderPathSplitsOnSlash() {
        let x = track("Artist/Album/x.flac")
        let y = track("Artist/Album/y.flac")
        let album = folder("Album", path: "Artist/Album", tracks: [x, y])
        let artist = folder("Artist", path: "Artist", children: [album])
        let root = folder("TEST", path: "", children: [artist])
        let idx = index(root: root, tracks: [x, y])
        let plan = ResumePlanner.plan(
            savedDirectory: ["Artist", "Album"],
            savedTrackPath: "Artist/Album/y.flac",
            savedPosition: 1,
            index: idx
        )
        #expect(plan.directory == ["Artist", "Album"])
        #expect(plan.restore?.queueTrackIDs == ["Artist/Album/x.flac", "Artist/Album/y.flac"])
        #expect(plan.restore?.startIndex == 1)
    }
}
