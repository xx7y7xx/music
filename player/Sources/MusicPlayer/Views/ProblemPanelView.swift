import SwiftUI
import PlayerCore

/// 问题面板（合并口径）：读取失败 / 完全没有标签 / 按类别计数块。
/// 顶部总数按曲目去重；类别计数互相重叠；「定位」跳到所在目录并高亮该行；点类别块看全部曲目。
struct ProblemPanelView: View {
    @ObservedObject var state: AppState
    let index: LibraryIndex
    let summary: ProblemSummary

    private var parseIssueTracks: [Track] { index.parseIssueTracks }
    private var untaggedTracks: [Track] { index.tracks.filter { ProblemCategory.untagged.matches($0) } }

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture { state.showProblemPanel = false }
            panel
                .frame(maxWidth: 700, maxHeight: 620)
                .padding(24)
        }
        .onExitCommand { state.showProblemPanel = false }
    }

    private var panel: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    parseIssueSection
                    Divider()
                    untaggedSection
                    Divider()
                    categorySection
                    footerNote
                }
                .padding(.horizontal, 18)
                .padding(.top, 2)
                .padding(.bottom, 14)
            }
        }
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.primary.opacity(0.12)))
        .shadow(color: Color.black.opacity(0.45), radius: 28, y: 12)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Image(systemName: "tag.slash")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.orange)
                    Text("问题面板")
                        .font(.system(size: 15, weight: .bold))
                    Text("\(summary.problemTrackCount) 首")
                        .font(.system(size: 15, weight: .bold).monospacedDigit())
                        .foregroundStyle(Color.orange)
                }
                Text("这里列出的都是待补项：缺歌词、缺封面、标签字段缺失、读取失败，合并在一起。顶部数字按曲目去重（一首缺多项只算一首）；下面按类别计数、会互相重叠。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button {
                state.showProblemPanel = false
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.secondary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    // MARK: 读取失败

    private var parseIssueSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            sectionHeading(
                dotColor: .red,
                title: "读取失败",
                count: summary.count(.parseIssue),
                note: "文件里有标签结构，但解析器读不出来"
            )
            if parseIssueTracks.isEmpty {
                Text("无")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.tertiary)
            } else {
                ForEach(Array(parseIssueTracks.prefix(30)), id: \.relativePath) { track in
                    itemRow(path: track.relativePath, detail: track.parseIssue ?? "", detailColor: .red) {
                        state.locate(relativePath: track.relativePath)
                    }
                }
                if parseIssueTracks.count > 30 {
                    Text("… 另 \(parseIssueTracks.count - 30) 首")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.bottom, 8)
    }

    // MARK: 完全没有标签

    private var untaggedSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            sectionHeading(
                dotColor: .gray,
                title: "完全没有标签",
                count: summary.count(.untagged),
                note: "六项标签一个都没有，列表里显示为文件名"
            )
            if untaggedTracks.isEmpty {
                Text("无")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.tertiary)
            } else {
                ForEach(Array(untaggedTracks.prefix(12)), id: \.relativePath) { track in
                    itemRow(path: track.relativePath, detail: "无任何标签字段", detailColor: .secondary) {
                        state.locate(relativePath: track.relativePath)
                    }
                }
                if untaggedTracks.count > 12 {
                    Text("… 另 \(untaggedTracks.count - 12) 首")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.bottom, 8)
    }

    // MARK: 按类别

    private var categorySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeading(
                dotColor: .orange,
                title: "按类别",
                count: nil,
                note: "缺歌词、缺封面、标签字段都在这里；同一首缺多项会在多列出现；点一块看全部"
            )
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(ProblemCategory.tileCategories, id: \.self) { category in
                    Button {
                        state.openProblemCategory(category)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(summary.count(category))")
                                .font(.system(size: 17, weight: .bold).monospacedDigit())
                            Text(category.displayName)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            Text("看列表 →")
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.08)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("查看全部「\(category.displayName)」的曲目")
                }
            }
            .padding(.bottom, 6)
        }
    }

    private var footerNote: some View {
        Text("曲目行里：缺标题的条目用灰色斜体文件名显示并带角标（悬停看缺哪些字段）；读取失败用红色角标；标题正常但有其它待补项（如缺歌词、缺封面、缺流派）的，标题后显示一个小圆点，悬停看具体缺什么。这些数字随你补齐歌词 / 封面 / 标签而变小。补的动作不在这里，由 CLI 的 scan / match / report / apply 负责。")
            .font(.system(size: 10.5))
            .foregroundStyle(.tertiary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 8)
    }

    // MARK: 小组件

    private func sectionHeading(dotColor: Color, title: String, count: Int?, note: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(dotColor).frame(width: 8, height: 8)
            Text(title)
                .font(.system(size: 12.5, weight: .bold))
            if let count {
                Text("\(count)")
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Text(note)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    private func itemRow(path: String, detail: String, detailColor: Color, onLocate: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(path)
                    .font(.system(size: 11, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(detail)
                    .font(.system(size: 10.5))
                    .foregroundStyle(detailColor)
            }
            Spacer(minLength: 8)
            Button("定位", action: onLocate)
                .controlSize(.small)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 7))
    }
}
