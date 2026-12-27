import Foundation

/// FLAC 文件头解析：STREAMINFO（时长）、VORBIS_COMMENT（六项标签）、PICTURE（封面是否存在）。
/// 只读元数据块，跳过图片二进制与音频帧。
public enum FlacMetadataReader {
    private static let magic: [UInt8] = [0x66, 0x4C, 0x61, 0x43] // "fLaC"

    public static func read(url: URL) -> RawAudioMetadata {
        var out = RawAudioMetadata()
        do {
            let reader = try FileByteReader(url: url)
            defer { reader.close() }

            var first4 = Array(try reader.read(4))

            // 现实里存在「ID3v2 标签 + fLaC」拼接的文件（Daft Punk / Linkin Park 等 13 首）：
            // 跳过 ID3v2 头（10 字节 + syncsafe 长度），再用其中的标签补齐 FLAC 里没有的字段。
            var id3PrefixMeta: RawAudioMetadata?
            if first4.count == 4, first4[0] == 0x49, first4[1] == 0x44, first4[2] == 0x33 {
                let rest = Array(try reader.read(6))
                let header = first4 + rest
                let major = header[3]
                let sizeBytes = [header[6], header[7], header[8], header[9]]
                guard !sizeBytes.contains(where: { $0 & 0x80 != 0 }) else {
                    out.issue = "开头的 ID3 标签长度非法"
                    return out
                }
                let tagSize = (Int(sizeBytes[0]) << 21) | (Int(sizeBytes[1]) << 14) | (Int(sizeBytes[2]) << 7) | Int(sizeBytes[3])
                guard tagSize <= 32 * 1024 * 1024 else {
                    out.issue = "开头的 ID3 标签过大（\(tagSize) 字节）"
                    return out
                }
                try reader.skip(tagSize)
                if major == 3 || major == 4 {
                    id3PrefixMeta = ID3Reader.read(url: url)
                }
                first4 = Array(try reader.read(4))
            }
            defer {
                if let prefix = id3PrefixMeta {
                    Self.merge(prefix, into: &out)
                }
            }

            guard first4 == magic else {
                out.issue = out.issue ?? "不是有效的 FLAC 文件（缺少 fLaC 标记）"
                return out
            }

            var isLast = false
            var blockIndex = 0
            while !isLast {
                let header = try reader.read(4)
                isLast = (header[0] & 0x80) != 0
                let type = header[0] & 0x7F
                let length = (Int(header[1]) << 16) | (Int(header[2]) << 8) | Int(header[3])

                if type == 127 {
                    out.issue = out.issue ?? "FLAC 元数据块类型非法（127）"
                    break
                }
                if blockIndex == 0 && type != 0 {
                    out.issue = out.issue ?? "FLAC 首个元数据块不是 STREAMINFO"
                }

                switch type {
                case 0: // STREAMINFO
                    guard length >= 34 else {
                        out.issue = out.issue ?? "STREAMINFO 块长度非法（\(length)）"
                        return out
                    }
                    let payload = try reader.read(length)
                    parseStreamInfo(payload, into: &out)
                case 4: // VORBIS_COMMENT
                    guard Int64(length) <= reader.remaining else {
                        out.issue = out.issue ?? "Vorbis Comment 块长度越界"
                        break
                    }
                    let payload = try reader.read(length)
                    parseVorbisComment(payload, into: &out)
                case 6: // PICTURE：只要存在性
                    out.hasEmbeddedCover = true
                    try reader.skip(length)
                default:
                    try reader.skip(length)
                }
                blockIndex += 1
            }
        } catch {
            out.issue = out.issue ?? "FLAC 元数据被截断"
        }
        return out
    }

    static func parseStreamInfo(_ payload: Data, into out: inout RawAudioMetadata) {
        let p = [UInt8](payload.prefix(18))
        guard p.count >= 18 else { return }
        // 0..1 min block、2..3 max block、4..6 min frame、7..9 max frame
        // 10..17：采样率 20 位 | 声道 3 位 | 位深 5 位 | 总采样数 36 位
        let sampleRate = (UInt32(p[10]) << 12) | (UInt32(p[11]) << 4) | (UInt32(p[12]) >> 4)
        let totalHigh = UInt64(p[13] & 0x0F)
        let totalLow = (UInt64(p[14]) << 24) | (UInt64(p[15]) << 16) | (UInt64(p[16]) << 8) | UInt64(p[17])
        let totalSamples = (totalHigh << 32) | totalLow
        if sampleRate > 0 && totalSamples > 0 {
            out.duration = Double(totalSamples) / Double(sampleRate)
        }
    }

    static func parseVorbisComment(_ payload: Data, into out: inout RawAudioMetadata) {
        let bytes = [UInt8](payload)
        func u32(_ offset: Int) -> Int? {
            guard offset >= 0, offset + 4 <= bytes.count else { return nil }
            return Int(bytes[offset])
                | (Int(bytes[offset + 1]) << 8)
                | (Int(bytes[offset + 2]) << 16)
                | (Int(bytes[offset + 3]) << 24)
        }

        guard let vendorLength = u32(0), vendorLength <= bytes.count - 4 else {
            out.issue = out.issue ?? "Vorbis Comment 块长度越界"
            return
        }
        var cursor = 4 + vendorLength
        guard let count = u32(cursor) else {
            out.issue = out.issue ?? "Vorbis Comment 块长度越界"
            return
        }
        cursor += 4

        for _ in 0..<count {
            guard cursor <= bytes.count, let length = u32(cursor), length <= bytes.count - cursor - 4 else {
                out.issue = out.issue ?? "Vorbis Comment 块长度越界"
                return
            }
            cursor += 4
            let item = Data(bytes[cursor..<(cursor + length)])
            cursor += length
            guard let text = String(data: item, encoding: .utf8) else {
                out.issue = out.issue ?? "标签文本不是有效的 UTF-8"
                continue
            }
            guard let eq = text.firstIndex(of: "=") else { continue }
            let key = text[..<eq].uppercased()
            let value = String(text[text.index(after: eq)...])
            applyField(key: key, value: value, into: &out)
        }
    }

    private static func applyField(key: String, value: String, into out: inout RawAudioMetadata) {
        switch key {
        case "TITLE":
            if out.title == nil { out.title = TagNormalizer.text(value) }
        case "ARTIST":
            if out.artist == nil { out.artist = TagNormalizer.text(value) }
        case "ALBUM":
            if out.album == nil { out.album = TagNormalizer.text(value) }
        case "DATE", "YEAR":
            if out.year == nil { out.year = TagNormalizer.year(value) }
        case "TRACKNUMBER":
            if out.trackNumber == nil { out.trackNumber = TagNormalizer.trackNumber(value) }
        case "GENRE":
            if out.genre == nil { out.genre = TagNormalizer.text(value) }
        default:
            break
        }
    }

    /// 把开头的 ID3 标签字段并入 FLAC 解析结果：FLAC 自己的标签优先，缺的用 ID3 补。
    private static func merge(_ prefix: RawAudioMetadata, into out: inout RawAudioMetadata) {
        if out.title == nil { out.title = prefix.title }
        if out.artist == nil { out.artist = prefix.artist }
        if out.album == nil { out.album = prefix.album }
        if out.year == nil { out.year = prefix.year }
        if out.trackNumber == nil { out.trackNumber = prefix.trackNumber }
        if out.genre == nil { out.genre = prefix.genre }
        if out.duration == nil { out.duration = prefix.duration }
        out.hasEmbeddedCover = out.hasEmbeddedCover || prefix.hasEmbeddedCover
    }
}
