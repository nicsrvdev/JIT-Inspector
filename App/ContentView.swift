import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = InspectorViewModel()

    var body: some View {
        NavigationStack {
            List {
                deviceSection
                processSection
                debuggerSection
                pathSection(title: "路径 A：独立 JIT 测试",
                            footer: "mmap RW → mprotect RX，执行前核实 EXECUTE 真在。TXM 设备预期 FAIL（执行位被剥），不会崩溃。",
                            result: viewModel.nativeJIT)
                pathSection(title: "路径 B：调试附加 JIT 测试",
                            footer: "先用支持 JIT 的调试附加工具对本应用启用 JIT，再打开本应用运行此测试。未附加时不发 brk，报 NOT_TESTED。",
                            result: viewModel.debuggerJIT)
                actionsSection
                Section {
                    NavigationLink("关于") { AboutView(snapshot: viewModel.snapshot) }
                }
                logsSection
            }
            .navigationTitle("JIT 检测")
            .sheet(isPresented: $viewModel.showingShareSheet) {
                if let url = viewModel.reportFileURL {
                    ShareSheet(items: [url])
                }
            }
        }
    }

    // MARK: - 当前设备（冷启动自动获取）

    private var deviceSection: some View {
        let device = viewModel.deviceInfo
        return Section {
            row("设备名称", device.deviceName)
            row("设备型号", device.localizedModel)
            row("硬件标识", device.machineIdentifier)
            row("系统", "\(device.systemName) \(device.systemVersion)")
            row("系统构建号", device.systemBuild)
            row("Darwin 版本", device.darwinVersion)
            row("Vendor ID", device.vendorIdentifier)
            row("设备类型", device.userInterfaceIdiom)
            row("运行环境", device.isSimulator ? "模拟器" : "真机")
            row("屏幕尺寸", device.screenSizePoints)
            row("屏幕像素", device.screenSizePixels)
            row("屏幕缩放", "\(device.screenScale)（原生 \(device.nativeScale)）")
            row("最高刷新率", device.maximumFramesPerSecond > 0
                ? "\(device.maximumFramesPerSecond) Hz" : "Unknown")
            row("物理内存", device.physicalMemory)
            row("处理器核心", "\(device.activeProcessorCount) / \(device.processorCount)")
            row("总存储", device.totalStorage)
            row("可用存储", device.availableStorage)
            row("电池", "\(device.batteryLevel) · \(device.batteryState)")
            row("低电量模式", device.lowPowerMode ? "开启" : "关闭")
            row("热状态", device.thermalState)
            row("语言", device.preferredLanguage)
            row("地区", device.localeIdentifier)
            row("时区", device.timeZone)
            row("获取时间", device.collectedAt)
        } header: {
            Text("当前设备")
        } footer: {
            Text("冷启动自动获取，只读公开 API，不取序列号、UDID 等私有标识。设备名称为系统返回的名称。")
        }
    }

    // MARK: - 当前进程

    private var processSection: some View {
        Section("当前进程") {
            row("PID", "\(viewModel.snapshot.pid)")
            row("Bundle ID", viewModel.snapshot.bundleID)
            row("iOS 版本", viewModel.snapshot.iosVersion)
            row("CPU 架构", viewModel.snapshot.architecture)
            row("应用版本", "\(viewModel.snapshot.appVersion) (\(viewModel.snapshot.buildNumber))")
            row("检测时间", viewModel.snapshot.timestamp)
        }
    }

    // MARK: - Debugger 证据

    private var debuggerSection: some View {
        Section {
            HStack {
                Text("CS_DEBUGGED 标志")
                Spacer()
                Text(viewModel.codeSigning?.csDebuggedDisplay ?? "NOT_TESTED")
                    .foregroundStyle(.secondary)
            }
            row("原始 Flags", viewModel.codeSigning?.flagsHex ?? "—")
            if let decoded = viewModel.codeSigning?.decodedFlags, !decoded.isEmpty {
                row("已知位", decoded.joined(separator: ", "))
            }
            if let errorCode = viewModel.codeSigning?.errorCode {
                row("csops errno", "\(errorCode)")
            }
            row("Mach 异常端口", viewModel.machDiagnostics?.display ?? "NOT_TESTED")
            if let detail = viewModel.machDiagnostics?.detail, !detail.isEmpty {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            row("附加握手", "Not Available")
            HStack {
                Text("综合附加证据").fontWeight(.semibold)
                Spacer()
                Text(viewModel.combinedEvidence)
                    .foregroundStyle(viewModel.combinedEvidence == "Evidence Found" ? .green : .secondary)
            }
        } header: {
            Text("Debugger 附加证据")
        } footer: {
            Text("CS_DEBUGGED 只证明当前或曾经被调试，不等于 debugger 此刻仍连接；Mach 异常端口只作证据。无握手时综合证据永不显示 Confirmed。")
        }
    }

    // MARK: - JIT 路径

    private func pathSection(title: String, footer: String, result: JITPathResult) -> some View {
        Section {
            stageRow("内存分配", result.memoryAllocation)
            stageRow("内存写入", result.memoryWrite)
            stageRow("保护转换", result.protectionTransition)
            stageRow("指令缓存同步", result.instructionCacheSync)
            stageRow("动态执行", result.dynamicExecution)
            row("期望返回值", "\(result.expectedReturnValue)")
            row("实际返回值", result.actualReturnValue.map(String.init) ?? "—")
            if let failureStage = result.failureStage {
                row("失败阶段", failureStage)
            }
        } header: {
            Text(title)
        } footer: {
            Text(footer)
        }
    }

    private func stageRow(_ label: String, _ stage: JITStageResult) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(label)
                Spacer()
                Text(stage.status.rawValue)
                    .font(.caption.bold())
                    .foregroundStyle(statusColor(stage.status))
            }
            if let detail = stage.detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let errorCode = stage.errorCode {
                Text("\(stage.errorDomain ?? "error") = \(errorCode)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func statusColor(_ status: JITTestStatus) -> Color {
        switch status {
        case .pass: return .green
        case .fail: return .red
        case .unknown, .notSupported: return .orange
        case .notTested: return .secondary
        }
    }

    // MARK: - 操作与日志

    private var actionsSection: some View {
        Section("操作") {
            Button("刷新设备信息") { viewModel.refreshDeviceInfo() }
            Button("完整诊断") { viewModel.runFullDiagnostic() }
            Button("Debugger 诊断") { viewModel.runDebuggerDiagnostics() }
            Button("独立 JIT 测试（路径 A）") { viewModel.runNativeJITTest() }
            Button("调试附加 JIT 测试（路径 B）") { viewModel.runDebuggerJITTest() }
            Button("导出 JSON 报告") { viewModel.exportReport() }
            if viewModel.isRunning {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("运行中…").foregroundStyle(.secondary)
                }
            }
        }
        .disabled(viewModel.isRunning)
    }

    private var logsSection: some View {
        Section("日志") {
            if viewModel.logLines.isEmpty {
                Text("暂无日志").foregroundStyle(.secondary)
            } else {
                ForEach(Array(viewModel.logLines.enumerated()), id: \.offset) { _, line in
                    Text(line).font(.caption.monospaced())
                }
            }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
    }
}
