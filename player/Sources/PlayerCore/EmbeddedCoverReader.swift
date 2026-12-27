import Foundation

/// 从音频文件里抽取内嵌封面图片的原始字节：FLAC 的 PICTURE 块 / ID3v2 的 APIC 帧。
/// 优先取「封面（Front Cover，类型 3）」；没有则取第一张。解析失败返回 nil（不抛错）。
public enum EmbeddedCoverReader {
    public static func read(url: URL, format: MediaFormat) -> Data? {
        switch format {
        case .flac:
            if let data = readFlacPicture(url: url) { return data }
            // 兼容「ID3v2 前缀 + fLaC」的文件：FLAC 里没有图片时再看开头的 ID3
            return readID3Picture(url: url)
        case .mp3:
            return readID3Picture(url: url)
        }
    }

    // MARK: - FLAC

    static func readFlacPicture(url: URL) -> Data? {
        do {
            let reader = try FileByteReader(url: url)
            defer { reader.close() }

            var head = Array(try reader.read(4))
            if head.count == 4, head[0] == 0x49, head[1] == 0x44, head[2] == 0x33 {
                // 跳过开头的 ID3v2 头（10 字节 + syncsafe 长度），与 FlacMetadataReader 一致
                let rest = Array(try reader.read(6))
                let header = head + rest
                let sizeBytes = [header[6], header[7], header[8], header[9]]
                guard !sizeBytes.contains(where: { $0 & 0x80 != 0 }) else { return nil }
                let tagSize = (Int(sizeBytes[0]) << 21) | (Int(sizeBytes[1]) << 14) | (Int(sizeBytes[2]) << 7) | Int(sizeBytes[3])
                guard tagSize <= 32 * 1024 * 1024 else { return nil }
                try reader.skip(tagSize)
                head = Array(try reader.read(4))
            }
            guard head == [0x66, 0x4C, 0x61, 0x43] else { return nil }

            var isLast = false
            var firstPicture: Data?
            while !isLast {
                let h = try reader.read(4)
                isLast = (h[0] & 0x80) != 0
                let type = h[0] & 0x7F
                let length = (Int(h[1]) << 16) | (Int(h[2]) << 8) | Int(h[3])
                if type == 6 {
                    guard length > 0, length <= 20 * 1024 * 1024, Int64(length) <= reader.remaining else {
                        return firstPicture
                    }
                    let payload = try reader.read(length)
                    if let parsed = parseFlacPictureBlock(payload) {
                        if parsed.type == 3 { return parsed.data } // 封面（Front Cover）
                        if firstPicture == nil { firstPicture = parsed.data }
                    }
                } else {
                    try reader.skip(length)
                }
            }
            return firstPicture
        } catch {
            return nil
        }
    }

    /// PICTURE 块（大端）：type u32 | mimeLen u32 + mime | descLen u32 + desc | width/height/depth/colors 各 u32 | dataLen u32 + data
    static func parseFlacPictureBlock(_ payload: Data) -> (type: UInt32, data: Data)? {
        let b = [UInt8](payload)
        var i = 0
        func nextU32() -> UInt32? {
            guard i + 4 <= b.count else { return nil }
            let value = (UInt32(b[i]) << 24) | (UInt32(b[i + 1]) << 16) | (UInt32(b[i + 2]) << 8) | UInt32(b[i + 3])
            i += 4
            return value
        }
        guard let pictureType = nextU32(), let mimeLength = nextU32(), Int(mimeLength) <= b.count - i else { return nil }
        i += Int(mimeLength)
        guard let descLength = nextU32(), Int(descLength) <= b.count - i else { return nil }
        i += Int(descLength)
        guard nextU32() != nil, nextU32() != nil, nextU32() != nil, nextU32() != nil else { return nil }
        guard let dataLength = nextU32(), dataLength > 0, Int(dataLength) <= b.count - i else { return nil }
        let data = Data(b[i..<(i + Int(dataLength))])
        return (pictureType, data)
    }

    // MARK: - ID3v2 APIC

    static func readID3Picture(url: URL) -> Data? {
        do {
            let reader = try FileByteReader(url: url)
            defer { reader.close() }

            let header = Array(try reader.readUpTo(10))
            guard header.count == 10, header[0] == 0x49, header[1] == 0x44, header[2] == 0x33 else { return nil }
            let major = header[3]
            guard major == 3 || major == 4 else { return nil }
            let s = [header[6], header[7], header[8], header[9]]
            guard !s.contains(where: { $0 & 0x80 != 0 }) else { return nil }
            let tagSize = (Int(s[0]) << 21) | (Int(s[1]) << 14) | (Int(s[2]) << 7) | Int(s[3])
            guard tagSize > 0, tagSize <= 32 * 1024 * 1024 else { return nil }
            let data = Array(try reader.readUpTo(tagSize))

            var pos = 0
            var firstPicture: Data?
            while pos + 10 <= data.count {
                if data[pos] == 0 { break } // 填充零
                let idBytes = Array(data[pos..<(pos + 4)])
                guard idBytes.allSatisfy({ ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x41 && $0 <= 0x5A) }) else { break }
                let frameID = String(bytes: idBytes, encoding: .ascii) ?? ""
                let size: Int
                if major == 4 {
                    let fb = Array(data[(pos + 4)..<(pos + 8)])
                    guard !fb.contains(where: { $0 & 0x80 != 0 }) else { break }
                    size = (Int(fb[0]) << 21) | (Int(fb[1]) << 14) | (Int(fb[2]) << 7) | Int(fb[3])
                } else {
                    size = (Int(data[pos + 4]) << 24) | (Int(data[pos + 5]) << 16) | (Int(data[pos + 6]) << 8) | Int(data[pos + 7])
                }
                guard pos + 10 + size <= data.count else { break }
                if frameID == "APIC" {
                    let payload = Array(data[(pos + 10)..<(pos + 10 + size)])
                    if let picture = parseAPIC(payload) {
                        if picture.type == 3 { return picture.data } // 封面（Front Cover）
                        if firstPicture == nil { firstPicture = picture.data }
                    }
                }
                pos += 10 + size
            }
            return firstPicture
        } catch {
            return nil
        }
    }

    /// APIC：encoding(1) | mime（Latin-1，0 结尾）| pictureType(1) | description（按编码的终止符结尾）| 图片数据
    static func parseAPIC(_ payload: [UInt8]) -> (type: UInt8, data: Data)? {
        guard payload.count > 4 else { return nil }
        let encoding = payload[0]
        var i = 1
        guard let mimeEnd = payload[i...].firstIndex(of: 0) else { return nil }
        i = mimeEnd + 1
        guard i < payload.count else { return nil }
        let pictureType = payload[i]
        i += 1
        if encoding == 1 || encoding == 2 {
            // UTF-16 描述：两个 0 字节结尾，按 2 字节步进
            var found = false
            while i + 1 < payload.count {
                if payload[i] == 0 && payload[i + 1] == 0 {
                    i += 2
                    found = true
                    break
                }
                i += 2
            }
            if !found { return nil }
        } else {
            guard let descEnd = payload[i...].firstIndex(of: 0) else { return nil }
            i = descEnd + 1
        }
        guard i < payload.count else { return nil }
        let image = Data(payload[i...])
        return image.isEmpty ? nil : (pictureType, image)
    }
}
