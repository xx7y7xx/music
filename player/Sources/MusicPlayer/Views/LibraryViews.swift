import SwiftUI
import PlayerCore

// MARK: - 资料库：专辑封面墙（首屏）

struct LibraryAlbumsView: View {
    @ObservedObject var state: AppState
    @ObservedObject var marker: NowPlayingMarker
    @AppStorage(PlayerDefaults.albumSort) private var sortRaw: String = LibraryCatalog.AlbumSort.artistYear.rawValue

    private var sort: LibraryCatalog.AlbumSort {
        LibraryCatalog.AlbumSort(rawValue: sortRaw) ?? .artistYear
    }

    var body: some View {
        if let catalog = state.catalog {
            let albums = catalog.sortedAlbums(sort)
            let visible = state.onlyProblems ? albums.filter(\.hasProblem) : albums
            let trackCount = visible.reduce(0) { $0 + $1.trackCount }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .lastTextBaseline, spacing: 8) {
                        Text("专辑")
                            .font(.system(size: 22, weight: .bold))
                        Text("\(visible.count) 张专辑 · \(trackCount) 首曲目")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        if state.onlyProblems {
                            OnlyProblemsChip(state: state)
                        }
                        Spacer(minLength: 0)
                        sortMenu
                    }
                    .padding(.bottom, 14)

                    if visible.isEmpty {
                        libraryEmptyState(state.onlyProblems ? "没有含待补项的专辑" : "曲库里还没有可用的专辑")
                    } else {
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 148, maximum: 176), spacing: 18, alignment: .top)],
                            alignment: .leading,
                            spacing: 20
                        ) {
                            ForEach(visible, id: \.id) { album in
                                LibraryAlbumCard(state: state, album: album)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 20)
            }
            .id("library:albums")
        }
    }

    private var sortMenu: some View {
        Menu {
            ForEach(LibraryCatalog.AlbumSort.allCases) { option in
                Button {
                    sortRaw = option.rawValue
                } label: {
                    if option == sort {
                        Label(option.displayName, systemImage: "checkmark")
                    } else {
                        Text(option.displayName)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text("排序")
                    .foregroundStyle(.secondary)
                Text(sort.displayName)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .font(.system(size: 11.5))
            .padding(.horizontal, 9)
            .frame(height: 26)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.primary.opacity(0.10)))
            .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("专辑排序方式")
    }
}

/// 专辑卡：封面（点击进详情）、悬停浮起 + 播放按钮、缺 N 角标、专辑名、艺术家 · 年份。
private struct LibraryAlbumCard: View {
    @ObservedObject var state: AppState
    let album: LibraryAlbum
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let resolver = state.coverResolver
        let issues = album.problemTrackCount
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                Button {
                    state.openLibrary(.album(album.id))
                } label: {
                    CoverArtView(
                        key: "album:" + album.id,
                        load: { [album, resolver] in resolver?.coverImage(for: album) },
                        placeholderSeed: album.title,
                        placeholderLabel: String(album.title.prefix(1))
                    )
                }
                .buttonStyle(.plain)
                .aspectRatio(1, contentMode: .fit)
                .shadow(color: Color.black.opacity(hovering ? 0.35 : 0), radius: hovering ? 12 : 0, y: hovering ? 6 : 0)
                .overlay(alignment: .bottomTrailing) {
                    Button {
                        state.player.play(trackIDs: album.tracks.map(\.relativePath), startAt: 0)
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.white)
                            .frame(width: 32, height: 32)
                            .background(Color.accentColor, in: Circle())
                            .shadow(color: Color.black.opacity(0.35), radius: 6, y: 2)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .padding(8)
                    .opacity(hovering ? 1 : 0)
                    .scaleEffect(hovering ? 1 : 0.9)
                    .help("播放整张专辑")
                }

                if issues > 0 {
                    Text("缺 \(issues)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.orange)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.55), in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.orange.opacity(0.45)))
                        .padding(6)
                        .help("\(issues) 首有待补项（缺歌词 / 缺封面 / 缺标签字段 / 读取失败，合并计数）")
                }
            }

            Button {
                state.openLibrary(.album(album.id))
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(album.title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .foregroundStyle(Color.primary)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .scaleEffect(hovering && !reduceMotion ? 1.03 : 1)
        .animation(.easeOut(duration: 0.18), value: hovering)
        .onHover { hovering = $0 }
        .zIndex(hovering ? 1 : 0)
    }

    private var subtitle: String {
        if let year = album.year {
            return "\(album.artist) · \(year)"
        }
        return album.artist
    }
}

// MARK: - 资料库：专辑详情

struct LibraryAlbumDetailView: View {
    @ObservedObject var state: AppState
    @ObservedObject var marker: NowPlayingMarker
    let albumID: String

    var body: some View {
        if let catalog = state.catalog, let album = catalog.album(id: albumID) {
            let resolver = state.coverResolver
            let tracks = state.onlyProblems ? album.tracks.filter(\.hasProblem) : album.tracks
            let trackIDs = tracks.map(\.relativePath)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    libraryBackButton("专辑") { state.openLibrary(.albums) }

                    HStack(alignment: .bottom, spacing: 22) {
                        CoverArtView(
                            key: "album:" + album.id,
                            load: { [album, resolver] in resolver?.coverImage(for: album) },
                            placeholderSeed: album.title,
                            placeholderLabel: String(album.title.prefix(1))
                        )
                        .frame(width: 164, height: 164)
                        .shadow(color: Color.black.opacity(0.35), radius: 14, y: 8)

                        VStack(alignment: .leading, spacing: 0) {
                            Text("专辑")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(.secondary)
                            Text(album.title)
                                .font(.system(size: 24, weight: .bold))
                                .lineLimit(2)
                                .padding(.top, 3)
                                .padding(.bottom, 8)

                            HStack(spacing: 6) {
                                Button {
                                    state.openLibrary(.artist(album.artistID))
                                } label: {
                                    Text(album.artist)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(Color.primary)
                                }
                                .buttonStyle(.plain)
                                .help("查看艺术家：\(album.artist)")

                                if let year = album.year {
                                    metaDot
                                    Text(String(year))
                                }
                                metaDot
                                Text("\(album.trackCount) 首")
                                metaDot
                                Text(formatLibraryDuration(album.totalDuration))
                            }
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)

                            LibraryPlayButtons(
                                isDisabled: trackIDs.isEmpty,
                                onPlay: { state.player.play(trackIDs: trackIDs, startAt: 0) },
                                onShuffle: { state.player.play(trackIDs: trackIDs.shuffled(), startAt: 0) }
                            )
                            .padding(.top, 14)
                        }
                    }
                    .padding(.bottom, 20)

                    librarySectionLabel("曲目")
                    if tracks.isEmpty {
                        libraryEmptyState(state.onlyProblems ? "这张专辑没有含待补项的曲目" : "这张专辑里没有可播放的曲目")
                    } else {
                        TrackListHeaderRow()
                        LazyVStack(spacing: 0) {
                            ForEach(Array(tracks.enumerated()), id: \.element.relativePath) { offset, track in
                                TrackRowView(
                                    track: track,
                                    rowIndex: offset + 1,
                                    isCurrent: marker.currentPath == track.relativePath,
                                    isPlaying: marker.isPlaying,
                                    showFolderPath: false,
                                    isFlashing: state.flashTrack == track.relativePath,
                                    onTap: {
                                        state.player.play(trackIDs: trackIDs, startAt: offset)
                                    }
                                )
                                .modifier(AddToPlaylistContextMenu(state: state, track: track))
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 20)
            }
            .id("library:album:" + album.id)
        }
    }
}

// MARK: - 资料库：艺术家网格

struct LibraryArtistsView: View {
    @ObservedObject var state: AppState
    @ObservedObject var marker: NowPlayingMarker

    var body: some View {
        if let catalog = state.catalog {
            let visible = state.onlyProblems ? catalog.artists.filter(\.hasProblem) : catalog.artists
            let albumCount = visible.reduce(0) { $0 + $1.albums.count }
            let trackCount = visible.reduce(0) { $0 + $1.trackCount }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .lastTextBaseline, spacing: 8) {
                        Text("艺术家")
                            .font(.system(size: 22, weight: .bold))
                        Text("\(visible.count) 位 · \(albumCount) 张专辑 · \(trackCount) 首曲目")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        if state.onlyProblems {
                            OnlyProblemsChip(state: state)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.bottom, 16)

                    if visible.isEmpty {
                        libraryEmptyState(state.onlyProblems ? "没有含待补项的艺术家" : "曲库里还没有可用的艺术家")
                    } else {
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 148, maximum: 176), spacing: 18, alignment: .top)],
                            alignment: .leading,
                            spacing: 22
                        ) {
                            ForEach(visible, id: \.id) { artist in
                                LibraryArtistCard(state: state, artist: artist)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 20)
            }
            .id("library:artists")
        }
    }
}

private struct LibraryArtistCard: View {
    @ObservedObject var state: AppState
    let artist: LibraryArtist
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            state.openLibrary(.artist(artist.id))
        } label: {
            VStack(spacing: 0) {
                LibraryArtistMosaic(artist: artist, resolver: state.coverResolver, diameter: 128)
                    .shadow(color: Color.black.opacity(hovering ? 0.42 : 0.25), radius: hovering ? 14 : 8, y: hovering ? 8 : 4)
                    .scaleEffect(hovering && !reduceMotion ? 1.03 : 1)
                    .animation(.easeOut(duration: 0.18), value: hovering)
                Text(artist.name)
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.primary)
                    .padding(.top, 10)
                Text("\(artist.albums.count) 张专辑 · \(artist.trackCount) 首")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

// MARK: - 资料库：艺术家详情

struct LibraryArtistDetailView: View {
    @ObservedObject var state: AppState
    @ObservedObject var marker: NowPlayingMarker
    let artistID: String
    @State private var showAllSongs = false

    var body: some View {
        if let catalog = state.catalog, let artist = catalog.artist(id: artistID) {
            let albums = state.onlyProblems ? artist.albums.filter(\.hasProblem) : artist.albums
            let allTracks = state.onlyProblems ? artist.albums.flatMap(\.tracks).filter(\.hasProblem) : artist.albums.flatMap(\.tracks)
            let trackIDs = allTracks.map(\.relativePath)
            let visibleTracks = showAllSongs ? allTracks : Array(allTracks.prefix(10))
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    libraryBackButton("艺术家") { state.openLibrary(.artists) }

                    HStack(alignment: .center, spacing: 20) {
                        LibraryArtistMosaic(artist: artist, resolver: state.coverResolver, diameter: 116)
                            .shadow(color: Color.black.opacity(0.25), radius: 8, y: 4)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("艺术家")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(.secondary)
                            Text(artist.name)
                                .font(.system(size: 24, weight: .bold))
                                .lineLimit(2)
                                .padding(.top, 3)
                                .padding(.bottom, 6)
                            HStack(spacing: 6) {
                                Text("\(artist.albums.count) 张专辑")
                                metaDot
                                Text("\(artist.trackCount) 首曲目")
                            }
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)

                            LibraryPlayButtons(
                                isDisabled: trackIDs.isEmpty,
                                onPlay: { state.player.play(trackIDs: trackIDs, startAt: 0) },
                                onShuffle: { state.player.play(trackIDs: trackIDs.shuffled(), startAt: 0) }
                            )
                            .padding(.top, 14)
                        }
                    }
                    .padding(.bottom, 20)

                    librarySectionLabel("专辑")
                    if albums.isEmpty {
                        libraryEmptyState(state.onlyProblems ? "这位艺术家没有含待补项的专辑" : "这位艺术家还没有专辑")
                    } else {
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 132, maximum: 152), spacing: 16, alignment: .top)],
                            alignment: .leading,
                            spacing: 18
                        ) {
                            ForEach(albums, id: \.id) { album in
                                LibraryAlbumCard(state: state, album: album)
                            }
                        }
                        .padding(.bottom, 8)
                    }

                    librarySectionLabel("歌曲")
                        .padding(.top, 10)
                    if allTracks.isEmpty {
                        libraryEmptyState(state.onlyProblems ? "这位艺术家没有含待补项的曲目" : "这位艺术家还没有歌曲")
                    } else {
                        TrackListHeaderRow()
                        LazyVStack(spacing: 0) {
                            ForEach(Array(visibleTracks.enumerated()), id: \.element.relativePath) { offset, track in
                                TrackRowView(
                                    track: track,
                                    rowIndex: offset + 1,
                                    isCurrent: marker.currentPath == track.relativePath,
                                    isPlaying: marker.isPlaying,
                                    showFolderPath: true,
                                    isFlashing: false,
                                    onTap: {
                                        state.player.play(trackIDs: trackIDs, startAt: offset)
                                    }
                                )
                                .modifier(AddToPlaylistContextMenu(state: state, track: track))
                            }
                        }
                        if allTracks.count > 10 {
                            Button {
                                showAllSongs.toggle()
                            } label: {
                                Text(showAllSongs ? "收起" : "显示全部 \(allTracks.count) 首")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(Color.accentColor)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 8)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 20)
            }
            .id("library:artist:" + artist.id)
            .onChange(of: artistID) { _, _ in showAllSongs = false }
        }
    }
}

// MARK: - 资料库：全部歌曲

struct LibrarySongsView: View {
    @ObservedObject var state: AppState
    @ObservedObject var marker: NowPlayingMarker

    var body: some View {
        if let catalog = state.catalog {
            let all = catalog.songs
            let tracks = state.onlyProblems ? all.filter(\.hasProblem) : all
            let trackIDs = tracks.map(\.relativePath)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .lastTextBaseline, spacing: 8) {
                        Text("歌曲")
                            .font(.system(size: 22, weight: .bold))
                        Text("\(tracks.count) 首曲目")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        if state.onlyProblems {
                            OnlyProblemsChip(state: state)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.bottom, 12)

                    if tracks.isEmpty {
                        libraryEmptyState(state.onlyProblems ? "没有含待补项的曲目" : "曲库里还没有可播放的曲目")
                    } else {
                        TrackListHeaderRow()
                        LazyVStack(spacing: 0) {
                            ForEach(Array(tracks.enumerated()), id: \.element.relativePath) { offset, track in
                                TrackRowView(
                                    track: track,
                                    rowIndex: offset + 1,
                                    isCurrent: marker.currentPath == track.relativePath,
                                    isPlaying: marker.isPlaying,
                                    showFolderPath: true,
                                    isFlashing: false,
                                    onTap: {
                                        state.player.play(trackIDs: trackIDs, startAt: offset)
                                    }
                                )
                                .modifier(AddToPlaylistContextMenu(state: state, track: track))
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 20)
            }
            .id("library:songs")
        }
    }
}

// MARK: - 共用小件

/// 上/左两排圆角拼贴的艺术家头像：本地没有艺人照片，用前 4 张专辑封面拼成圆形；不足 4 张补渐变占位。
struct LibraryArtistMosaic: View {
    let artist: LibraryArtist
    let resolver: CoverResolver?
    var diameter: CGFloat = 128

    var body: some View {
        let albums = artist.mosaicAlbums
        let tile = diameter / 2
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                tileView(index: 0, albums: albums, size: tile)
                tileView(index: 1, albums: albums, size: tile)
            }
            HStack(spacing: 0) {
                tileView(index: 2, albums: albums, size: tile)
                tileView(index: 3, albums: albums, size: tile)
            }
        }
        .frame(width: diameter, height: diameter)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Color.white.opacity(0.10)))
    }

    @ViewBuilder
    private func tileView(index: Int, albums: [LibraryAlbum], size: CGFloat) -> some View {
        if albums.indices.contains(index) {
            let album = albums[index]
            CoverArtView(
                key: "mosaic:\(artist.id):\(index):\(album.id)",
                load: { [album, resolver] in resolver?.coverImage(for: album) },
                placeholderSeed: artist.name,
                placeholderLabel: index == 0 ? String(artist.name.prefix(1)) : nil,
                cornerRadius: 0
            )
            .frame(width: size, height: size)
        } else {
            ZStack {
                LinearGradient(
                    colors: [
                        Color(hue: coverHue(for: artist.name), saturation: 0.42, brightness: 0.40),
                        Color(hue: (coverHue(for: artist.name) + 0.10).truncatingRemainder(dividingBy: 1), saturation: 0.48, brightness: 0.24)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                if index == 0 {
                    Text(String(artist.name.prefix(1)))
                        .font(.system(size: size * 0.36, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white.opacity(0.35))
                }
            }
            .frame(width: size, height: size)
        }
    }
}

/// 专辑详情 / 艺术家详情共用的「播放 / 随机播放」按钮组。
private struct LibraryPlayButtons: View {
    let isDisabled: Bool
    let onPlay: () -> Void
    let onShuffle: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onPlay) {
                Label("播放", systemImage: "play.fill")
                    .font(.system(size: 12.5, weight: .semibold))
                    .padding(.horizontal, 14)
                    .frame(height: 30)
                    .background(Color.accentColor, in: Capsule())
                    .foregroundStyle(Color.white)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(isDisabled)
            .opacity(isDisabled ? 0.45 : 1)
            .help("从第一首开始播放")

            Button(action: onShuffle) {
                Label("随机播放", systemImage: "shuffle")
                    .font(.system(size: 12.5, weight: .semibold))
                    .padding(.horizontal, 14)
                    .frame(height: 30)
                    .background(Color.primary.opacity(0.08), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.10)))
                    .foregroundStyle(Color.primary)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(isDisabled)
            .opacity(isDisabled ? 0.45 : 1)
            .help("打乱顺序播放")
        }
    }
}

private var metaDot: some View {
    Text("·").foregroundStyle(.tertiary)
}

private func librarySectionLabel(_ text: String) -> some View {
    Text(text)
        .font(.system(size: 11.5, weight: .bold))
        .foregroundStyle(.secondary)
        .padding(.top, 12)
        .padding(.bottom, 8)
}

private func libraryBackButton(_ title: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        HStack(spacing: 3) {
            Image(systemName: "chevron.left")
                .font(.system(size: 10, weight: .semibold))
            Text(title)
                .font(.system(size: 12))
        }
        .foregroundStyle(.secondary)
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .help("返回\(title)")
}

private func libraryEmptyState(_ text: String) -> some View {
    Text(text)
        .font(.callout)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.vertical, 40)
}

private func formatLibraryDuration(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds > 0 else { return "0:00" }
    let total = Int(seconds.rounded())
    let minutes = total / 60
    let secs = total % 60
    if minutes >= 60 {
        return String(format: "%d:%02d:%02d", minutes / 60, minutes % 60, secs)
    }
    return String(format: "%d:%02d", minutes, secs)
}
