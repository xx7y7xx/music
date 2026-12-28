import Foundation

public struct RawAudioMetadata: Equatable, Sendable {
    public var title: String?
    public var artist: String?
    public var album: String?
    public var year: Int?
    public var trackNumber: Int?
    public var genre: String?
    public var duration: Double?
    public var hasEmbeddedCover: Bool = false
    /// 仅「有标签/封面结构但读不出来」才设置。
    public var issue: String?

    public init() {}
}

public enum AudioMetadataReader {
    public static func read(url: URL, format: MediaFormat) -> RawAudioMetadata {
        switch format {
        case .flac:
            return FlacMetadataReader.read(url: url)
        case .mp3:
            var meta = ID3Reader.read(url: url)
            // MP3 的 ID3 标签不含时长：扫描阶段用 AudioToolbox 只读头部补上（M7），列表不再显示「–:–」。
            if meta.duration == nil {
                meta.duration = AudioDurationProbe.estimatedDuration(url: url)
            }
            return meta
        }
    }
}

/// 顺序读文件的最小封装（只读文件头，不把整首歌读进内存）。
final class FileByteReader {
    enum ReadError: Error { case truncated }

    private let handle: FileHandle
    let size: Int64
    private(set) var offset: Int64 = 0

    init(url: URL) throws {
        handle = try FileHandle(forReadingFrom: url)
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
    }

    func close() {
        try? handle.close()
    }

    var remaining: Int64 { max(0, size - offset) }

    func read(_ count: Int) throws -> Data {
        guard count > 0 else { return Data() }
        guard let data = try handle.read(upToCount: count), data.count == count else {
            throw ReadError.truncated
        }
        offset += Int64(count)
        return data
    }

    /// 读最多 count 字节（文件尾不足时返回实际读到的；不抛错）。
    func readUpTo(_ count: Int) throws -> Data {
        guard count > 0 else { return Data() }
        let data = try handle.read(upToCount: count) ?? Data()
        offset += Int64(data.count)
        return data
    }

    func skip(_ count: Int) throws {
        guard count > 0 else { return }
        guard offset + Int64(count) <= size else { throw ReadError.truncated }
        let target = offset + Int64(count)
        try handle.seek(toOffset: UInt64(target))
        offset = target
    }
}
