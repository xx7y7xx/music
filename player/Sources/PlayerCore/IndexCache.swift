import Foundation
import CryptoKit

/// 索引缓存：`~/Library/Caches/MusicPlayer/index-<曲库路径哈希>.json`（可再生的派生数据）。
public final class IndexCacheStore {
    /// 2：Track.duration 开始为 MP3 补齐（AudioToolbox 探测）——旧缓存自动失效，重读一次。
    public static let schemaVersion = 2

    public let directoryURL: URL

    public init(directoryURL: URL? = nil) {
        if let directoryURL {
            self.directoryURL = directoryURL
        } else {
            let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            self.directoryURL = base.appendingPathComponent("MusicPlayer", isDirectory: true)
        }
    }

    public func cacheFileURL(forRootPath rootPath: String) -> URL {
        let digest = SHA256.hash(data: Data(rootPath.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined().prefix(16)
        return directoryURL.appendingPathComponent("index-\(hex).json")
    }

    /// 读缓存；文件不存在、损坏、schema 版本或 rootPath 不匹配都返回 nil（当作没有缓存，重新扫描即可）。
    public func load(rootPath: String) -> IndexSnapshot? {
        let url = cacheFileURL(forRootPath: rootPath)
        guard let data = try? Data(contentsOf: url) else { return nil }
        guard let snapshot = try? JSONDecoder().decode(IndexSnapshot.self, from: data) else { return nil }
        guard snapshot.schemaVersion == Self.schemaVersion, snapshot.rootPath == rootPath else { return nil }
        return snapshot
    }

    public func save(rootPath: String, generatedAt: Date, tracks: [Track]) throws {
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let snapshot = IndexSnapshot(
            schemaVersion: Self.schemaVersion,
            rootPath: rootPath,
            generatedAt: generatedAt,
            tracks: tracks
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(snapshot)
        try data.write(to: cacheFileURL(forRootPath: rootPath), options: .atomic)
    }
}
