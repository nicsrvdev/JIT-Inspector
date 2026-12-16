import Foundation

/// JIT 测试结果状态
enum JITTestStatus: String, CaseIterable, Codable {
    case pass = "PASS"
    case fail = "FAIL"
    case unknown = "UNKNOWN"
    case notSupported = "NOT_SUPPORTED"
    case notTested = "NOT_TESTED"
}

/// 单个 JIT 测试阶段的结果
struct JITStageResult {
    let stage: String
    let status: JITTestStatus
    let detail: String?
    let errorCode: Int?

    init(stage: String, status: JITTestStatus, detail: String? = nil, errorCode: Int? = nil) {
        self.stage = stage
        self.status = status
        self.detail = detail
        self.errorCode = errorCode
    }
}

/// 独立 JIT 测试的完整结果
struct NativeJITResult {
    let memoryAllocation: JITStageResult
    let memoryWrite: JITStageResult
    let protectionTransition: JITStageResult
    let instructionCacheSync: JITStageResult
    let dynamicExecution: JITStageResult
    let expectedReturnValue: Int
    let actualReturnValue: Int?
    let systemErrorDomain: String?
    let systemErrorCode: Int?
    let failureStage: String?
}

/// JIT 测试协议：抽象不同 JIT 适配器，避免 UI 和底层实现耦合
protocol JITTestProtocol {
    /// 适配器名称
    var adapterName: String { get }
    /// 适配器支持的平台
    var supportedPlatforms: [String] { get }
    /// 前置条件说明
    var preconditions: String { get }
    /// 已知限制
    var knownLimitations: String { get }

    /// 运行完整的 JIT 测试
    func run() -> NativeJITResult
}

/// 默认实现：提供通用的 stage 结果构建
extension JITTestProtocol {
    func makeStage(_ name: String, status: JITTestStatus, detail: String? = nil, errorCode: Int? = nil) -> JITStageResult {
        JITStageResult(stage: name, status: status, detail: detail, errorCode: errorCode)
    }
}
