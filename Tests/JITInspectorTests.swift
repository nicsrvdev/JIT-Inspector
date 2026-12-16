import XCTest
@testable import JITInspector

final class JITInspectorTests: XCTestCase {

    func testProcessInfoProvider() {
        let info = ProcessInfoProvider.current()
        XCTAssertGreaterThan(info.pid, 0)
        XCTAssertFalse(info.bundleID.isEmpty)
        XCTAssertFalse(info.iosVersion.isEmpty)
        XCTAssertFalse(info.architecture.isEmpty)
        XCTAssertFalse(info.timestamp.isEmpty)
    }

    func testCodeSigningInspectorReturnsResult() {
        let result = CodeSigningInspector.inspect()
        // csDebuggedDisplay 应为 "Set"、"Not Set" 或 "Unknown"
        XCTAssertTrue(["Set", "Not Set", "Unknown"].contains(result.csDebuggedDisplay))
    }

    func testDebuggerInspectorReturnsResult() {
        let result = DebuggerInspector.inspect()
        XCTAssertTrue(["Available", "Task valid, ports unreadable", "Unknown"].contains(result.display))
    }

    func testJITTestStatusRawValues() {
        XCTAssertEqual(JITTestStatus.pass.rawValue, "PASS")
        XCTAssertEqual(JITTestStatus.fail.rawValue, "FAIL")
        XCTAssertEqual(JITTestStatus.unknown.rawValue, "UNKNOWN")
        XCTAssertEqual(JITTestStatus.notSupported.rawValue, "NOT_SUPPORTED")
        XCTAssertEqual(JITTestStatus.notTested.rawValue, "NOT_TESTED")
    }

    func testNativeJITAdapterHasExpectedProperties() {
        let adapter = NativeJITAdapter()
        XCTAssertEqual(adapter.adapterName, "NativeJITAdapter")
        XCTAssertFalse(adapter.supportedPlatforms.isEmpty)
        XCTAssertFalse(adapter.preconditions.isEmpty)
    }

    func testLiveStoreJITAdapterReturnsNotTested() {
        let adapter = LiveStoreJITAdapter()
        let result = adapter.run()
        XCTAssertEqual(result.memoryAllocation.status, .notTested)
        XCTAssertEqual(result.dynamicExecution.status, .notTested)
        XCTAssertEqual(result.failureStage, "LiveStore 适配器未集成")
    }

    func testReportGeneration() {
        let processInfo = ProcessInfoProvider.current()
        let codeSigning = CodeSigningResult(rawFlags: 0, csDebugged: false, errorCode: nil)
        let jitResult = NativeJITResult(
            memoryAllocation: JITStageResult(stage: "Memory Allocation", status: .notSupported),
            memoryWrite: JITStageResult(stage: "Memory Write", status: .notSupported),
            protectionTransition: JITStageResult(stage: "Protection Transition", status: .notSupported),
            instructionCacheSync: JITStageResult(stage: "Instruction Cache Sync", status: .notSupported),
            dynamicExecution: JITStageResult(stage: "Dynamic Execution", status: .notSupported),
            expectedReturnValue: 42,
            actualReturnValue: nil,
            systemErrorDomain: nil,
            systemErrorCode: nil,
            failureStage: "Memory Allocation"
        )
        let report = TestReportGenerator.generate(
            processInfo: processInfo,
            codeSigning: codeSigning,
            machDiagnostics: "Unknown",
            attachmentHandshake: "Not Available",
            jitResult: jitResult,
            adapterName: "NativeJITAdapter"
        )
        XCTAssertNotNil(TestReportGenerator.jsonString(from: report))
    }
}
