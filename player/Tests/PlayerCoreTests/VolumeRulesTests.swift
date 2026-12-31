import Testing
import Foundation
@testable import PlayerCore

@Suite("音量与静音联动规则")
struct VolumeRulesTests {

    @Test func normalizedFallsBackToDefaultWhenMissing() {
        #expect(VolumeRules.normalized(saved: nil) == 0.7)
        #expect(VolumeRules.normalized(saved: nil) == VolumeRules.defaultVolume)
    }

    @Test func normalizedClampsStoredValue() {
        #expect(VolumeRules.normalized(saved: -0.2) == 0)
        #expect(VolumeRules.normalized(saved: 1.6) == 1)
        #expect(VolumeRules.normalized(saved: 0.4) == 0.4)
        #expect(VolumeRules.normalized(saved: 0) == 0)
    }

    @Test func memoryStartsUnmutedForPositiveVolume() {
        let m = VolumeRules.MuteMemory(volume: 0.4)
        #expect(!m.isMuted)
        #expect(m.volumeBeforeMute == 0.4)
    }

    @Test func memoryStartsMutedForZeroVolume() {
        let m = VolumeRules.MuteMemory(volume: 0)
        #expect(m.isMuted)
        #expect(m.volumeBeforeMute == 0.7) // 静音前音量不持久化，初值恒为默认音量
    }

    @Test func raisingVolumeRemembersItAndUnmutes() {
        var m = VolumeRules.MuteMemory(volume: 0.5)
        m.volumeChanged(to: 0)
        #expect(m.isMuted)
        #expect(m.volumeBeforeMute == 0.5)
        m.volumeChanged(to: 0.3)
        #expect(!m.isMuted)
        #expect(m.volumeBeforeMute == 0.3)
        m.volumeChanged(to: 0.8)
        #expect(!m.isMuted)
        #expect(m.volumeBeforeMute == 0.8)
    }

    @Test func writingZeroAgainKeepsLastNonZeroVolume() {
        var m = VolumeRules.MuteMemory(volume: 0.6)
        m.volumeChanged(to: 0)
        m.volumeChanged(to: 0)
        #expect(m.isMuted)
        #expect(m.volumeBeforeMute == 0.6)
    }

    @Test func toggleTargetIsZeroWhenAudible() {
        var m = VolumeRules.MuteMemory(volume: 0.4)
        let target = m.toggledTarget(currentVolume: 0.6)
        #expect(target == 0)
        m.volumeChanged(to: target)
        #expect(m.isMuted)
        #expect(m.volumeBeforeMute == 0.4)
    }

    @Test func toggleTargetRestoresVolumeBeforeMute() {
        var m = VolumeRules.MuteMemory(volume: 0.6)
        m.volumeChanged(to: 0)
        #expect(m.toggledTarget(currentVolume: 0) == 0.6)
    }

    @Test func toggleTwiceReturnsToOriginalVolume() {
        var m = VolumeRules.MuteMemory(volume: 0.55)
        var volume = 0.55
        // 第一次 M：静音
        volume = m.toggledTarget(currentVolume: volume)
        m.volumeChanged(to: volume)
        #expect(volume == 0)
        #expect(m.isMuted)
        // 第二次 M：恢复
        volume = m.toggledTarget(currentVolume: volume)
        m.volumeChanged(to: volume)
        #expect(volume == 0.55)
        #expect(!m.isMuted)
    }

    @Test func launchMutedRestoresDefaultOnToggle() {
        // 上次静音退出：音量存档为 0 → 启动归一为 0 → 静音；按 M 回到默认 0.7
        let initial = VolumeRules.normalized(saved: 0)
        let m = VolumeRules.MuteMemory(volume: initial)
        #expect(m.isMuted)
        #expect(m.toggledTarget(currentVolume: initial) == VolumeRules.defaultVolume)
    }

    @Test func steppedClampsToBounds() {
        #expect(VolumeRules.stepped(from: 0.7, by: 0.05) == 0.75)
        #expect(VolumeRules.stepped(from: 0.99, by: 0.05) == 1)
        #expect(VolumeRules.stepped(from: 1, by: 0.05) == 1)
        #expect(VolumeRules.stepped(from: 0.02, by: -0.05) == 0)
        #expect(VolumeRules.stepped(from: 0, by: 0.05) == 0.05)
        #expect(VolumeRules.stepped(from: 0, by: -0.05) == 0)
    }

    @Test func steppedRoundsToTwoDecimals() {
        #expect(VolumeRules.stepped(from: 0.1, by: 0.05) == 0.15)
        #expect(VolumeRules.stepped(from: 0.15, by: -0.05) == 0.1)
        #expect(VolumeRules.stepped(from: 0.3, by: -0.05) == 0.25)
    }
}
