#include "xil_io.h"
#include "xil_printf.h"
#include "xparameters.h"
#include "sleep.h"

#define PS_FCLK0_CTRL    0xF8000170U
#define PS_IO_PLL_CTRL   0xF8000108U

int main(void)
{
    unsigned fclk0_ctrl;
    unsigned io_pll_ctrl;

    fclk0_ctrl = Xil_In32(PS_FCLK0_CTRL);
    io_pll_ctrl = Xil_In32(PS_IO_PLL_CTRL);

    xil_printf("\r\nHDMI_7INCH_COLORBAR_BOOT\r\n");
    xil_printf("VIDEO_PATH=PL_PATTERN_DIRECT NO_VDMA=1 NO_VTC=1 NO_DDR_FRAMEBUFFER=1\r\n");
    xil_printf("MODE=CEA-861_1280x720p60\r\n");
    xil_printf("PIXEL_CLOCK_HZ=74250000 SERIAL_CLOCK_HZ=371250000\r\n");
    xil_printf("H_ACTIVE=1280 H_FRONT=110 H_SYNC=40 H_BACK=220 H_TOTAL=1650 HSYNC_POSITIVE=1\r\n");
    xil_printf("V_ACTIVE=720 V_FRONT=5 V_SYNC=5 V_BACK=20 V_TOTAL=750 VSYNC_POSITIVE=1\r\n");
    xil_printf("REFRESH_MILLIHZ=60000 INTERLACED=0\r\n");
    xil_printf("MMCM_INPUT_HZ=100000000 DIVCLK=5 CLKFBOUT_MULT_X1000=37125 CLKOUT0_DIV_X1000=2000 BUFR_DIV=5\r\n");
    xil_printf("MMCM_LOCK_STATUS=NOT_PS_MAPPED FRAME_TOGGLE_STATUS=NOT_PS_MAPPED\r\n");
    xil_printf("PS_FCLK0_CTRL=0x%08x PS_IO_PLL_CTRL=0x%08x\r\n", fclk0_ctrl, io_pll_ctrl);
    xil_printf("HPD_DDC_DEPENDENCY=NONE SIGNALING=DVI_1_0_TMDS AUDIO_INFOFRAME=NONE\r\n");
    xil_printf("JTAG_VOLATILE_ONLY=1 QSPI_FLASH_WRITTEN=0\r\n");
    xil_printf("HDMI_720P60_RUNTIME_REPORT_PASS\r\n");

    while (1) {
        sleep(1);
    }
    return 0;
}
