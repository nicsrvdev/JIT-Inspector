import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = InspectorViewModel()

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    // 顶部：当前进程信息
                    processInfoSection

                    Divider()

                    // Debugger 状态
                    debuggerStateSection

                    Divider()

                    // JIT 执行状态
                    jitExecutionSection

                    Divider()

                    // 操作按钮
                    actionsSection

                    Divider()

                    // 日志预览
                    logsSection
                }
                .padding()
            }
            .navigationTitle("JIT 检测")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("导出 JSON") {
                        viewModel.exportReport()
                    }
                }
            }
            .alert("诊断报告", isPresented: $viewModel.showingReport) {
                Button("确定", role: .cancel) {}
            } message: {
                Text(viewModel.reportJSON ?? "")
            }
            .sheet(isPresented: $viewModel.showingShareSheet) {
                ShareSheet(items: [viewModel.reportFileURL as Any])
            }
        }
    }

    // MARK: - 当前进程信息
    private var processInfoSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("当前进程")
                .font(.headline)
                .foregroundColor(.secondary)

            InfoRow(label: "PID", value: "\(viewModel.processInfo.pid)")
            InfoRow(label: "Bundle ID", value: viewModel.processInfo.bundleID)
            InfoRow(label: "iOS 版本", value: viewModel.processInfo.iosVersion)
            InfoRow(label: "CPU 架构", value: viewModel.processInfo.architecture)
            InfoRow(label: "检测时间", value: viewModel.processInfo.timestamp)
        }
        .padding()
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .cornerRadius(10)
    }

    // MARK: - Debugger 状态
    private var debuggerStateSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Debugger 状态")
                .font(.headline)
                .foregroundColor(.secondary)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("CS_DEBUGGED 标志")
                    Spacer()
                    StatusBadge(text: viewModel.codeSigning.csDebuggedDisplay)
                }

                HStack {
                    Text("原始 Flags")
                    Spacer()
                    Text(String(format: "0x%08X", viewModel.codeSigning.rawFlags))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                HStack {
                    Text("系统错误码")
                    Spacer()
                    Text(viewModel.codeSigning.errorCodeDisplay)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Divider()

                HStack {
                    Text("Mach 异常端口")
                    Spacer()
                    StatusBadge(text: viewModel.machDiagnostics.display)
                }

                HStack {
                    Text("附加握手")
                    Spacer()
                    StatusBadge(text: viewModel.attachmentHandshake.display)
                }

                Divider()

                HStack {
                    Text("综合附加证据")
                    Spacer()
                    StatusBadge(text: viewModel.combinedAttachmentEvidence.display)
                }
            }

            Text("说明：没有可靠实时证据时，不显示“Debugger Connected”。CS_DEBUGGED 仅表示代码签名调试标志，不能单独证明 debugger 仍连接。")
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.top, 4)
        }
        .padding()
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .cornerRadius(10)
    }

    // MARK: - JIT 执行状态
    private var jitExecutionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("JIT 执行状态")
                .font(.headline)
                .foregroundColor(.secondary)

            VStack(alignment: .leading, spacing: 6) {
                JITRow(label: "内存分配", status: viewModel.jit.memoryAllocation)
                JITRow(label: "内存写入", status: viewModel.jit.memoryWrite)
                JITRow(label: "保护转换", status: viewModel.jit.protectionTransition)
                JITRow(label: "指令缓存同步", status: viewModel.jit.instructionCacheSync)
                JITRow(label: "动态执行", status: viewModel.jit.dynamicExecution)
                JITRow(label: "预期返回值", status: viewModel.jit.expectedReturnValue)
                JITRow(label: "实际返回值", status: viewModel.jit.actualReturnValue)

                if let errorDomain = viewModel.jit.systemErrorDomain, !errorDomain.isEmpty {
                    HStack {
                        Text("错误域")
                        Spacer()
                        Text(errorDomain)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                if let errorCode = viewModel.jit.systemErrorCode {
                    HStack {
                        Text("错误码")
                        Spacer()
                        Text("\(errorCode)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                if let failureStage = viewModel.jit.failureStage, !failureStage.isEmpty {
                    HStack {
                        Text("失败阶段")
                        Spacer()
                        Text(failureStage)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }

            Text("说明：只有动态代码实际执行且返回值正确，JIT 执行才 PASS。内存分配成功不等于 JIT 成功。")
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.top, 4)
        }
        .padding()
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .cornerRadius(10)
    }

    // MARK: - 操作按钮
    private var actionsSection: some View {
        VStack(spacing: 10) {
            Text("操作")
                .font(.headline)
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: { viewModel.runFullDiagnostic() }) {
                Label("运行完整诊断", systemImage: "stethoscope")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(viewModel.isRunning)

            Button(action: { viewModel.runDebuggerDiagnostics() }) {
                Label("运行 Debugger 诊断", systemImage: "ladybug")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(viewModel.isRunning)

            Button(action: { viewModel.runNativeJITTest() }) {
                Label("运行独立 JIT 测试", systemImage: "cpu")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(viewModel.isRunning)

            Button(action: { viewModel.runLiveStoreCompatibleTest() }) {
                Label("运行 LiveStore 兼容测试", systemImage: "link")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(viewModel.isRunning)

            if viewModel.isRunning {
                ProgressView("检测中…")
            }
        }
        .padding()
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .cornerRadius(10)
    }

    // MARK: - 日志预览
    private var logsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("诊断日志")
                    .font(.headline)
                    .foregroundColor(.secondary)
                Spacer()
                Button("查看全部") {
                    viewModel.showLogs = true
                }
                .font(.caption)
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(viewModel.recentLogs, id: \.self) { log in
                        Text(log)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .frame(maxHeight: 120)
        }
        .padding()
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .cornerRadius(10)
    }
}

// MARK: - 辅助视图

struct InfoRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.system(.body, design: .monospaced))
        }
    }
}

struct StatusBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .fontWeight(.medium)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(badgeColor.opacity(0.15))
            .foregroundColor(badgeColor)
            .cornerRadius(6)
    }

    private var badgeColor: Color {
        switch text.lowercased() {
        case s where s.contains("pass") || s.contains("confirmed") || s.contains("not set"):
            return .green
        case s where s.contains("fail") || s.contains("not supported"):
            return .red
        case s where s.contains("unknown") || s.contains("not tested"):
            return .orange
        default:
            return .blue
        }
    }
}

struct JITRow: View {
    let label: String
    let status: String

    var body: some View {
        HStack {
            Text(label)
            Spacer()
            StatusBadge(text: status)
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
