import Foundation

/// 当前进程的基础信息
struct ProcessInfo {
    let pid: Int32
    let bundleID: String
    let iosVersion: String
    let architecture: String
    let timestamp: String
}

/// 进程信息提供者
final class ProcessInfoProvider {
    static func current() -> ProcessInfo {
        let pid = getpid()
        let bundleID = Bundle.main.bundleIdentifier ?? "Unknown"
        let iosVersion = ProcessInfo.processInfo.operatingSystemVersionString
        let architecture: String = {
            #if arch(arm64)
            return "arm64"
            #elseif arch(x86_64)
            return "x86_64 (simulator)"
            #else
            return "unknown"
            #endif
        }()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let timestamp = formatter.string(from: Date())

        return ProcessInfo(
            pid: pid,
            bundleID: bundleID,
            iosVersion: iosVersion,
            architecture: architecture,
            timestamp: timestamp
        )
    }
}
