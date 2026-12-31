import Foundation
import AppKit
import CoreImage
import CryptoKit

/// 封面解析（只读）：同目录第一张 jpg（按文件名排序）→ 曲目内嵌封面 → nil（UI 用渐变占位）。
/// 内嵌封面解码后缩到 ≤ 900px 并缓存为 JPEG 到 `~/Library/Caches/MusicPlayer/covers/<哈希>.jpg`；
/// 目录 jpg 只做内存缓存；主色用 CoreImage CIAreaAverage 取平均色。线程安全（可在后台线程调用）。
public final class CoverResolver: @unchecked Sendable {
    public static let maxImageDimension: CGFloat = 900

    private let rootURL: URL
    private let cacheDirectory: URL

    private let lock = NSLock()
    private var foldersChecked = Set<String>()
    private var folderImages: [String: URL] = [:]
    private var memoryImages: [String: NSImage] = [:]
    private var memoryColors: [String: NSColor] = [:]

    public init(rootURL: URL, cacheDirectory: URL? = nil) {
        self.rootURL = rootURL
        if let cacheDirectory {
            self.cacheDirectory = cacheDirectory
        } else {
            let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            self.cacheDirectory = base
                .appendingPathComponent("MusicPlayer", isDirectory: true)
                .appendingPathComponent("covers", isDirectory: true)
        }
    }

    // MARK: - 对外

    /// 曲目封面：同目录第一张 jpg → 内嵌封面 → nil。
    public func coverImage(for track: Track) -> NSImage? {
        let directory = Self.directoryPath(of: track.relativePath)
        if let url = firstImageURL(inRelativeDirectory: directory) {
            return loadFolderImage(url: url)
        }
        guard track.hasEmbeddedCover else { return nil }
        return loadEmbeddedImage(for: track)
    }

    /// 目录卡片封面：目录自己的 jpg → 目录第一首曲目的内嵌封面 → nil。
    public func coverImage(for node: FolderNode) -> NSImage? {
        if let url = firstImageURL(inRelativeDirectory: node.relativePath) {
            return loadFolderImage(url: url)
        }
        if let first = node.tracks.first, first.hasEmbeddedCover {
            return loadEmbeddedImage(for: first)
        }
        return nil
    }

    /// 专辑封面：专辑目录（多碟时为上级专辑目录）的第一张 jpg → 专辑里第一首带内嵌封面的曲目 → nil。
    /// 资料库视图用；不跨目录借图，拿不到返回 nil 由 UI 显示占位。
    public func coverImage(for album: LibraryAlbum) -> NSImage? {
        if let url = firstImageURL(inRelativeDirectory: album.imageDirectory) {
            return loadFolderImage(url: url)
        }
        if let track = album.coverTrack {
            return loadEmbeddedImage(for: track)
        }
        return nil
    }

    /// 曲目封面的主色（平均色）；没有封面返回 nil。
    public func dominantColor(for track: Track) -> NSColor? {
        let key = "color:track:\(track.relativePath)|\(track.fileSize)|\(track.modifiedAt)"
        lock.lock()
        if let cached = memoryColors[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()
        guard let image = coverImage(for: track), let color = Self.averageColor(of: image) else { return nil }
        lock.lock()
        memoryColors[key] = color
        lock.unlock()
        return color
    }

    /// 内嵌封面的磁盘缓存路径（测试与排查用）。
    public func cacheFileURL(for track: Track) -> URL {
        let digest = SHA256.hash(data: Data("embedded|\(track.relativePath)|\(track.fileSize)|\(track.modifiedAt)".utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined().prefix(20)
        return cacheDirectory.appendingPathComponent("\(hex).jpg")
    }

    // MARK: - 目录 jpg

    private static func directoryPath(of relativePath: String) -> String {
        let dir = (relativePath as NSString).deletingLastPathComponent
        return dir == "." ? "" : dir
    }

    private func firstImageURL(inRelativeDirectory relative: String) -> URL? {
        lock.lock()
        if foldersChecked.contains(relative) {
            let cached = folderImages[relative]
            lock.unlock()
            return cached
        }
        lock.unlock()

        let dirURL = relative.isEmpty ? rootURL : rootURL.appendingPathComponent(relative, isDirectory: true)
        let entries = (try? FileManager.default.contentsOfDirectory(at: dirURL, includingPropertiesForKeys: nil, options: [])) ?? []
        let images = entries.filter { url in
            let name = url.lastPathComponent
            if name.hasPrefix(".") { return false }
            let ext = url.pathExtension.lowercased()
            return ext == "jpg" || ext == "jpeg"
        }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        let first = images.first

        lock.lock()
        foldersChecked.insert(relative)
        if let first { folderImages[relative] = first }
        lock.unlock()
        return first
    }

    private func loadFolderImage(url: URL) -> NSImage? {
        let key = "folder:" + url.path
        lock.lock()
        if let cached = memoryImages[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()
        guard let image = NSImage(contentsOf: url) else { return nil }
        let scaled = Self.downscaled(image, maxDimension: Self.maxImageDimension)
        lock.lock()
        memoryImages[key] = scaled
        lock.unlock()
        return scaled
    }

    // MARK: - 内嵌封面

    private func loadEmbeddedImage(for track: Track) -> NSImage? {
        let key = "embedded:\(track.relativePath)|\(track.fileSize)|\(track.modifiedAt)"
        lock.lock()
        if let cached = memoryImages[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let fileURL = cacheFileURL(for: track)
        if let data = try? Data(contentsOf: fileURL), let image = NSImage(data: data) {
            lock.lock()
            memoryImages[key] = image
            lock.unlock()
            return image
        }

        let sourceURL = rootURL.appendingPathComponent(track.relativePath)
        guard let raw = EmbeddedCoverReader.read(url: sourceURL, format: track.format),
              let image = NSImage(data: raw) else { return nil }
        let scaled = Self.downscaled(image, maxDimension: Self.maxImageDimension)
        // 写缩略图缓存（派生数据；写失败不影响显示）
        if let cg = scaled.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            let rep = NSBitmapImageRep(cgImage: cg)
            if let jpeg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.85]) {
                try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
                try? jpeg.write(to: fileURL, options: .atomic)
            }
        }
        lock.lock()
        memoryImages[key] = scaled
        lock.unlock()
        return scaled
    }

    // MARK: - 缩放与取色

    static func downscaled(_ image: NSImage, maxDimension: CGFloat) -> NSImage {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return image }
        let width = CGFloat(cg.width), height = CGFloat(cg.height)
        guard width > 0, height > 0 else { return image }
        let scale = min(1, maxDimension / max(width, height))
        if scale >= 1 {
            return NSImage(cgImage: cg, size: NSSize(width: width, height: height))
        }
        let targetWidth = max(1, Int((width * scale).rounded()))
        let targetHeight = max(1, Int((height * scale).rounded()))
        guard let context = CGContext(
            data: nil,
            width: targetWidth,
            height: targetHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return image }
        context.interpolationQuality = .high
        context.draw(cg, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
        guard let out = context.makeImage() else { return image }
        return NSImage(cgImage: out, size: NSSize(width: targetWidth, height: targetHeight))
    }

    /// 对整图取平均色（CIAreaAverage → 1×1 位图；软件渲染，无 GPU 环境也稳定）。
    public static func averageColor(of image: NSImage) -> NSColor? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let input = CIImage(cgImage: cg)
        guard let filter = CIFilter(name: "CIAreaAverage") else { return nil }
        filter.setValue(input, forKey: kCIInputImageKey)
        filter.setValue(CIVector(cgRect: input.extent), forKey: kCIInputExtentKey)
        guard let output = filter.outputImage else { return nil }
        let context = CIContext(options: [.useSoftwareRenderer: true])
        var bitmap = [UInt8](repeating: 0, count: 4)
        context.render(
            output.cropped(to: CGRect(x: 0, y: 0, width: 1, height: 1)),
            toBitmap: &bitmap,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        return NSColor(
            srgbRed: CGFloat(bitmap[0]) / 255.0,
            green: CGFloat(bitmap[1]) / 255.0,
            blue: CGFloat(bitmap[2]) / 255.0,
            alpha: 1
        )
    }
}
