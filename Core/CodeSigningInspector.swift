import Foundation

/// 代码签名状态。CS_DEBUGGED 只证明进程当前或曾经被调试、
/// 允许运行无效页，不能单独证明 debugger 此刻仍连接。
struct CodeSigningResult {
    /// 原始 flags；csops 失败时为 nil（UNKNOWN，不猜）。
    let rawFlags: UInt32?
    /// CS_DEBUGGED 是否置位；csops 失败时为 nil。
    let csDebugged: Bool?
    /// csops 失败时的 errno；成功为 nil。
    let errorCode: Int32?

    var flagsHex: String {
        guard let rawFlags else { return "UNKNOWN" }
        return String(format: "0x%08X", rawFlags)
    }

    var csDebuggedDisplay: String {
        guard let csDebugged else { return "UNKNOWN" }
        return csDebugged ? "Set" : "Not Set"
    }

    /// 已知位解码（XNU osfmk/kern/cs_blobs.h）。
    var decodedFlags: [String] {
        guard let rawFlags else { return [] }
        let table: [(UInt32, String)] = [
            (0x00000001, "CS_VALID"),
            (0x00000002, "CS_ADHOC"),
            (0x00000004, "CS_GET_TASK_ALLOW"),
            (0x00000008, "CS_INSTALLER"),
            (0x00000010, "CS_FORCED_LV"),
            (0x00000020, "CS_INVALID_ALLOWED"),
            (0x00000100, "CS_HARD"),
            (0x00000200, "CS_KILL"),
            (0x00000400, "CS_CHECK_EXPIRATION"),
            (0x00000800, "CS_RESTRICT"),
            (0x00001000, "CS_ENFORCEMENT"),
            (0x00002000, "CS_REQUIRE_LV"),
            (0x00004000, "CS_ENTITLEMENTS_VALIDATED"),
            (0x00010000, "CS_RUNTIME"),
            (0x00020000, "CS_LINKER_SIGNED"),
            (0x00100000, "CS_EXEC_SET_HARD"),
            (0x00200000, "CS_EXEC_SET_KILL"),
            (0x00400000, "CS_EXEC_SET_ENFORCEMENT"),
            (0x00800000, "CS_EXEC_INHERIT_SIP"),
            (0x01000000, "CS_KILLED"),
            (0x02000000, "CS_DYLD_PLATFORM"),
            (0x04000000, "CS_PLATFORM_BINARY"),
            (0x08000000, "CS_PLATFORM_PATH"),
            (0x10000000, "CS_DEBUGGED"),
            (0x20000000, "CS_SIGNED"),
            (0x40000000, "CS_DEV_CODE"),
        ]
        return table.filter { rawFlags & $0.0 != 0 }.map { $0.1 }
    }
}

enum CodeSigningInspector {
    static let csDebuggedBit: UInt32 = 0x1000_0000

    static func inspect() -> CodeSigningResult {
        var flags: UInt32 = 0
        let err = ji_csops_status(&flags)
        guard err == 0 else {
            return CodeSigningResult(rawFlags: nil, csDebugged: nil, errorCode: err)
        }
        return CodeSigningResult(
            rawFlags: flags,
            csDebugged: flags & csDebuggedBit != 0,
            errorCode: nil
        )
    }
}
