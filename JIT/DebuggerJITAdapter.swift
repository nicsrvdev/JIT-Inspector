import Foundation

/// 路径 B：调试附加 JIT 测试（通用）。
/// 前置：已用支持 JIT 的调试附加工具对本应用启用 JIT（附加端在处理断点协议）。
/// 经通用 brk #0xf00d prepare-region 协议（x16=1）请附加端逐页写出 RX 区，
/// 本地 vm_remap 可写别名写入机器码，同步 icache 后调用验 42。
/// 未附加（CS_DEBUGGED 未置位）绝不发 brk——无人处理会 SIGTRAP 崩溃。
/// 绝不发命令 0 (detach)，驻留会话必须保持。
final class DebuggerJITAdapter: JITTestProtocol {
    let adapterName = "DebuggerJITAdapter"
    let preconditions = "先用支持 JIT 的调试附加工具对本应用启用 JIT，再打开本应用运行此测试"
    let knownLimitations = "CS_DEBUGGED 只证明当前或曾经被调试；prepare 成功且动态代码返回 42 才证明附加链路此刻可用。"

    func run() -> JITPathResult {
        guard isARM64 else { return notSupportedResult() }
        var result = baseResult()
        let size = 16384

        // 前置核实：紧临发 brk 前重查 CS_DEBUGGED
        let signing = CodeSigningInspector.inspect()
        guard signing.csDebugged == true else {
            let detail: String
            if signing.csDebugged == nil {
                detail = "csops 失败（errno=\(signing.errorCode ?? -1)），无法确认附加状态，未发 brk"
            } else {
                detail = "CS_DEBUGGED 未置位：先用支持 JIT 的调试附加工具对本应用启用 JIT，未发 brk"
            }
            let stage = JITStageResult(status: .notTested, detail: detail)
            result.memoryAllocation = stage
            result.memoryWrite = stage
            result.protectionTransition = stage
            result.instructionCacheSync = stage
            result.dynamicExecution = stage
            result.failureStage = "precondition_cs_debugged"
            return result
        }

        // 阶段 1：prepare region，附加端分配并逐页写出 RX 区
        guard let rx = ji_prepare_region(nil, size) else {
            let stage = JITStageResult(
                status: .fail,
                detail: "prepare region 返回 NULL：附加端未分配 RX 区或脚本未处理 brk")
            result.memoryAllocation = stage
            result.fail(stage: "memory_allocation", result: stage)
            return result
        }
        defer { ji_deallocate(rx, size) }
        result.memoryAllocation = JITStageResult(
            status: .pass,
            detail: "prepare 返回 RX 区 \(hexAddress(rx)) size=\(size)")

        // 核实 RX 区当前保护（证据记录；执行前仍以此为准）
        var protection: Int32 = 0
        var maxProtection: Int32 = 0
        let kr = ji_region_protection(rx, &protection, &maxProtection)
        if kr != 0 {
            let stage = JITStageResult(
                status: .unknown,
                detail: "vm_region_64 核实 RX 区保护失败，未跳转",
                errorDomain: "kern_return", errorCode: Int(kr))
            result.protectionTransition = stage
            result.fail(stage: "protection_transition", result: stage)
            return result
        }
        guard protection & VM_PROT_EXECUTE != 0 else {
            let stage = JITStageResult(
                status: .fail,
                detail: "prepare 返回区当前保护为 \(protectionString(protection))（max \(protectionString(maxProtection))），不含 EXECUTE，未跳转")
            result.protectionTransition = stage
            result.fail(stage: "protection_transition", result: stage)
            return result
        }
        result.protectionTransition = JITStageResult(
            status: .pass,
            detail: "RX 区当前保护 \(protectionString(protection))（max \(protectionString(maxProtection))）")

        // 阶段 2：可写别名写入机器码
        var rw: UnsafeMutableRawPointer?
        let remapKR = ji_remap_writable(rx, size, &rw)
        guard remapKR == 0, let rw else {
            let stage = JITStageResult(
                status: .fail, detail: "vm_remap 可写别名失败",
                errorDomain: "kern_return", errorCode: Int(remapKR))
            result.memoryWrite = stage
            result.fail(stage: "memory_write", result: stage)
            return result
        }
        defer { ji_deallocate(rw, size) }
        ARM64TestCode.write(to: rw)
        result.memoryWrite = JITStageResult(
            status: .pass,
            detail: "经可写别名 \(hexAddress(rw)) 写入 mov x0, #42; ret")

        // 阶段 3：指令缓存同步
        ji_icache_invalidate(rx, size)
        result.instructionCacheSync = JITStageResult(
            status: .pass, detail: "sys_icache_invalidate 完成")

        // 阶段 4：动态执行并验返回值
        let returned = ARM64TestCode.call(at: rx)
        result.actualReturnValue = Int(returned)
        if returned == ARM64TestCode.expectedReturn {
            result.dynamicExecution = JITStageResult(
                status: .pass, detail: "动态代码返回 \(returned)")
        } else {
            let stage = JITStageResult(
                status: .fail,
                detail: "返回值不匹配：期望 42，实际 \(returned)")
            result.dynamicExecution = stage
            result.fail(stage: "dynamic_execution", result: stage)
        }
        return result
    }
}
