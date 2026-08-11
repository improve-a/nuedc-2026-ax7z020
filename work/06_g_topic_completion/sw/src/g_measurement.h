#ifndef G_MEASUREMENT_H
#define G_MEASUREMENT_H

#include "xil_types.h"
#include "g_calibration.h"

#define G_FS_HZ              2500000.0
#define G_FFT_N              8192U
#define G_INPUT_SAMPLES      164160U
#define G_COMPONENTS_MAX     3U
#define G_BIN_HZ             (G_FS_HZ / (double)G_FFT_N)
#define G_COMPONENT_MIN_PEAK_MV 4.5
#define G_MEASURE_NO_SIGNAL  (-4)

typedef struct {
    u32 capture_id;
    u32 frame_id;
    u32 config_version;
} GFrameIdentity;

typedef struct {
    u32 harmonic;
    double frequency_hz;
    double peak;       /* Raw fitted peak, codepk; retained for UART compatibility. */
    double phase_rad;
    double peak_mv;
    double correction;
} GComponent;

typedef struct {
    GFrameIdentity identity;
    u32 valid;
    u32 calibrated;
    u32 component_count;
    u32 model_residual_warning;
    u32 candidate_attempts;
    u32 edge_candidate_attempted;
    double f1_hz;
    double last_candidate_hz;
    double last_candidate_peak_mv;
    double edge_candidate_peak_mv;
    double dc;
    double upp;
    double urms_sample;
    double urms_model;
    double residual_rms;
    double raw_upp_crosscheck;
    double dc_mv;
    double upp_mv;
    double urms_mv;
    double urms_sample_mv;
    double residual_rms_mv;
    double raw_upp_crosscheck_mv;
    GComponent component[G_COMPONENTS_MAX];
} GMeasurement;

int GMeasureFrame(const s32 filtered[G_FFT_N], const u64 fft_words[G_FFT_N],
                  const s32 raw[G_INPUT_SAMPLES], const GFrameIdentity *identity,
                  const GCalibration *cal, GMeasurement *out);
int GComponentPeakIsSignal(double peak_mv);

#endif
