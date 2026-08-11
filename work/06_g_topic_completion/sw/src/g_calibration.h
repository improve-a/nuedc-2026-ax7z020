#ifndef G_CALIBRATION_H
#define G_CALIBRATION_H

#include "xil_types.h"

#define G_CAL_POINTS 8U
#define G_CALIBRATION_EXPECTED_CRC32 0xCB09EFA8U
#define G_CALIBRATION_EXPECTED_VERSION "DGDBG-CB09EFA8"

typedef struct {
    u32 valid;
    u32 crc32;
    char version[32];
    char timestamp[32];
    double offset_code;
    double mv_per_code;
    double frequency_hz[G_CAL_POINTS];
    double gain_correction[G_CAL_POINTS];
} GCalibration;

extern const GCalibration GCalibrationTable;

int GCalibrationIsValid(const GCalibration *cal);
double GCalibrationGainAt(const GCalibration *cal, double frequency_hz);

#endif
