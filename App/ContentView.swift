import SwiftUI
import UIKit

/// 第一版 UI：结论先行的概览 + 设备 / 检测 / 日志四 Tab。
/// 功能与旧版一一对应：冷启动设备信息、Debugger 证据、路径 A/B、导出 JSON、日志、关于。
struct ContentView: View {
    @StateObject private var viewModel = InspectorViewModel()

    var body: some View {
        TabView {
            OverviewView(viewModel: viewModel)
                .tabItem { Label("概览", systemImage: "house.fill") }
            DeviceView(viewModel: viewModel)
                .tabItem { Label("设备", systemImage: "iphone") }
            DiagnosticsView(viewModel: viewModel)
                .tabItem { Label("检测", systemImage: "waveform.path.ecg") }
            LogsView(viewModel: viewModel)
                .tabItem { Label("日志", systemImage: "doc.text") }
        }
        .tint(Theme.teal)
        .sheet(isPresented: $viewModel.showingShareSheet) {
            if let url = viewModel.reportFileURL {
                ShareSheet(items: [url])
            }
        }
    }
}

private enum Theme {
    static let teal = Color(red: 0.04, green: 0.58, blue: 0.52)
    static let heroStart = Color(red: 0.02, green: 0.25, blue: 0.23)
    static let heroEnd = Color(red: 0.07, green: 0.65, blue: 0.58)
    static let card = Color(.secondarySystemGroupedBackground)
    static let page = Color(.systemGroupedBackground)
}

// MARK: - 概览

private struct OverviewView: View {
    @ObservedObject var viewModel: InspectorViewModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    header
                    hero
                    actions
                    SectionTitle(title: "当前设备", trailing: "冷启动自动获取")
                    deviceSummary
                    SectionTitle(title: "JIT 路径", trailing: "两条独立报告")
                    pathCards
                    SectionTitle(title: "进程", trailing: "只检测自身")
                    processCard
                    Text("CS_DEBUGGED 只证明当前或曾经被调试，不等于 Debugger 此刻仍连接。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(16)
            }
            .background(Theme.page)
            .navigationBarHidden(true)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("JIT 检测")
                .font(.system(size: 26, weight: .bold))
            Text("\(viewModel.snapshot.appVersion) (\(viewModel.snapshot.buildNumber))")
                .font(.caption.bold())
                .foregroundStyle(Theme.teal)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Theme.teal.opacity(0.14), in: Capsule())
            Spacer()
            Button { viewModel.refreshDeviceInfo() } label: {
                Image(systemName: "arrow.clockwise")
                    .frame(width: 36, height: 36)
                    .background(Theme.card, in: Circle())
            }
            .accessibilityLabel("刷新设备信息")
            NavigationLink { AboutView(snapshot: viewModel.snapshot) } label: {
                Image(systemName: "info.circle")
                    .frame(width: 36, height: 36)
                    .background(Theme.card, in: Circle())
            }
            .accessibilityLabel("关于")
        }
        .foregroundStyle(.primary)
    }

    private var heroSubtitle: String {
        if viewModel.debuggerJIT.dynamicExecution.status == .pass {
            return "检测到 Debugger 附加证据，动态代码已实际执行并返回 \(viewModel.debuggerJIT.actualReturnValue ?? 42)。"
        }
        switch viewModel.combinedEvidence {
        case "Evidence Found":
            return "检测到 Debugger 附加证据，运行完整诊断验证动态代码执行。"
        case "Unknown":
            return "附加证据未知，运行 Debugger 诊断重新采集。"
        default:
            return "未检测到 Debugger 附加证据。先启用 JIT 再打开本应用运行路径 B。"
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("综合附加证据")
                .font(.caption.bold())
                .opacity(0.78)
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(viewModel.combinedEvidence)
                        .font(.system(size: 30, weight: .heavy))
                    Text(heroSubtitle)
                        .font(.subheadline)
                        .opacity(0.88)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Image(systemName: viewModel.combinedEvidence == "Evidence Found"
                      ? "checkmark" : "questionmark")
                    .font(.system(size: 30, weight: .bold))
                    .frame(width: 66, height: 66)
                    .background(Color.white.opacity(0.15), in: Circle())
            }
            HStack(spacing: 8) {
                HeroChip(text: "CS_DEBUGGED \(viewModel.codeSigning?.csDebuggedDisplay ?? "NOT_TESTED")")
                HeroChip(text: "路径 B \(overallShortLabel(viewModel.debuggerJIT, isNative: false))")
                HeroChip(text: "路径 A \(overallShortLabel(viewModel.nativeJIT, isNative: true))")
            }
            .padding(.top, 10)
        }
        .foregroundStyle(Color(red: 0.92, green: 1, blue: 0.98))
        .padding(20)
        .background(
            LinearGradient(colors: [Theme.heroStart, Theme.heroEnd],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 26))
    }

    private var actions: some View {
        HStack(spacing: 10) {
            Button { viewModel.runFullDiagnostic() } label: {
                HStack {
                    if viewModel.isRunning { ProgressView().tint(.white) }
                    Text(viewModel.isRunning ? "运行中…" : "完整诊断")
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(Theme.teal, in: RoundedRectangle(cornerRadius: 17))
                .foregroundStyle(.white)
            }
            Button { viewModel.exportReport() } label: {
                Text("导出报告")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 17))
            }
        }
        .disabled(viewModel.isRunning)
    }

    private var deviceSummary: some View {
        let device = viewModel.deviceInfo
        return Card {
            SummaryRow(icon: "iphone", title: device.machineIdentifier,
                       detail: "\(device.localizedModel) · \(device.isSimulator ? "模拟器" : "真机") · \(viewModel.snapshot.architecture)",
                       value: "\(device.systemName) \(device.systemVersion)\n构建号 \(device.systemBuild)")
            Divider()
            SummaryRow(icon: "display", title: "屏幕 \(device.screenSizePoints)",
                       detail: "\(device.screenSizePixels) · \(device.screenScale)",
                       value: device.maximumFramesPerSecond > 0
                           ? "\(device.maximumFramesPerSecond) Hz" : "Unknown")
            Divider()
            SummaryRow(icon: "cpu", title: "\(device.physicalMemory) 内存 · \(device.processorCount) 核",
                       detail: "可用存储 \(device.availableStorage)",
                       value: "电池 \(device.batteryLevel)")
        }
    }

    private var pathCards: some View {
        HStack(alignment: .top, spacing: 12) {
            PathCard(kicker: "路径 A", title: "独立 JIT",
                     detail: "TXM 剥掉执行位时预期未通过，符合预期，不跳转不崩溃。",
                     result: viewModel.nativeJIT, isNative: true)
            PathCard(kicker: "路径 B", title: "调试附加 JIT",
                     detail: "prepare-region 后真调用验返回值。",
                     result: viewModel.debuggerJIT, isNative: false)
        }
    }

    private var processCard: some View {
        Card {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(viewModel.snapshot.bundleID).font(.subheadline.bold())
                    Text("PID \(viewModel.snapshot.pid) · 检测于 \(viewModel.snapshot.timestamp)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Pill(text: "\(viewModel.snapshot.appVersion) (\(viewModel.snapshot.buildNumber))",
                     color: .secondary)
            }
            .padding(.vertical, 6)
        }
    }
}

// MARK: - 设备

private struct DeviceView: View {
    @ObservedObject var viewModel: InspectorViewModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    let device = viewModel.deviceInfo
                    SectionTitle(title: "设备身份", trailing: "点按行可复制")
                    Card {
                        InfoRow(label: "设备名称", value: device.deviceName)
                        InfoRow(label: "设备型号", value: device.localizedModel)
                        InfoRow(label: "硬件标识", value: device.machineIdentifier)
                        InfoRow(label: "Vendor ID", value: device.vendorIdentifier)
                        InfoRow(label: "运行环境",
                                value: "\(device.isSimulator ? "模拟器" : "真机") · \(device.userInterfaceIdiom)",
                                last: true)
                    }
                    GroupLabel(text: "系统")
                    Card {
                        InfoRow(label: "系统", value: "\(device.systemName) \(device.systemVersion)")
                        InfoRow(label: "系统构建号", value: device.systemBuild)
                        InfoRow(label: "Darwin 版本", value: device.darwinVersion)
                        InfoRow(label: "语言 / 地区",
                                value: "\(device.preferredLanguage) · \(device.localeIdentifier)")
                        InfoRow(label: "时区", value: device.timeZone, last: true)
                    }
                    GroupLabel(text: "屏幕与硬件")
                    Card {
                        InfoRow(label: "屏幕",
                                value: "\(device.screenSizePoints)\n\(device.screenSizePixels)")
                        InfoRow(label: "缩放 / 刷新率",
                                value: "\(device.screenScale)（原生 \(device.nativeScale)）· "
                                    + (device.maximumFramesPerSecond > 0
                                       ? "\(device.maximumFramesPerSecond) Hz" : "Unknown"))
                        InfoRow(label: "内存 / 核心",
                                value: "\(device.physicalMemory) · \(device.activeProcessorCount) / \(device.processorCount)")
                        InfoRow(label: "存储",
                                value: "可用 \(device.availableStorage) / \(device.totalStorage)",
                                last: true)
                    }
                    GroupLabel(text: "当前状态")
                    Card {
                        InfoRow(label: "电池", value: "\(device.batteryLevel) · \(device.batteryState)")
                        InfoRow(label: "低电量模式", value: device.lowPowerMode ? "开启" : "关闭")
                        InfoRow(label: "热状态", value: device.thermalState)
                        InfoRow(label: "获取时间", value: device.collectedAt, last: true)
                    }
                    Button { viewModel.refreshDeviceInfo() } label: {
                        Text("刷新设备信息")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Theme.teal.opacity(0.14),
                                        in: RoundedRectangle(cornerRadius: 17))
                            .foregroundStyle(Theme.teal)
                    }
                    Text("冷启动自动获取，只读公开 API，不取序列号、UDID 等私有标识。设备名称为系统返回的名称。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(16)
            }
            .background(Theme.page)
            .navigationTitle("当前设备")
        }
    }
}

// MARK: - 检测

private struct DiagnosticsView: View {
    @ObservedObject var viewModel: InspectorViewModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    SectionTitle(title: "Debugger 附加证据",
                                 trailing: viewModel.combinedEvidence)
                    debuggerCard
                    RunButton(title: "Debugger 诊断", running: viewModel.isRunning) {
                        viewModel.runDebuggerDiagnostics()
                    }
                    SectionTitle(title: "路径 B · 调试附加 JIT",
                                 trailing: overallShortLabel(viewModel.debuggerJIT, isNative: false))
                    PathTimeline(result: viewModel.debuggerJIT, isNative: false)
                    Text("先用支持 JIT 的调试附加工具对本应用启用 JIT，再打开本应用运行此测试。未附加时不发 brk，报 NOT_TESTED。")
                        .font(.footnote).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    RunButton(title: "运行路径 B", running: viewModel.isRunning) {
                        viewModel.runDebuggerJITTest()
                    }
                    SectionTitle(title: "路径 A · 独立 JIT",
                                 trailing: overallShortLabel(viewModel.nativeJIT, isNative: true))
                    PathTimeline(result: viewModel.nativeJIT, isNative: true)
                    Text("mmap RW → mprotect RX，执行前核实 EXECUTE 真在。TXM 设备预期未通过（执行位被剥），符合预期，不会崩溃。")
                        .font(.footnote).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    RunButton(title: "运行路径 A", running: viewModel.isRunning) {
                        viewModel.runNativeJITTest()
                    }
                }
                .padding(16)
            }
            .background(Theme.page)
            .navigationTitle("检测")
        }
    }

    private var debuggerCard: some View {
        Card {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("CS_DEBUGGED").font(.subheadline.bold())
                    Text("原始 Flags \(viewModel.codeSigning?.flagsHex ?? "—")")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Pill(text: viewModel.codeSigning?.csDebuggedDisplay ?? "NOT_TESTED",
                     color: viewModel.codeSigning?.csDebugged == true ? .green : .secondary)
            }
            .padding(.vertical, 8)
            if let decoded = viewModel.codeSigning?.decodedFlags, !decoded.isEmpty {
                Divider()
                InfoRow(label: "已知位", value: decoded.joined(separator: ", "))
            }
            if let errorCode = viewModel.codeSigning?.errorCode {
                Divider()
                InfoRow(label: "csops errno", value: "\(errorCode)")
            }
            Divider()
            InfoRow(label: "Mach 异常端口",
                    value: viewModel.machDiagnostics?.display ?? "NOT_TESTED")
            if let detail = viewModel.machDiagnostics?.detail, !detail.isEmpty {
                Text(detail)
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 8)
            }
            Divider()
            InfoRow(label: "附加握手", value: "Not Available", last: true)
            Text("CS_DEBUGGED 只证明当前或曾经被调试，不等于 Debugger 此刻仍连接；Mach 异常端口只作证据。无握手时综合证据永不显示 Confirmed。")
                .font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
        }
    }
}

// MARK: - 日志

private struct LogsView: View {
    @ObservedObject var viewModel: InspectorViewModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    SectionTitle(title: "日志", trailing: "本地保存 · 不上传")
                    Text(viewModel.logLines.isEmpty
                         ? "暂无日志"
                         : viewModel.logLines.joined(separator: "\n"))
                        .font(.caption.monospaced())
                        .foregroundStyle(Color(red: 0.73, green: 0.96, blue: 0.88))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(Color(red: 0.04, green: 0.08, blue: 0.08),
                                    in: RoundedRectangle(cornerRadius: 20))
                        .textSelection(.enabled)
                    HStack(spacing: 10) {
                        Button { viewModel.exportReport() } label: {
                            Text("导出 JSON 报告")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 15)
                                .background(Theme.teal, in: RoundedRectangle(cornerRadius: 17))
                                .foregroundStyle(.white)
                        }
                        Button {
                            UIPasteboard.general.string = viewModel.logLines.joined(separator: "\n")
                        } label: {
                            Text("复制日志")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 15)
                                .background(Theme.card, in: RoundedRectangle(cornerRadius: 17))
                        }
                    }
                    .disabled(viewModel.isRunning)
                    SectionTitle(title: "关于", trailing: nil)
                    Card {
                        NavigationLink { AboutView(snapshot: viewModel.snapshot) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("JIT Inspector").font(.subheadline.bold())
                                    Text("通用 JIT 检测工具 · MIT\nnicsrvdev/JIT-Inspector")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Pill(text: "\(viewModel.snapshot.appVersion) (\(viewModel.snapshot.buildNumber))",
                                     color: .secondary)
                                Image(systemName: "chevron.right")
                                    .font(.caption.bold()).foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 6)
                        }
                        .foregroundStyle(.primary)
                    }
                }
                .padding(16)
            }
            .background(Theme.page)
            .navigationTitle("日志")
        }
    }
}

// MARK: - 组件

private struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 22))
    }
}

private struct SectionTitle: View {
    let title: String
    let trailing: String?
    var body: some View {
        HStack {
            Text(title).font(.headline)
            Spacer()
            if let trailing {
                Text(trailing).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.top, 6)
    }
}

private struct GroupLabel: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.caption.bold())
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
    }
}

private struct InfoRow: View {
    let label: String
    let value: String
    var last = false
    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                Text(label).font(.subheadline)
                Spacer(minLength: 16)
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
                    .textSelection(.enabled)
            }
            .padding(.vertical, 11)
            if !last { Divider() }
        }
    }
}

private struct SummaryRow: View {
    let icon: String
    let title: String
    let detail: String
    let value: String
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(Theme.teal)
                .frame(width: 36, height: 36)
                .background(Theme.teal.opacity(0.14),
                            in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.bold())
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(value)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 10)
    }
}

private struct Pill: View {
    let text: String
    let color: Color
    var body: some View {
        Text(text)
            .font(.caption2.bold())
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(color.opacity(0.14), in: Capsule())
    }
}

private struct HeroChip: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.caption2.bold())
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.22), in: Capsule())
    }
}

private struct PathCard: View {
    let kicker: String
    let title: String
    let detail: String
    let result: JITPathResult
    let isNative: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(kicker).font(.caption.bold()).foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(detail)
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 34, alignment: .topLeading)
            HStack(spacing: 5) {
                ForEach(Array(stages(of: result).enumerated()), id: \.offset) { _, stage in
                    Capsule()
                        .fill(stageColor(stage.1, name: stage.0, result: result, isNative: isNative).opacity(
                            stage.1.status == .notTested ? 0.25 : 1))
                        .frame(height: 6)
                }
            }
            .padding(.vertical, 6)
            Pill(text: pillText, color: overallColor(result, isNative: isNative))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 22))
    }

    private var pillText: String {
        overallLabel(result, isNative: isNative)
    }
}

private struct PathTimeline: View {
    let result: JITPathResult
    let isNative: Bool

    var body: some View {
        Card {
            ForEach(Array(stages(of: result).enumerated()), id: \.offset) { index, stage in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: stageIcon(stage.1.status))
                        .font(.caption.bold())
                        .foregroundStyle(stageColor(stage.1, name: stage.0, result: result, isNative: isNative))
                        .frame(width: 28, height: 28)
                        .background(stageColor(stage.1, name: stage.0, result: result, isNative: isNative).opacity(0.14), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(stage.0).font(.subheadline.bold())
                        if let detail = stage.1.detail {
                            Text(detail).font(.caption).foregroundStyle(.secondary)
                        }
                        if let errorCode = stage.1.errorCode {
                            Text("\(stage.1.errorDomain ?? "error") = \(errorCode)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Pill(text: stageLabel(stage.1, name: stage.0, result: result, isNative: isNative),
                         color: stageColor(stage.1, name: stage.0, result: result, isNative: isNative))
                }
                .padding(.vertical, 9)
                if index < stages(of: result).count - 1 { Divider() }
            }
            Divider()
            InfoRow(label: "期望返回值", value: "\(result.expectedReturnValue)")
            InfoRow(label: "实际返回值",
                    value: result.actualReturnValue.map(String.init) ?? "—",
                    last: result.failureStage == nil)
            if let failureStage = result.failureStage {
                InfoRow(label: "失败阶段", value: failureStage, last: true)
            }
        }
    }

    private func stageIcon(_ status: JITTestStatus) -> String {
        switch status {
        case .pass: return "checkmark"
        case .fail: return "xmark"
        case .unknown, .notSupported: return "questionmark"
        case .notTested: return "minus"
        }
    }
}

private struct RunButton: View {
    let title: String
    let running: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(running ? "运行中…" : title)
                .font(.subheadline.bold())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(Theme.teal.opacity(0.14),
                            in: RoundedRectangle(cornerRadius: 15))
                .foregroundStyle(Theme.teal)
        }
        .disabled(running)
    }
}

// MARK: - 状态归纳

private func stages(of result: JITPathResult) -> [(String, JITStageResult)] {
    [
        ("内存分配", result.memoryAllocation),
        ("内存写入", result.memoryWrite),
        ("保护转换", result.protectionTransition),
        ("指令缓存同步", result.instructionCacheSync),
        ("动态执行", result.dynamicExecution)
    ]
}

private func overallStatus(_ result: JITPathResult) -> JITTestStatus {
    if result.dynamicExecution.status == .pass { return .pass }
    if stages(of: result).contains(where: { $0.1.status == .fail }) { return .fail }
    return result.dynamicExecution.status
}

private func statusColor(_ status: JITTestStatus) -> Color {
    switch status {
    case .pass: return .green
    case .fail: return .red
    case .unknown, .notSupported: return .orange
    case .notTested: return .secondary
    }
}

// 路径 A 在 TXM 设备上执行位被剥是预期结果，显示「未通过·符合预期」并用橙色，
// 不与真异常的红色混淆；路径 B 通过显示「符合预期」。JSON 报告仍保留 PASS/FAIL 原值。
private func isExpectedNativeFailure(_ result: JITPathResult, isNative: Bool) -> Bool {
    isNative
        && result.failureStage == "protection_transition"
        && result.protectionTransition.status == .fail
        && (result.protectionTransition.detail?.contains("execute stripped") ?? false)
}

private func overallShortLabel(_ result: JITPathResult, isNative: Bool) -> String {
    if isExpectedNativeFailure(result, isNative: isNative) { return "未通过" }
    switch overallStatus(result) {
    case .pass: return isNative ? "通过" : "符合预期"
    case .fail: return "未通过"
    case .unknown: return "未知"
    case .notSupported: return "不支持"
    case .notTested: return "未测试"
    }
}

private func overallLabel(_ result: JITPathResult, isNative: Bool) -> String {
    if isExpectedNativeFailure(result, isNative: isNative) { return "未通过·符合预期" }
    let status = overallStatus(result)
    if status == .pass, let actual = result.actualReturnValue {
        return "\(overallShortLabel(result, isNative: isNative)) · \(actual)"
    }
    return overallShortLabel(result, isNative: isNative)
}

private func overallColor(_ result: JITPathResult, isNative: Bool) -> Color {
    if isExpectedNativeFailure(result, isNative: isNative) { return .orange }
    return statusColor(overallStatus(result))
}

private func isExpectedStage(_ stage: JITStageResult, name: String,
                             result: JITPathResult, isNative: Bool) -> Bool {
    name == "保护转换" && isExpectedNativeFailure(result, isNative: isNative)
}

private func stageLabel(_ stage: JITStageResult, name: String,
                        result: JITPathResult, isNative: Bool) -> String {
    if isExpectedStage(stage, name: name, result: result, isNative: isNative) {
        return "未通过·符合预期"
    }
    switch stage.status {
    case .pass: return "通过"
    case .fail: return "未通过"
    case .unknown: return "未知"
    case .notSupported: return "不支持"
    case .notTested: return "未测试"
    }
}

private func stageColor(_ stage: JITStageResult, name: String,
                        result: JITPathResult, isNative: Bool) -> Color {
    if isExpectedStage(stage, name: name, result: result, isNative: isNative) {
        return .orange
    }
    return statusColor(stage.status)
}
