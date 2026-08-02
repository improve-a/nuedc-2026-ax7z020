#include "g_calibration.h"
#include <math.h>
#include <stdio.h>
#include <string.h>

static int close_to(double actual, double expected)
{
    return fabs(actual - expected) < 1e-10;
}

int main(void)
{
    const double low_expected = 1.0004174536 +
        ((68500.0 - 50000.0) / (100000.0 - 50000.0)) *
        (1.0035750047 - 1.0004174536);

    if (!GCalibrationIsValid(&GCalibrationTable)) return 1;
    if (strcmp(GCalibrationTable.version, "DGDBG-CB09EFA8") != 0) return 2;
    if (!close_to(GCalibrationGainAt(&GCalibrationTable, 68500.0), low_expected)) return 3;
    if (!close_to(GCalibrationGainAt(&GCalibrationTable, 205500.0), 1.0)) return 4;
    if (!close_to(GCalibrationGainAt(&GCalibrationTable, 342500.0), 1.0)) return 5;
    if (!close_to(GCalibrationGainAt(&GCalibrationTable, 479500.0), 1.0)) return 6;
    if (!close_to(GCalibrationGainAt(&GCalibrationTable, 500000.0), 1.0)) return 7;

    puts("G_HF_CALIBRATION_DEBUG_UNIT_PASS version=DGDBG-CB09EFA8");
    return 0;
}
