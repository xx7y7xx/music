import SwiftUI
import AppKit
import PlayerCore

/// 底部播放条：当前曲目真实封面（点击封面 / 标题展开沉浸页）、随机 / 上一首 / 播放暂停 / 下一首 / 循环、进度、音量。
struct PlayerBarView: View {
    @ObservedObject var player: PlaybackController
    let coverResolver: CoverResolver?
    let coverNamespace: Namespace.ID
    let isImmersive: Bool
    let onOpenImmersive: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 14) {
            nowPlayingInfo
                .frame(width: 250, alignment: .leading)

            Spacer(minLength: 0)

            VStack(spacing: 4) {
                HStack(spacing: 18) {
                    Button { player.toggleShuffle() } label: {
                        Image(systemName: "shuffle").font(.system(size: 14))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(player.isShuffled ? Color.accentColor : Color.secondary)
                    .help("随机播放")

                    Button { player.previous() } label: {
                        Image(systemName: "backward.end.fill").font(.system(size: 15))
                    }
                    .buttonStyle(.plain)
                    .disabled(player.currentTrack == nil)
                    .help("上一首（播放超过 3 秒时为回到本曲开头）")

                    Button { player.togglePlayPause() } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 18))
                            .frame(width: 34, height: 34)
                            .background(Color.primary.opacity(0.08), in: Circle())
                            .symbolEffect(.bounce, value: player.isPlaying && !reduceMotion)
                    }
                    .buttonStyle(.plain)
                    .disabled(player.currentTrack == nil)
                    .help("播放 / 暂停（空格）")

                    Button { player.next() } label: {
                        Image(systemName: "forward.end.fill").font(.system(size: 15))
                    }
                    .buttonStyle(.plain)
                    .disabled(player.currentTrack == nil)
                    .help("下一首")

                    Button { player.cycleRepeatMode() } label: {
                        Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                            .font(.system(size: 14))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(player.repeatMode == .off ? Color.secondary : Color.accentColor)
                    .help(repeatHelp)
                }

                HStack(spacing: 8) {
                    Text(formatPlaybackTime(player.currentTime))
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 34, alignment: .trailing)
                    Slider(
                        value: Binding(
                            get: { min(player.currentTime, max(player.duration, 0.01)) },
                            set: { player.scrub(to: $0) }
                        ),
                        in: 0...max(player.duration, 0.01),
                        onEditingChanged: { player.scrubBeganOrEnded($0) }
                    )
                    .disabled(player.currentTrack == nil)
                    Text(formatPlaybackTime(player.duration))
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 34, alignment: .leading)
                }
            }
            .frame(maxWidth: 470)

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                Image(systemName: "speaker.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Slider(value: $player.volume, in: 0...1)
                    .frame(width: 64)
                    .controlSize(.small)
                Image(systemName: "speaker.wave.2.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Button(action: onOpenImmersive) {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.secondary)
                .disabled(player.currentTrack == nil)
                .help("展开沉浸播放页")
            }
            .frame(width: 176, alignment: .trailing)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 9)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.6))
    }

    private var nowPlayingInfo: some View {
        Button(action: onOpenImmersive) {
            HStack(spacing: 10) {
                coverThumb
                VStack(alignment: .leading, spacing: 2) {
                    if let track = player.currentTrack {
                        if let title = track.title {
                            Text(title)
                                .font(.system(size: 13, weight: .semibold))
                                .lineLimit(1)
                        } else {
                            Text(track.fileName)
                                .font(.system(size: 12))
                                .italic()
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Text(track.artist ?? "—")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text("未在播放")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(player.currentTrack == nil)
        .help(player.currentTrack == nil ? "未在播放" : "点击展开沉浸播放页")
    }

    @ViewBuilder
    private var coverThumb: some View {
        if let track = player.currentTrack {
            CoverArtView(
                key: "bar:" + track.relativePath,
                load: { [coverResolver, track] in coverResolver?.coverImage(for: track) },
                placeholderSeed: track.album ?? track.fileName,
                placeholderLabel: String((track.title ?? track.fileName).prefix(1)),
                cornerRadius: 6
            )
            .frame(width: 46, height: 46)
            .matchedGeometryEffect(id: "nowPlayingCover", in: coverNamespace, isSource: !isImmersive)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.08))
                Image(systemName: "music.note").font(.system(size: 20)).foregroundStyle(.secondary)
            }
            .frame(width: 46, height: 46)
        }
    }

    private var repeatHelp: String {
        switch player.repeatMode {
        case .off: return "循环：关（点击切换：列表循环 → 单曲循环）"
        case .all: return "循环：列表循环（点击切换：单曲循环 → 关）"
        case .one: return "循环：单曲循环（点击切换：关 → 列表循环）"
        }
    }
}

/// 播放错误条：显示具体文件名 + 原因，不自动跳歌；手动关闭。
struct ErrorBannerView: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Color.red)
                .font(.system(size: 12))
            Text(message)
                .font(.callout)
                .foregroundStyle(Color.red)
                .lineLimit(2)
                .textSelection(.enabled)
            Spacer(minLength: 8)
            Button("知道了", action: onDismiss)
                .controlSize(.small)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 7)
        .background(Color.red.opacity(0.12))
    }
}

private func formatPlaybackTime(_ seconds: TimeInterval) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let total = Int(seconds)
    return String(format: "%d:%02d", total / 60, total % 60)
}
