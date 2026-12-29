import SwiftUI
import PlayerCore

/// 主区：按当前状态在三种视图间切换——问题类别列表 / 搜索结果 / 目录视图。
struct ContentAreaView: View {
    @ObservedObject var state: AppState
    @ObservedObject var marker: NowPlayingMarker

    var body: some View {
        Group {
            if let category = state.problemCategory {
                ProblemListView(state: state, marker: marker, category: category)
            } else {
                let query = state.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !query.isEmpty {
                    SearchListView(state: state, marker: marker, query: query)
                } else {
                    FolderContentView(state: state, marker: marker)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

// MARK: - 目录视图（子目录网格 + 曲目列表 + 「定位」滚动高亮）

private struct FolderContentView: View {
    @ObservedObject var state: AppState
    @ObservedObject var marker: NowPlayingMarker

    var body: some View {
        if let index = state.index {
            let node = state.currentFolder ?? index.root
            let children = state.onlyProblems ? node.children.filter { $0.problemTrackCount > 0 } : node.children
            let tracks = state.onlyProblems ? node.tracks.filter(\.hasProblem) : node.tracks
            let key = "folder:" + state.currentPath.joined(separator: "/")
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        BreadcrumbBar(state: state, rootName: index.rootName, path: state.currentPath)
                        metaLine(node: node, childrenCount: children.count, tracksCount: tracks.count)

                        if children.isEmpty && tracks.isEmpty {
                            emptyState(state.onlyProblems ? "这个目录里没有符合条件的子目录或曲目" : "这个目录里没有可播放的音频文件")
                        } else {
                            if !children.isEmpty {
                                sectionLabel(state.currentPath.isEmpty ? "艺术家 / 目录" : "子目录")
                                LazyVGrid(
                                    columns: [GridItem(.adaptive(minimum: 148, maximum: 176), spacing: 18, alignment: .top)],
                                    alignment: .leading,
                                    spacing: 20
                                ) {
                                    ForEach(children, id: \.relativePath) { child in
                                        FolderCardView(node: child, resolver: state.coverResolver) {
                                            state.navigate(to: state.currentPath + [child.name])
                                        }
                                    }
                                }
                            }
                            if !tracks.isEmpty {
                                sectionLabel("曲目")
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
                                                state.player.play(trackIDs: tracks.map(\.relativePath), startAt: offset)
                                            }
                                        )
                                        .id(track.relativePath)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 20)
                }
                .id(key)
                .onAppear { scrollToFlash(proxy) }
                .onChange(of: state.flashTrack) { _, newValue in
                    if newValue != nil { scrollToFlash(proxy) }
                }
            }
        }
    }

    private func metaLine(node: FolderNode, childrenCount: Int, tracksCount: Int) -> some View {
        let text: String
        if !node.children.isEmpty && !node.tracks.isEmpty {
            text = "\(childrenCount) 个子目录 · \(tracksCount) 首曲目"
        } else if !node.children.isEmpty {
            text = "\(childrenCount) 个子目录 · 共 \(node.totalTrackCount) 首"
        } else {
            text = "\(tracksCount) 首曲目"
        }
        return HStack(spacing: 8) {
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            if state.onlyProblems {
                OnlyProblemsChip(state: state)
            }
            Spacer(minLength: 0)
        }
        .padding(.bottom, 8)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5, weight: .bold))
            .foregroundStyle(.secondary)
            .padding(.top, 12)
            .padding(.bottom, 8)
    }

    private func emptyState(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 40)
    }

    private func scrollToFlash(_ proxy: ScrollViewProxy) {
        guard let target = state.flashTrack else { return }
        DispatchQueue.main.async {
            withAnimation(.easeInOut(duration: 0.25)) {
                proxy.scrollTo(target, anchor: .center)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                state.clearFlash(target)
            }
        }
    }
}

// MARK: - 面包屑与筛选提示

private struct BreadcrumbBar: View {
    @ObservedObject var state: AppState
    let rootName: String
    let path: [String]

    var body: some View {
        HStack(spacing: 5) {
            Button(rootName) { state.navigate(to: []) }
                .buttonStyle(.plain)
                .foregroundStyle(path.isEmpty ? Color.primary : Color.secondary)
                .fontWeight(path.isEmpty ? .semibold : .regular)
                .lineLimit(1)
            ForEach(Array(path.enumerated()), id: \.offset) { index, segment in
                Image(systemName: "chevron.right")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(.tertiary)
                if index == path.count - 1 {
                    Text(segment)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                } else {
                    Button(segment) { state.navigate(to: Array(path.prefix(index + 1))) }
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .font(.system(size: 12))
        .padding(.bottom, 4)
    }
}

private struct OnlyProblemsChip: View {
    @ObservedObject var state: AppState

    var body: some View {
        Button {
            state.onlyProblems = false
        } label: {
            Text("已筛选：只看有问题的曲目 ×")
                .font(.system(size: 11))
                .foregroundStyle(Color.orange)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(Color.orange.opacity(0.15), in: Capsule())
        }
        .buttonStyle(.plain)
        .help("点击取消筛选")
    }
}

// MARK: - 目录卡片

private struct FolderCardView: View {
    let node: FolderNode
    let resolver: CoverResolver?
    let onOpen: () -> Void

    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let issues = node.problemTrackCount
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .topTrailing) {
                    CoverArtView(
                        key: "card:" + node.relativePath,
                        load: { [resolver, node] in resolver?.coverImage(for: node) },
                        placeholderSeed: node.name,
                        placeholderLabel: String(node.name.prefix(1))
                    )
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
                .aspectRatio(1, contentMode: .fit)
                .shadow(color: Color.black.opacity(hovering ? 0.35 : 0), radius: hovering ? 12 : 0, y: hovering ? 6 : 0)

                Text(node.name)
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(Color.primary)

                Text("\(node.totalTrackCount) 首")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
            .scaleEffect(hovering && !reduceMotion ? 1.03 : 1)
            .animation(.easeOut(duration: 0.18), value: hovering)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .zIndex(hovering ? 1 : 0)
    }
}

// MARK: - 搜索结果

private struct SearchListView: View {
    @ObservedObject var state: AppState
    @ObservedObject var marker: NowPlayingMarker
    let query: String

    var body: some View {
        let needle = query.lowercased()
        let hits: [Track] = (state.index?.tracks ?? []).filter { track in
            if state.onlyProblems && !track.hasProblem { return false }
            return [track.title, track.artist, track.album, track.fileName, track.relativePath]
                .compactMap { $0 }
                .joined(separator: "\u{1}")
                .lowercased()
                .contains(needle)
        }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text("搜索：\(query)")
                        .font(.system(size: 15, weight: .bold))
                        .lineLimit(1)
                    Text("\(hits.count) 个结果")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    if state.onlyProblems {
                        OnlyProblemsChip(state: state)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.bottom, 10)

                if hits.isEmpty {
                    Text("没有找到匹配的曲目")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 40)
                } else {
                    TrackListHeaderRow()
                    LazyVStack(spacing: 0) {
                        ForEach(Array(hits.enumerated()), id: \.element.relativePath) { offset, track in
                            TrackRowView(
                                track: track,
                                rowIndex: offset + 1,
                                isCurrent: marker.currentPath == track.relativePath,
                                isPlaying: marker.isPlaying,
                                showFolderPath: true,
                                isFlashing: false,
                                onTap: {
                                    state.player.play(trackIDs: hits.map(\.relativePath), startAt: offset)
                                }
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 20)
        }
        .id("search:" + query)
    }
}

// MARK: - 问题类别列表（问题面板点类别后进来）

private struct ProblemListView: View {
    @ObservedObject var state: AppState
    @ObservedObject var marker: NowPlayingMarker
    let category: ProblemCategory

    var body: some View {
        let hits = (state.index?.tracks ?? []).filter { category.matches($0) }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    state.clearProblemCategory()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left").font(.system(size: 10, weight: .semibold))
                        Text("返回目录").font(.system(size: 12))
                    }
                    .foregroundStyle(Color.secondary)
                }
                .buttonStyle(.plain)
                .padding(.bottom, 8)

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("问题 · \(category.displayName)")
                        .font(.system(size: 15, weight: .bold))
                    Text("\(hits.count) 首")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                Text(explanation)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
                    .padding(.bottom, 10)

                if hits.isEmpty {
                    Text("这一类目前没有问题")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 40)
                } else {
                    TrackListHeaderRow()
                    LazyVStack(spacing: 0) {
                        ForEach(Array(hits.enumerated()), id: \.element.relativePath) { offset, track in
                            TrackRowView(
                                track: track,
                                rowIndex: offset + 1,
                                isCurrent: marker.currentPath == track.relativePath,
                                isPlaying: marker.isPlaying,
                                showFolderPath: true,
                                isFlashing: false,
                                onTap: {
                                    state.player.play(trackIDs: hits.map(\.relativePath), startAt: offset)
                                }
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 20)
        }
        .id("problem:" + category.rawValue)
    }

    private var explanation: String {
        switch category {
        case .title, .artist, .album, .year, .trackNumber, .genre:
            let field = String(category.displayName.dropFirst())
            return "缺少「\(field)」标签（空串、纯空白、字面值 None 都算缺失）"
        case .cover:
            return "既没有内嵌封面，所在目录里也没有 jpg"
        case .lyrics:
            return "同目录里没有与音频同名的 .lrc 文件"
        case .untagged:
            return "六项标签一个都没有（读取失败的不算在这一类）"
        case .parseIssue:
            return "文件里有标签结构，但解析器读不出来"
        }
    }
}
