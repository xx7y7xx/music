import Testing
import Foundation
@testable import PlayerCore

@Suite("播放位置与模式规则")
struct PlaybackRulesTests {

    @Test func clampedSeekTargetBounds() {
        #expect(PlaybackRules.clampedSeekTarget(-3, duration: 200) == 0)
        #expect(PlaybackRules.clampedSeekTarget(250, duration: 200) == 200)
        #expect(PlaybackRules.clampedSeekTarget(10, duration: 0) == 0)
        #expect(PlaybackRules.clampedSeekTarget(10, duration: -5) == 0)
        #expect(PlaybackRules.clampedSeekTarget(10, duration: 200) == 10)
    }

    @Test func resumePositionWhileSeekingDoesNotClampToDuration() {
        #expect(PlaybackRules.resumePosition(currentTime: 250, duration: 200, isSeeking: true) == 250)
        #expect(PlaybackRules.resumePosition(currentTime: -4, duration: 200, isSeeking: true) == 0)
    }

    @Test func resumePositionClampsToDurationWhenNotSeeking() {
        #expect(PlaybackRules.resumePosition(currentTime: 250, duration: 200, isSeeking: false) == 200)
        #expect(PlaybackRules.resumePosition(currentTime: -4, duration: 200, isSeeking: false) == 0)
        #expect(PlaybackRules.resumePosition(currentTime: 10, duration: 0, isSeeking: false) == 0)
        #expect(PlaybackRules.resumePosition(currentTime: 10, duration: 200, isSeeking: false) == 10)
    }

    @Test func restorePositionLeavesGapAtEnd() {
        let maxRestore = 200 - PlaybackRules.endRestartTolerance
        #expect(PlaybackRules.restorePosition(-1, duration: 200) == 0)
        #expect(PlaybackRules.restorePosition(999, duration: 200) == maxRestore)
        #expect(PlaybackRules.restorePosition(10, duration: 200) == 10)
    }

    @Test func restorePositionCollapsesForVeryShortDuration() {
        #expect(PlaybackRules.restorePosition(0.5, duration: 0.01) == 0)
        #expect(PlaybackRules.restorePosition(10, duration: 0) == 0)
    }

    @Test func restartFromBeginningRequiresValidDuration() {
        #expect(!PlaybackRules.shouldRestartFromBeginning(currentTime: 0, duration: 0))
        #expect(!PlaybackRules.shouldRestartFromBeginning(currentTime: -0.05, duration: 0))
    }

    @Test func restartFromBeginningAtEndBoundary() {
        let boundary = 200 - PlaybackRules.endRestartTolerance
        #expect(PlaybackRules.shouldRestartFromBeginning(currentTime: boundary, duration: 200))
        #expect(!PlaybackRules.shouldRestartFromBeginning(currentTime: boundary.nextDown, duration: 200))
        #expect(PlaybackRules.shouldRestartFromBeginning(currentTime: 200.1, duration: 200))
        #expect(!PlaybackRules.shouldRestartFromBeginning(currentTime: 10, duration: 200))
    }

    @Test func previousRestartsWithCurrentTrackAfterThreeSeconds() {
        #expect(PlaybackRules.previousAction(currentTime: 3.0) == .goBack) // 严格大于 3 秒才回开头
        #expect(PlaybackRules.previousAction(currentTime: 3.01) == .restartCurrent)
        #expect(PlaybackRules.previousAction(currentTime: 0) == .goBack)
        #expect(PlaybackRules.previousAction(currentTime: 299) == .restartCurrent)
    }

    @Test func persistResumePositionEveryTwoSeconds() {
        #expect(!PlaybackRules.shouldPersistResumePosition(currentTime: 9.99, lastPersisted: 8))
        #expect(PlaybackRules.shouldPersistResumePosition(currentTime: 10, lastPersisted: 8))
        #expect(PlaybackRules.shouldPersistResumePosition(currentTime: 8, lastPersisted: 10))
        #expect(!PlaybackRules.shouldPersistResumePosition(currentTime: 10, lastPersisted: 10))
    }

    @Test func repeatModeCycles() {
        #expect(RepeatMode.off.next == .all)
        #expect(RepeatMode.all.next == .one)
        #expect(RepeatMode.one.next == .off)
    }
}
