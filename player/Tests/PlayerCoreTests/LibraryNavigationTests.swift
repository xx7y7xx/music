import Testing
import Foundation
@testable import PlayerCore

@Suite("资料库导航判定")
struct LibraryNavigationTests {

    private func track(
        _ path: String,
        title: String = "T",
        artist: String? = nil,
        album: String? = nil,
        year: Int? = nil,
        trackNumber: Int? = nil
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
            genre: "流行",
            duration: 200,
            fileSize: 1000,
            modifiedAt: 1,
            hasEmbeddedCover: false,
            parseIssue: nil,
            hasLRC: true,
            folderHasImage: false
        )
    }

    private func folder(_ name: String, path: String, children: [FolderNode] = []) -> FolderNode {
        FolderNode(name: name, relativePath: path, children: children)
    }

    // MARK: 侧栏高亮

    @Test func draftHidesHighlight() {
        #expect(LibraryNavigation.highlightedSection(
            route: .albums,
            hasPlaylistDraft: true,
            problemCategory: nil,
            selectedPlaylist: nil,
            searchText: ""
        ) == nil)
    }

    @Test func problemCategoryHidesHighlight() {
        #expect(LibraryNavigation.highlightedSection(
            route: .albums,
            hasPlaylistDraft: false,
            problemCategory: .lyrics,
            selectedPlaylist: nil,
            searchText: ""
        ) == nil)
    }

    @Test func selectedPlaylistHidesHighlight() {
        #expect(LibraryNavigation.highlightedSection(
            route: .songs,
            hasPlaylistDraft: false,
            problemCategory: nil,
            selectedPlaylist: "abc.m3u",
            searchText: ""
        ) == nil)
    }

    @Test func nonEmptySearchHidesHighlightButWhitespaceDoesNot() {
        #expect(LibraryNavigation.highlightedSection(
            route: .artists,
            hasPlaylistDraft: false,
            problemCategory: nil,
            selectedPlaylist: nil,
            searchText: "周杰伦"
        ) == nil)
        #expect(LibraryNavigation.highlightedSection(
            route: .artists,
            hasPlaylistDraft: false,
            problemCategory: nil,
            selectedPlaylist: nil,
            searchText: "  \n\t "
        ) == .artists)
    }

    @Test func routeMapsToSection() {
        func section(_ route: LibraryRoute) -> LibrarySection? {
            LibraryNavigation.highlightedSection(
                route: route,
                hasPlaylistDraft: false,
                problemCategory: nil,
                selectedPlaylist: nil,
                searchText: ""
            )
        }
        #expect(section(.albums) == .albums)
        #expect(section(.album("dir:Artist/Album")) == .albums)
        #expect(section(.artists) == .artists)
        #expect(section(.artist("周杰伦")) == .artists)
        #expect(section(.songs) == .songs)
        #expect(section(.folders) == nil)
    }

    // MARK: 路由校验

    @Test func validatedRouteFallsBackToAlbumsWithoutCatalog() {
        #expect(LibraryNavigation.validatedRoute(.songs, catalog: nil) == .albums)
        #expect(LibraryNavigation.validatedRoute(.folders, catalog: nil) == .albums)
        #expect(LibraryNavigation.validatedRoute(.album("dir:x"), catalog: nil) == .albums)
    }

    @Test func validatedRouteKeepsExistingAlbumAndArtist() {
        let catalog = LibraryCatalog(tracks: [
            track(
                "周杰伦/2001 - 范特西/01 - 简单爱.flac",
                title: "简单爱",
                artist: "周杰伦",
                album: "范特西",
                year: 2001,
                trackNumber: 1
            )
        ])
        let albumID = catalog.albums[0].id
        let artistID = catalog.artists[0].id
        #expect(LibraryNavigation.validatedRoute(.album(albumID), catalog: catalog) == .album(albumID))
        #expect(LibraryNavigation.validatedRoute(.artist(artistID), catalog: catalog) == .artist(artistID))
    }

    @Test func validatedRouteFallsBackWhenAlbumOrArtistVanished() {
        let catalog = LibraryCatalog(tracks: [
            track("A/2001 - 专辑/01 - x.flac", title: "x", artist: "A", album: "专辑", year: 2001, trackNumber: 1)
        ])
        #expect(LibraryNavigation.validatedRoute(.album("dir:nope"), catalog: catalog) == .albums)
        #expect(LibraryNavigation.validatedRoute(.artist("nope"), catalog: catalog) == .albums)
    }

    @Test func validatedRouteKeepsNonDetailRoutes() {
        let catalog = LibraryCatalog(tracks: [])
        #expect(LibraryNavigation.validatedRoute(.folders, catalog: catalog) == .folders)
        #expect(LibraryNavigation.validatedRoute(.albums, catalog: catalog) == .albums)
        #expect(LibraryNavigation.validatedRoute(.artists, catalog: catalog) == .artists)
        #expect(LibraryNavigation.validatedRoute(.songs, catalog: catalog) == .songs)
    }

    // MARK: 定位路径

    @Test func folderPathRejectsEmptyPath() {
        let root = folder("TEST", path: "")
        #expect(LibraryNavigation.folderPath(forTrackAt: "", root: root) == nil)
    }

    @Test func folderPathForRootLevelTrackIsEmpty() {
        let root = folder("TEST", path: "")
        #expect(LibraryNavigation.folderPath(forTrackAt: "x.flac", root: root) == [])
    }

    @Test func folderPathDropsFileName() {
        let root = folder("TEST", path: "", children: [
            folder("Artist", path: "Artist", children: [folder("Album", path: "Artist/Album")])
        ])
        #expect(LibraryNavigation.folderPath(forTrackAt: "Artist/Album/x.flac", root: root) == ["Artist", "Album"])
    }

    @Test func folderPathRejectsMissingFolder() {
        let root = folder("TEST", path: "", children: [folder("Artist", path: "Artist")])
        #expect(LibraryNavigation.folderPath(forTrackAt: "Artist/Nope/x.flac", root: root) == nil)
        #expect(LibraryNavigation.folderPath(forTrackAt: "Ghost/x.flac", root: root) == nil)
    }
}
