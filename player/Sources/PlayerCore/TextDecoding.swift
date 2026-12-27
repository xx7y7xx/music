import Foundation
import CoreFoundation

/// 文本解码：BOM 优先 → 严格 UTF-8 → GB18030（覆盖 GBK）。
public enum TextDecoding {
    public static let gb18030: String.Encoding = String.Encoding(
        rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
        )
    )

    /// 用于 .lrc 等文本文件；无法解码返回 nil（调用方必须显式提示，不显示乱码）。
    public static func decodeTextFile(_ data: Data) -> String? {
        if data.starts(with: [0xEF, 0xBB, 0xBF]) {
            return String(data: data.dropFirst(3), encoding: .utf8)
        }
        if data.starts(with: [0xFF, 0xFE]) {
            return String(data: data.dropFirst(2), encoding: .utf16LittleEndian)
        }
        if data.starts(with: [0xFE, 0xFF]) {
            return String(data: data.dropFirst(2), encoding: .utf16BigEndian)
        }
        if let s = String(data: data, encoding: .utf8) { return s }
        if let s = String(data: data, encoding: gb18030) { return s }
        return nil
    }

    /// ID3v2 文本帧解码。encoding：0=ISO-8859-1（对非 ASCII 常见中国区标签实际是 GBK，先按 GB18030 试）、
    /// 1=UTF-16（带 BOM）、2=UTF-16BE、3=UTF-8。解码失败返回 nil。
    public static func decodeID3Text(encoding: UInt8, bytes: Data) -> String? {
        var decoded: String?
        switch encoding {
        case 0:
            if bytes.allSatisfy({ $0 < 0x80 }) {
                decoded = String(data: bytes, encoding: .isoLatin1)
            } else if let gb = String(data: bytes, encoding: gb18030) {
                decoded = gb
            } else {
                decoded = String(data: bytes, encoding: .isoLatin1)
            }
        case 1:
            if bytes.starts(with: [0xFF, 0xFE]) {
                decoded = String(data: bytes.dropFirst(2), encoding: .utf16LittleEndian)
            } else if bytes.starts(with: [0xFE, 0xFF]) {
                decoded = String(data: bytes.dropFirst(2), encoding: .utf16BigEndian)
            } else {
                decoded = String(data: bytes, encoding: .utf16LittleEndian)
                    ?? String(data: bytes, encoding: .utf16BigEndian)
            }
        case 2:
            decoded = String(data: bytes, encoding: .utf16BigEndian)
        case 3:
            decoded = String(data: bytes, encoding: .utf8)
        default:
            decoded = nil
        }
        guard let text = decoded else { return nil }
        // 多值帧以 NUL 分隔，这里取第一个值；去掉结尾的 NUL 填充。
        let first = text.split(separator: "\0", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
        return first
    }
}
