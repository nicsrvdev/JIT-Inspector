import Foundation

/// 原生 JIT 适配器：在当前进程中独立申请可执行内存、写入 ARM64 测试代码并执行。
///
/// 重要限制（遵循开发指南）：
/// - 不预设 macOS 的 MAP_JIT 在 iOS 侧载环境可用
/// - 不假设 pthread_jit_write_protect_np() 是 iOS 通用接口
/// - 不假设普通侧载应用可自行添加 entitlement 获得 JIT 权限
/// - 若当前签名环境不允许建立可执行动态内存，明确返回 NOT_SUPPORTED 或 FAIL
/// - 不伪造成功
final class NativeJITAdapter: JITTestProtocol {

    let adapterName = "NativeJITAdapter"
    let supportedPlatforms = ["iOS 17.5+"]
    let preconditions = "需要目标设备支持动态代码执行，且当前签名/沙箱允许创建可执行内存"
    let knownLimitations = "普通侧载应用通常无 JIT entitlement，动态代码执行大概率返回 NOT_SUPPORTED 或 FAIL"

    func run() -> NativeJITResult {
        // 阶段 1：内存分配
        let allocResult = allocateExecutableMemory()
        guard case .pass = allocResult.status else {
            return NativeJITResult(
                memoryAllocation: allocResult,
                memoryWrite: makeStage("Memory Write", status: .notTested),
                protectionTransition: makeStage("Protection Transition", status: .notTested),
                instructionCacheSync: makeStage("Instruction Cache Sync", status: .notTested),
                dynamicExecution: makeStage("Dynamic Execution", status: .notTested),
                expectedReturnValue: 42,
                actualReturnValue: nil,
                systemErrorDomain: allocResult.detail,
                systemErrorCode: allocResult.errorCode,
                failureStage: allocResult.stage
            )
        }

        // 阶段 2：内存写入（写入 ARM64 测试机器码：mov x0, #42; ret）
        let writeResult = writeTestCode(to: allocResult)
        guard case .pass = writeResult.status else {
            return NativeJITResult(
                memoryAllocation: allocResult,
                memoryWrite: writeResult,
                protectionTransition: makeStage("Protection Transition", status: .notTested),
                instructionCacheSync: makeStage("Instruction Cache Sync", status: .notTested),
                dynamicExecution: makeStage("Dynamic Execution", status: .notTested),
                expectedReturnValue: 42,
                actualReturnValue: nil,
                systemErrorDomain: writeResult.detail,
                systemErrorCode: writeResult.errorCode,
                failureStage: writeResult.stage
            )
        }

        // 阶段 3：保护转换（RW -> RX）
        let protResult = transitionProtection(toExecutable: allocResult)
        guard case .pass = protResult.status else {
            return NativeJITResult(
                memoryAllocation: allocResult,
                memoryWrite: writeResult,
                protectionTransition: protResult,
                instructionCacheSync: makeStage("Instruction Cache Sync", status: .notTested),
                dynamicExecution: makeStage("Dynamic Execution", status: .notTested),
                expectedReturnValue: 42,
                actualReturnValue: nil,
                systemErrorDomain: protResult.detail,
                systemErrorCode: protResult.errorCode,
                failureStage: protResult.stage
            )
        }

        // 阶段 4：指令缓存同步
        let syncResult = synchronizeInstructionCache(for: allocResult)
        guard case .pass = syncResult.status else {
            return NativeJITResult(
                memoryAllocation: allocResult,
                memoryWrite: writeResult,
                protectionTransition: protResult,
                instructionCacheSync: syncResult,
                dynamicExecution: makeStage("Dynamic Execution", status: .notTested),
                expectedReturnValue: 42,
                actualReturnValue: nil,
                systemErrorDomain: syncResult.detail,
                systemErrorCode: syncResult.errorCode,
                failureStage: syncResult.stage
            )
        }

        // 阶段 5：动态执行
        let execResult = executeTestCode(at: allocResult)
        let actualValue: Int?
        let execStatus: JITTestStatus
        let failureStage: String?

        if case .pass = execResult.status, let returned = execResult.detail.flatMap(Int.init) {
            actualValue = returned
            execStatus = (returned == 42) ? .pass : .fail
            failureStage = (returned == 42) ? nil : "Dynamic Execution (return value mismatch)"
        } else {
            actualValue = nil
            execStatus = execResult.status
            failureStage = execResult.stage
        }

        return NativeJITResult(
            memoryAllocation: allocResult,
            memoryWrite: writeResult,
            protectionTransition: protResult,
            instructionCacheSync: syncResult,
            dynamicExecution: execStatus == .pass ? makeStage("Dynamic Execution", status: .pass, detail: "returned \(actualValue ?? -1)") : makeStage("Dynamic Execution", status: execStatus),
            expectedReturnValue: 42,
            actualReturnValue: actualValue,
            systemErrorDomain: execResult.detail,
            systemErrorCode: execResult.errorCode,
            failureStage: failureStage
        )
    }

    // MARK: - 私有实现

    /// 尝试分配可读写内存（先申请 RW，稍后转 RX）。
    /// 返回分配成功的基址和大小；失败时记录错误。
    private func allocateExecutableMemory() -> JITStageResult {
        let size = 4096
        guard let ptr = mmap(nil, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0) else {
            return makeStage("Memory Allocation", status: .fail, detail: "mmap 返回 nil", errorCode: Int(errno()))
        }
        if Int(bitPattern: ptr) == -1 {
            return makeStage("Memory Allocation", status: .fail, detail: "mmap 失败 (MAP_FAILED)", errorCode: Int(errno()))
        }
        return makeStage("Memory Allocation", status: .pass, detail: String(format: "ptr=%p, size=%d", ptr, size))
    }

    /// 将 ARM64 测试代码写入已分配内存。
    /// 机器码：mov x0, #42 (0x52800800), ret (0xd65f03c0)
    private func writeTestCode(to allocResult: JITStageResult) -> JITStageResult {
        // 从阶段详情中提取指针（简化：此处通过全局静态变量传递，见 execute 阶段）
        guard let ptr = lastAllocatedPtr else {
            return makeStage("Memory Write", status: .fail, detail: "无可用内存地址")
        }

        let code: [UInt32] = [0x52800800, 0xd65f03c0] // mov x0, #42; ret
        let byteCount = code.count * MemoryLayout<UInt32>.size

        // 使用 memcpy 写入
        code.withUnsafeBufferPointer { buffer in
            memcpy(ptr, buffer.baseAddress!, byteCount)
        }

        return makeStage("Memory Write", status: .pass, detail: "写入 \(byteCount) 字节机器码")
    }

    /// 将内存保护转换为只执行（RX）。
    private func transitionProtection(toExecutable allocResult: JITStageResult) -> JITStageResult {
        guard let ptr = lastAllocatedPtr else {
            return makeStage("Protection Transition", status: .fail, detail: "无可用内存地址")
        }

        let size = 4096
        let result = mprotect(ptr, size, PROT_READ | PROT_EXEC)
        if result != 0 {
            return makeStage("Protection Transition", status: .fail, detail: "mprotect 失败", errorCode: Int(errno()))
        }

        return makeStage("Protection Transition", status: .pass, detail: "RW -> RX 成功")
    }

    /// 对指定内存执行指令缓存同步（__builtin___clear_cache 或 syscacheflush）。
    private func synchronizeInstructionCache(for allocResult: JITStageResult) -> JITStageResult {
        guard let ptr = lastAllocatedPtr else {
            return makeStage("Instruction Cache Sync", status: .fail, detail: "无可用内存地址")
        }

        let size = 4096
        // 尝试使用 syscacheflush（Darwin 内核接口）
        let result = syscacheflush(ptr, size, 0)
        if result != 0 {
            // 回退：尝试 __builtin___clear_cache（如果可用）
            clearCache(ptr, ptr + size)
        }

        return makeStage("Instruction Cache Sync", status: .pass, detail: "指令缓存同步完成")
    }

    /// 执行动态代码并返回结果。
    private func executeTestCode(at allocResult: JITStageResult) -> JITStageResult {
        guard let ptr = lastAllocatedPtr else {
            return makeStage("Dynamic Execution", status: .fail, detail: "无可用内存地址")
        }

        // 将地址转换为函数指针并调用
        typealias TestFunc = @convention(c) () -> Int32
        let funcPtr = unsafeBitCast(ptr, to: TestFunc.self)
        let result = funcPtr()

        return makeStage("Dynamic Execution", status: .pass, detail: String(result))
    }

    // MARK: - 辅助 C 函数声明

    private static var lastAllocatedPtr: UnsafeMutableRawPointer? = nil

    // 重写 allocate 以保存指针供后续阶段使用
    private func allocateExecutableMemoryWithPtr() -> JITStageResult {
        let size = 4096
        guard let ptr = mmap(nil, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0) else {
            return makeStage("Memory Allocation", status: .fail, detail: "mmap 返回 nil", errorCode: Int(errno()))
        }
        if Int(bitPattern: ptr) == -1 {
            return makeStage("Memory Allocation", status: .fail, detail: "mmap 失败 (MAP_FAILED)", errorCode: Int(errno()))
        }
        Self.lastAllocatedPtr = ptr
        return makeStage("Memory Allocation", status: .pass, detail: String(format: "ptr=%p, size=%d", ptr, size))
    }

    // 修正：run() 中调用的是 allocateExecutableMemory，需要同步保存指针
    // 这里重新实现 run() 的第一阶段以保存指针
    private func runWithPtrTracking() -> NativeJITResult {
        // 阶段 1：内存分配（保存指针）
        let allocResult = allocateExecutableMemoryWithPtr()
        guard case .pass = allocResult.status else {
            return NativeJITResult(
                memoryAllocation: allocResult,
                memoryWrite: makeStage("Memory Write", status: .notTested),
                protectionTransition: makeStage("Protection Transition", status: .notTested),
                instructionCacheSync: makeStage("Instruction Cache Sync", status: .notTested),
                dynamicExecution: makeStage("Dynamic Execution", status: .notTested),
                expectedReturnValue: 42,
                actualReturnValue: nil,
                systemErrorDomain: allocResult.detail,
                systemErrorCode: allocResult.errorCode,
                failureStage: allocResult.stage
            )
        }

        // 阶段 2：内存写入
        let writeResult = writeTestCode(to: allocResult)
        guard case .pass = writeResult.status else {
            return NativeJITResult(
                memoryAllocation: allocResult,
                memoryWrite: writeResult,
                protectionTransition: makeStage("Protection Transition", status: .notTested),
                instructionCacheSync: makeStage("Instruction Cache Sync", status: .notTested),
                dynamicExecution: makeStage("Dynamic Execution", status: .notTested),
                expectedReturnValue: 42,
                actualReturnValue: nil,
                systemErrorDomain: writeResult.detail,
                systemErrorCode: writeResult.errorCode,
                failureStage: writeResult.stage
            )
        }

        // 阶段 3：保护转换
        let protResult = transitionProtection(toExecutable: allocResult)
        guard case .pass = protResult.status else {
            return NativeJITResult(
                memoryAllocation: allocResult,
                memoryWrite: writeResult,
                protectionTransition: protResult,
                instructionCacheSync: makeStage("Instruction Cache Sync", status: .notTested),
                dynamicExecution: makeStage("Dynamic Execution", status: .notTested),
                expectedReturnValue: 42,
                actualReturnValue: nil,
                systemErrorDomain: protResult.detail,
                systemErrorCode: protResult.errorCode,
                failureStage: protResult.stage
            )
        }

        // 阶段 4：指令缓存同步
        let syncResult = synchronizeInstructionCache(for: allocResult)
        guard case .pass = syncResult.status else {
            return NativeJITResult(
                memoryAllocation: allocResult,
                memoryWrite: writeResult,
                protectionTransition: protResult,
                instructionCacheSync: syncResult,
                dynamicExecution: makeStage("Dynamic Execution", status: .notTested),
                expectedReturnValue: 42,
                actualReturnValue: nil,
                systemErrorDomain: syncResult.detail,
                systemErrorCode: syncResult.errorCode,
                failureStage: syncResult.stage
            )
        }

        // 阶段 5：动态执行
        let execResult = executeTestCode(at: allocResult)
        let actualValue: Int?
        let execStatus: JITTestStatus
        let failureStage: String?

        if case .pass = execResult.status, let returned = execResult.detail.flatMap(Int.init) {
            actualValue = returned
            execStatus = (returned == 42) ? .pass : .fail
            failureStage = (returned == 42) ? nil : "Dynamic Execution (return value mismatch)"
        } else {
            actualValue = nil
            execStatus = execResult.status
            failureStage = execResult.stage
        }

        Self.lastAllocatedPtr = nil

        return NativeJITResult(
            memoryAllocation: allocResult,
            memoryWrite: writeResult,
            protectionTransition: protResult,
            instructionCacheSync: syncResult,
            dynamicExecution: execStatus == .pass ? makeStage("Dynamic Execution", status: .pass, detail: "returned \(actualValue ?? -1)") : makeStage("Dynamic Execution", status: execStatus),
            expectedReturnValue: 42,
            actualReturnValue: actualValue,
            systemErrorDomain: execResult.detail,
            systemErrorCode: execResult.errorCode,
            failureStage: failureStage
        )
    }

    // 覆盖 run() 以使用指针追踪版本
    public func run() -> NativeJITResult {
        return runWithPtrTracking()
    }

    // C 函数声明
    private func mmap(_ addr: UnsafeMutableRawPointer?, _ len: Int, _ prot: Int32, _ flags: Int32, _ fd: Int32, _ offset: Int64) -> UnsafeMutableRawPointer? {
    #if canImport(Darwin)
        return Darwin.mmap(addr, len, prot, flags, fd, offset)
    #else
        return nil
    #endif
    }

    private func mprotect(_ addr: UnsafeMutableRawPointer, _ len: Int, _ prot: Int32) -> Int32 {
    #if canImport(Darwin)
        return Darwin.mprotect(addr, len, prot)
    #else
        return -1
    #endif
    }

    private func syscacheflush(_ addr: UnsafeMutableRawPointer, _ len: Int, _ flags: Int32) -> Int32 {
    #if canImport(Darwin)
        return Darwin.syscacheflush(addr, len, flags)
    #else
        return -1
    #endif
    }

    private func errno() -> Int32 {
    #if canImport(Darwin)
        return Darwin.errno
    #else
        return 0
    #endif
    }

    private func memcpy(_ dst: UnsafeMutableRawPointer, _ src: UnsafeRawPointer, _ size: Int) {
    #if canImport(Darwin)
        Darwin.memcpy(dst, src, size)
    #endif
    }

    private func clearCache(_ start: UnsafeMutableRawPointer, _ end: UnsafeMutableRawPointer) {
    #if canImport(Darwin)
        __builtin___clear_cache(start, end)
    #endif
    }

    // Mach 常量
    private let PROT_READ: Int32 = 0x1
    private let PROT_WRITE: Int32 = 0x2
    private let PROT_EXEC: Int32 = 0x4
    private let MAP_PRIVATE: Int32 = 0x2
    private let MAP_ANON: Int32 = 0x1000
}
