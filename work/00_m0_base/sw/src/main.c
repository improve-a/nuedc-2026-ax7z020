#include "xparameters.h"
#include "xil_io.h"
#include "xil_printf.h"

#if defined(XPAR_M0_CTRL_REGS_0_S00_AXI_BASEADDR)
#define M0_BASEADDR XPAR_M0_CTRL_REGS_0_S00_AXI_BASEADDR
#elif defined(XPAR_M0_CTRL_REGS_0_S_AXI_BASEADDR)
#define M0_BASEADDR XPAR_M0_CTRL_REGS_0_S_AXI_BASEADDR
#elif defined(XPAR_M0_CTRL_REGS_0_BASEADDR)
#define M0_BASEADDR XPAR_M0_CTRL_REGS_0_BASEADDR
#else
#error "M0 AXI base address macro not found in xparameters.h"
#endif

#define REG_VERSION    0x0000U
#define REG_STATUS     0x0004U
#define REG_CONTROL    0x0008U
#define REG_HEARTBEAT  0x000CU
#define REG_TEST_FLAGS 0x0010U
#define VERSION_VALUE  0x4D300001U
#define READY_MASK     0x00000007U
#define CONTROL_TEST   0xA55AC33CU
#define DELAY_COUNT    2000000U

static u32 reg_read(u32 offset) { return Xil_In32(M0_BASEADDR + offset); }
static void reg_write(u32 offset, u32 value) { Xil_Out32(M0_BASEADDR + offset, value); }

int main(void)
{
    u32 version, status, hb1, hb2, control, flags;
    volatile unsigned int i;
    int failures = 0;

    xil_printf("\r\nM0 BASE TEST\r\n\r\n");
    version = reg_read(REG_VERSION);
    xil_printf("VERSION      : 0x%08lx %s\r\n", (unsigned long)version,
               version == VERSION_VALUE ? "PASS" : "FAIL");
    failures += (version != VERSION_VALUE);

    status = reg_read(REG_STATUS);
    xil_printf("STATUS       : 0x%08lx %s\r\n", (unsigned long)status,
               (status & READY_MASK) == READY_MASK ? "PASS" : "FAIL");
    failures += ((status & READY_MASK) != READY_MASK);

    hb1 = reg_read(REG_HEARTBEAT);
    for (i = 0; i < DELAY_COUNT; ++i) __asm__ volatile ("nop");
    hb2 = reg_read(REG_HEARTBEAT);
    xil_printf("HEARTBEAT #1 : 0x%08lx\r\n", (unsigned long)hb1);
    xil_printf("HEARTBEAT #2 : 0x%08lx %s\r\n", (unsigned long)hb2,
               hb1 != hb2 ? "PASS" : "FAIL");
    failures += (hb1 == hb2);

    reg_write(REG_CONTROL, CONTROL_TEST);
    control = reg_read(REG_CONTROL);
    xil_printf("CONTROL      : %s\r\n", control == CONTROL_TEST ? "PASS" : "FAIL");
    failures += (control != CONTROL_TEST);

    flags = reg_read(REG_TEST_FLAGS);
    xil_printf("TEST FLAG    : SET %s\r\n", (flags & 1U) ? "PASS" : "FAIL");
    failures += ((flags & 1U) == 0U);
    reg_write(REG_TEST_FLAGS, 1U);
    flags = reg_read(REG_TEST_FLAGS);
    xil_printf("W1C CLEAR    : %s\r\n", (flags & 1U) == 0U ? "PASS" : "FAIL");
    failures += ((flags & 1U) != 0U);

    xil_printf("\r\nM0 RESULT    : %s\r\n", failures == 0 ? "PASS" : "FAIL");
    return failures == 0 ? 0 : 1;
}
