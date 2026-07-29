#include "g_calibration.h"

/*
 * Deliberately invalid until tools/lab_acceptance.py generates a table from
 * traceable DG4162/oscilloscope measurements.  Setting valid=1 by hand is not
 * sufficient: the program also requires a non-placeholder version, finite
 * positive scale/corrections and a strictly increasing frequency grid.
 */
const GCalibration GCalibrationTable = {
    0U, 0U, "UNCALIBRATED", "UNSET", 0.0, 1.0,
    {10000.0, 20000.0, 50000.0, 100000.0, 200000.0, 300000.0, 400000.0, 500000.0},
    {1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0}
};

int GCalibrationIsValid(const GCalibration *cal)
{
    u32 i;
    if (!cal || cal->valid != 1U || cal->crc32 == 0U ||
        cal->version[0] == '\0' || cal->version[0] == 'U' ||
        !(cal->mv_per_code > 0.0))
        return 0;
    for (i = 0U; i < G_CAL_POINTS; ++i) {
        if (!(cal->gain_correction[i] > 0.0)) return 0;
        if (i && !(cal->frequency_hz[i] > cal->frequency_hz[i-1U])) return 0;
    }
    return 1;
}

double GCalibrationGainAt(const GCalibration *cal, double frequency_hz)
{
    u32 i;
    double alpha;
    if (!GCalibrationIsValid(cal)) return 1.0;
    if (frequency_hz <= cal->frequency_hz[0]) return cal->gain_correction[0];
    for (i = 1U; i < G_CAL_POINTS; ++i) {
        if (frequency_hz <= cal->frequency_hz[i]) {
            alpha = (frequency_hz - cal->frequency_hz[i-1U]) /
                    (cal->frequency_hz[i] - cal->frequency_hz[i-1U]);
            return cal->gain_correction[i-1U] + alpha *
                   (cal->gain_correction[i] - cal->gain_correction[i-1U]);
        }
    }
    return cal->gain_correction[G_CAL_POINTS-1U];
}
