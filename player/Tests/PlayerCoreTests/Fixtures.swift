import Foundation
import AppKit
@testable import PlayerCore

/// 合成夹具：不含任何受版权保护的音频；只拼最小的二进制头供解析器测试。
enum Fixture {
    static func makeTempDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("music-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }

    static func delete(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: - FLAC

    static func flacData(
        sampleRate: Int = 44100,
        totalSamples: Int = 200 * 44100,
        tags: [(String, String)] = [],
        picture: Bool = false,
        corruptFirstItemLength: Bool = false,
        embeddedCoverImage: Data? = nil,
        extraPictures: [(type: UInt32, data: Data)] = []
    ) -> Data {
        var blocks: [(type: UInt8, payload: Data)] = []

        var streamInfo = Data(count: 34)
        streamInfo[0] = 0x10
        streamInfo[1] = 0x00
        streamInfo[2] = 0x10
        streamInfo[3] = 0x00
        let packed: UInt64 = (UInt64(sampleRate) << 44)
            | (UInt64(1) << 41)        // channels - 1 = 1
            | (UInt64(15) << 36)       // bits per sample - 1 = 15
            | UInt64(totalSamples)
        for i in 0..<8 {
            streamInfo[10 + i] = UInt8(truncatingIfNeeded: packed >> UInt64(56 - 8 * i))
        }
        blocks.append((0, streamInfo))

        if !tags.isEmpty {
            var comment = Data()
            let vendor = Array("fixture".utf8)
            appendLE32(&comment, UInt32(vendor.count))
            comment.append(contentsOf: vendor)
            appendLE32(&comment, UInt32(tags.count))
            for (index, pair) in tags.enumerated() {
                let item = Array("\(pair.0)=\(pair.1)".utf8)
                let length = (corruptFirstItemLength && index == 0) ? item.count + 64 : item.count
                appendLE32(&comment, UInt32(length))
                comment.append(contentsOf: item)
            }
            blocks.append((4, comment))
        }

        if picture {
            blocks.append((6, flacPicturePayload(type: 3, data: Data([0xFF, 0xD8, 0xFF, 0xD9]))))
        }
        if let embeddedCoverImage {
            blocks.append((6, flacPicturePayload(type: 3, data: embeddedCoverImage)))
        }
        for extra in extraPictures {
            blocks.append((6, flacPicturePayload(type: extra.type, data: extra.data)))
        }

        var data = Data([0x66, 0x4C, 0x61, 0x43]) // "fLaC"
        for (index, item) in blocks.enumerated() {
            data.append(block(type: item.type, payload: item.payload, isLast: index == blocks.count - 1))
        }
        return data
    }

    /// FLAC PICTURE 块负载：type | mime | desc | width/height/depth/colors | data
    static func flacPicturePayload(type: UInt32, data: Data, mime: String = "image/jpeg") -> Data {
        var payload = Data()
        appendBE32(&payload, type)
        let mimeBytes = Array(mime.utf8)
        appendBE32(&payload, UInt32(mimeBytes.count))
        payload.append(contentsOf: mimeBytes)
        appendBE32(&payload, 0) // description length
        appendBE32(&payload, 16) // width
        appendBE32(&payload, 16) // height
        appendBE32(&payload, 24) // depth
        appendBE32(&payload, 0)  // colors
        appendBE32(&payload, UInt32(data.count))
        payload.append(data)
        return payload
    }

    static func block(type: UInt8, payload: Data, isLast: Bool) -> Data {
        var out = Data()
        out.append(type | (isLast ? 0x80 : 0))
        let length = payload.count
        out.append(UInt8((length >> 16) & 0xFF))
        out.append(UInt8((length >> 8) & 0xFF))
        out.append(UInt8(length & 0xFF))
        out.append(payload)
        return out
    }

    static func appendLE32(_ data: inout Data, _ value: UInt32) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
        data.append(UInt8((value >> 16) & 0xFF))
        data.append(UInt8((value >> 24) & 0xFF))
    }

    static func appendBE32(_ data: inout Data, _ value: UInt32) {
        data.append(UInt8((value >> 24) & 0xFF))
        data.append(UInt8((value >> 16) & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
        data.append(UInt8(value & 0xFF))
    }

    static func appendSyncSafe32(_ data: inout Data, _ value: UInt32) {
        data.append(UInt8((value >> 21) & 0x7F))
        data.append(UInt8((value >> 14) & 0x7F))
        data.append(UInt8((value >> 7) & 0x7F))
        data.append(UInt8(value & 0x7F))
    }

    // MARK: - ID3

    static func id3Tag(version: UInt8 = 3, frames: [(id: String, payload: Data)]) -> Data {
        var body = Data()
        for frame in frames {
            body.append(contentsOf: Array(frame.id.utf8))
            if version == 4 {
                appendSyncSafe32(&body, UInt32(frame.payload.count))
            } else {
                appendBE32(&body, UInt32(frame.payload.count))
            }
            body.append(0)
            body.append(0)
            body.append(frame.payload)
        }
        var tag = Data([0x49, 0x44, 0x33, version, 0x00, 0x00])
        appendSyncSafe32(&tag, UInt32(body.count))
        tag.append(body)
        return tag
    }

    static func textFrame(_ text: String, encoding: UInt8 = 3) -> Data {
        var data = Data([encoding])
        switch encoding {
        case 0:
            data.append(contentsOf: Array(text.utf8))
        case 1:
            data.append(contentsOf: [0xFF, 0xFE])
            for unit in text.utf16 {
                data.append(UInt8(unit & 0xFF))
                data.append(UInt8(unit >> 8))
            }
        case 2:
            for unit in text.utf16 {
                data.append(UInt8(unit >> 8))
                data.append(UInt8(unit & 0xFF))
            }
        default:
            data.append(contentsOf: Array(text.utf8))
        }
        return data
    }

    /// ID3v2.3 里常见的非规范写法：encoding=0 却塞 GBK 字节。
    static func gbkFrame(_ text: String) -> Data {
        var data = Data([0x00])
        data.append(text.data(using: TextDecoding.gb18030) ?? Data())
        return data
    }

    // MARK: - 封面夹具

    /// APIC 帧负载：encoding | mime(0结尾) | pictureType | description(按编码终止) | 图片数据
    static func apicFrame(
        imageData: Data,
        pictureType: UInt8 = 3,
        mime: String = "image/jpeg",
        description: String = "",
        encoding: UInt8 = 0
    ) -> Data {
        var payload = Data([encoding])
        payload.append(contentsOf: Array(mime.utf8))
        payload.append(0)
        payload.append(pictureType)
        switch encoding {
        case 1:
            payload.append(contentsOf: [0xFF, 0xFE])
            for unit in description.utf16 {
                payload.append(UInt8(unit & 0xFF))
                payload.append(UInt8(unit >> 8))
            }
            payload.append(0)
            payload.append(0)
        case 2:
            for unit in description.utf16 {
                payload.append(UInt8(unit >> 8))
                payload.append(UInt8(unit & 0xFF))
            }
            payload.append(0)
            payload.append(0)
        default:
            payload.append(contentsOf: Array(description.utf8))
            payload.append(0)
        }
        payload.append(imageData)
        return payload
    }

    /// 纯色小图（PNG / JPEG 字节），用于封面解析与取色测试。
    static func solidImageData(
        red: CGFloat,
        green: CGFloat,
        blue: CGFloat,
        type: NSBitmapImageRep.FileType = .png,
        side: Int = 8
    ) -> Data {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: side,
            pixelsHigh: side,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        for y in 0..<side {
            for x in 0..<side {
                rep.setColor(NSColor(deviceRed: red, green: green, blue: blue, alpha: 1), atX: x, y: y)
            }
        }
        return rep.representation(using: type, properties: [:])!
    }
}
