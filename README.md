# JIT Inspector — JIT 检测

独立、轻量、离线的 iOS 应用，分别检测当前应用自身是否具有 debugger 附加证据，以及是否真正能够执行动态生成的机器代码。两项独立报告，互不替代。

- **应用名：** JIT 检测
- **Bundle ID：** `com.jitinspector.app`
- **目标系统：** iOS 17.5+，ARM64 真机
- **技术栈：** SwiftUI + 少量 C/Darwin API，无第三方依赖、无网络

## 检测内容

0. **当前设备信息**：冷启动自动获取并显示在首屏，无需点按。含设备名称（系统返回）、型号、硬件标识（如 `iPhone18,2`）、系统版本与构建号、Darwin 版本、Vendor ID、屏幕尺寸/像素/缩放/最高刷新率、物理内存、处理器核心、总/可用存储、电池与低电量模式、热状态、语言/地区/时区。只用公开 API，不取序列号、UDID 等私有标识；操作区可手动刷新，导出 JSON 报告时同步刷新并写入 `device` 字段。
1. **Debugger 附加证据**：`csops(getpid(), CS_OPS_STATUS)` 查 `CS_DEBUGGED`（0x10000000），显示原始 flags 与已知位解码；Mach 异常端口诊断只作补充证据。`CS_DEBUGGED` 只证明当前或曾经被调试，不等于 debugger 此刻仍连接；无附加握手时综合证据永不显示 Confirmed。
2. **路径 A 独立 JIT**：mmap RW → 写 ARM64 测试代码（`mov x0, #42; ret`）→ mprotect RX → `vm_region_64` 核实当前保护真含 EXECUTE → 同步指令缓存 → 调用验返回值 42。TXM 设备上执行位会被剥掉，此时报 FAIL 且不跳转，不会崩溃。内存分配成功不等于 JIT 成功。
3. **路径 B 调试附加 JIT**：经通用 `brk #0xf00d` prepare-region 协议（x16=1）请支持 JIT 的调试附加端逐页写出 RX 区，本地 `vm_remap` 可写别名写入机器码，同步缓存后调用验 42。未附加（`CS_DEBUGGED` 未置位）时绝不发 brk，报 `NOT_TESTED`。

结果状态只用 `PASS`、`FAIL`、`UNKNOWN`、`NOT_SUPPORTED`、`NOT_TESTED`；每阶段保留详情与错误码；可导出 snake_case JSON 报告（两条路径分别记录）。

界面为四 Tab：概览（结论大卡、设备摘要、路径 A/B 双卡、进程）、设备（分组完整设备信息）、检测（Debugger 证据与两条路径阶段时间线）、日志（深色日志块、导出/复制、关于）。

## 用法（真机）

1. 用任意侧载工具安装本 IPA。
2. 未启用 JIT 时打开应用跑「完整诊断」：预期 `CS_DEBUGGED` Not Set、路径 A 在 TXM 设备 FAIL（execute stripped）不崩溃、路径 B `NOT_TESTED`。
3. 先用支持 JIT 的调试附加工具对本应用启用 JIT，再打开应用跑路径 B：预期 `CS_DEBUGGED` Set、prepare 返回 RX 区、动态代码返回 42（PASS）。
4. 需要留档时点「导出 JSON 报告」。

## 构建

推送到 `main` 或手动触发 GitHub Actions（macos-15）：未签名构建 iphoneos app，手工打包 `Payload/*.app` 为 IPA 上传 artifact（`JITInspector-ipa`），构建号为 Actions run number。IPA 未签名，需经侧载工具签名安装。

本地构建：Xcode 15+ 打开 `JITInspector.xcodeproj`，选择真机目标运行。

## 项目结构

```
App/          SwiftUI 入口、主界面、视图模型
Core/         设备信息、进程信息、csops 检测、Mach 诊断、C 桥（JITNative）
JIT/          状态模型、路径 A 独立测试、路径 B 调试附加测试
Diagnostics/  日志与 JSON 报告
Tests/        单元测试
JITInspector/ Info.plist
```

## 限制

- 只检测自身进程，不发起附加、不修改其他进程或系统设置。
- 不预设 macOS `MAP_JIT` / `pthread_jit_write_protect_np()` 在 iOS 侧载环境可用；普通侧载应用无 dynamic-codesigning entitlement。
- 模拟器结果（`NOT_SUPPORTED`）不能替代真机验收。

## 作者与许可证

作者 nicsrvdev，MIT 许可证（见 LICENSE）。仓库：https://github.com/nicsrvdev/JIT-Inspector
