import SwiftUI
import Foundation

/// 主视图模型：编排所有检测逻辑，驱动 UI 状态更新
final class InspectorViewModel: ObservableObject {

    // MARK: - 已发布状态
    @Published var processInfo: ProcessInfo = ProcessInfoProvider.current()
    @Published var codeSigning: CodeSigningResult = CodeSigningResult(rawFlags: 0, csDebugged: false, errorCode: nil)
    @Published var machDiagnostics: MachDiagnosticsResult = MachDiagnosticsResult(taskPortValid: false, exceptionPortsReadable: false, display: "Not Tested")
    @Published var attachmentHandshake: String = "Not Available"
    @Published var combinedAttachmentEvidence: String = "Not Detected"

    @Published var jit: JITDisplayState = JITDisplayState()
    @Published var isRunning: Bool = false

    @Published var showingReport: Bool = false
    @Published var reportJSON: String?
    @Published var showingShareSheet: Bool = false
    @Published var reportFileURL: URL = URL(fileURLWithPath: "")

    // MARK: - 日志
    var recentLogs: [String] {
        DiagnosticLogger.shared.recentLogs(limit: 30)
    }

    // MARK: - 完整诊断
    func runFullDiagnostic() {
        isRunning = true
        DiagnosticLogger.shared.info("开始完整诊断")

        // 1. 进程信息
        processInfo = ProcessInfoProvider.current()
        DiagnosticLogger.shared.info("PID: \(processInfo.pid), Bundle ID: \(processInfo.bundleID)")

        // 2. 代码签名
        codeSigning = CodeSigningInspector.inspect()
        DiagnosticLogger.shared.info("CS_DEBUGGED: \(codeSigning.csDebuggedDisplay), Flags: 0x\(String(format: "%08X", codeSigning.rawFlags))")

        // 3. Mach 诊断
        machDiagnostics = DebuggerInspector.inspect()
        DiagnosticLogger.shared.info("Mach 诊断: \(machDiagnostics.display)")

        // 4. 附加握手（当前无可靠实时附加端）
        attachmentHandshake = "Not Available"
        DiagnosticLogger.shared.warning("附加握手: 不可用（无可信的附加端配合）")

        // 5. 综合附加证据
        combinedAttachmentEvidence = computeCombinedAttachmentEvidence()
        DiagnosticLogger.shared.info("综合附加证据: \(combinedAttachmentEvidence)")

        // 6. 独立 JIT 测试
        let nativeAdapter = NativeJITAdapter()
        let jitResult = nativeAdapter.run()
        updateJITDisplay(from: jitResult, adapterName: nativeAdapter.adapterName)

        // 7. 生成 JSON 报告
        generateReport(adapterName: nativeAdapter.adapterName, jitResult: jitResult)

        isRunning = false
        DiagnosticLogger.shared.info("完整诊断结束")
    }

    // MARK: - 仅运行 Debugger 诊断
    func runDebuggerDiagnostics() {
        isRunning = true
        DiagnosticLogger.shared.info("开始 Debugger 诊断")

        codeSigning = CodeSigningInspector.inspect()
        machDiagnostics = DebuggerInspector.inspect()
        attachmentHandshake = "Not Available"
        combinedAttachmentEvidence = computeCombinedAttachmentEvidence()

        DiagnosticLogger.shared.info("Debugger 诊断结束")
        isRunning = false
    }

    // MARK: - 仅运行独立 JIT 测试
    func runNativeJITTest() {
        isRunning = true
        DiagnosticLogger.shared.info("开始独立 JIT 测试")

        let nativeAdapter = NativeJITAdapter()
        let jitResult = nativeAdapter.run()
        updateJITDisplay(from: jitResult, adapterName: nativeAdapter.adapterName)
        generateReport(adapterName: nativeAdapter.adapterName, jitResult: jitResult)

        DiagnosticLogger.shared.info("独立 JIT 测试结束")
        isRunning = false
    }

    // MARK: - 运行 LiveStore 兼容测试
    func runLiveStoreCompatibleTest() {
        isRunning = true
        DiagnosticLogger.shared.info("开始 LiveStore 兼容测试")

        let liveStoreAdapter = LiveStoreJITAdapter()
        let jitResult = liveStoreAdapter.run()
        updateJITDisplay(from: jitResult, adapterName: liveStoreAdapter.adapterName)
        generateReport(adapterName: liveStoreAdapter.adapterName, jitResult: jitResult)

        DiagnosticLogger.shared.warning("LiveStore 适配器未集成，返回 NOT_TESTED")
        isRunning = false
    }

    // MARK: - 私有辅助

    private func computeCombinedAttachmentEvidence() -> String {
        // 没有可靠实时证据时，不得显示“Debugger Connected”
        if codeSigning.csDebugged {
            return "Evidence Found"
        }
        return "Not Detected"
    }

    private func updateJITDisplay(from result: NativeJITResult, adapterName: String) {
        jit.memoryAllocation = result.memoryAllocation.status.rawValue
        jit.memoryWrite = result.memoryWrite.status.rawValue
        jit.protectionTransition = result.protectionTransition.status.rawValue
        jit.instructionCacheSync = result.instructionCacheSync.status.rawValue
        jit.dynamicExecution = result.dynamicExecution.status.rawValue
        jit.expectedReturnValue = String(result.expectedReturnValue)
        jit.actualReturnValue = result.actualReturnValue.map { String($0) } ?? "—"
        jit.systemErrorDomain = result.systemErrorDomain
        jit.systemErrorCode = result.systemErrorCode.map { String($0) }
        jit.failureStage = result.failureStage
    }

    private func generateReport(adapterName: String, jitResult: NativeJITResult) {
        let report = TestReportGenerator.generate(
            processInfo: processInfo,
            codeSigning: codeSigning,
            machDiagnostics: machDiagnostics.display,
            attachmentHandshake: attachmentHandshake,
            jitResult: jitResult,
            adapterName: adapterName
        )

        if let json = TestReportGenerator.jsonString(from: report) {
            reportJSON = json
            saveReportToFile(json)
            DiagnosticLogger.shared.info("JSON 报告已生成")
        }
    }

    private func saveReportToFile(_ json: String) {
        let fileManager = FileManager.default
        guard let docsDir = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let fileURL = docsDir.appendingPathComponent("JITInspector_Report.json")
        do {
            try json.write(to: fileURL, atomically: true, encoding: .utf8)
            reportFileURL = fileURL
            DiagnosticLogger.shared.info("报告已保存: \(fileURL.path)")
        } catch {
            DiagnosticLogger.shared.error("保存报告失败: \(error)")
        }
    }

    func exportReport() {
        guard reportJSON != nil else { return }
        showingShareSheet = true
    }
}

/// JIT 显示状态
struct JITDisplayState {
    var memoryAllocation: String = JITTestStatus.notTested.rawValue
    var memoryWrite: String = JITTestStatus.notTested.rawValue
    var protectionTransition: String = JITTestStatus.notTested.rawValue
    var instructionCacheSync: String = JITTestStatus.notTested.rawValue
    var dynamicExecution: String = JITTestStatus.notTested.rawValue
    var expectedReturnValue: String = "—"
    var actualReturnValue: String = "—"
    var systemErrorDomain: String?
    var systemErrorCode: String?
    var failureStage: String?
}

// MARK: - 分享表（用于导出 JSON）
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
