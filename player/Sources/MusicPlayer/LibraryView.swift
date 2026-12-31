import SwiftUI
import PlayerCore

/// 主界面：侧栏目录树（含底部问题胶囊）+ 工具栏 + 主区 + 播放条 + 沉浸播放页 + 问题面板。
struct LibraryView: View {
    @ObservedObject var state: AppState
    @Namespace private var coverNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    SidebarView(state: state)
                        .frame(width: 226)
                    Divider()
                    VStack(spacing: 0) {
                        ToolbarView(state: state)
                        Divider()
                        if let notice = state.notice {
                            HStack(spacing: 6) {
                                Image(systemName: "info.circle.fill").font(.system(size: 11))
                                Text(notice).font(.caption)
                                Spacer()
                                Button {
                                    state.notice = nil
                                } label: {
                                    Image(systemName: "xmark").font(.system(size: 10, weight: .semibold))
                                }
                                .buttonStyle(.plain)
                                .help("关闭提示")
                            }
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 4)
                            .background(Color.accentColor.opacity(0.10))
                        }
                        if let cacheError = state.cacheError {
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10))
                                Text(cacheError).font(.caption)
                                Spacer()
                            }
                            .foregroundStyle(Color.orange)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 4)
                            .background(Color.orange.opacity(0.08))
                        }
                        if let refreshError = state.refreshError {
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10))
                                Text(refreshError).font(.caption)
                                Spacer()
                                Button {
                                    state.refreshError = nil
                                } label: {
                                    Image(systemName: "xmark").font(.system(size: 10, weight: .semibold))
                                }
                                .buttonStyle(.plain)
                                .help("关闭提示")
                            }
                            .foregroundStyle(Color.orange)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 4)
                            .background(Color.orange.opacity(0.08))
                        }
                        ContentAreaView(state: state, marker: state.player.marker)
                        if let error = state.player.errorMessage {
                            ErrorBannerView(message: error) { state.player.clearError() }
                        }
                        PlayerBarView(
                            player: state.player,
                            coverResolver: state.coverResolver,
                            coverNamespace: coverNamespace,
                            isImmersive: state.isImmersive,
                            onOpenImmersive: openImmersive
                        )
                    }
                    // 右侧内容区（工具栏 + 主区 + 播放条）铺不透明底；侧栏留给透明材质
                    .background(Color(nsColor: .windowBackgroundColor))
                }
            }
            if state.isImmersive, state.player.currentTrack != nil {
                ImmersivePlayerView(state: state, player: state.player, namespace: coverNamespace, onClose: closeImmersive)
                    .transition(.opacity)
                    .zIndex(5)
            }
            if state.showProblemPanel, let index = state.index, let summary = state.problemSummary {
                ProblemPanelView(state: state, index: index, summary: summary)
                    .zIndex(10)
            }
        }
        // 窗口设为透明，侧栏的 .behindWindow 材质才能透出桌面壁纸（右侧内容区自己铺底）
        .background(WindowChromeConfigurator())
        .onKeyboardShortcuts(state: state)
    }

    private func openImmersive() {
        guard state.player.currentTrack != nil else { return }
        withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.85)) {
            state.isImmersive = true
        }
    }

    private func closeImmersive() {
        withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.85)) {
            state.isImmersive = false
        }
    }
}

/// 工具栏：全曲库搜索框 + 「只看有问题的曲目」开关。
struct ToolbarView: View {
    @ObservedObject var state: AppState

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.secondary)
                TextField("搜索标题、歌手、专辑或文件名", text: $state.searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .disabled(state.playlistDraft != nil)
                    .onChange(of: state.searchText) { _, newValue in
                        guard state.playlistDraft == nil else { return }
                        if !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            state.problemCategory = nil
                            state.selectedPlaylist = nil
                        }
                    }
                if !state.searchText.isEmpty {
                    Button {
                        state.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Color.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 9)
            .frame(height: 28)
            .frame(maxWidth: 380)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.primary.opacity(0.1)))
            .opacity(state.playlistDraft != nil ? 0.45 : 1)

            Button {
                state.onlyProblems.toggle()
            } label: {
                Text(state.onlyProblems ? "只看有问题的曲目 · 开" : "只看有问题的曲目")
                    .font(.system(size: 11.5))
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .background(state.onlyProblems ? Color.orange.opacity(0.18) : Color.primary.opacity(0.05), in: Capsule())
                    .overlay(Capsule().strokeBorder(state.onlyProblems ? Color.orange.opacity(0.45) : Color.primary.opacity(0.12)))
                    .foregroundStyle(state.onlyProblems ? Color.orange : Color.secondary)
            }
            .buttonStyle(.plain)
            .disabled(toggleDisabled)
            .opacity(toggleDisabled ? 0.45 : 1)
            .help("只显示有待补项的曲目（缺歌词 / 缺封面 / 缺标签字段 / 读取失败）；目录 / 专辑 / 艺术家网格只显示含待补项的条目")

            Spacer()
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
    }

    /// 问题类别视图、歌单视图与歌单编辑态都不吃「只看有问题的曲目」筛选
    private var toggleDisabled: Bool {
        state.problemCategory != nil || state.currentPlaylist != nil || state.playlistDraft != nil
    }
}
