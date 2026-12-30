import SwiftUI
import PlayerCore

/// 歌单编辑视图（方案 B）：改名、拖拽排序、移除行；点「保存」才写卡上 `_explaylist_data/<歌单名>.m3u`。
struct PlaylistEditorView: View {
    @ObservedObject var state: AppState
    @State private var showPicker = false

    var body: some View {
        if let draft = state.playlistDraft {
            VStack(alignment: .leading, spacing: 0) {
                header(draft: draft)
                Divider()
                if draft.rows.isEmpty {
                    emptyState
                } else {
                    rowList(draft: draft)
                }
                Divider()
                HStack(spacing: 8) {
                    Button {
                        showPicker = true
                    } label: {
                        Label("添加曲目…", systemImage: "plus")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("从全曲库搜索并追加到歌单末尾")
                    Spacer()
                    Text("当前 \(draft.rows.count) 首")
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
            }
            .sheet(isPresented: $showPicker) {
                TrackPickerSheet(state: state)
            }
        }
    }

    private func header(draft: PlaylistDraft) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                TextField("歌单名", text: Binding(
                    get: { state.playlistDraft?.name ?? "" },
                    set: { state.updateDraftName($0) }
                ))
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 240)
                if draft.isDirty {
                    Text("未保存")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.orange)
                }
                Spacer(minLength: 0)
                Button("取消") { state.cancelEditingPlaylist() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Button("保存") { state.saveEditingPlaylist() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }
            Text("\(PlaylistReader.folderName)/\(PlaylistWriter.fileName(forName: draft.name))")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            Text("保存后写入卡上 m3u；在设备上「全选删除歌单」再点「导入歌单」生效。拖拽行可调整顺序，移除行不会删除音频文件。")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Text("这个歌单还没有曲目")
                .font(.callout)
                .foregroundStyle(.secondary)
            Text("点下方「添加曲目…」从全曲库挑选；不能保存空歌单")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func rowList(draft: PlaylistDraft) -> some View {
        List {
            ForEach(Array(draft.rows.enumerated()), id: \.offset) { index, row in
                HStack(spacing: 10) {
                    Text("\(index + 1)")
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundStyle(.tertiary)
                        .frame(width: 24, alignment: .trailing)
                    rowContent(row)
                    Spacer(minLength: 8)
                    Button {
                        state.removeDraftRow(at: index)
                    } label: {
                        Image(systemName: "minus.circle")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("从歌单移除（不删除音频文件）")
                }
                .padding(.vertical, 2)
                .contentShape(Rectangle())
                .listRowSeparator(.hidden)
            }
            .onMove { offsets, destination in
                state.moveDraftRows(fromOffsets: offsets, toOffset: destination)
            }
        }
        .listStyle(.plain)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func rowContent(_ row: PlaylistDraft.Row) -> some View {
        if let relative = row.relativePath {
            if let track = trackByPath[relative] {
                VStack(alignment: .leading, spacing: 1) {
                    Text(track.title ?? track.fileName)
                        .font(.system(size: 12.5))
                        .lineLimit(1)
                    Text(track.artist ?? relative)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                        Text("不在曲库中")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    Text(relative)
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
        } else {
            Text(row.rawLine)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private var trackByPath: [String: Track] {
        Dictionary(uniqueKeysWithValues: (state.index?.tracks ?? []).map { ($0.relativePath, $0) })
    }
}

/// 添加曲目弹窗：搜索全曲库，点行尾 + 追加到草稿末尾（允许重复添加，已在歌单会标注）。
private struct TrackPickerSheet: View {
    @ObservedObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("添加曲目到歌单")
                    .font(.system(size: 14, weight: .bold))
                Spacer()
                Button("完成") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 8)

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.secondary)
                TextField("搜索标题、歌手、专辑或文件名", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
            }
            .padding(.horizontal, 9)
            .frame(height: 28)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.primary.opacity(0.1)))
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            Divider()

            if trimmedQuery.isEmpty {
                Text("输入关键词搜索全曲库，点行尾 + 追加到歌单末尾")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if hits.isEmpty {
                Text("没有找到匹配的曲目")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(hits.enumerated()), id: \.element.relativePath) { index, track in
                            HStack(spacing: 10) {
                                Text("\(index + 1)")
                                    .font(.system(size: 10.5).monospacedDigit())
                                    .foregroundStyle(.tertiary)
                                    .frame(width: 32, alignment: .trailing)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(track.title ?? track.fileName)
                                        .font(.system(size: 12.5))
                                        .lineLimit(1)
                                    Text(track.relativePath)
                                        .font(.system(size: 10))
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                Spacer(minLength: 8)
                                if inDraft(track) {
                                    Text("已在歌单")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                }
                                Button {
                                    state.addTrackToDraft(track)
                                } label: {
                                    Image(systemName: "plus.circle")
                                        .font(.system(size: 14))
                                        .foregroundStyle(Color.accentColor)
                                }
                                .buttonStyle(.plain)
                                .help("追加到歌单末尾")
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 5)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
        }
        .frame(width: 640, height: 480)
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hits: [Track] {
        let needle = trimmedQuery.lowercased()
        guard !needle.isEmpty else { return [] }
        return (state.index?.tracks ?? []).filter { track in
            [track.title, track.artist, track.album, track.fileName, track.relativePath]
                .compactMap { $0 }
                .joined(separator: "\u{1}")
                .lowercased()
                .contains(needle)
        }
    }

    private func inDraft(_ track: Track) -> Bool {
        state.playlistDraft?.rows.contains(where: { $0.relativePath == track.relativePath }) ?? false
    }
}
