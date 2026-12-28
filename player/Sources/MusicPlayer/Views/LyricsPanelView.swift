import SwiftUI
import PlayerCore

/// 沉浸页右侧歌词面板（M5）：
/// 按需读取与音频同名的 `.lrc`（编码探测在 `PlayerCore.LyricsLoader`）；有时间轴时逐行高亮、自动滚动居中、点击行跳到该时间；
/// 无歌词 / 读不出来 / 无时间轴（纯文本）分别给出明确状态，绝不显示乱码。
struct LyricsPanelView: View {
    let track: Track
    let rootURL: URL?
    @ObservedObject var player: PlaybackController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var document: LyricsDocument?
    @State private var currentIndex: Int?

    /// 每行歌词的最小行高（当前行 18.5pt 也会被它兜住），保证高亮切换时行高不抖动。
    private let lyricMinHeight: CGFloat = 26
    private let lyricSpacing: CGFloat = 14

    private var trackKey: String {
        "\(track.relativePath)|\(track.fileSize)|\(track.modifiedAt)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: trackKey) { await loadDocument() }
        .onChange(of: player.currentTime) { _, time in
            guard let document else { return }
            let index = document.currentLineIndex(at: time)
            if index != currentIndex { currentIndex = index }
        }
    }

    // MARK: - 加载

    private func loadDocument() async {
        document = nil
        currentIndex = nil
        guard let rootURL else {
            document = .unreadable(reason: "曲库路径不可用")
            return
        }
        let track = self.track
        let root = rootURL
        // U 盘是 FAT32，读文件放后台线程，不卡界面。
        let loaded = await Task.detached(priority: .userInitiated) {
            LyricsLoader.load(for: track, rootURL: root)
        }.value
        guard !Task.isCancelled else { return }
        document = loaded
        currentIndex = loaded.currentLineIndex(at: player.currentTime)
    }

    // MARK: - 头部

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "text.quote").font(.system(size: 11))
            Text("歌词").font(.system(size: 12, weight: .semibold))
            if isPlainText {
                Text("无时间轴")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(0.55))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Color.white.opacity(0.10), in: Capsule())
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Color.white.opacity(0.55))
        .padding(.top, 4)
    }

    private var isPlainText: Bool {
        if case .some(.plainText) = document { return true }
        return false
    }

    // MARK: - 四态内容

    @ViewBuilder
    private var content: some View {
        switch document {
        case nil:
            loadingView
        case .some(.missing):
            placeholderView(
                icon: "text.quote",
                title: "暂无歌词",
                note: "同目录里没有与音频同名的 .lrc 文件；缺歌词会计入问题面板"
            )
        case .some(.unreadable(let reason)):
            placeholderView(
                icon: "exclamationmark.triangle",
                title: "歌词无法读取",
                note: reason,
                isWarning: true
            )
        case .some(.plainText(let lines)):
            plainTextList(lines)
        case .some(.timed(let lines)):
            timedList(lines)
        }
    }

    private var loadingView: some View {
        VStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
                .tint(Color.white.opacity(0.7))
            Text("正在读取歌词…")
                .font(.system(size: 11.5))
                .foregroundStyle(Color.white.opacity(0.4))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func placeholderView(icon: String, title: String, note: String, isWarning: Bool = false) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 24))
                .foregroundStyle(isWarning ? Color.orange.opacity(0.85) : Color.white.opacity(0.22))
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.62))
            Text(note)
                .font(.system(size: 11.5))
                .foregroundStyle(Color.white.opacity(0.42))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 28)
    }

    // MARK: - 时间轴歌词

    private func timedList(_ lines: [LyricLine]) -> some View {
        GeometryReader { geo in
            ScrollViewReader { proxy in
                // 首尾留出半屏空档：第一行和最后一行也能滚到视口正中（开头几秒不会再把当前行顶在 header 下方）。
                let edgeSpacer = max(0, geo.size.height / 2 - lyricMinHeight / 2)
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: lyricSpacing) {
                        Color.clear.frame(height: edgeSpacer)
                        ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                            lyricRow(line, index: index)
                        }
                        Color.clear.frame(height: edgeSpacer)
                    }
                    .padding(.trailing, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                // 上下渐隐遮罩：滚动区边缘不再硬裁切，视线自然聚到中线的当前行。
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .white, location: 0.14),
                            .init(color: .white, location: 0.86),
                            .init(color: .clear, location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .onChange(of: currentIndex) { _, index in
                    scroll(proxy, to: index, animated: true)
                }
                .onAppear {
                    // 首次出现时布局尚未完成，挪到下一个 runloop 再居中。
                    guard let index = currentIndex else { return }
                    DispatchQueue.main.async {
                        scroll(proxy, to: index, animated: false)
                    }
                }
            }
        }
    }

    private func lyricRow(_ line: LyricLine, index: Int) -> some View {
        let active = currentIndex == index
        return Button {
            player.seek(to: line.time)
            if currentIndex != index { currentIndex = index }
        } label: {
            Text(line.text)
                // 字号直接切换（不再用 scaleEffect），当前行放大到 18.5pt、非当前行 15pt，都按原生字号渲染保持清晰。
                .font(.system(size: active ? 18.5 : 15, weight: active ? .semibold : .regular))
                .foregroundStyle(Color.white.opacity(active ? 1 : 0.55))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                // minHeight 固定行高：字号切换不改变行高，下面的行不会随高亮跳动。
                .frame(maxWidth: .infinity, minHeight: lyricMinHeight, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("跳到这里（\(formatLyricTime(line.time))）")
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: active)
    }

    private func scroll(_ proxy: ScrollViewProxy, to index: Int?, animated: Bool) {
        guard let index else { return }
        if animated, !reduceMotion {
            withAnimation(.easeInOut(duration: 0.3)) {
                proxy.scrollTo(index, anchor: .center)
            }
        } else {
            proxy.scrollTo(index, anchor: .center)
        }
    }

    // MARK: - 无时间轴（纯文本静态显示）

    private func plainTextList(_ lines: [String]) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(size: 14))
                        .foregroundStyle(Color.white.opacity(0.72))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.vertical, 16)
            .padding(.trailing, 12)
            .textSelection(.enabled)
        }
    }
}

private func formatLyricTime(_ seconds: TimeInterval) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let total = Int(seconds)
    return String(format: "%d:%02d", total / 60, total % 60)
}
