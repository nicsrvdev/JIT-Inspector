import Foundation

/// 结果状态。UNKNOWN 不得自动转 PASS/FAIL。
enum JITTestStatus: String, CaseIterable, Codable {
    case pass = "PASS"
    case fail = "FAIL"
    case unknown = "UNKNOWN"
    case notSupported = "NOT_SUPPORTED"
    case notTested = "NOT_TESTED"
}

/// 单阶段结果，保留失败阶段、错误域与错误码。
struct JITStageResult: Codable {
    let status: JITTestStatus
    let detail: String?
    let errorDomain: String?
    let errorCode: Int?

    init(status: JITTestStatus, detail: String? = nil,
         errorDomain: String? = nil, errorCode: Int? = nil) {
        self.status = status
        self.detail = detail
        self.errorDomain = errorDomain
        self.errorCode = errorCode
    }

    static func notTested(_ detail: String? = nil) -> JITStageResult {
        JITStageResult(status: .notTested, detail: detail)
    }

    enum CodingKeys: String, CodingKey {
        case status, detail
        case errorDomain = "error_domain"
        case errorCode = "error_code"
    }
}

/// 一条 JIT 路径的完整分阶段结果。两条路径分别记录、互不替代。
struct JITPathResult: Codable {
    let adapter: String
    let preconditions: String
    let knownLimitations: String
    var memoryAllocation: JITStageResult
    var memoryWrite: JITStageResult
    var protectionTransition: JITStageResult
    var instructionCacheSync: JITStageResult
    var dynamicExecution: JITStageResult
    let expectedReturnValue: Int
    var actualReturnValue: Int?
    var failureStage: String?
    var systemErrorDomain: String?
    var systemErrorCode: Int?

    /// 全部阶段未测的初始结果（不缓存上次结果冒充本次）。
    static func notTested(adapter: String, preconditions: String,
                          knownLimitations: String, detail: String) -> JITPathResult {
        JITPathResult(
            adapter: adapter, preconditions: preconditions,
            knownLimitations: knownLimitations,
            memoryAllocation: .notTested(detail),
            memoryWrite: .notTested(detail),
            protectionTransition: .notTested(detail),
            instructionCacheSync: .notTested(detail),
            dynamicExecution: .notTested(detail),
            expectedReturnValue: 42, actualReturnValue: nil,
            failureStage: nil, systemErrorDomain: nil, systemErrorCode: nil
        )
    }

    mutating func fail(stage: String, result: JITStageResult) {
        failureStage = stage
        systemErrorDomain = result.errorDomain
        systemErrorCode = result.errorCode
    }

    enum CodingKeys: String, CodingKey {
        case adapter, preconditions
        case knownLimitations = "known_limitations"
        case memoryAllocation = "memory_allocation"
        case memoryWrite = "memory_write"
        case protectionTransition = "protection_transition"
        case instructionCacheSync = "instruction_cache_sync"
        case dynamicExecution = "dynamic_execution"
        case expectedReturnValue = "expected_return_value"
        case actualReturnValue = "actual_return_value"
        case failureStage = "failure_stage"
        case systemErrorDomain = "system_error_domain"
        case systemErrorCode = "system_error_code"
    }
}

protocol JITTestProtocol {
    var adapterName: String { get }
    var preconditions: String { get }
    var knownLimitations: String { get }
    func run() -> JITPathResult
}

extension JITTestProtocol {
    func baseResult() -> JITPathResult {
        .notTested(adapter: adapterName, preconditions: preconditions,
                   knownLimitations: knownLimitations, detail: "尚未运行")
    }

    /// 非 arm64（模拟器）直接 NOT_SUPPORTED，不冒充真机结果。
    var isARM64: Bool {
        #if arch(arm64)
        return true
        #else
        return false
        #endif
    }

    func notSupportedResult() -> JITPathResult {
        var result = baseResult()
        let stage = JITStageResult(status: .notSupported,
                                   detail: "非 arm64 环境，动态代码测试不适用")
        result.memoryAllocation = stage
        result.memoryWrite = stage
        result.protectionTransition = stage
        result.instructionCacheSync = stage
        result.dynamicExecution = stage
        result.fail(stage: "memory_allocation", result: stage)
        return result
    }
}

/// 测试机器码：mov w0, #42; ret
/// MOVZ W0, #imm 编码为 0x5280_0000 | imm << 5，由期望值
/// 推导，避免手写立即数错位（曾写 0x5280_0800 = mov w0, #64，
/// 真机动态执行返回 64）。
enum ARM64TestCode {
    static let expectedReturn = 42
    static let words: [UInt32] = [
        0x5280_0000 | UInt32(expectedReturn) << 5,
        0xD65F_03C0 // ret
    ]

    static func write(to ptr: UnsafeMutableRawPointer) {
        words.withUnsafeBufferPointer { buffer in
            memcpy(ptr, buffer.baseAddress!, words.count * MemoryLayout<UInt32>.size)
        }
    }

    /// 调用动态代码。调用方必须先核实目标页当前保护真含 EXECUTE，
    /// 否则跳转会崩溃。
    static func call(at ptr: UnsafeMutableRawPointer) -> Int32 {
        typealias TestFunc = @convention(c) () -> Int32
        return unsafeBitCast(ptr, to: TestFunc.self)()
    }
}

func protectionString(_ protection: Int32) -> String {
    var text = ""
    text += protection & 1 != 0 ? "r" : "-"
    text += protection & 2 != 0 ? "w" : "-"
    text += protection & 4 != 0 ? "x" : "-"
    return text
}

func hexAddress(_ ptr: UnsafeMutableRawPointer?) -> String {
    guard let ptr else { return "NULL" }
    return String(format: "0x%llx", UInt64(UInt(bitPattern: ptr)))
}

// 显式编码 null，保证报告字段齐全（UNKNOWN 不被省略成缺失）。
extension JITStageResult {
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(status, forKey: .status)
        try container.encode(detail, forKey: .detail)
        try container.encode(errorDomain, forKey: .errorDomain)
        try container.encode(errorCode, forKey: .errorCode)
    }
}

extension JITPathResult {
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(adapter, forKey: .adapter)
        try container.encode(preconditions, forKey: .preconditions)
        try container.encode(knownLimitations, forKey: .knownLimitations)
        try container.encode(memoryAllocation, forKey: .memoryAllocation)
        try container.encode(memoryWrite, forKey: .memoryWrite)
        try container.encode(protectionTransition, forKey: .protectionTransition)
        try container.encode(instructionCacheSync, forKey: .instructionCacheSync)
        try container.encode(dynamicExecution, forKey: .dynamicExecution)
        try container.encode(expectedReturnValue, forKey: .expectedReturnValue)
        try container.encode(actualReturnValue, forKey: .actualReturnValue)
        try container.encode(failureStage, forKey: .failureStage)
        try container.encode(systemErrorDomain, forKey: .systemErrorDomain)
        try container.encode(systemErrorCode, forKey: .systemErrorCode)
    }
}
