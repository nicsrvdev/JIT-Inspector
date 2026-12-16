import Foundation

/// 诊断日志条目
struct DiagnosticLogEntry {
    let timestamp: String
    let level: String
    let message: String
}

/// 诊断日志记录器：记录分阶段日志和原始错误码
final class DiagnosticLogger {
    static let shared = DiagnosticLogger()
    private(set) var logs: [DiagnosticLogEntry] = []
    private let queue = DispatchQueue(label: "com.jitinspector.logger")

    private init() {}

    func log(level: String, message: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let timestamp = formatter.string(from: Date())
        let entry = DiagnosticLogEntry(timestamp: timestamp, level: level, message: message)

        queue.async {
            self.logs.append(entry)
            // 只保留最近 500 条
            if self.logs.count > 500 {
                self.logs = Array(self.logs.suffix(500))
            }
        }
    }

    func info(_ message: String) {
        log(level: "INFO", message: message)
    }

    func warning(_ message: String) {
        log(level: "WARNING", message: message)
    }

    func error(_ message: String) {
        log(level: "ERROR", message: message)
    }

    func recentLogs(limit: Int = 50) -> [String] {
        var result: [String] = []
        queue.sync {
            let recent = Array(logs.suffix(limit))
            result = recent.map { "[\($0.timestamp)] [\($0.level)] \($0.message)" }
        }
        return result
    }

    func clear() {
        queue.async {
            self.logs.removeAll()
        }
    }
}

/// 完整的诊断测试报告，用于 JSON 导出
struct TestReport: Codable {
    let timestamp: String
    let iosVersion: String
    let deviceArchitecture: String
    let pid: Int32
    let bundleID: String

    // 代码签名
    let codeSigningFlags: UInt32
    let csDebugged: Bool

    // Mach 诊断
    let machDiagnostics: String

    // 附加握手
    let attachmentHandshake: String

    // JIT
    let jitAdapter: String
    let memoryAllocation: String
    let memoryWrite: String
    let protectionTransition: String
    let instructionCacheSync: String
    let dynamicExecution: String
    let expectedReturnValue: Int
    let actualReturnValue: Int?
    let systemErrorDomain: String?
    let systemErrorCode: Int?
    let failureStage: String?

    // 元数据
    let reportVersion: String = "1.0"
    let notes: String = "JIT Inspector 诊断报告。CS_DEBUGGED 不等于 debugger 实时连接；内存分配成功不等于 JIT 成功。"
}

/// 诊断报告生成器：将检测结果整理为 JSON 报告
final class TestReportGenerator {
    static func generate(
        processInfo: ProcessInfo,
        codeSigning: CodeSigningResult,
        machDiagnostics: String,
        attachmentHandshake: String,
        jitResult: NativeJITResult,
        adapterName: String
    ) -> TestReport {
        return TestReport(
            timestamp: processInfo.timestamp,
            iosVersion: processInfo.iosVersion,
            deviceArchitecture: processInfo.architecture,
            pid: processInfo.pid,
            bundleID: processInfo.bundleID,
            codeSigningFlags: codeSigning.rawFlags,
            csDebugged: codeSigning.csDebugged,
            machDiagnostics: machDiagnostics,
            attachmentHandshake: attachmentHandshake,
            jitAdapter: adapterName,
            memoryAllocation: jitResult.memoryAllocation.status.rawValue,
            memoryWrite: jitResult.memoryWrite.status.rawValue,
            protectionTransition: jitResult.protectionTransition.status.rawValue,
            instructionCacheSync: jitResult.instructionCacheSync.status.rawValue,
            dynamicExecution: jitResult.dynamicExecution.status.rawValue,
            expectedReturnValue: jitResult.expectedReturnValue,
            actualReturnValue: jitResult.actualReturnValue,
            systemErrorDomain: jitResult.systemErrorDomain,
            systemErrorCode: jitResult.systemErrorCode,
            failureStage: jitResult.failureStage
        )
    }

    static func jsonString(from report: TestReport) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        do {
            let data = try encoder.encode(report)
            return String(data: data, encoding: .utf8)
        } catch {
            DiagnosticLogger.shared.error("JSON 编码失败: \(error)")
            return nil
        }
    }
}
