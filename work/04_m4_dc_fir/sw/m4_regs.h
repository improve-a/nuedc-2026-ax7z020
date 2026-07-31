#ifndef M4_REGS_H
#define M4_REGS_H

#include "xparameters.h"
#include "xil_io.h"

#if defined(XPAR_M4_STREAM_SUBSYSTEM_0_S_AXI_BASEADDR)
# define M4_BASE XPAR_M4_STREAM_SUBSYSTEM_0_S_AXI_BASEADDR
#elif defined(XPAR_M4_STREAM_SUBSYSTEM_0_BASEADDR)
# define M4_BASE XPAR_M4_STREAM_SUBSYSTEM_0_BASEADDR
#else
# error "Generated M4 control base macro missing"
#endif

#define M4_VERSION_EXPECTED       0x00040100U
#define M4_R_VERSION              0x0000U
#define M4_R_CAPABILITY           0x0004U
#define M4_R_SHADOW_CONTROL       0x0010U
#define M4_R_COMMAND              0x0014U
#define M4_R_STATUS               0x0018U
#define M4_R_CONFIG_VERSION       0x001CU
#define M4_R_ERROR_STICKY         0x0020U
#define M4_R_COMMIT_REJECT_COUNT  0x0024U
#define M4_R_INPUT_OVERFLOW_COUNT 0x0028U
#define M4_R_INPUT_DROP_COUNT     0x002CU
#define M4_R_INPUT_STALL_CYCLES   0x0034U
#define M4_R_INPUT_SAMPLE_COUNT   0x0038U
#define M4_R_OUTPUT_SAMPLE_COUNT  0x003CU
#define M4_R_SAT_POS_COUNT        0x0040U
#define M4_R_SAT_NEG_COUNT        0x0044U
#define M4_R_DEBUG_DROP_COUNT     0x0048U
#define M4_R_MAX_STALL            0x004CU
#define M4_R_ACTIVE_CONTROL       0x0050U
#define M4_R_DEBUG_SUMMARY        0x8000U

#define M4_CMD_COMMIT             0x01U
#define M4_CMD_ALGORITHM_CLEAR    0x02U
#define M4_CMD_STATUS_CLEAR       0x04U

#define M4_ST_IDLE                0x10U
#define M4_ST_PACKET_BUSY         0x20U
#define M4_ST_CONTROL_BUSY        0x40U
#define M4_ST_UNSETTLED           0x80U

#define M4_MODE_RAW               0U
#define M4_MODE_DC_ONLY           1U
#define M4_MODE_FIR_ONLY          2U
#define M4_MODE_DC_FIR            3U
#define M4_ERR_COMMIT_REJECT      0x01U
#define M4_ERR_INPUT_OVERFLOW     0x02U
#define M4_ERR_INPUT_DROP         0x04U
#define M4_ERR_REALTIME_VIOLATION 0x08U

static inline void m4_write(u32 offset, u32 value) { Xil_Out32(M4_BASE + offset, value); }
static inline u32 m4_read(u32 offset) { return Xil_In32(M4_BASE + offset); }

#endif
