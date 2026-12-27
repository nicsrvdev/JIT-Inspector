import Foundation

struct DiagnosticLogEntry {
    let timestamp: String
    let level: String
    let message: String
}

/// 分阶段日志，本地保存，不上传。
final class DiagnosticLogger {
    static let shared = DiagnosticLogger()
    private var logs: [DiagnosticLogEntry] = []
    private let queue = DispatchQueue(label: "com.jitinspector.logger")

    private init() {}

    func log(level: String, message: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        let entry = DiagnosticLogEntry(
            timestamp: formatter.string(from: Date()),
            level: level, message: message)
        queue.sync {
            logs.append(entry)
            if logs.count > 500 {
                logs = Array(logs.suffix(500))
            }
        }
    }

    func info(_ message: String) { log(level: "INFO", message: message) }
    func warning(_ message: String) { log(level: "WARN", message: message) }
    func error(_ message: String) { log(level: "ERROR", message: message) }

    func recentLogs(limit: Int = 30) -> [String] {
        queue.sync {
            logs.suffix(limit).map { "[\($0.timestamp)] [\($0.level)] \($0.message)" }
        }
    }
}

/// JSON 报告（指南第 6 节 snake_case，两条路径分别记录）。
struct TestReport: Codable {
    let device: DeviceSnapshot
    let timestamp: String
    let iosVersion: String
    let deviceArchitecture: String
    let pid: Int32
    let bundleID: String
    let appVersion: String
    let buildNumber: String
    let codeSigningFlags: String?
    let codeSigningDecodedFlags: [String]
    let csDebugged: Bool?
    let csopsErrorCode: Int32?
    let machDiagnostics: MachReport
    let attachmentHandshake: String
    let combinedAttachmentEvidence: String
    let nativeJIT: JITPathResult
    let debuggerJIT: JITPathResult
    let notes: String

    struct MachReport: Codable {
        let kernReturn: Int32
        let portCount: Int?
        let validPortCount: Int?
        let detail: String

        enum CodingKeys: String, CodingKey {
            case kernReturn = "kern_return"
            case portCount = "port_count"
            case validPortCount = "valid_port_count"
            case detail
        }
    }

    enum CodingKeys: String, CodingKey {
        case device
        case timestamp
        case iosVersion = "ios_version"
        case deviceArchitecture = "device_architecture"
        case pid
        case bundleID = "bundle_id"
        case appVersion = "app_version"
        case buildNumber = "build_number"
        case codeSigningFlags = "code_signing_flags"
        case codeSigningDecodedFlags = "code_signing_decoded_flags"
        case csDebugged = "cs_debugged"
        case csopsErrorCode = "csops_error_code"
        case machDiagnostics = "mach_diagnostics"
        case attachmentHandshake = "attachment_handshake"
        case combinedAttachmentEvidence = "combined_attachment_evidence"
        case nativeJIT = "native_jit"
        case debuggerJIT = "debugger_jit"
        case notes
    }
}

enum TestReportGenerator {
    static func generate(device: DeviceSnapshot,
                         snapshot: ProcessSnapshot,
                         codeSigning: CodeSigningResult,
                         mach: MachDiagnosticsResult,
                         combinedEvidence: String,
                         nativeJIT: JITPathResult,
                         debuggerJIT: JITPathResult) -> TestReport {
        TestReport(
            device: device,
            timestamp: snapshot.timestamp,
            iosVersion: snapshot.iosVersion,
            deviceArchitecture: snapshot.architecture,
            pid: snapshot.pid,
            bundleID: snapshot.bundleID,
            appVersion: snapshot.appVersion,
            buildNumber: snapshot.buildNumber,
            codeSigningFlags: codeSigning.rawFlags.map { String(format: "0x%08X", $0) },
            codeSigningDecodedFlags: codeSigning.decodedFlags,
            csDebugged: codeSigning.csDebugged,
            csopsErrorCode: codeSigning.errorCode,
            machDiagnostics: TestReport.MachReport(
                kernReturn: mach.kernReturn, portCount: mach.portCount,
                validPortCount: mach.validPortCount, detail: mach.detail),
            attachmentHandshake: "NOT_AVAILABLE",
            combinedAttachmentEvidence: combinedEvidence,
            nativeJIT: nativeJIT,
            debuggerJIT: debuggerJIT,
            notes: "CS_DEBUGGED 不等于 debugger 实时连接；内存分配成功不等于 JIT 成功；两条路径分别报告。"
        )
    }

    static func jsonString(from report: TestReport) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(report) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

extension TestReport {
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(device, forKey: .device)
        try container.encode(timestamp, forKey: .timestamp)
        try container.encode(iosVersion, forKey: .iosVersion)
        try container.encode(deviceArchitecture, forKey: .deviceArchitecture)
        try container.encode(pid, forKey: .pid)
        try container.encode(bundleID, forKey: .bundleID)
        try container.encode(appVersion, forKey: .appVersion)
        try container.encode(buildNumber, forKey: .buildNumber)
        try container.encode(codeSigningFlags, forKey: .codeSigningFlags)
        try container.encode(codeSigningDecodedFlags, forKey: .codeSigningDecodedFlags)
        try container.encode(csDebugged, forKey: .csDebugged)
        try container.encode(csopsErrorCode, forKey: .csopsErrorCode)
        try container.encode(machDiagnostics, forKey: .machDiagnostics)
        try container.encode(attachmentHandshake, forKey: .attachmentHandshake)
        try container.encode(combinedAttachmentEvidence, forKey: .combinedAttachmentEvidence)
        try container.encode(nativeJIT, forKey: .nativeJIT)
        try container.encode(debuggerJIT, forKey: .debuggerJIT)
        try container.encode(notes, forKey: .notes)
    }
}

extension TestReport.MachReport {
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kernReturn, forKey: .kernReturn)
        try container.encode(portCount, forKey: .portCount)
        try container.encode(validPortCount, forKey: .validPortCount)
        try container.encode(detail, forKey: .detail)
    }
}
