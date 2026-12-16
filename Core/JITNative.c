#include "JITNative.h"

#include <errno.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <mach/mach.h>
#include <libkern/OSCacheControl.h>

// csops 未在 iOS 公开 SDK 头文件声明，按 XNU bsd/sys/codesign.h 声明。
extern int csops(pid_t pid, unsigned int ops, void *useraddr, size_t usersize);

#define JI_CS_OPS_STATUS 0 /* return status */

int ji_csops_status(uint32_t *flagsOut) {
    if (flagsOut == NULL) {
        return EINVAL;
    }
    uint32_t flags = 0;
    if (csops(getpid(), JI_CS_OPS_STATUS, &flags, sizeof(flags)) != 0) {
        return errno;
    }
    *flagsOut = flags;
    return 0;
}

#if defined(__arm64__)
// 通用调试附加 JIT 协议（brk #0xf00d prepare-region）：
//   x16 = 命令号，1 = prepare region；x0 = addr（可 NULL），x1 = len；
//   附加端逐页写后把 RX 地址写回 x0。绝不发送命令 0 (detach)。
__attribute__((noinline, optnone, naked))
void *ji_prepare_region(void *addr, size_t len) {
    __asm__ volatile(
        "mov x16, #1\n"
        "brk #0xf00d\n"
        "ret\n");
}
#else
void *ji_prepare_region(void *addr, size_t len) {
    (void)addr;
    (void)len;
    return NULL;
}
#endif

void ji_icache_invalidate(void *addr, size_t len) {
    sys_icache_invalidate(addr, len);
}

int ji_region_protection(void *addr, int *protectionOut, int *maxProtectionOut) {
    vm_address_t address = (vm_address_t)addr;
    vm_size_t size = 0;
    vm_region_basic_info_data_64_t info;
    mach_msg_type_number_t count = VM_REGION_BASIC_INFO_COUNT_64;
    mach_port_t objectName = MACH_PORT_NULL;
    kern_return_t kr = vm_region_64(mach_task_self(), &address, &size,
                                    VM_REGION_BASIC_INFO_64,
                                    (vm_region_info_t)&info, &count, &objectName);
    if (objectName != MACH_PORT_NULL) {
        mach_port_deallocate(mach_task_self(), objectName);
    }
    if (kr != KERN_SUCCESS) {
        return (int)kr;
    }
    if (protectionOut != NULL) {
        *protectionOut = (int)info.protection;
    }
    if (maxProtectionOut != NULL) {
        *maxProtectionOut = (int)info.max_protection;
    }
    return 0;
}

int ji_remap_writable(void *rx, size_t len, void **rwOut) {
    if (rx == NULL || rwOut == NULL) {
        return KERN_INVALID_ARGUMENT;
    }
    vm_address_t rw = 0;
    vm_prot_t curProt = VM_PROT_NONE;
    vm_prot_t maxProt = VM_PROT_NONE;
    kern_return_t kr = vm_remap(mach_task_self(), &rw, (vm_size_t)len, 0,
                                VM_FLAGS_ANYWHERE, mach_task_self(),
                                (vm_address_t)rx, FALSE, &curProt, &maxProt,
                                VM_INHERIT_NONE);
    if (kr != KERN_SUCCESS) {
        return (int)kr;
    }
    kr = vm_protect(mach_task_self(), rw, (vm_size_t)len, FALSE,
                    VM_PROT_READ | VM_PROT_WRITE);
    if (kr != KERN_SUCCESS) {
        vm_deallocate(mach_task_self(), rw, (vm_size_t)len);
        return (int)kr;
    }
    *rwOut = (void *)rw;
    return 0;
}

void ji_deallocate(void *addr, size_t len) {
    if (addr != NULL) {
        vm_deallocate(mach_task_self(), (vm_address_t)addr, (vm_size_t)len);
    }
}

int ji_mach_exception_ports(int *countOut, int *validCountOut, char *buf, size_t bufLen) {
    if (buf != NULL && bufLen > 0) {
        buf[0] = '\0';
    }
    exception_mask_t masks[EXC_TYPES_COUNT];
    mach_port_t ports[EXC_TYPES_COUNT];
    exception_behavior_t behaviors[EXC_TYPES_COUNT];
    thread_state_flavor_t flavors[EXC_TYPES_COUNT];
    mach_msg_type_number_t count = EXC_TYPES_COUNT;

    kern_return_t kr = task_get_exception_ports(mach_task_self(), EXC_MASK_ALL,
                                                masks, &count, ports,
                                                behaviors, flavors);
    if (kr != KERN_SUCCESS) {
        return (int)kr;
    }

    int valid = 0;
    size_t used = 0;
    for (mach_msg_type_number_t i = 0; i < count; i++) {
        int isValid = (ports[i] != MACH_PORT_NULL && ports[i] != MACH_PORT_DEAD);
        if (isValid) {
            valid++;
        }
        if (buf != NULL && bufLen > used + 1) {
            int written = snprintf(buf + used, bufLen - used,
                                   "%smask=0x%x behavior=%d flavor=%d port=%s",
                                   i == 0 ? "" : "; ",
                                   (unsigned)masks[i], (int)behaviors[i],
                                   (int)flavors[i], isValid ? "valid" : "null");
            if (written > 0) {
                used += (size_t)written < bufLen - used ? (size_t)written : bufLen - used - 1;
            }
        }
        if (ports[i] != MACH_PORT_NULL) {
            mach_port_deallocate(mach_task_self(), ports[i]);
        }
    }
    if (countOut != NULL) {
        *countOut = (int)count;
    }
    if (validCountOut != NULL) {
        *validCountOut = valid;
    }
    return 0;
}
