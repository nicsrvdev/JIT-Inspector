#ifndef JITNative_h
#define JITNative_h

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/// csops(getpid(), CS_OPS_STATUS=0) 查询代码签名 flags。
/// 成功返回 0 并写入 *flagsOut；失败返回 errno。
int ji_csops_status(uint32_t *flagsOut);

/// LiveStore 驻留脚本客户端：brk #0xf00d, x16=1 (prepare region)。
/// addr 可为 NULL（由附加端分配 RX 区），len 为字节数，返回 RX 地址。
/// 前置条件：进程必须已被 debugger 附加（CS_DEBUGGED 置位），
/// 否则 brk 无人处理会以 SIGTRAP 杀死进程。调用方必须先核实。
/// 非 arm64 返回 NULL。
void *ji_prepare_region(void *addr, size_t len);

/// sys_icache_invalidate 指令缓存同步。
void ji_icache_invalidate(void *addr, size_t len);

/// vm_region_64 查询 addr 所在区域的当前/最大保护位。
/// 成功返回 0 (KERN_SUCCESS)，失败返回 kern_return_t。
int ji_region_protection(void *addr, int *protectionOut, int *maxProtectionOut);

/// 为 RX 区创建同物理页的可写别名 (vm_remap + vm_protect RW)。
/// 成功返回 0 并写入 *rwOut；失败返回 kern_return_t。
int ji_remap_writable(void *rx, size_t len, void **rwOut);

/// vm_deallocate 释放区域（别名或 prepare 返回的 RX 区）。
void ji_deallocate(void *addr, size_t len);

/// Mach 异常端口诊断：task_get_exception_ports(EXC_MASK_ALL)。
/// 返回 kern_return_t；成功时写入端口条数、有效端口数，
/// 并把每条 mask/behavior/flavor/port 有效性写进 buf（分号分隔）。
/// 只作证据，不证明端口属于 debugserver。
int ji_mach_exception_ports(int *countOut, int *validCountOut, char *buf, size_t bufLen);

#ifdef __cplusplus
}
#endif

#endif /* JITNative_h */
