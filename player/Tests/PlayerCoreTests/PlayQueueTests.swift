import Testing
import Foundation
@testable import PlayerCore

@Suite("播放队列与播放模式")
struct PlayQueueTests {

    private let ids = ["a", "b", "c", "d"]

    @Test func manualNextAndPreviousWrapAround() {
        var q = PlayQueue(trackIDs: ids, startAt: 1)
        #expect(q.currentTrackID == "b")
        #expect(q.advanceManual() == 2)
        #expect(q.advanceManual() == 3)
        #expect(q.advanceManual() == 0) // 到底回开头
        #expect(q.advanceManual() == 1)
        #expect(q.goBackManual() == 0)
        #expect(q.goBackManual() == 3) // 到头回末尾
        #expect(q.currentTrackID == "d")
    }

    @Test func naturalEndRespectsRepeatMode() {
        var q = PlayQueue(trackIDs: ids, startAt: 2, repeatMode: .off)
        #expect(q.advanceAfterEnd() == .play(3))
        #expect(q.advanceAfterEnd() == .stop)
        #expect(q.currentTrackID == "d") // 停时仍停在最后一首

        q.repeatMode = .all
        #expect(q.advanceAfterEnd() == .play(0)) // 列表循环回到开头
        #expect(q.advanceAfterEnd() == .play(1))

        q.repeatMode = .one
        #expect(q.advanceAfterEnd() == .replayCurrent)
        #expect(q.currentTrackID == "b")
    }

    @Test func singleTrackQueue() {
        var q = PlayQueue(trackIDs: ["only"], startAt: 0, repeatMode: .off)
        #expect(q.advanceAfterEnd() == .stop)
        #expect(q.advanceManual() == 0)
        #expect(q.goBackManual() == 0)
        q.repeatMode = .all
        #expect(q.advanceAfterEnd() == .play(0))
        q.repeatMode = .one
        #expect(q.advanceAfterEnd() == .replayCurrent)
    }

    @Test func shuffleKeepsCurrentFirstAndVisitsEveryTrackOnce() {
        var q = PlayQueue(trackIDs: ids, startAt: 2)
        // 确定性「洗牌」：反转，方便断言
        q.setShuffled(true, shuffle: { $0.reversed() })
        #expect(q.isShuffled)
        #expect(q.order.first == 2)                 // 当前曲目排最前
        #expect(Set(q.order) == Set([0, 1, 2, 3]))  // 不丢不重
        #expect(q.order.count == 4)

        // 按随机顺序走完 4 首，不重复；第 5 次才回绕
        var visited = [q.currentIndex!]
        for _ in 0..<3 {
            let next = q.advanceManual()!
            #expect(!visited.contains(next))
            visited.append(next)
        }
        #expect(Set(visited) == Set([0, 1, 2, 3]))
        #expect(visited.last == q.order.last)
        #expect(q.advanceManual() == q.order.first)

        // 关掉随机：恢复自然顺序，当前曲目不变
        let current = q.currentIndex!
        q.setShuffled(false)
        #expect(q.order == [0, 1, 2, 3])
        #expect(q.currentIndex == current)
    }

    @Test func shuffleWithRepeatOffStopsAtEndOfShuffledOrder() {
        var q = PlayQueue(trackIDs: ids, startAt: 0, repeatMode: .off)
        q.setShuffled(true, shuffle: { $0.reversed() })
        #expect(q.order == [0, 3, 2, 1])
        #expect(q.advanceAfterEnd() == .play(3))
        #expect(q.advanceAfterEnd() == .play(2))
        #expect(q.advanceAfterEnd() == .play(1))
        #expect(q.advanceAfterEnd() == .stop)
    }

    @Test func settingNewQueueKeepsShuffleAndStartsAtChosenTrack() {
        var q = PlayQueue(trackIDs: ids, startAt: 0)
        q.setShuffled(true, shuffle: { $0 })
        q.setQueue(trackIDs: ["x", "y", "z"], startAt: 1)
        #expect(q.currentTrackID == "y")
        #expect(q.order.first == 1)
        #expect(Set(q.order) == Set([0, 1, 2]))
        #expect(q.isShuffled)
    }
}
