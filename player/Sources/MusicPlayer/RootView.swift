import SwiftUI
import PlayerCore

/// 进入各里程碑界面的入口：U 盘拔出 / 未选曲库 / 扫描中 / 曲库界面 / 失败。
struct RootView: View {
    @StateObject private var state = AppState.shared

    var body: some View {
        ZStack {
            // 曲库界面由 LibraryView 自己铺底（侧栏为透明材质，右侧内容区铺不透明底）；其余状态用窗口底色
            if !showsLibrary {
                Color(nsColor: .windowBackgroundColor).ignoresSafeArea()
            }
            if state.isLibraryUnmounted {
                unmountedView
            } else {
                switch state.phase {
                case .idle:
                    idleView
                case .restoringCache:
                    // 读缓存通常几十毫秒：只留窗口底色（由上面 ZStack 铺底），不闪文字/转圈
                    Color.clear
                case .scanning:
                    scanningView
                case .done:
                    LibraryView(state: state)
                case .failed(let message):
                    failedView(message)
                }
            }
        }
        .alert(errorTitle, isPresented: errorBinding, presenting: errorPayload) { _ in
            Button("好") { state.clearPlaylistDialog() }
        } message: { payload in
            Text(payload.message)
        }
        .confirmationDialog(
            unsavedTitle,
            isPresented: unsavedBinding,
            presenting: unsavedName
        ) { _ in
            Button("保存") { state.savePendingPlaylistAction() }
            Button("丢弃更改", role: .destructive) { state.discardPendingPlaylistAction() }
            Button("取消", role: .cancel) { state.cancelPendingPlaylistAlert() }
        } message: { _ in
            Text("不保存将丢失本次修改。")
        }
        .confirmationDialog(
            deleteTitle,
            isPresented: deleteBinding,
            presenting: deleteFileName
        ) { fileName in
            Button("删除", role: .destructive) { state.confirmDeletePlaylist(fileName: fileName) }
            Button("取消", role: .cancel) { state.cancelPendingPlaylistAlert() }
        } message: { fileName in
            Text("只删卡上 \(PlaylistReader.folderName)/\(fileName)（删除前先备份到本机 PlaylistBackups），不删音频文件。设备里的旧歌单需在设备上「全选删除歌单」后重新导入。")
        }
    }

    /// 仅「曲库已加载且 U 盘在」的 LibraryView 状态不铺窗口底色（让侧栏材质透出桌面）
    private var showsLibrary: Bool {
        guard !state.isLibraryUnmounted else { return false }
        if case .done = state.phase { return true }
        return false
    }

    // MARK: 歌单弹窗（错误 / 未保存确认 / 删除确认）

    private var errorPayload: (title: String, message: String)? {
        if case .error(let title, let message) = state.playlistDialog {
            return (title, message)
        }
        return nil
    }

    private var errorTitle: String {
        errorPayload?.title ?? ""
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { errorPayload != nil },
            set: { newValue in
                if !newValue, case .error = state.playlistDialog { state.clearPlaylistDialog() }
            }
        )
    }

    private var unsavedName: String? {
        if case .unsaved(let name) = state.playlistDialog { return name }
        return nil
    }

    private var unsavedTitle: String {
        "歌单「\(unsavedName ?? "")」有未保存的修改"
    }

    private var unsavedBinding: Binding<Bool> {
        Binding(
            get: { unsavedName != nil },
            set: { newValue in
                if !newValue, case .unsaved = state.playlistDialog { state.playlistDialog = nil }
            }
        )
    }

    private var deleteFileName: String? {
        if case .confirmDelete(let fileName) = state.playlistDialog { return fileName }
        return nil
    }

    private var deleteTitle: String {
        let name = ((deleteFileName ?? "") as NSString).deletingPathExtension
        return "删除歌单「\(name)」？"
    }

    private var deleteBinding: Binding<Bool> {
        Binding(
            get: { deleteFileName != nil },
            set: { newValue in
                if !newValue, case .confirmDelete = state.playlistDialog { state.playlistDialog = nil }
            }
        )
    }

    // MARK: U 盘拔出（M6）

    private var unmountedView: some View {
        VStack(spacing: 12) {
            Image(systemName: "externaldrive.badge.xmark")
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(.secondary)
            Text("U 盘已拔出")
                .font(.title3.weight(.semibold))
            Text("曲库位置已不可用：\(state.currentLibraryPath ?? "—")\n重新插入后会重新扫描曲库（走缓存）并回到当前目录，不会自动继续播放。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 560)
            Button("选择其他文件夹…") { state.chooseLibrary() }
                .controlSize(.large)
                .padding(.top, 6)
        }
        .padding(40)
    }

    // MARK: 未选曲库

    private var idleView: some View {
        VStack(spacing: 12) {
            Image(systemName: "externaldrive")
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(.secondary)
            Text("尚未选择曲库")
                .font(.title3.weight(.semibold))
            Text("选一个 U 盘（或包含 FLAC / MP3 的文件夹）作为曲库；扫描只读文件头，不会改动任何文件。")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button("选择曲库文件夹…") { state.chooseLibrary() }
                .controlSize(.large)
                .padding(.top, 6)
        }
        .multilineTextAlignment(.center)
        .padding(40)
    }

    // MARK: 扫描中

    private var scanningView: some View {
        let p = state.progress
        let found = p?.filesFound ?? 0
        let processed = p?.filesProcessed ?? 0
        let current = p?.currentPath ?? ""
        return VStack(spacing: 10) {
            Image(systemName: "externaldrive.badge.magnifyingglass")
                .font(.system(size: 36, weight: .regular))
                .foregroundStyle(.secondary)
            Text("正在扫描曲库…")
                .font(.title3.weight(.semibold))
            Text("逐个读取文件头（标签 / 封面是否存在），不读音频本体")
                .font(.footnote)
                .foregroundStyle(.secondary)
            ProgressView(value: Double(processed), total: Double(max(found, 1)))
                .frame(width: 340)
                .padding(.top, 4)
            Text(found == 0 ? "正在枚举目录…" : "\(processed) / \(found)")
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
            Text(current.isEmpty ? " " : "…/\(current)")
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 560)
            if let path = state.currentLibraryPath {
                Text(path)
                    .font(.caption2)
                    .foregroundStyle(.quaternary)
            }
        }
        .padding(40)
    }

    // MARK: 失败

    private func failedView(_ message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 36, weight: .regular))
                .foregroundStyle(.orange)
            Text(message)
                .font(.callout)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 560)
            HStack(spacing: 10) {
                Button("重新选择文件夹…") { state.chooseLibrary() }
                if let path = state.currentLibraryPath {
                    Button("重试") { state.startScan(path: path) }
                }
            }
            .padding(.top, 4)
        }
        .padding(40)
    }
}
