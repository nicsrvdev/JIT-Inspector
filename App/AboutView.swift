import SwiftUI

struct AboutView: View {
    let snapshot: ProcessSnapshot

    var body: some View {
        List {
            Section {
                VStack(spacing: 8) {
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 44))
                        .foregroundStyle(Color(red: 0.04, green: 0.58, blue: 0.52))
                    Text("JIT 检测")
                        .font(.title2.bold())
                    Text("版本 \(snapshot.appVersion) (\(snapshot.buildNumber))")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            Section("定位") {
                Text("独立、轻量、离线的通用 JIT 检测工具：分别报告当前应用自身的 debugger 附加证据与动态代码实际执行能力，两项互不替代。")
            }
            Section("检测原理") {
                Text("附加证据：csops 查询 CS_DEBUGGED 标志并辅以 Mach 异常端口诊断；该标志只证明当前或曾经被调试，不等于 debugger 此刻仍连接。")
                Text("路径 A 独立测试：mmap RW 写机器码后 mprotect RX，执行前核实 EXECUTE 真在，TXM 设备上执行位被剥时报 FAIL 且不崩溃。")
                Text("路径 B 调试附加测试：先用支持 JIT 的调试附加工具对本应用启用 JIT，再经通用 brk #0xf00d prepare-region 协议（x16=1）请附加端逐页写出 RX 区，本地可写别名写入机器码，同步指令缓存后真调用验返回值 42。未附加时绝不发 brk。")
            }
            Section("项目") {
                Link("GitHub 仓库", destination: URL(string: "https://github.com/nicsrvdev/JIT-Inspector")!)
                HStack {
                    Text("作者")
                    Spacer()
                    Text("nicsrvdev").foregroundStyle(.secondary)
                }
                HStack {
                    Text("许可证")
                    Spacer()
                    Text("MIT").foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("关于")
        .navigationBarTitleDisplayMode(.inline)
    }
}
