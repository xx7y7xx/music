import Foundation

/// 一首曲目的歌词文档状态。四态分开，读不出来时带原因——绝不把乱码当歌词显示。
public enum LyricsDocument: Equatable, Sendable {
    /// 同目录没有同名 .lrc（`Track.hasLRC == false`）。
    case missing
    /// 有 .lrc 但读不出来 / 解码失败 / 没有可显示内容；associated value 是给人看的原因。
    case unreadable(reason: String)
    /// 整首没有任何时间标签：按纯文本静态显示，界面标注「无时间轴」。
    case plainText(lines: [String])
    /// 有时间轴：按时间排序的歌词行。
    case timed([LyricLine])
}

public extension LyricsDocument {
    /// 当前应高亮的时间行下标：不晚于 `time` 的最后一行；早于第一行时返回 nil。
    /// 非时间轴文档恒为 nil。
    func currentLineIndex(at time: TimeInterval) -> Int? {
        guard case .timed(let lines) = self, !lines.isEmpty else { return nil }
        // lines 已按时间升序（LrcParser 保证），二分找最后一个 time <= 给定时间。
        var low = 0
        var high = lines.count - 1
        var answer: Int?
        while low <= high {
            let mid = (low + high) / 2
            if lines[mid].time <= time {
                answer = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return answer
    }
}

/// 歌词定位、解码与解析（M5）：与音频同名同目录的 `.lrc`；编码探测复用 `TextDecoding`（BOM → UTF-8 → GB18030）。
public enum LyricsLoader {
    /// 定位同名 `.lrc`：优先按同名直接拼，找不到再列目录按「去扩展名后不区分大小写相同」匹配
    /// （与 `LibraryScanner` 的 `hasLRC` 判定口径一致，兼容 `.LRC` 大写扩展名）。
    public static func locateLRC(for track: Track, rootURL: URL) -> URL? {
        guard track.hasLRC else { return nil }
        let audioURL = rootURL.appendingPathComponent(track.relativePath)
        let directory = audioURL.deletingLastPathComponent()
        let base = (track.fileName as NSString).deletingPathExtension.lowercased()
        let direct = directory.appendingPathComponent((track.fileName as NSString).deletingPathExtension + ".lrc")
        if FileManager.default.fileExists(atPath: direct.path) { return direct }
        guard let entries = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else {
            return nil
        }
        for url in entries {
            let name = url.lastPathComponent
            if name.hasPrefix(".") { continue }
            if url.pathExtension.lowercased() == "lrc",
               (name as NSString).deletingPathExtension.lowercased() == base {
                return url
            }
        }
        return nil
    }

    /// 读取某首曲目的歌词：只在播放 / 沉浸页需要时调用，不参与扫描。
    public static func load(for track: Track, rootURL: URL) -> LyricsDocument {
        guard track.hasLRC else { return .missing }
        guard let url = locateLRC(for: track, rootURL: rootURL) else {
            return .unreadable(reason: "找不到与音频同名的 .lrc 文件（可能已被移除）")
        }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            return .unreadable(reason: "无法读取歌词文件：\(error.localizedDescription)")
        }
        return decode(data: data)
    }

    /// 纯数据入口（单测与 `load` 共用）：解码字节 → 歌词文档状态。
    public static func decode(data: Data) -> LyricsDocument {
        guard let text = TextDecoding.decodeTextFile(data) else {
            return .unreadable(reason: "歌词文件编码无法识别（不是 UTF-8 / UTF-16，也不是 GBK / GB18030）")
        }
        return decode(text: text)
    }

    /// 文本入口：有时间标签走时间轴；整首都没有时间标签则按纯文本（去掉空行与 `[ti:]` 等元信息标签）。
    public static func decode(text: String) -> LyricsDocument {
        let timed = LrcParser.parse(text)
        if !timed.isEmpty { return .timed(timed) }
        let plain = plainLines(from: text)
        if plain.isEmpty { return .unreadable(reason: "歌词文件里没有可显示的内容") }
        return .plainText(lines: plain)
    }

    /// 无时间轴时的纯文本行：去空行，去 `[ti:…]` `[ar:…]` 这类只有 ASCII 键 + 冒号的元信息标签。
    public static func plainLines(from text: String) -> [String] {
        text.split(whereSeparator: \.isNewline).compactMap { raw in
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty, !isMetadataTag(line) else { return nil }
            return line
        }
    }

    private static func isMetadataTag(_ line: String) -> Bool {
        guard line.hasPrefix("["), line.hasSuffix("]") else { return false }
        let inner = line.dropFirst().dropLast()
        guard let colon = inner.firstIndex(of: ":") else { return false }
        let key = inner[..<colon]
        return !key.isEmpty && key.allSatisfy { $0.isASCII && ($0.isLetter || $0 == "_" || $0 == "-") }
    }
}
