import Foundation
import Darwin

/// 扫描线程降 IO 优先级（调研方案 E：`setiopolicy_np` + `IOPOL_THROTTLE`）。
///
/// 使用约束（2027-01-01 本机实测）：
/// - **必须在自建线程（`Thread` / pthread）上调用**：libdispatch 全局队列的 worker 线程上
///   `setiopolicy_np(IOPOL_TYPE_DISK, IOPOL_SCOPE_THREAD, IOPOL_THROTTLE)` 返回 EINVAL（errno 22），
///   主线程与自建 pthread 上正常（返回 0）。扫描任务因此用独立 `Thread` 跑。
/// - dispatch 线程会复用，`IOPOL_SCOPE_THREAD` 的策略**必须**在结束时恢复，否则会污染该线程后续任务。
public enum IOThrottle {
    /// 记录当前线程旧策略并设为 `IOPOL_THROTTLE`。
    /// 返回旧策略供 `restore`；设置失败返回 -1（不中止扫描，由调用方记日志）。
    public static func enable() -> Int32 {
        let saved = getiopolicy_np(IOPOL_TYPE_DISK, IOPOL_SCOPE_THREAD)
        guard setiopolicy_np(IOPOL_TYPE_DISK, IOPOL_SCOPE_THREAD, IOPOL_THROTTLE) == 0 else {
            return -1
        }
        return saved
    }

    /// 恢复到 `enable()` 返回的旧策略；`saved < 0` 时什么也不做。
    public static func restore(_ saved: Int32) {
        guard saved >= 0 else { return }
        _ = setiopolicy_np(IOPOL_TYPE_DISK, IOPOL_SCOPE_THREAD, saved)
    }
}
