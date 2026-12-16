import Foundation
import SwiftUI

/// 编排检测：Debugger 证据与两条 JIT 路径独立报告，互不替代。
/// 每次运行都重新采集，不缓存上次结果冒充本次。
@MainActor
final class InspectorViewModel: ObservableObject {
    @Published var snapshot = ProcessInfoProvider.current()
    @Published var codeSigning: CodeSigningResult?
    @Published var machDiagnostics: MachDiagnosticsResult?
    /// 综合附加证据：无握手永不 Confirmed。
    @Published var combinedEvidence = "Not Detected"
    @Published var nativeJIT = NativeJITAdapter().baseResult()
    @Published var liveStoreJIT = LiveStoreJITAdapter().baseResult()
    @Published var isRunning = false
    @Published var reportFileURL: URL?
    @Published var showingShareSheet = false
    @Published var logLines: [String] = []

    func runFullDiagnostic() {
        perform(native: true, liveStore: true)
    }

    func runDebuggerDiagnostics() {
        perform(native: false, liveStore: false)
    }

    func runNativeJITTest() {
        perform(native: true, liveStore: false)
    }

    func runLiveStoreJITTest() {
        perform(native: false, liveStore: true)
    }

    func exportReport() {
        guard !isRunning else { return }
        snapshot = ProcessInfoProvider.current()
        let report = TestReportGenerator.generate(
            snapshot: snapshot,
            codeSigning: codeSigning ?? CodeSigningInspector.inspect(),
            mach: machDiagnostics ?? DebuggerInspector.inspect(),
            combinedEvidence: combinedEvidence,
            nativeJIT: nativeJIT,
            liveStoreJIT: liveStoreJIT)
        guard let json = TestReportGenerator.jsonString(from: report),
              let docs = FileManager.default.urls(
                for: .documentDirectory, in: .userDomainMask).first else {
            DiagnosticLogger.shared.error("JSON 报告生成失败")
            refreshLogs()
            return
        }
        let url = docs.appendingPathComponent("JITInspector_Report.json")
        do {
            try json.write(to: url, atomically: true, encoding: .utf8)
            reportFileURL = url
            showingShareSheet = true
            DiagnosticLogger.shared.info("JSON 报告已生成")
        } catch {
            DiagnosticLogger.shared.error("报告保存失败：\(error)")
        }
        refreshLogs()
    }

    // MARK: - 私有

    private func perform(native: Bool, liveStore: Bool) {
        guard !isRunning else { return }
        isRunning = true
        Task.detached(priority: .userInitiated) {
            let before = Self.collectEvidence()
            let nativeResult = native ? NativeJITAdapter().run() : nil
            let liveResult = liveStore ? LiveStoreJITAdapter().run() : nil
            let after = Self.collectEvidence()
            await MainActor.run {
                self.apply(before)
                if let nativeResult { self.nativeJIT = nativeResult }
                if let liveResult { self.liveStoreJIT = liveResult }
                self.apply(after)
                self.isRunning = false
                self.refreshLogs()
            }
        }
    }

    private struct Evidence {
        let snapshot: ProcessSnapshot
        let signing: CodeSigningResult
        let mach: MachDiagnosticsResult
        let combined: String
    }

    private nonisolated static func collectEvidence() -> Evidence {
        let snapshot = ProcessInfoProvider.current()
        let signing = CodeSigningInspector.inspect()
        let mach = DebuggerInspector.inspect()
        let combined: String
        switch signing.csDebugged {
        case .some(true): combined = "Evidence Found"
        case .some(false): combined = "Not Detected"
        case .none: combined = "Unknown"
        }
        DiagnosticLogger.shared.info(
            "PID=\(snapshot.pid) flags=\(signing.flagsHex) CS_DEBUGGED=\(signing.csDebuggedDisplay) Mach=\(mach.display) 综合=\(combined)")
        return Evidence(snapshot: snapshot, signing: signing, mach: mach, combined: combined)
    }

    private func apply(_ evidence: Evidence) {
        snapshot = evidence.snapshot
        codeSigning = evidence.signing
        machDiagnostics = evidence.mach
        combinedEvidence = evidence.combined
    }

    private func refreshLogs() {
        logLines = DiagnosticLogger.shared.recentLogs(limit: 30)
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
