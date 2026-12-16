import Foundation

/// 当前进程快照（只检测自身进程）。
struct ProcessSnapshot {
    let pid: Int32
    let bundleID: String
    let iosVersion: String
    let architecture: String
    let timestamp: String
    let appVersion: String
    let buildNumber: String
}

enum ProcessInfoProvider {
    static func current() -> ProcessSnapshot {
        let architecture: String
        #if arch(arm64)
        architecture = "arm64"
        #elseif arch(x86_64)
        architecture = "x86_64 (simulator)"
        #else
        architecture = "unknown"
        #endif

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let info = Bundle.main.infoDictionary
        return ProcessSnapshot(
            pid: getpid(),
            bundleID: Bundle.main.bundleIdentifier ?? "Unknown",
            iosVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            architecture: architecture,
            timestamp: formatter.string(from: Date()),
            appVersion: info?["CFBundleShortVersionString"] as? String ?? "Unknown",
            buildNumber: info?["CFBundleVersion"] as? String ?? "Unknown"
        )
    }
}
