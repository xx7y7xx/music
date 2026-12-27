import SwiftUI
import PlayerCore

/// 进入各里程碑界面的入口：U 盘拔出 / 未选曲库 / 扫描中 / 曲库界面 / 失败。
struct RootView: View {
    @StateObject private var state = AppState.shared

    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor).ignoresSafeArea()
            if state.isLibraryUnmounted {
                unmountedView
            } else {
                switch state.phase {
                case .idle:
                    idleView
                case .scanning:
                    scanningView
                case .done:
                    LibraryView(state: state)
                case .failed(let message):
                    failedView(message)
                }
            }
        }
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
