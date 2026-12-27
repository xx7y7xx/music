import SwiftUI
import AppKit
import PlayerCore

/// 沉浸播放页（覆盖整个窗口）：封面从播放条飞入、封面主色模糊背景、曲目信息、歌词区（下一步接入）、底部控制。
struct ImmersivePlayerView: View {
    @ObservedObject var state: AppState
    @ObservedObject var player: PlaybackController
    let namespace: Namespace.ID
    let onClose: () -> Void

    @State private var backdropImage: NSImage?
    @State private var dominantColor: NSColor?
    @State private var escapeMonitor: Any?

    private var track: Track? { player.currentTrack }

    private var trackKey: String {
        guard let track else { return "none" }
        return "\(track.relativePath)|\(track.fileSize)|\(track.modifiedAt)"
    }

    var body: some View {
        // 用 GeometryReader 把整个沉浸页钉死在窗口的实际尺寸内：
        // 背景图（真实封面）不再参与外层布局的理想尺寸计算，顶部返回与底部控制永远在窗口内。
        GeometryReader { geo in
            ZStack {
                backdrop(size: geo.size)
                if let track {
                    content(track)
                        .frame(width: geo.size.width, height: geo.size.height)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .background(Color.black)
        .task(id: trackKey) {
            guard let track, let resolver = state.coverResolver else {
                withAnimation(.easeInOut(duration: 0.4)) {
                    backdropImage = nil
                    dominantColor = nil
                }
                return
            }
            let key = trackKey
            let result = await Task.detached(priority: .userInitiated) { () -> (NSImage?, NSColor?) in
                let image = resolver.coverImage(for: track)
                let color = image != nil ? resolver.dominantColor(for: track) : nil
                return (image, color)
            }.value
            guard !Task.isCancelled, trackKey == key else { return }
            withAnimation(.easeInOut(duration: 0.4)) {
                backdropImage = result.0
                dominantColor = result.1
            }
        }
        .onExitCommand { onClose() }
        .onAppear { installEscapeMonitor() }
        .onDisappear { removeEscapeMonitor() }
    }

    // MARK: - 返回键（Esc）

    /// `.onExitCommand` 需要视图拿到焦点才触发；这里用 App 级键盘监听兜底，沉浸页打开期间按 Esc 必然返回。
    private func installEscapeMonitor() {
        guard escapeMonitor == nil else { return }
        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { // Esc
                onClose()
                return nil
            }
            return event
        }
    }

    private func removeEscapeMonitor() {
        if let monitor = escapeMonitor {
            NSEvent.removeMonitor(monitor)
            escapeMonitor = nil
        }
    }

    // MARK: - 背景

    /// 背景严格按传入的窗口尺寸绘制（不参与布局撑高）；模糊图外扩一圈避免边缘发虚露底。
    @ViewBuilder
    private func backdrop(size: CGSize) -> some View {
        ZStack {
            Color.black
            if let image = backdropImage {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size.width + 160, height: size.height + 160)
                    .blur(radius: 65)
                    .opacity(0.72)
            } else if let track {
                placeholderGradient(track)
            }
            if let nsColor = dominantColor {
                let base = Color(nsColor: nsColor)
                LinearGradient(
                    colors: [base.opacity(0.42), Color.black.opacity(0.32), Color.black.opacity(0.62)],
                    startPoint: .topLeading,
                    endPoint: .bottom
                )
            } else {
                LinearGradient(
                    colors: [Color.black.opacity(0.15), Color.black.opacity(0.6)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    private func placeholderGradient(_ track: Track) -> some View {
        let hue = coverHue(for: track.album ?? track.fileName)
        return LinearGradient(
            colors: [
                Color(hue: hue, saturation: 0.62, brightness: 0.55),
                Color(hue: (hue + 0.10).truncatingRemainder(dividingBy: 1), saturation: 0.50, brightness: 0.20)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    // MARK: - 内容

    private func content(_ track: Track) -> some View {
        VStack(spacing: 0) {
            topBar
            HStack(alignment: .center, spacing: 56) {
                leftColumn(track)
                rightColumn
            }
            .padding(.horizontal, 64)
            .padding(.top, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            bottomControls
        }
    }

    private var topBar: some View {
        HStack {
            Button(action: onClose) {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold))
                    Text("返回").font(.system(size: 12.5))
                }
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.white.opacity(0.92))
            .help("返回（Esc）")
            Spacer()
        }
        .padding(.horizontal, 20)
        .frame(height: 52)
    }

    private func leftColumn(_ track: Track) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            CoverArtView(
                key: "immersive:" + track.relativePath,
                load: { [resolver = state.coverResolver, track] in resolver?.coverImage(for: track) },
                placeholderSeed: track.album ?? track.fileName,
                placeholderLabel: String((track.title ?? track.fileName).prefix(1)),
                cornerRadius: 14
            )
            .frame(width: 320, height: 320)
            .shadow(color: Color.black.opacity(0.55), radius: 30, y: 18)
            .matchedGeometryEffect(id: "nowPlayingCover", in: namespace, isSource: true)

            titleBlock(track)
                .padding(.top, 22)
        }
        .frame(maxWidth: 360, alignment: .leading)
    }

    @ViewBuilder
    private func titleBlock(_ track: Track) -> some View {
        if let title = track.title {
            Text(title)
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(Color.white)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
        } else {
            Text(track.fileName)
                .font(.system(size: 20, weight: .medium))
                .italic()
                .foregroundStyle(Color.white.opacity(0.85))
                .lineLimit(2)
        }

        HStack(spacing: 6) {
            Text(track.artist ?? "—")
                .font(.system(size: 14))
                .foregroundStyle(Color.white.opacity(0.75))
            if track.parseIssue == nil && !track.problemLabels.isEmpty {
                Image(systemName: "circle.fill")
                    .font(.system(size: 5))
                    .foregroundStyle(Color.orange.opacity(0.9))
                    .help("缺：\(track.problemLabels.joined(separator: "、"))")
            }
        }
        .padding(.top, 6)

        Text(albumLine(track))
            .font(.system(size: 11.5))
            .foregroundStyle(Color.white.opacity(0.5))
            .lineLimit(1)
            .padding(.top, 6)

        if let issue = track.parseIssue {
            HStack(spacing: 5) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10))
                Text("读取失败：\(issue)").font(.system(size: 11))
            }
            .foregroundStyle(Color(red: 1, green: 0.55, blue: 0.52))
            .padding(.top, 6)
        }
    }

    private func albumLine(_ track: Track) -> String {
        var parts: [String] = []
        if let album = track.album, !album.isEmpty { parts.append(album) }
        let folder = track.relativePath.split(separator: "/").dropLast().joined(separator: " / ")
        if !folder.isEmpty { parts.append(folder) }
        return parts.joined(separator: " · ")
    }

    /// 歌词区（M5 接入逐行高亮与滚动；先占好右侧版位）。
    private var rightColumn: some View {
        VStack {
            Spacer()
            VStack(spacing: 10) {
                Image(systemName: "text.quote")
                    .font(.system(size: 24))
                    .foregroundStyle(Color.white.opacity(0.22))
                Text("歌词")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.55))
                Text("歌词与逐行高亮将在下一步接入")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.white.opacity(0.4))
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var bottomControls: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Text(formatImmersiveTime(player.currentTime))
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(Color.white.opacity(0.6))
                    .frame(width: 36, alignment: .trailing)
                Slider(
                    value: Binding(
                        get: { min(player.currentTime, max(player.duration, 0.01)) },
                        set: { player.scrub(to: $0) }
                    ),
                    in: 0...max(player.duration, 0.01),
                    onEditingChanged: { player.scrubBeganOrEnded($0) }
                )
                Text(formatImmersiveTime(player.duration))
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(Color.white.opacity(0.6))
                    .frame(width: 36, alignment: .leading)
            }
            .padding(.horizontal, 64)

            HStack(spacing: 24) {
                Button { player.toggleShuffle() } label: {
                    Image(systemName: "shuffle").font(.system(size: 16))
                }
                .buttonStyle(.plain)
                .foregroundStyle(player.isShuffled ? Color.accentColor : Color.white.opacity(0.8))
                .help("随机播放")

                Button { player.previous() } label: {
                    Image(systemName: "backward.end.fill").font(.system(size: 18))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.white.opacity(0.88))
                .help("上一首")

                Button { player.togglePlayPause() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 19))
                        .frame(width: 44, height: 44)
                        .background(Color.white.opacity(0.16), in: Circle())
                        .symbolEffect(.bounce, value: player.isPlaying)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.white)
                .help("播放 / 暂停")

                Button { player.next() } label: {
                    Image(systemName: "forward.end.fill").font(.system(size: 18))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.white.opacity(0.88))
                .help("下一首")

                Button { player.cycleRepeatMode() } label: {
                    Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                        .font(.system(size: 16))
                }
                .buttonStyle(.plain)
                .foregroundStyle(player.repeatMode == .off ? Color.white.opacity(0.8) : Color.accentColor)
                .help("循环模式")
            }
        }
        .padding(.top, 4)
        .padding(.bottom, 20)
    }
}

private func formatImmersiveTime(_ seconds: TimeInterval) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let total = Int(seconds)
    return String(format: "%d:%02d", total / 60, total % 60)
}
