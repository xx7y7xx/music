import Foundation
import AudioToolbox

/// 音频时长探测（M7 收尾）：用 AudioToolbox 的解析器只读头部取「预计时长」。
/// FLAC 的时长来自 STREAMINFO；MP3 的 ID3 标签里没有时长，M1–M6 扫描时留空、列表显示「–:–」。
/// M7 起在扫描阶段为缺时长的文件补上（索引缓存 schema 1 → 2，旧缓存自动失效重读一次）。
public enum AudioDurationProbe {
    /// 读音频文件（MP3 等）的预计时长（秒）；打不开或解析不出返回 nil（调用方保持原值，不报错）。
    public static func estimatedDuration(url: URL) -> Double? {
        var fileID: AudioFileID?
        let openStatus = AudioFileOpenURL(url as CFURL, .readPermission, 0, &fileID)
        guard openStatus == noErr, let fileID else { return nil }
        defer { _ = AudioFileClose(fileID) }

        var duration: Float64 = 0
        var size = UInt32(MemoryLayout<Float64>.size)
        let status = AudioFileGetProperty(fileID, kAudioFilePropertyEstimatedDuration, &size, &duration)
        guard status == noErr, duration.isFinite, duration > 0 else { return nil }
        return duration
    }
}
