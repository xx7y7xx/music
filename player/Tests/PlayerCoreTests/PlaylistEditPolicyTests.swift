import Testing
import Foundation
@testable import PlayerCore

@Suite("歌单编辑保护判定")
struct PlaylistEditPolicyTests {

    private func track(_ path: String, title: String? = "T") -> Track {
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

    private func playlist(
        fileName: String = "abc.m3u",
        name: String = "abc",
        paths: [String],
        readError: String? = nil
    ) -> Playlist {
        let entries = paths.enumerated().map { index, path in
            PlaylistEntry(
                lineNumber: index + 1,
                rawLine: "A:\\" + path.replacingOccurrences(of: "/", with: "\\"),
                pathState: .parsed(relativePath: path)
            )
        }
        return Playlist(fileName: fileName, name: name, entries: entries, readError: readError)
    }

    /// 可编辑歌单的对齐结果（行都按「缺文件」占位即可，判定只关心 playlist 与 invalid 行）
    private func resolved(_ playlist: Playlist) -> ResolvedPlaylist {
        let rows = playlist.entries.enumerated().map { index, entry -> ResolvedPlaylist.Row in
            if case .parsed(let path) = entry.pathState {
                return .missing(relativePath: path, number: index + 1)
            }
            return .invalid(rawLine: entry.rawLine, number: index + 1)
        }
        return ResolvedPlaylist(playlist: playlist, rows: rows)
    }

    private func lockedResolved(fileName: String = "abc.m3u", name: String = "abc") -> ResolvedPlaylist {
        let entry = PlaylistEntry(lineNumber: 1, rawLine: "A:\\..\\x.mp3", pathState: .unrecognized)
        let p = Playlist(fileName: fileName, name: name, entries: [entry], readError: nil)
        return ResolvedPlaylist(playlist: p, rows: [.invalid(rawLine: entry.rawLine, number: 1)])
    }

    // MARK: 只读锁因

    @Test func readErrorLocks() {
        let p = playlist(paths: [], readError: "缺少读取权限")
        let r = ResolvedPlaylist(playlist: p, rows: [])
        #expect(PlaylistEditPolicy.lockReason(r) == "歌单无法读取（缺少读取权限），已锁定为只读")
        #expect(!PlaylistEditPolicy.isEditable(r))
    }

    @Test func invalidRowLocks() {
        let r = lockedResolved()
        #expect(PlaylistEditPolicy.lockReason(r) == "歌单含无法解析的行，已锁定为只读（避免写回时损坏）；请先在文本编辑器里修好卡上文件")
        #expect(!PlaylistEditPolicy.isEditable(r))
    }

    @Test func cleanPlaylistIsEditable() {
        let r = resolved(playlist(paths: ["x/1.flac", "x/2.flac"]))
        #expect(PlaylistEditPolicy.lockReason(r) == nil)
        #expect(PlaylistEditPolicy.isEditable(r))
    }

    // MARK: 可快捷添加列表

    @Test func editablePlaylistsEmptyWhileEditing() {
        let p1 = playlist(fileName: "a.m3u", name: "a", paths: ["x/1.flac"])
        let p2 = playlist(fileName: "b.m3u", name: "b", paths: ["x/2.flac"])
        let map = [p1.fileName: resolved(p1), p2.fileName: resolved(p2)]
        #expect(PlaylistEditPolicy.editablePlaylists(playlists: [p1, p2], resolved: map, isEditing: true).isEmpty)
    }

    @Test func editablePlaylistsSkipsLockedAndUnresolved() {
        let ok = playlist(fileName: "ok.m3u", name: "ok", paths: ["x/1.flac"])
        let locked = playlist(fileName: "bad.m3u", name: "bad", paths: ["x/1.flac"], readError: "boom")
        let orphan = playlist(fileName: "orphan.m3u", name: "orphan", paths: ["x/1.flac"])
        let map = [ok.fileName: resolved(ok), locked.fileName: resolved(locked)]
        let result = PlaylistEditPolicy.editablePlaylists(playlists: [ok, locked, orphan], resolved: map, isEditing: false)
        #expect(result.map(\.fileName) == ["ok.m3u"])
    }

    // MARK: 新歌单默认名

    @Test func defaultNameStartsFromBase() {
        #expect(PlaylistEditPolicy.defaultNewPlaylistName(existingNames: []) == "新建歌单")
        #expect(PlaylistEditPolicy.defaultNewPlaylistName(existingNames: ["晨跑"]) == "新建歌单")
    }

    @Test func defaultNameSkipsExistingNumbers() {
        #expect(PlaylistEditPolicy.defaultNewPlaylistName(existingNames: ["新建歌单"]) == "新建歌单 2")
        #expect(PlaylistEditPolicy.defaultNewPlaylistName(existingNames: ["新建歌单", "新建歌单 2"]) == "新建歌单 3")
        #expect(PlaylistEditPolicy.defaultNewPlaylistName(existingNames: ["新建歌单 2", "新建歌单"]) == "新建歌单 3")
        #expect(PlaylistEditPolicy.defaultNewPlaylistName(existingNames: ["新建歌单", "新建歌单 3"]) == "新建歌单 2")
    }

    // MARK: 快捷添加前置判定

    @Test func quickAddAppendsNewRowAtEnd() throws {
        let r = resolved(playlist(name: "晨跑", paths: ["x/1.flac"]))
        let decision = try PlaylistEditPolicy.quickAddDecision(
            resolved: r,
            currentHash: "h1",
            expectedHash: "h1",
            track: track("x/2.flac", title: "二")
        )
        guard case .append(let draft) = decision else {
            Issue.record("应为 append，实际为 \(decision)")
            return
        }
        #expect(draft.rows.count == 2)
        #expect(draft.rows[0].relativePath == "x/1.flac")
        #expect(!draft.rows[0].isNew)
        #expect(draft.rows[1].relativePath == "x/2.flac")
        #expect(draft.rows[1].isNew)
        #expect(draft.baseHash == "h1")
        #expect(draft.originalFileName == "abc.m3u")
        #expect(draft.name == "晨跑")
        #expect(draft.isDirty)
    }

    @Test func quickAddDuplicateNoticeUsesTitle() throws {
        let r = resolved(playlist(name: "晨跑", paths: ["x/1.flac"]))
        let decision = try PlaylistEditPolicy.quickAddDecision(
            resolved: r,
            currentHash: "h",
            expectedHash: "h",
            track: track("x/1.flac", title: "简单爱")
        )
        #expect(decision == .alreadyInPlaylist(notice: "「简单爱」已在歌单「晨跑」中"))
    }

    @Test func quickAddDuplicateNoticeFallsBackToFileName() throws {
        let r = resolved(playlist(name: "晨跑", paths: ["x/1.flac"]))
        let decision = try PlaylistEditPolicy.quickAddDecision(
            resolved: r,
            currentHash: "h",
            expectedHash: "h",
            track: track("x/1.flac", title: nil)
        )
        #expect(decision == .alreadyInPlaylist(notice: "「1.flac」已在歌单「晨跑」中"))
    }

    @Test func quickAddStaleHashWinsOverOtherChecks() throws {
        let r = resolved(playlist(paths: ["x/1.flac"]))
        // 现算哈希拿不到
        #expect(try PlaylistEditPolicy.quickAddDecision(resolved: r, currentHash: nil, expectedHash: "h", track: track("x/2.flac")) == .staleCard)
        // 扫描时没有哈希记录
        #expect(try PlaylistEditPolicy.quickAddDecision(resolved: r, currentHash: "h", expectedHash: nil, track: track("x/2.flac")) == .staleCard)
        // 哈希不一致
        #expect(try PlaylistEditPolicy.quickAddDecision(resolved: r, currentHash: "a", expectedHash: "b", track: track("x/2.flac")) == .staleCard)
        // 哈希不一致且内容含无法解析行：仍先报 staleCard（与现状顺序一致）
        #expect(try PlaylistEditPolicy.quickAddDecision(
            resolved: lockedResolved(),
            currentHash: "a",
            expectedHash: "b",
            track: track("x/2.flac")
        ) == .staleCard)
    }

    @Test func quickAddLockedWhenDraftCannotBeBuilt() throws {
        let decision = try PlaylistEditPolicy.quickAddDecision(
            resolved: lockedResolved(),
            currentHash: "h",
            expectedHash: "h",
            track: track("x/2.flac")
        )
        #expect(decision == .locked(message: "这个歌单已锁定为只读（含无法解析的行）。"))
    }

    @Test func quickAddThrowsForInvalidPath() {
        let r = resolved(playlist(paths: ["x/1.flac"]))
        #expect(throws: PlaylistValidationError.newRowNotInLibrary("")) {
            _ = try PlaylistEditPolicy.quickAddDecision(
                resolved: r,
                currentHash: "h",
                expectedHash: "h",
                track: track("", title: "坏路径")
            )
        }
    }
}
