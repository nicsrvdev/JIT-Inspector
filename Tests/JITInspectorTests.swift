import XCTest
@testable import JITInspector

final class JITInspectorTests: XCTestCase {

    func testProcessSnapshot() {
        let info = ProcessInfoProvider.current()
        XCTAssertGreaterThan(info.pid, 0)
        XCTAssertFalse(info.bundleID.isEmpty)
        XCTAssertFalse(info.architecture.isEmpty)
    }

    @MainActor
    func testDeviceSnapshot() {
        let device = DeviceInfoProvider.current()
        XCTAssertFalse(device.deviceName.isEmpty)
        XCTAssertFalse(device.model.isEmpty)
        XCTAssertFalse(device.machineIdentifier.isEmpty)
        XCTAssertFalse(device.systemName.isEmpty)
        XCTAssertFalse(device.systemVersion.isEmpty)
        XCTAssertFalse(device.collectedAt.isEmpty)
        XCTAssertGreaterThan(device.processorCount, 0)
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

    func testARM64TestCodeEncoding() {
        // mov w0, #42 = 0x5280_0540；ret = 0xD65F_03C0。
        // 立即数位于 bits[20:5]，解码须与期望返回值一致。
        XCTAssertEqual(ARM64TestCode.words, [0x5280_0540, 0xD65F_03C0])
        let immediate = (ARM64TestCode.words[0] >> 5) & 0xFFFF
        XCTAssertEqual(Int(immediate), ARM64TestCode.expectedReturn)
    }

    func testAdaptersStartNotTested() {
        XCTAssertEqual(NativeJITAdapter().baseResult().dynamicExecution.status, .notTested)
        XCTAssertEqual(DebuggerJITAdapter().baseResult().dynamicExecution.status, .notTested)
    }

    @MainActor
    func testReportJSONSnakeCase() throws {
        let report = TestReportGenerator.generate(
            device: DeviceInfoProvider.current(),
            snapshot: ProcessInfoProvider.current(),
            codeSigning: CodeSigningResult(rawFlags: 0, csDebugged: false, errorCode: nil),
            mach: MachDiagnosticsResult(kernReturn: 0, portCount: 0, validPortCount: 0, detail: ""),
            combinedEvidence: "Not Detected",
            nativeJIT: NativeJITAdapter().baseResult(),
            debuggerJIT: DebuggerJITAdapter().baseResult())
        let json = try XCTUnwrap(TestReportGenerator.jsonString(from: report))
        XCTAssertTrue(json.contains("\"device\""))
        XCTAssertTrue(json.contains("\"machine_identifier\""))
        XCTAssertTrue(json.contains("\"system_build\""))
        XCTAssertTrue(json.contains("\"ios_version\""))
        XCTAssertTrue(json.contains("\"cs_debugged\""))
        XCTAssertTrue(json.contains("\"native_jit\""))
        XCTAssertTrue(json.contains("\"debugger_jit\""))
        XCTAssertTrue(json.contains("\"dynamic_execution\""))
    }
}
