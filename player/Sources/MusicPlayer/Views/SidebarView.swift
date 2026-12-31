import SwiftUI
import PlayerCore

/// 侧栏：曲库信息 + 目录树 + 底部常驻「问题 N ›」胶囊（点开问题面板）。
struct SidebarView: View {
    @ObservedObject var state: AppState
    @State private var expanded: Set<String> = []

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    if state.index != nil {
                        sectionLabel("资料库")
                            .padding(.top, 2)
                        SidebarLibraryRow(
                            state: state,
                            section: .albums,
                            icon: "square.stack",
                            title: "专辑",
                            count: state.catalog?.albums.count,
                            help: "专辑：按目录聚合的封面墙（首屏）"
                        )
                        SidebarLibraryRow(
                            state: state,
                            section: .artists,
                            icon: "person.2",
                            title: "艺术家",
                            count: state.catalog?.artists.count,
                            help: "艺术家：按歌手标签聚合（本地无艺人照片，用 2×2 专辑封面拼贴）"
                        )
                        SidebarLibraryRow(
                            state: state,
                            section: .songs,
                            icon: "music.note",
                            title: "歌曲",
                            count: state.catalog?.songs.count,
                            help: "歌曲：全库曲目表"
                        )
                        Divider()
                            .padding(.vertical, 6)

                        HStack(spacing: 4) {
                            sectionLabel("歌单")
                            Spacer(minLength: 0)
                            Button {
                                state.requestNewPlaylist()
                            } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 16, height: 16)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("新建歌单（保存时写入卡上 \(PlaylistReader.folderName)/<歌单名>.m3u）")
                        }
                        .padding(.horizontal, 5)
                        .padding(.bottom, 2)
                        if state.playlists.isEmpty {
                            Text("还没有歌单，点 + 新建")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                        }
                        ForEach(state.playlists, id: \.fileName) { playlist in
                            SidebarPlaylistRow(state: state, playlist: playlist)
                        }
                        Divider()
                            .padding(.vertical, 6)

                        sectionLabel("文件夹")
                            .padding(.bottom, 2)
                    }
                    if let index = state.index {
                        ForEach(index.root.children, id: \.relativePath) { child in
                            SidebarNodeView(
                                state: state,
                                node: child,
                                path: [child.name],
                                depth: 0,
                                expanded: $expanded
                            )
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            footer
        }
        // 原生 .sidebar 材质：窗口透明（见 WindowChromeConfigurator），透出桌面壁纸 / 随深浅色自动适配
        .background {
            VisualEffectView(material: .sidebar, blendingMode: .behindWindow)
                .ignoresSafeArea()
        }
        .onAppear { expandAncestors(of: state.currentPath) }
        .onChange(of: state.currentPath) { _, newPath in
            expandAncestors(of: newPath)
        }
    }

    private var header: some View {
        HStack(spacing: 9) {
            ZStack {
                RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.08))
                Image(systemName: "externaldrive")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
            }
            .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(state.index?.rootName ?? "曲库")
                    .font(.system(size: 13, weight: .bold))
                    .lineLimit(1)
                Text(state.index?.rootPath ?? "")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 0)
            Menu {
                Button("重新扫描") { state.rescan() }
                Toggle("启动时检查更新", isOn: $state.isStartupCheckUpdatesEnabled)
                Divider()
                Button("选择其他文件夹…") { state.chooseLibrary() }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.secondary)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("曲库操作：重新扫描 / 启动时检查更新 / 选择其他文件夹")
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var footer: some View {
        VStack(spacing: 0) {
            if let refresh = state.backgroundRefresh {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.mini)
                    Text(refreshSummary(refresh))
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .help(refreshHelp(refresh))
            }
            problemButton
        }
    }

    /// 后台刷新进度小字（阶段 1 枚举目录期间还没有进度，只显示「后台刷新中…」）。
    private func refreshSummary(_ refresh: AppState.BackgroundRefresh) -> String {
        if let p = refresh.progress, p.filesFound > 0 {
            return "后台刷新中 \(p.filesProcessed)/\(p.filesFound)"
        }
        return "后台刷新中…"
    }

    private func refreshHelp(_ refresh: AppState.BackgroundRefresh) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm"
        var parts = ["后台刷新：不挡界面，完成只换数据（不重置导航 / 搜索 / 播放）"]
        parts.append("首屏缓存生成于 \(formatter.string(from: refresh.sourceGeneratedAt))")
        if let stats = state.lastScanStats {
            parts.append(String(
                format: "上次扫描：总 %.2fs（枚举 %.2fs · 读头 %.2fs；命中 %d · 读头 %d）",
                stats.elapsedSeconds, stats.enumerateSeconds, stats.headerSeconds,
                stats.cacheHits, stats.headerReads
            ))
        }
        return parts.joined(separator: "\n")
    }

    private var problemButton: some View {
        let count = state.problemSummary?.problemTrackCount ?? 0
        return Button {
            state.showProblemPanel.toggle()
        } label: {
            HStack(spacing: 7) {
                Circle().fill(Color.orange).frame(width: 8, height: 8)
                Text("问题").font(.system(size: 12))
                Text("\(count)")
                    .font(.system(size: 12, weight: .bold).monospacedDigit())
                    .foregroundStyle(Color.orange)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.orange.opacity(0.30)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("点击打开问题面板：缺歌词、缺封面、标签字段缺失、读取失败，全部合并计数（按曲目去重）")
        .padding(10)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .bold))
            .foregroundStyle(.secondary)
    }

    private func expandAncestors(of path: [String]) {
        guard !path.isEmpty else { return }
        for length in 1...path.count {
            expanded.insert(path.prefix(length).joined(separator: "/"))
        }
    }
}

/// 目录树节点（递归）：展开/折叠 + 点击导航。
private struct SidebarNodeView: View {
    @ObservedObject var state: AppState
    let node: FolderNode
    let path: [String]
    let depth: Int
    @Binding var expanded: Set<String>

    private var key: String { path.joined(separator: "/") }
    private var hasChildren: Bool { !node.children.isEmpty }
    private var isExpanded: Bool { expanded.contains(key) }
    private var isActive: Bool {
        let browsing = state.problemCategory == nil
            && state.playlistDraft == nil
            && state.libraryRoute == .folders
            && state.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return browsing && state.selectedPlaylist == nil && state.currentPath == path
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 2) {
                if hasChildren {
                    Button {
                        if isExpanded { expanded.remove(key) } else { expanded.insert(key) }
                    } label: {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 14, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else {
                    Color.clear.frame(width: 14, height: 22)
                }

                Button {
                    state.navigate(to: path)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: hasChildren ? "folder.fill" : "music.note")
                            .font(.system(size: 11))
                            .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
                            .frame(width: 14)
                        Text(node.name)
                            .font(.system(size: 12.5, weight: isActive ? .semibold : .regular))
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text("\(node.totalTrackCount)")
                            .font(.system(size: 10).monospacedDigit())
                            .foregroundStyle(.tertiary)
                    }
                    .foregroundStyle(isActive ? Color.primary : Color.secondary)
                    .padding(.vertical, 4)
                    .padding(.horizontal, 5)
                    .background(isActive ? Color.accentColor.opacity(0.16) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.leading, CGFloat(depth) * 12)

            if hasChildren && isExpanded {
                ForEach(node.children, id: \.relativePath) { child in
                    SidebarNodeView(
                        state: state,
                        node: child,
                        path: path + [child.name],
                        depth: depth + 1,
                        expanded: $expanded
                    )
                }
            }
        }
    }
}

/// 侧栏「资料库」行（专辑 / 艺术家 / 歌曲）：样式对齐目录行与歌单行。
private struct SidebarLibraryRow: View {
    @ObservedObject var state: AppState
    let section: AppState.LibrarySection
    let icon: String
    let title: String
    let count: Int?
    let help: String

    private var isActive: Bool { state.highlightedLibrarySection == section }

    var body: some View {
        Button {
            switch section {
            case .albums: state.openLibrary(.albums)
            case .artists: state.openLibrary(.artists)
            case .songs: state.openLibrary(.songs)
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11))
                    .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
                    .frame(width: 14)
                Text(title)
                    .font(.system(size: 12.5, weight: isActive ? .semibold : .regular))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let count {
                    Text("\(count)")
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
            }
            .foregroundStyle(isActive ? Color.primary : Color.secondary)
            .padding(.vertical, 4)
            .padding(.horizontal, 5)
            .background(isActive ? Color.accentColor.opacity(0.16) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

/// 侧栏歌单行：来自卡根 `_explaylist_data/*.m3u`，样式对齐目录行；右键删除，点击打开（编辑中显示铅笔）。
private struct SidebarPlaylistRow: View {
    @ObservedObject var state: AppState
    let playlist: Playlist

    private var isActive: Bool {
        let browsing = state.problemCategory == nil
            && state.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return browsing && state.selectedPlaylist == playlist.fileName
    }

    private var isEditing: Bool {
        state.playlistDraft?.originalFileName == playlist.fileName
    }

    var body: some View {
        Button {
            state.openPlaylist(fileName: playlist.fileName)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 11))
                    .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
                    .frame(width: 14)
                Text(playlist.name)
                    .font(.system(size: 12.5, weight: isActive ? .semibold : .regular))
                    .lineLimit(1)
                if isEditing {
                    Image(systemName: "pencil")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }
                Spacer(minLength: 4)
                Text("\(state.resolvedPlaylists[playlist.fileName]?.playableCount ?? 0)")
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
            .foregroundStyle(isActive ? Color.primary : Color.secondary)
            .padding(.vertical, 4)
            .padding(.horizontal, 5)
            .background(isActive ? Color.accentColor.opacity(0.16) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("删除…") { state.requestDeletePlaylist(fileName: playlist.fileName) }
        }
        .help("歌单：\(PlaylistReader.folderName)/\(playlist.fileName)（点击查看；右键删除）")
    }
}
