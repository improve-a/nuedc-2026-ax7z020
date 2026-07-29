#ifndef G_UI_H
#define G_UI_H

#include "xil_types.h"
#include "g_measurement.h"

#define G_UI_WIDTH  1280U
#define G_UI_HEIGHT 720U
#define G_UI_STRIDE (G_UI_WIDTH*3U)
#define G_UI_FRAME_BYTES (G_UI_STRIDE*G_UI_HEIGHT)

typedef enum { G_PAGE_TIME=0, G_PAGE_SPECTRUM=1, G_PAGE_DIAGNOSTIC=2 } GPage;

void GUiRender(u8 *frame, const GMeasurement *m, GPage page, u32 periods,
               const char *status, const char *calibration_version,
               double last_elapsed_ms);

#endif
