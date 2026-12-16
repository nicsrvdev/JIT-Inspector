# JIT Inspector — JIT 检测

独立、轻量、离线的 iOS 应用，用于检测当前应用自身是否具有调试附加证据，以及是否真正能够执行动态生成的机器代码。

## 项目定位

- **应用名：** JIT 检测
- **目标系统：** iOS 17.5+
- **技术栈：** SwiftUI + 少量 C/Darwin API
- **目标设备：** ARM64 真机优先
- **构建：** GitHub Actions (macOS runner) 生成 IPA
- **仓库：** 公开

## 核心功能

1. **Debugger Attach Evidence**：检查当前进程的代码签名 `CS_DEBUGGED` 标志，收集 Mach 诊断信息作为附加证据的补充。
2. **JIT Execution**：验证当前进程是否真的能够执行运行时生成的 ARM64 机器码（分阶段：内存分配 → 写入 → 保护转换 → 指令缓存同步 → 动态执行 → 返回值验证）。

两项检测独立报告，互不替代。

## 结果状态

`PASS`、`FAIL`、`UNKNOWN`、`NOT_SUPPORTED`、`NOT_TESTED`

## 构建说明

### 本地构建

1. 用 Xcode 15.0+ 打开 `JITInspector.xcodeproj`
2. 选择真机目标（iOS 17.5+）
3. 签名方式：Automatic
4. Product → Archive 生成归档，然后导出 IPA

### GitHub Actions 构建

推送代码到 `main` 或 `master` 分支，或手动触发 `workflow_dispatch`，即可在 macOS runner 上自动构建 IPA。

构建完成的 IPA 可从 GitHub Actions 的 **Artifacts** 页面下载（名为 `JITInspector-ipa`，保留 30 天）。

## 项目结构

```
JITInspector/
├── App/
│   ├── InspectorApp.swift        # SwiftUI 入口
│   ├── ContentView.swift         # 主界面
│   └── InspectorViewModel.swift  # 视图模型（编排检测逻辑）
├── Core/
│   ├── ProcessInfoProvider.swift # 进程信息（PID、Bundle ID 等）
│   ├── CodeSigningInspector.swift # csops() 检查 CS_DEBUGGED
│   └── DebuggerInspector.swift   # Mach 辅助诊断
├── JIT/
│   ├── JITTestProtocol.swift     # JIT 测试协议
│   ├── NativeJITAdapter.swift    # 独立 JIT 执行测试
│   └── LiveStoreJITAdapter.swift # LiveStore 兼容适配器（未集成）
├── Diagnostics/
│   └── DiagnosticLogger.swift    # 诊断日志 + JSON 报告
├── Tests/
│   └── JITInspectorTests.swift   # 单元测试
├── JITInspector/
│   └── Info.plist                # 应用配置
├── JITInspector.xcodeproj/       # Xcode 项目
├── .github/workflows/build-ipa.yml # GitHub Actions CI
└── README.md
```

## 重要限制（遵循开发指南）

- 不预设 macOS 的 `MAP_JIT` 在 iOS 侧载环境可用
- 不假设 `pthread_jit_write_protect_np()` 是 iOS 通用接口
- 不假设普通侧载应用可自行添加 entitlement 获得 JIT 权限
- `CS_DEBUGGED` 不等于 debugger 实时连接
- 内存分配成功不等于 JIT 成功
- 不能将模拟器结果冒充真机结果
- LiveStore 适配器当前未集成，返回 `NOT_TESTED`，等待项目维护者提供集成接口

## 许可证

MIT License
