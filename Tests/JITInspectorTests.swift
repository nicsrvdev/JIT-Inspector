import XCTest
@testable import JITInspector

final class JITInspectorTests: XCTestCase {

    func testProcessSnapshot() {
        let info = ProcessInfoProvider.current()
        XCTAssertGreaterThan(info.pid, 0)
        XCTAssertFalse(info.bundleID.isEmpty)
        XCTAssertFalse(info.architecture.isEmpty)
    }

    func testCodeSigningConstants() {
        XCTAssertEqual(CodeSigningInspector.csDebuggedBit, 0x1000_0000)
        let result = CodeSigningResult(rawFlags: 0x1000_0001, csDebugged: true, errorCode: nil)
        XCTAssertEqual(result.csDebuggedDisplay, "Set")
        XCTAssertTrue(result.decodedFlags.contains("CS_DEBUGGED"))
        XCTAssertTrue(result.decodedFlags.contains("CS_VALID"))
        let unknown = CodeSigningResult(rawFlags: nil, csDebugged: nil, errorCode: 1)
        XCTAssertEqual(unknown.csDebuggedDisplay, "UNKNOWN")
    }

    func testStatusRawValues() {
        XCTAssertEqual(JITTestStatus.pass.rawValue, "PASS")
        XCTAssertEqual(JITTestStatus.fail.rawValue, "FAIL")
        XCTAssertEqual(JITTestStatus.unknown.rawValue, "UNKNOWN")
        XCTAssertEqual(JITTestStatus.notSupported.rawValue, "NOT_SUPPORTED")
        XCTAssertEqual(JITTestStatus.notTested.rawValue, "NOT_TESTED")
    }

    func testAdaptersStartNotTested() {
        XCTAssertEqual(NativeJITAdapter().baseResult().dynamicExecution.status, .notTested)
        XCTAssertEqual(LiveStoreJITAdapter().baseResult().dynamicExecution.status, .notTested)
    }

    func testReportJSONSnakeCase() throws {
        let report = TestReportGenerator.generate(
            snapshot: ProcessInfoProvider.current(),
            codeSigning: CodeSigningResult(rawFlags: 0, csDebugged: false, errorCode: nil),
            mach: MachDiagnosticsResult(kernReturn: 0, portCount: 0, validPortCount: 0, detail: ""),
            combinedEvidence: "Not Detected",
            nativeJIT: NativeJITAdapter().baseResult(),
            liveStoreJIT: LiveStoreJITAdapter().baseResult())
        let json = try XCTUnwrap(TestReportGenerator.jsonString(from: report))
        XCTAssertTrue(json.contains("\"ios_version\""))
        XCTAssertTrue(json.contains("\"cs_debugged\""))
        XCTAssertTrue(json.contains("\"native_jit\""))
        XCTAssertTrue(json.contains("\"livestore_jit\""))
        XCTAssertTrue(json.contains("\"dynamic_execution\""))
    }
}
