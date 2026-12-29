import SwiftUI
import PlayerCore

/// 曲目行（目录列表 / 搜索结果 / 问题类别列表共用）。
/// 问题可见性（合并口径）：
/// - 读取失败 → 灰色斜体文件名 + 红色警告角标（悬停看原因）
/// - 缺标题 → 灰色斜体文件名 + 橙色 tagslash 角标（悬停看缺哪些）
/// - 标题正常但有其它待补项（缺歌词 / 封面 / 字段）→ 标题后小圆点（悬停看缺哪些）
struct TrackRowView: View {
    let track: Track
    /// 当前显示列表里的位置（1 起；目录曲目 / 搜索结果 / 问题类别各自从 1 排，筛掉的行不占号）。
    let rowIndex: Int
    let isCurrent: Bool
    let isPlaying: Bool
    let showFolderPath: Bool
    let isFlashing: Bool
    let onTap: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                Group {
                    if isCurrent {
                        Image(systemName: isPlaying ? "speaker.wave.2.fill" : "speaker.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.accentColor)
                    } else {
                        // 播放中的行序号让位给喇叭（Spotify 式），其余行显示列表内序号。
                        Text("\(rowIndex)")
                            .font(.system(size: 10.5).monospacedDigit())
                            .foregroundStyle(.tertiary)
                    }
                }
                .frame(width: 22)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        titleContent
                    }
                    if showFolderPath {
                        Text(folderPathText)
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(track.artist ?? "—")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(width: 132, alignment: .leading)

                Text(track.duration.map(formatDuration) ?? "–:–")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 40, alignment: .trailing)

                Text(track.format.rawValue.uppercased())
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.secondary.opacity(0.35)))
                    .frame(width: 38)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, showFolderPath ? 5 : 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(background, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeInOut(duration: 0.2), value: isFlashing)
    }

    @ViewBuilder
    private var titleContent: some View {
        if let issue = track.parseIssue {
            Text(track.fileName)
                .font(.system(size: 12))
                .italic()
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10))
                .foregroundStyle(.red)
                .help("读取失败：\(issue)（点击行仍可尝试播放）")
        } else if let title = track.title {
            Text(title)
                .font(.system(size: 12.5, weight: isCurrent ? .semibold : .regular))
                .lineLimit(1)
            let labels = track.problemLabels
            if !labels.isEmpty {
                Image(systemName: "circle.fill")
                    .font(.system(size: 5))
                    .foregroundStyle(Color.orange.opacity(0.85))
                    .help("缺：\(labels.joined(separator: "、"))")
            }
        } else {
            Text(track.fileName)
                .font(.system(size: 12))
                .italic()
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Image(systemName: "tag.slash")
                .font(.system(size: 10))
                .foregroundStyle(.orange)
                .help("缺：\(track.problemLabels.joined(separator: "、"))")
        }
    }

    private var folderPathText: String {
        let parts = track.relativePath.split(separator: "/").dropLast()
        return parts.isEmpty ? "/" : parts.joined(separator: " / ")
    }

    private var background: Color {
        if isFlashing { return Color.yellow.opacity(0.28) }
        if isCurrent { return Color.accentColor.opacity(0.14) }
        if hovering { return Color.primary.opacity(0.05) }
        return .clear
    }
}

/// 曲目列表表头（列宽与 TrackRowView 对齐）。
struct TrackListHeaderRow: View {
    var body: some View {
        HStack(spacing: 10) {
            Text("#").frame(width: 22, alignment: .center)
            Text("标题").frame(maxWidth: .infinity, alignment: .leading)
            Text("歌手").frame(width: 132, alignment: .leading)
            Text("时长").frame(width: 40, alignment: .trailing)
            Text("格式").frame(width: 38, alignment: .center)
        }
        .font(.system(size: 10.5))
        .foregroundStyle(.tertiary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .overlay(alignment: .bottom) { Divider() }
        .padding(.bottom, 2)
    }
}

private func formatDuration(_ seconds: TimeInterval) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let total = Int(seconds)
    return String(format: "%d:%02d", total / 60, total % 60)
}
