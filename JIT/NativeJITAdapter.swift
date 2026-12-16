import Foundation

/// 路径 A：独立 JIT 测试。mmap RW → 写机器码 → mprotect RX →
/// vm_region_64 核实当前保护真含 EXECUTE → 同步 icache → 调用验 42。
/// TXM 设备上执行位会被剥掉（mprotect 仍返回 0），此时如实 FAIL
/// 且绝不跳转，避免崩溃。内存分配成功不等于 JIT 成功。
final class NativeJITAdapter: JITTestProtocol {
    let adapterName = "NativeJITAdapter"
    let preconditions = "无附加前提；测当前签名/系统环境下能否独立创建可执行动态内存"
    let knownLimitations = "普通侧载应用无 dynamic-codesigning entitlement；TXM 设备上 mprotect 的 EXECUTE 会被剥掉，预期 FAIL。此路径不证明 LiveStore 附加链路。"

    func run() -> JITPathResult {
        guard isARM64 else { return notSupportedResult() }
        var result = baseResult()
        let size = 16384

        // 阶段 1：分配 RW 内存
        let ptr = mmap(nil, size, PROT_READ | PROT_WRITE,
                       MAP_PRIVATE | MAP_ANON, -1, 0)
        guard let ptr, ptr != MAP_FAILED else {
            let err = errno
            let stage = JITStageResult(status: .fail, detail: "mmap 失败",
                                       errorDomain: "errno", errorCode: Int(err))
            result.memoryAllocation = stage
            result.fail(stage: "memory_allocation", result: stage)
            return result
        }
        defer { munmap(ptr, size) }
        result.memoryAllocation = JITStageResult(
            status: .pass, detail: "ptr=\(hexAddress(ptr)) size=\(size) RW")

        // 阶段 2：写入机器码
        ARM64TestCode.write(to: ptr)
        result.memoryWrite = JITStageResult(
            status: .pass, detail: "写入 mov x0, #42; ret（8 字节）")

        // 阶段 3：保护转换 RW -> RX，并核实执行位真在
        if mprotect(ptr, size, PROT_READ | PROT_EXEC) != 0 {
            let err = errno
            let stage = JITStageResult(status: .fail, detail: "mprotect RW->RX 失败",
                                       errorDomain: "errno", errorCode: Int(err))
            result.protectionTransition = stage
            result.fail(stage: "protection_transition", result: stage)
            return result
        }
        var protection: Int32 = 0
        var maxProtection: Int32 = 0
        let kr = ji_region_protection(ptr, &protection, &maxProtection)
        guard kr == 0 else {
            let stage = JITStageResult(
                status: .unknown,
                detail: "mprotect 返回 0，但 vm_region_64 核实失败，无法确认执行位，不跳转",
                errorDomain: "kern_return", errorCode: Int(kr))
            result.protectionTransition = stage
            result.fail(stage: "protection_transition", result: stage)
            return result
        }
        guard protection & VM_PROT_EXECUTE != 0 else {
            let stage = JITStageResult(
                status: .fail,
                detail: "execute stripped：mprotect 返回 0 但当前保护为 \(protectionString(protection))（max \(protectionString(maxProtection))），执行位被剥，未跳转",
                errorDomain: nil, errorCode: nil)
            result.protectionTransition = stage
            result.fail(stage: "protection_transition", result: stage)
            return result
        }
        result.protectionTransition = JITStageResult(
            status: .pass,
            detail: "RW->RX，vm_region_64 核实当前保护 \(protectionString(protection))（max \(protectionString(maxProtection))）")

        // 阶段 4：指令缓存同步
        ji_icache_invalidate(ptr, size)
        result.instructionCacheSync = JITStageResult(
            status: .pass, detail: "sys_icache_invalidate 完成")

        // 阶段 5：动态执行并验返回值
        let returned = ARM64TestCode.call(at: ptr)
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
