import Testing
import Foundation
@testable import PlayerCore

@Suite("歌单写盘（PlaylistDraft / PlaylistWriter / PlaylistStore）")
struct PlaylistWriterTests {

    /// 与设备导出（abc.m3u）同构：无头无 EXTINF、`A:\` + 反斜杠、UTF-8 无 BOM、CRLF、末行也带 CRLF。
    private static let abcText = [
        "A:\\孙燕姿\\2005 - 完美的一天\\01 - 完美的一天.flac",
        "A:\\Daft Punk\\2013 - Random Access Memories\\08 - Get Lucky.flac",
        "A:\\Westlife（西城男孩）\\1999 - Swear It Again\\02 - Forever.flac",
        "A:\\孙燕姿\\2005 - 完美的一天\\02 - 另一天.flac",
        "A:\\Daft Punk\\2013 - Random Access Memories\\10 - Motherboard.flac",
        "A:\\Westlife（西城男孩）\\1999 - Swear It Again\\01 - Swear It Again.flac",
    ].joined(separator: "\r\n") + "\r\n"

    private static let library: Set<String> = [
        "a/1.flac",
        "b/2.flac",
        "中文/空格 路径/02 - x.flac",
    ]

    private func makeRoots() throws -> (root: URL, backupRoot: URL) {
        let root = try Fixture.makeTempDirectory()
        let backupRoot = root.appendingPathComponent("backups", isDirectory: true)
        return (root, backupRoot)
    }

    private func playlistDirectory(_ root: URL) -> URL {
        root.appendingPathComponent(PlaylistReader.folderName, isDirectory: true)
    }

    private func filesUnder(_ root: URL) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey]
        ) else { return [] }
        var result: [URL] = []
        for case let url as URL in enumerator {
            if (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                result.append(url)
            }
        }
        return result
    }

    // MARK: 1. golden 往返：设备导出文件 → 解析 → 草稿 → 写回，逐字节相等

    @Test func goldenRoundtripMatchesDeviceExportBytes() throws {
        let original = Data(Self.abcText.utf8)
        let entries = PlaylistReader.parse(text: Self.abcText)
        let playlist = Playlist(fileName: "abc.m3u", name: "abc", entries: entries)
        let draft = try #require(PlaylistDraft(playlist: playlist, baseHash: "hash"))
        #expect(!draft.isDirty)

        let rendered = PlaylistWriter.render(lines: draft.rows.map(\.rawLine))
        #expect(rendered == original)
        #expect(!rendered.starts(with: [0xEF, 0xBB, 0xBF]))
        #expect(rendered.filter { $0 == 0x0A }.count == 6)
        #expect(rendered.filter { $0 == 0x0D }.count == 6)
        #expect(rendered.last == 0x0A)

        // 落盘端到端：写原字节 → 读 → 草稿 → 保存 → 字节不变
        let (root, backupRoot) = try makeRoots()
        defer {
            Fixture.delete(root)
        }
        let dir = playlistDirectory(root)
        try Fixture.write(original, to: dir.appendingPathComponent("abc.m3u"))
        let loaded = try #require(PlaylistReader.load(rootURL: root).first)
        let hash = try #require(try PlaylistStore.hashOfFile(rootURL: root, fileName: "abc.m3u"))
        let savedDraft = try #require(PlaylistDraft(playlist: loaded, baseHash: hash))
        let fileName = try PlaylistStore.save(
            draft: savedDraft,
            rootURL: root,
            existingFileNames: ["abc.m3u"],
            libraryPaths: [],
            backupRoot: backupRoot
        )
        #expect(fileName == "abc.m3u")
        #expect(try Data(contentsOf: dir.appendingPathComponent("abc.m3u")) == original)
    }

    // MARK: 2. 生成行：中文 / 空格 / 全角括号 / en dash；换行与空路径拒绝

    @Test func lineGenerationEncodesRelativePath() throws {
        #expect(
            try PlaylistWriter.line(forRelativePath: "孙燕姿/2005 - 完美的一天/01 - 完美的一天.flac")
                == "A:\\孙燕姿\\2005 - 完美的一天\\01 - 完美的一天.flac"
        )
        #expect(
            try PlaylistWriter.line(forRelativePath: "Westlife（西城男孩）/1999 - Swear It Again/02 - Forever.flac")
                == "A:\\Westlife（西城男孩）\\1999 - Swear It Again\\02 - Forever.flac"
        )
        #expect(
            try PlaylistWriter.line(forRelativePath: "周杰伦 – 爱在西元前.flac")
                == "A:\\周杰伦 – 爱在西元前.flac"
        )
        #expect(throws: PlaylistValidationError.lineContainsNewline) {
            _ = try PlaylistWriter.line(forRelativePath: "a\nb.flac")
        }
        #expect(throws: PlaylistValidationError.lineContainsNewline) {
            _ = try PlaylistWriter.line(forRelativePath: "a\rb.flac")
        }
        #expect(throws: PlaylistValidationError.newRowNotInLibrary("")) {
            _ = try PlaylistWriter.line(forRelativePath: "")
        }
        #expect(throws: PlaylistValidationError.newRowNotInLibrary("/leading.flac")) {
            _ = try PlaylistWriter.line(forRelativePath: "/leading.flac")
        }
    }

    // MARK: 3. 文件名规则

    @Test func nameValidationRules() throws {
        let existing = ["abc.m3u", "west life.m3u"]
        #expect(try PlaylistWriter.validateName("我的歌单", existing: existing, originalFileName: nil) == "我的歌单")
        #expect(try PlaylistWriter.validateName("  mix 2026  ", existing: existing, originalFileName: nil) == "mix 2026")
        #expect(try PlaylistWriter.validateName("（测试）", existing: existing, originalFileName: nil) == "（测试）")

        #expect(throws: PlaylistValidationError.emptyName) {
            _ = try PlaylistWriter.validateName("   ", existing: existing, originalFileName: nil)
        }
        #expect(throws: PlaylistValidationError.leadingDot) {
            _ = try PlaylistWriter.validateName(".hidden", existing: existing, originalFileName: nil)
        }
        for bad in ["a/b", "a\\b", "a:b", "a*b", "a?b", "a\"b", "a<b", "a>b", "a|b", "a\u{01}b"] {
            #expect(throws: PlaylistValidationError.illegalCharacters) {
                _ = try PlaylistWriter.validateName(bad, existing: existing, originalFileName: nil)
            }
        }
        #expect(throws: PlaylistValidationError.trailingSpaceOrDot) {
            _ = try PlaylistWriter.validateName("abc.", existing: existing, originalFileName: nil)
        }
        // 197 个汉字 + ".m3u" = 201 个 UTF-16 单元 → 过长；196 + 4 = 200 → 通过
        #expect(throws: PlaylistValidationError.tooLong) {
            _ = try PlaylistWriter.validateName(String(repeating: "歌", count: 197), existing: existing, originalFileName: nil)
        }
        #expect(try PlaylistWriter.validateName(String(repeating: "歌", count: 196), existing: existing, originalFileName: nil).count == 196)

        // 大小写不敏感冲突 / 仅大小写改名 / 原地不改名
        #expect(throws: PlaylistValidationError.nameConflict) {
            _ = try PlaylistWriter.validateName("ABC", existing: existing, originalFileName: nil)
        }
        #expect(throws: PlaylistValidationError.nameConflict) {
            _ = try PlaylistWriter.validateName("abc", existing: existing, originalFileName: "west life.m3u")
        }
        #expect(try PlaylistWriter.validateName("abc", existing: existing, originalFileName: "abc.m3u") == "abc")
        #expect(throws: PlaylistValidationError.caseOnlyRename) {
            _ = try PlaylistWriter.validateName("ABC", existing: existing, originalFileName: "abc.m3u")
        }
        #expect(try PlaylistWriter.validateName("new name", existing: existing, originalFileName: "abc.m3u") == "new name")
    }

    // MARK: 4. 新草稿保存 / 重名与目标已存在拒绝

    @Test func saveNewDraftWritesExactDeviceFormat() throws {
        let (root, backupRoot) = try makeRoots()
        defer {
            Fixture.delete(root)
        }
        var draft = PlaylistDraft(name: "新歌单")
        #expect(!draft.isDirty)
        try draft.append(relativePath: "a/1.flac")
        try draft.append(relativePath: "中文/空格 路径/02 - x.flac")
        #expect(draft.isDirty)

        let fileName = try PlaylistStore.save(
            draft: draft,
            rootURL: root,
            existingFileNames: [],
            libraryPaths: Self.library,
            backupRoot: backupRoot
        )
        #expect(fileName == "新歌单.m3u")
        let url = playlistDirectory(root).appendingPathComponent("新歌单.m3u")
        let data = try Data(contentsOf: url)
        #expect(data == Data("A:\\a\\1.flac\r\nA:\\中文\\空格 路径\\02 - x.flac\r\n".utf8))
        #expect(!data.starts(with: [0xEF, 0xBB, 0xBF]))

        let loaded = PlaylistReader.load(rootURL: root)
        #expect(loaded.map(\.fileName) == ["新歌单.m3u"])
        #expect(loaded[0].entries.map(\.rawLine) == [
            "A:\\a\\1.flac",
            "A:\\中文\\空格 路径\\02 - x.flac",
        ])

        var duplicate = PlaylistDraft(name: "新歌单")
        try duplicate.append(relativePath: "a/1.flac")
        #expect(throws: PlaylistValidationError.nameConflict) {
            _ = try PlaylistStore.save(
                draft: duplicate,
                rootURL: root,
                existingFileNames: ["新歌单.m3u"],
                libraryPaths: Self.library,
                backupRoot: backupRoot
            )
        }
        #expect(throws: PlaylistStoreError.targetExists("新歌单.m3u")) {
            _ = try PlaylistStore.save(
                draft: duplicate,
                rootURL: root,
                existingFileNames: [],
                libraryPaths: Self.library,
                backupRoot: backupRoot
            )
        }
    }

    // MARK: 5. 外部变更检测（sha256，不信 mtime）

    @Test func saveRejectsExternalChangeAndKeepsFile() throws {
        let (root, backupRoot) = try makeRoots()
        defer {
            Fixture.delete(root)
        }
        let dir = playlistDirectory(root)
        let initial = Data("A:\\a\\1.flac\r\n".utf8)
        try Fixture.write(initial, to: dir.appendingPathComponent("demo.m3u"))

        let loaded = try #require(PlaylistReader.load(rootURL: root).first)
        let hash = try #require(try PlaylistStore.hashOfFile(rootURL: root, fileName: "demo.m3u"))
        var draft = try #require(PlaylistDraft(playlist: loaded, baseHash: hash))
        try draft.append(relativePath: "b/2.flac")

        let tampered = Data("A:\\b\\2.flac\r\n".utf8)
        try Fixture.write(tampered, to: dir.appendingPathComponent("demo.m3u"))

        #expect(throws: PlaylistStoreError.externalChange) {
            _ = try PlaylistStore.save(
                draft: draft,
                rootURL: root,
                existingFileNames: ["demo.m3u"],
                libraryPaths: Self.library,
                backupRoot: backupRoot
            )
        }
        #expect(try Data(contentsOf: dir.appendingPathComponent("demo.m3u")) == tampered)
    }

    // MARK: 6. 备份 + 原子写：无 .tmp / ._ 残留

    @Test func editBacksUpOriginalAndWritesAtomically() throws {
        let (root, backupRoot) = try makeRoots()
        defer {
            Fixture.delete(root)
        }
        let dir = playlistDirectory(root)

        var draft = PlaylistDraft(name: "demo")
        try draft.append(relativePath: "a/1.flac")
        _ = try PlaylistStore.save(
            draft: draft,
            rootURL: root,
            existingFileNames: [],
            libraryPaths: Self.library,
            backupRoot: backupRoot
        )
        // 新建不产生备份
        #expect(filesUnder(backupRoot).isEmpty)

        let originalData = try Data(contentsOf: dir.appendingPathComponent("demo.m3u"))
        let loaded = try #require(PlaylistReader.load(rootURL: root).first)
        let hash = try #require(try PlaylistStore.hashOfFile(rootURL: root, fileName: "demo.m3u"))
        var edit = try #require(PlaylistDraft(playlist: loaded, baseHash: hash))
        try edit.append(relativePath: "b/2.flac")
        _ = try PlaylistStore.save(
            draft: edit,
            rootURL: root,
            existingFileNames: ["demo.m3u"],
            libraryPaths: Self.library,
            backupRoot: backupRoot
        )

        let backups = filesUnder(backupRoot)
        #expect(backups.count == 1)
        #expect(backups.first?.lastPathComponent == "demo.m3u")
        #expect(try Data(contentsOf: try #require(backups.first)) == originalData)

        let names = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        #expect(Set(names) == ["demo.m3u"])
        #expect(names.filter { $0.hasPrefix(".MusicPlayer-") || $0.hasPrefix("._") }.isEmpty)

        let updated = try Data(contentsOf: dir.appendingPathComponent("demo.m3u"))
        #expect(updated == Data("A:\\a\\1.flac\r\nA:\\b\\2.flac\r\n".utf8))
    }

    // MARK: 7. 删除：先备份，不存在报明确错误

    @Test func deleteBacksUpThenRemovesAndReportsMissing() throws {
        let (root, backupRoot) = try makeRoots()
        defer {
            Fixture.delete(root)
        }
        let dir = playlistDirectory(root)
        var draft = PlaylistDraft(name: "demo")
        try draft.append(relativePath: "a/1.flac")
        _ = try PlaylistStore.save(
            draft: draft,
            rootURL: root,
            existingFileNames: [],
            libraryPaths: Self.library,
            backupRoot: backupRoot
        )
        let originalData = try Data(contentsOf: dir.appendingPathComponent("demo.m3u"))

        let backupURL = try PlaylistStore.delete(fileName: "demo.m3u", rootURL: root, backupRoot: backupRoot)
        #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("demo.m3u").path))
        #expect(FileManager.default.fileExists(atPath: backupURL.path))
        #expect(try Data(contentsOf: backupURL) == originalData)

        #expect(throws: PlaylistStoreError.fileNotFound("demo.m3u")) {
            _ = try PlaylistStore.delete(fileName: "demo.m3u", rootURL: root, backupRoot: backupRoot)
        }
    }

    // MARK: 8. 改名：新文件在、旧文件删、备份有旧内容；冲突时两边都不动

    @Test func renameWritesNewDeletesOldAndRejectsConflict() throws {
        let (root, backupRoot) = try makeRoots()
        defer {
            Fixture.delete(root)
        }
        let dir = playlistDirectory(root)
        var draft = PlaylistDraft(name: "demo")
        try draft.append(relativePath: "a/1.flac")
        _ = try PlaylistStore.save(
            draft: draft,
            rootURL: root,
            existingFileNames: [],
            libraryPaths: Self.library,
            backupRoot: backupRoot
        )
        let oldData = try Data(contentsOf: dir.appendingPathComponent("demo.m3u"))

        let loaded = try #require(PlaylistReader.load(rootURL: root).first)
        let hash = try #require(try PlaylistStore.hashOfFile(rootURL: root, fileName: "demo.m3u"))
        var rename = try #require(PlaylistDraft(playlist: loaded, baseHash: hash))
        rename.name = "renamed"
        let newFileName = try PlaylistStore.save(
            draft: rename,
            rootURL: root,
            existingFileNames: ["demo.m3u"],
            libraryPaths: Self.library,
            backupRoot: backupRoot
        )
        #expect(newFileName == "renamed.m3u")
        #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("demo.m3u").path))
        #expect(try Data(contentsOf: dir.appendingPathComponent("renamed.m3u")) == oldData)
        let backups = filesUnder(backupRoot)
        #expect(backups.contains { $0.lastPathComponent == "demo.m3u" && (try? Data(contentsOf: $0)) == oldData })

        // 冲突：改名到已存在的 other
        var other = PlaylistDraft(name: "other")
        try other.append(relativePath: "b/2.flac")
        _ = try PlaylistStore.save(
            draft: other,
            rootURL: root,
            existingFileNames: ["renamed.m3u"],
            libraryPaths: Self.library,
            backupRoot: backupRoot
        )
        let renamedLoaded = try #require(PlaylistReader.load(rootURL: root).first { $0.fileName == "renamed.m3u" })
        let renamedHash = try #require(try PlaylistStore.hashOfFile(rootURL: root, fileName: "renamed.m3u"))
        var conflict = try #require(PlaylistDraft(playlist: renamedLoaded, baseHash: renamedHash))
        conflict.name = "other"
        let renamedBefore = try Data(contentsOf: dir.appendingPathComponent("renamed.m3u"))
        let otherBefore = try Data(contentsOf: dir.appendingPathComponent("other.m3u"))
        #expect(throws: PlaylistValidationError.nameConflict) {
            _ = try PlaylistStore.save(
                draft: conflict,
                rootURL: root,
                existingFileNames: ["renamed.m3u", "other.m3u"],
                libraryPaths: Self.library,
                backupRoot: backupRoot
            )
        }
        #expect(try Data(contentsOf: dir.appendingPathComponent("renamed.m3u")) == renamedBefore)
        #expect(try Data(contentsOf: dir.appendingPathComponent("other.m3u")) == otherBefore)
    }

    // MARK: 9. 空歌单不允许保存

    @Test func emptyDraftIsRejectedWithoutWriting() throws {
        let (root, backupRoot) = try makeRoots()
        defer {
            Fixture.delete(root)
        }
        let draft = PlaylistDraft(name: "empty")
        #expect(throws: PlaylistValidationError.emptyPlaylist) {
            _ = try PlaylistStore.save(
                draft: draft,
                rootURL: root,
                existingFileNames: [],
                libraryPaths: Self.library,
                backupRoot: backupRoot
            )
        }
        #expect(!FileManager.default.fileExists(atPath: playlistDirectory(root).appendingPathComponent("empty.m3u").path))
    }

    // MARK: 10. 不可编辑（无法解析 / 读失败）与缺失行策略 + 行操作

    @Test func lockedPlaylistsAndMissingRowPolicy() throws {
        let (root, backupRoot) = try makeRoots()
        defer {
            Fixture.delete(root)
        }
        let dir = playlistDirectory(root)

        // 含无法解析行 → 草稿为 nil（锁定只读）
        let invalid = Playlist(
            fileName: "bad.m3u",
            name: "bad",
            entries: PlaylistReader.parse(text: "A:\\a\\1.flac\n/no/drive.flac\n")
        )
        #expect(PlaylistDraft(playlist: invalid, baseHash: "x") == nil)
        // 读取失败 → 草稿为 nil
        let broken = Playlist(fileName: "broken.m3u", name: "broken", entries: [], readError: "不是合法的 UTF-8 文本")
        #expect(PlaylistDraft(playlist: broken, baseHash: "x") == nil)

        // 含「不在曲库中」行：可编辑、原样保留
        let line1 = "A:\\a\\1.flac"
        let line2 = "A:\\gone\\x.ape"
        let line3 = "A:\\b\\2.flac"
        let mixText = [line1, line2, line3].joined(separator: "\r\n") + "\r\n"
        try Fixture.write(Data(mixText.utf8), to: dir.appendingPathComponent("mix.m3u"))
        let loaded = try #require(PlaylistReader.load(rootURL: root).first)
        let mixHash = try #require(try PlaylistStore.hashOfFile(rootURL: root, fileName: "mix.m3u"))
        let draft = try #require(PlaylistDraft(playlist: loaded, baseHash: mixHash))
        #expect(draft.rows.count == 3)
        #expect(draft.rows[1].relativePath == "gone/x.ape")
        #expect(draft.rows[1].rawLine == line2)
        #expect(!draft.rows[1].isNew)
        #expect(!draft.isDirty)

        // 保留缺失行原样保存 → 字节不变
        _ = try PlaylistStore.save(
            draft: draft,
            rootURL: root,
            existingFileNames: ["mix.m3u"],
            libraryPaths: Self.library,
            backupRoot: backupRoot
        )
        #expect(try String(contentsOf: dir.appendingPathComponent("mix.m3u"), encoding: .utf8) == mixText)

        // move 语义与 SwiftUI onMove 一致，移回原位不算 dirty
        var editing = draft
        editing.move(fromOffsets: IndexSet(integer: 2), toOffset: 0)
        #expect(editing.rows.map(\.rawLine) == [line3, line1, line2])
        #expect(editing.isDirty)
        editing.move(fromOffsets: IndexSet(integer: 0), toOffset: 3)
        #expect(editing.rows.map(\.rawLine) == [line1, line2, line3])
        #expect(!editing.isDirty)
        editing.move(fromOffsets: IndexSet([0, 1]), toOffset: 3)
        #expect(editing.rows.map(\.rawLine) == [line3, line1, line2])

        // 删除缺失行后可保存
        var cleaned = draft
        cleaned.remove(at: 1)
        #expect(cleaned.rows.map(\.rawLine) == [line1, line3])
        _ = try PlaylistStore.save(
            draft: cleaned,
            rootURL: root,
            existingFileNames: ["mix.m3u"],
            libraryPaths: Self.library,
            backupRoot: backupRoot
        )
        #expect(try String(contentsOf: dir.appendingPathComponent("mix.m3u"), encoding: .utf8) == [line1, line3].joined(separator: "\r\n") + "\r\n")

        // 新增行不在索引 → 拒绝且不写盘
        var withNew = draft
        try withNew.append(relativePath: "not/in/library.flac")
        let before = try Data(contentsOf: dir.appendingPathComponent("mix.m3u"))
        #expect(throws: PlaylistValidationError.newRowNotInLibrary("not/in/library.flac")) {
            _ = try PlaylistStore.save(
                draft: withNew,
                rootURL: root,
                existingFileNames: ["mix.m3u"],
                libraryPaths: Self.library,
                backupRoot: backupRoot
            )
        }
        #expect(try Data(contentsOf: dir.appendingPathComponent("mix.m3u")) == before)
    }

    // MARK: 11. 规范化：LF-only / 带 BOM / 注释与空行改写后归一化

    @Test func normalizationDropsCommentsBlankLinesBomAndUsesCRLF() throws {
        let noisy = "\u{FEFF}#EXTM3U\nA:\\a\\1.flac\n\n#comment\nA:\\b\\2.flac\n"
        let entries = PlaylistReader.parse(text: noisy)
        let draft = try #require(PlaylistDraft(
            playlist: Playlist(fileName: "n.m3u", name: "n", entries: entries),
            baseHash: nil
        ))
        let rendered = PlaylistWriter.render(lines: draft.rows.map(\.rawLine))
        #expect(rendered == Data("A:\\a\\1.flac\r\nA:\\b\\2.flac\r\n".utf8))
        #expect(!rendered.starts(with: [0xEF, 0xBB, 0xBF]))

        // LF-only 文件改写后变 CRLF
        let (root, backupRoot) = try makeRoots()
        defer {
            Fixture.delete(root)
        }
        let dir = playlistDirectory(root)
        try Fixture.write(Data("A:\\a\\1.flac\n".utf8), to: dir.appendingPathComponent("lf.m3u"))
        let loaded = try #require(PlaylistReader.load(rootURL: root).first)
        let hash = try #require(try PlaylistStore.hashOfFile(rootURL: root, fileName: "lf.m3u"))
        var edit = try #require(PlaylistDraft(playlist: loaded, baseHash: hash))
        try edit.append(relativePath: "b/2.flac")
        _ = try PlaylistStore.save(
            draft: edit,
            rootURL: root,
            existingFileNames: ["lf.m3u"],
            libraryPaths: Self.library,
            backupRoot: backupRoot
        )
        #expect(try Data(contentsOf: dir.appendingPathComponent("lf.m3u")) == Data("A:\\a\\1.flac\r\nA:\\b\\2.flac\r\n".utf8))
    }
}
