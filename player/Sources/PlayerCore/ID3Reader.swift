import Foundation

/// MP3 的 ID3v2（v2.3 / v2.4）解析：标题 / 歌手 / 专辑 / 年份 / 曲序 / 流派 / 是否有内嵌封面（APIC）。
/// 没有 ID3 标签不算读取失败（只是没有标签）；ID3v2.2 等不支持的版本、长度越界、截断记入 issue。
public enum ID3Reader {
    public static func read(url: URL) -> RawAudioMetadata {
        var out = RawAudioMetadata()
        do {
            let reader = try FileByteReader(url: url)
            defer { reader.close() }

            let header = try reader.readUpTo(10)
            guard header.count >= 10, header[0] == 0x49, header[1] == 0x44, header[2] == 0x33 else {
                return out // 没有 ID3v2 标签头
            }
            let major = header[3]
            guard major == 3 || major == 4 else {
                out.issue = "ID3v2.\(major) 标签版本不支持"
                return out
            }
            let sizeBytes = [header[6], header[7], header[8], header[9]]
            if sizeBytes.contains(where: { $0 & 0x80 != 0 }) {
                out.issue = "ID3 标签长度非法"
                return out
            }
            let tagSize = (Int(sizeBytes[0]) << 21) | (Int(sizeBytes[1]) << 14) | (Int(sizeBytes[2]) << 7) | Int(sizeBytes[3])
            if tagSize == 0 { return out }
            if tagSize > 32 * 1024 * 1024 {
                out.issue = "ID3 标签过大（\(tagSize) 字节）"
                return out
            }
            if Int64(tagSize) > reader.remaining {
                out.issue = "ID3 标签被截断（声明 \(tagSize) 字节，实际 \(reader.remaining) 字节）"
            }
            let data = [UInt8](try reader.readUpTo(tagSize))
            parseFrames(data, major: major, into: &out)
        } catch {
            out.issue = out.issue ?? "文件被截断，无法读取元数据"
        }
        return out
    }

    static func parseFrames(_ data: [UInt8], major: UInt8, into out: inout RawAudioMetadata) {
        let n = data.count
        var pos = 0
        while pos < n {
            if data[pos] == 0 { break } // 之后都是填充零
            guard n - pos >= 10 else {
                out.issue = out.issue ?? "ID3 帧被截断"
                break
            }
            let idBytes = Array(data[pos..<(pos + 4)])
            let validID = idBytes.allSatisfy { ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x41 && $0 <= 0x5A) }
            guard validID else {
                out.issue = out.issue ?? "ID3 帧头非法"
                break
            }
            let frameID = String(bytes: idBytes, encoding: .ascii) ?? ""
            let size: Int
            if major == 4 {
                let s = Array(data[(pos + 4)..<(pos + 8)])
                if s.contains(where: { $0 & 0x80 != 0 }) {
                    out.issue = out.issue ?? "ID3 帧长度字段非法（\(frameID)）"
                    break
                }
                size = (Int(s[0]) << 21) | (Int(s[1]) << 14) | (Int(s[2]) << 7) | Int(s[3])
            } else {
                size = (Int(data[pos + 4]) << 24) | (Int(data[pos + 5]) << 16) | (Int(data[pos + 6]) << 8) | Int(data[pos + 7])
            }
            guard pos + 10 + size <= n else {
                out.issue = out.issue ?? "ID3 帧长度越界（\(frameID)）"
                break
            }
            let payload = Array(data[(pos + 10)..<(pos + 10 + size)])
            applyFrame(id: frameID, payload: payload, into: &out)
            pos += 10 + size
        }
    }

    private static func applyFrame(id: String, payload: [UInt8], into out: inout RawAudioMetadata) {
        if id == "APIC" {
            out.hasEmbeddedCover = true // 只记存在性；M4 由封面解析按需再读
            return
        }
        guard ["TIT2", "TPE1", "TALB", "TYER", "TDRC", "TRCK", "TCON"].contains(id) else { return }
        guard let encoding = payload.first else { return }
        let raw = Data(payload.dropFirst())
        guard let text = TextDecoding.decodeID3Text(encoding: encoding, bytes: raw) else {
            out.issue = out.issue ?? "标签文本解码失败（\(id)）"
            return
        }
        switch id {
        case "TIT2":
            if out.title == nil { out.title = TagNormalizer.text(text) }
        case "TPE1":
            if out.artist == nil { out.artist = TagNormalizer.text(text) }
        case "TALB":
            if out.album == nil { out.album = TagNormalizer.text(text) }
        case "TYER", "TDRC":
            if out.year == nil { out.year = TagNormalizer.year(text) }
        case "TRCK":
            if out.trackNumber == nil { out.trackNumber = TagNormalizer.trackNumber(text) }
        case "TCON":
            if out.genre == nil { out.genre = TagNormalizer.text(text) }
        default:
            break
        }
    }
}
