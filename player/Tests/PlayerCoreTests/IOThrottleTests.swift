import Testing
import Foundation
import Darwin
@testable import PlayerCore

@Suite("扫描线程 IO 节流")
struct IOThrottleTests {
    private struct Probe: @unchecked Sendable {
        var before: Int32
        var saved: Int32
        var during: Int32
        var after: Int32
    }

    /// `setiopolicy_np` 在 dispatch worker 线程上返回 EINVAL（2027-01-01 实测），
    /// 真实扫描也是跑在自建 Thread 上，所以这里同样开一个自建 Thread 测。
    private func probeOnDedicatedThread() -> Probe? {
        final class Box: @unchecked Sendable {
            var value: Probe?
        }
        let box = Box()
        let done = DispatchSemaphore(value: 0)
        let thread = Thread {
            let before = getiopolicy_np(IOPOL_TYPE_DISK, IOPOL_SCOPE_THREAD)
            let saved = IOThrottle.enable()
            let during = getiopolicy_np(IOPOL_TYPE_DISK, IOPOL_SCOPE_THREAD)
            IOThrottle.restore(saved)
            let after = getiopolicy_np(IOPOL_TYPE_DISK, IOPOL_SCOPE_THREAD)
            box.value = Probe(before: before, saved: saved, during: during, after: after)
            done.signal()
        }
        thread.start()
        done.wait()
        return box.value
    }

    @Test func enableSetsThrottleAndRestorePutsItBack() throws {
        let probe = try #require(probeOnDedicatedThread())
        #expect(probe.saved >= 0)
        #expect(probe.during == IOPOL_THROTTLE)
        #expect(probe.after == probe.before)
    }

    @Test func restoreIgnoresFailureSentinel() {
        final class Box: @unchecked Sendable {
            var before: Int32 = -2
            var after: Int32 = -2
        }
        let box = Box()
        let done = DispatchSemaphore(value: 0)
        let thread = Thread {
            box.before = getiopolicy_np(IOPOL_TYPE_DISK, IOPOL_SCOPE_THREAD)
            IOThrottle.restore(-1)
            box.after = getiopolicy_np(IOPOL_TYPE_DISK, IOPOL_SCOPE_THREAD)
            done.signal()
        }
        thread.start()
        done.wait()
        #expect(box.after == box.before)
    }
}
