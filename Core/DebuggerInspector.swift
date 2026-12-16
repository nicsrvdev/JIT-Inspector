import Foundation

/// Mach 诊断结果
struct MachDiagnosticsResult {
    let taskPortValid: Bool
    let exceptionPortsReadable: Bool
    let display: String
}

/// Mach 辅助诊断：收集当前 task 的 Mach 相关信息，仅作为附加证据的补充，
/// 不能单独决定 debugger 是否实时附加。
final class DebuggerInspector {
    static func inspect() -> MachDiagnosticsResult {
        var result = MachDiagnosticsResult(
            taskPortValid: false,
            exceptionPortsReadable: false,
            display: "Unknown"
        )

        // mach_task_self() 是否有效
        let task = mach_task_self()
        result.taskPortValid = (task != MACH_PORT_NULL)

        // task_get_exception_ports 是否可读
        var exceptionPortMask: exception_type_t = 0
        var ports: exception_port_t_array_t?
        var count: mach_msg_type_number_t = 0
        let kr = task_get_exception_ports(
            task,
            EXCEPT_MASK_ALL,
            &exceptionPortMask,
            ports,
            &count
        )

        result.exceptionPortsReadable = (kr == KERN_SUCCESS)

        switch (result.taskPortValid, result.exceptionPortsReadable) {
        case (true, true):
            result.display = "Available"
        case (true, false):
            result.display = "Task valid, ports unreadable"
        case (false, _):
            result.display = "Unknown"
        }

        return result
    }
}

// MARK: - C 函数声明 (Darwin/Mach)

private func mach_task_self() -> mach_port_name_t {
    #if canImport(Darwin)
    return Darwin.mach_task_self()
    #else
    return 0
    #endif
}

private func task_get_exception_ports(
    _ target_task: task_t,
    _ exception_mask: exception_type_t,
    _ masks: UnsafeMutablePointer<exception_type_t>,
    _ old_ports: UnsafeMutablePointer<exception_port_t>?,
    _ oldCnt: UnsafeMutablePointer<mach_msg_type_number_t>
) -> kern_return_t {
    #if canImport(Darwin)
    return Darwin.task_get_exception_ports(target_task, exception_mask, masks, old_ports, oldCnt)
    #else
    return Int32(KERN_FAILURE)
    #endif
}

// MARK: - Mach 类型与常量

#if canImport(Darwin)
import Darwin
#else
typealias mach_port_name_t = UInt32
typealias task_t = UInt32
typealias exception_type_t = UInt32
typealias exception_port_t = UInt32
typealias mach_msg_type_number_t = UInt32
typealias kern_return_t = Int32

let MACH_PORT_NULL: mach_port_name_t = 0
let EXCEPT_MASK_ALL: exception_type_t = 0xFFFFFFFF
let KERN_SUCCESS: kern_return_t = 0
let KERN_FAILURE: kern_return_t = 1

typealias exception_port_t_array_t = UnsafeMutablePointer<exception_port_t>?
#endif
