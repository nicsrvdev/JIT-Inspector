import Foundation

/// 代码签名检查结果
struct CodeSigningResult {
    let rawFlags: UInt32
    let csDebugged: Bool
    let errorCode: Int?
    let csDebuggedDisplay: String
    let errorCodeDisplay: String

    init(rawFlags: UInt32, csDebugged: Bool, errorCode: Int?) {
        self.rawFlags = rawFlags
        self.csDebugged = csDebugged
        self.errorCode = errorCode

        if let errorCode = errorCode, errorCode != 0 {
            self.csDebuggedDisplay = "Unknown"
            self.errorCodeDisplay = "\(errorCode)"
        } else {
            self.csDebuggedDisplay = csDebugged ? "Set" : "Not Set"
            self.errorCodeDisplay = "0"
        }
    }
}

/// 代码签名检测器：调用 Darwin csops() 检查 CS_DEBUGGED 标志
final class CodeSigningInspector {
    static func inspect() -> CodeSigningResult {
        var flags: UInt32 = 0
        let result = csops(getpid(), CS_OPS_STATUS, &flags, MemoryLayout<UInt32>.size)

        if result != 0 {
            let errnoValue = errno
            return CodeSigningResult(
                rawFlags: 0,
                csDebugged: false,
                errorCode: Int(errnoValue)
            )
        }

        let debugged = (flags & CS_DEBUGGED) != 0
        return CodeSigningResult(
            rawFlags: flags,
            csDebugged: debugged,
            errorCode: nil
        )
    }
}

// MARK: - C 函数声明 (Darwin)

@discardableResult
private func csops(_ pid: Int32, _ ops: Int32, _ useraddr: UnsafeMutableRawPointer, _ usersize: Int) -> Int32 {
    #if canImport(Darwin)
    return Darwin.csops(pid, ops, useraddr, usersize)
    #else
    return -1
    #endif
}

private let CS_OPS_STATUS: Int32 = 1
private let CS_DEBUGGED: UInt32 = 0x00100000

private func errno() -> Int32 {
    #if canImport(Darwin)
    return Darwin.errno
    #else
    return 0
    #endif
}
