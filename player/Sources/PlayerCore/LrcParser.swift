import Foundation

public struct LyricLine: Equatable, Codable, Sendable {
    public let time: TimeInterval
    public let text: String

    public init(time: TimeInterval, text: String) {
        self.time = time
        self.text = text
    }
}

/// LRC 解析：支持 `[mm:ss]`、`[mm:ss.xx]`、`[mm:ss.xxx]`；一行多时间标签拆成多行；
/// `[ti:]` `[ar:]` 等元信息标签与无时间标签的行忽略；结果按时间升序。
public enum LrcParser {
    public static func parse(_ text: String) -> [LyricLine] {
        var lines: [LyricLine] = []
        for rawLine in text.split(whereSeparator: \.isNewline) {
            var rest = Substring(rawLine)
            var times: [TimeInterval] = []
            while rest.hasPrefix("[") {
                guard let close = rest.firstIndex(of: "]") else { break }
                let inside = rest[rest.index(after: rest.startIndex)..<close]
                if let t = parseTimestamp(inside) { times.append(t) }
                rest = rest[rest.index(after: close)...]
                if !rest.hasPrefix("[") { break }
            }
            let lyric = rest.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !times.isEmpty, !lyric.isEmpty else { continue }
            for t in times {
                lines.append(LyricLine(time: t, text: lyric))
            }
        }
        return lines.sorted { $0.time < $1.time }
    }

    /// 解码 + 解析；编码无法识别返回 nil（调用方必须显式提示，不显示乱码）。
    public static func parse(data: Data) -> [LyricLine]? {
        guard let text = TextDecoding.decodeTextFile(data) else { return nil }
        return parse(text)
    }

    static func parseTimestamp(_ raw: Substring) -> TimeInterval? {
        let parts = raw.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return nil }
        let minutePart = parts[0].trimmingCharacters(in: .whitespaces)
        guard !minutePart.isEmpty, minutePart.allSatisfy(\.isNumber), let minutes = Int(minutePart) else { return nil }

        var secondPart = parts[1].trimmingCharacters(in: .whitespaces)
        var fractionPart = ""
        if let dotIndex = secondPart.firstIndex(where: { $0 == "." || $0 == "," }) {
            fractionPart = String(secondPart[secondPart.index(after: dotIndex)...])
            secondPart = String(secondPart[..<dotIndex])
        }
        guard !secondPart.isEmpty, secondPart.allSatisfy(\.isNumber), let seconds = Int(secondPart), seconds >= 0 else {
            return nil
        }
        guard fractionPart.allSatisfy(\.isNumber) else { return nil }
        var fraction = 0.0
        if !fractionPart.isEmpty {
            guard let f = Double("0." + fractionPart) else { return nil }
            fraction = f
        }
        return Double(minutes * 60 + seconds) + fraction
    }
}
