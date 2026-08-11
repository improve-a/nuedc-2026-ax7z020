#include "g_calibration.h"
#include <math.h>
#include <string.h>

/*
 * JTAG-only high-frequency calibration debug candidate derived from the
 * formal DGSET-700AE106 table.  Measurements with the same 90 mVpk component
 * moved between 68.5, 205.5 and 342.5 kHz showed that the former 1.1--1.4 %
 * high-frequency correction, rather than signal amplitude, dominated the
 * displayed error.  Keep the accepted <=100 kHz entries and use unity from
 * 200 through 500 kHz while this candidate is physically evaluated.
 *
 * Traceability payload: work/07_hdmi_7inch_debug/config/
 * hf_calibration_debug_v1.json (CRC32 CB09EFA8).
 */
const GCalibration GCalibrationTable = {
    1U, G_CALIBRATION_EXPECTED_CRC32, G_CALIBRATION_EXPECTED_VERSION,
    "2026-07-31T00:00:00Z", 11.2525146482, 1.1912841691,
    {10000.0, 20000.0, 50000.0, 100000.0, 200000.0, 300000.0, 400000.0, 500000.0},
    {1.0019459023, 1.0047281526, 1.0004174536, 1.0035750047,
     1.0000000000, 1.0000000000, 1.0000000000, 1.0000000000}
};

int GCalibrationIsValid(const GCalibration *cal)
{
    u32 i;
    if (!cal || cal->valid != 1U ||
        cal->crc32 != G_CALIBRATION_EXPECTED_CRC32 ||
        strcmp(cal->version, G_CALIBRATION_EXPECTED_VERSION) != 0 ||
        cal->timestamp[0] == '\0' || !isfinite(cal->offset_code) ||
        !isfinite(cal->mv_per_code) || !(cal->mv_per_code > 0.0))
        return 0;
    for (i = 0U; i < G_CAL_POINTS; ++i) {
        if (!isfinite(cal->frequency_hz[i]) || !isfinite(cal->gain_correction[i]) ||
            !(cal->frequency_hz[i] > 0.0) || !(cal->gain_correction[i] > 0.0)) return 0;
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
