import Foundation

/// Mach 辅助诊断。异常端口配置只作证据，
/// 不能证明端口属于 debugserver，更不能证明实时连接。
struct MachDiagnosticsResult {
    /// task_get_exception_ports 的 kern_return_t；0 = KERN_SUCCESS。
    let kernReturn: Int32
    let portCount: Int?
    let validPortCount: Int?
    let detail: String

    var display: String {
        guard kernReturn == 0, let portCount, let validPortCount else {
            return "UNKNOWN (kr=\(kernReturn))"
        }
        return "\(portCount) 条，有效端口 \(validPortCount)"
    }
}

enum DebuggerInspector {
    static func inspect() -> MachDiagnosticsResult {
        var count: Int32 = 0
        var valid: Int32 = 0
        var buffer = [CChar](repeating: 0, count: 1024)
        let kr = ji_mach_exception_ports(&count, &valid, &buffer, buffer.count)
        guard kr == 0 else {
            return MachDiagnosticsResult(
                kernReturn: kr, portCount: nil, validPortCount: nil,
                detail: "task_get_exception_ports 失败 kr=\(kr)"
            )
        }
        return MachDiagnosticsResult(
            kernReturn: 0,
            portCount: Int(count),
            validPortCount: Int(valid),
            detail: String(cString: buffer)
        )
    }
}
