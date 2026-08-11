#include "g_measurement.h"
#include <math.h>
#include <string.h>

#define G_PI 3.14159265358979323846
#define G_COMPONENT_MIN_HZ 10000.0
#define G_COMPONENT_MAX_HZ 500000.0
#define G_SEARCH_FIRST_BIN 33U
#define G_SEARCH_LAST_BIN  1639U /* ceil(500 kHz/G_BIN_HZ); bin 1640 is the right guard. */
#define G_PEAKS_MAX        12U
#define G_MAX_HARMONIC     50U   /* 500 kHz / 10 kHz contest-band limit. */
#define G_CANDIDATE_ATTEMPTS_MAX 32U
#define G_CANDIDATES_MAX   (G_PEAKS_MAX * G_MAX_HARMONIC)
#define G_REJECT_BAND_HZ   (2.0 * G_BIN_HZ)

typedef struct { u32 bin; double power; } Peak;

static s32 sign24(u32 value)
{
    value &= 0x00ffffffU;
    return (value & 0x00800000U) ? (s32)(value | 0xff000000U) : (s32)value;
}

static double fft_power(u64 word)
{
    s32 re = sign24((u32)word);
    s32 im = sign24((u32)(word >> 24));
    return (double)re * (double)re + (double)im * (double)im;
}

static void insert_peak(Peak peaks[G_PEAKS_MAX], u32 *count, u32 bin, double power)
{
    u32 i, weakest = 0U;
    if (*count < G_PEAKS_MAX) {
        peaks[*count].bin = bin; peaks[*count].power = power; ++(*count); return;
    }
    for (i = 1U; i < G_PEAKS_MAX; ++i)
        if (peaks[i].power < peaks[weakest].power) weakest = i;
    if (power > peaks[weakest].power) { peaks[weakest].bin = bin; peaks[weakest].power = power; }
}

static double near_power(const u64 fft[G_FFT_N], u32 bin)
{
    double a = fft_power(fft[bin]);
    double b = (bin > 0U) ? fft_power(fft[bin-1U]) : 0.0;
    double c = (bin + 1U <= G_FFT_N/2U) ? fft_power(fft[bin+1U]) : 0.0;
    return (a > b ? (a > c ? a : c) : (b > c ? b : c));
}

int GComponentPeakIsSignal(double peak_mv)
{
    return isfinite(peak_mv) && peak_mv >= G_COMPONENT_MIN_PEAK_MV;
}

static int candidate_rejected(double f0, const double rejected[G_CANDIDATE_ATTEMPTS_MAX], u32 count)
{
    u32 i;
    for (i = 0U; i < count; ++i)
        if (fabs(f0 - rejected[i]) <= G_REJECT_BAND_HZ) return 1;
    return 0;
}

static int coarse_candidate(const u64 fft[G_FFT_N], double *f0_out,
                            u32 harmonics[G_COMPONENTS_MAX], u32 *harmonic_count,
                            const double rejected[G_PEAKS_MAX], u32 rejected_count)
{
    Peak peaks[G_PEAKS_MAX];
    double candidates[G_CANDIDATES_MAX], strongest = 0.0, best_score = -1.0;
    double best_energy[G_MAX_HARMONIC + 1U];
    u32 i, h, npeak = 0U, ncand = 0U, best_hmax = 1U, best_count = 0U;
    memset(peaks, 0, sizeof(peaks)); memset(best_energy, 0, sizeof(best_energy));
    for (i = G_SEARCH_FIRST_BIN; i <= G_SEARCH_LAST_BIN; ++i) {
        double p = fft_power(fft[i]);
        double pl = (i == G_SEARCH_FIRST_BIN) ? -1.0 : fft_power(fft[i-1U]);
        double pr = fft_power(fft[i+1U]);
        if (p >= pl && p >= pr) insert_peak(peaks, &npeak, i, p);
        if (p > strongest) strongest = p;
    }
    if (npeak == 0U || strongest <= 0.0) return -1;
    {
        u32 edge_bin = (u32)(G_COMPONENT_MAX_HZ / G_BIN_HZ + 0.5);
        double edge_power = near_power(fft, edge_bin);
        if (edge_power >= strongest * 0.000064 &&
            !candidate_rejected(G_COMPONENT_MAX_HZ, rejected, rejected_count))
            candidates[ncand++] = G_COMPONENT_MAX_HZ;
    }
    for (i = 0U; i < npeak; ++i) {
        if (peaks[i].power < strongest * 0.0001) continue;
        for (h = 1U; h <= G_MAX_HARMONIC && ncand < G_CANDIDATES_MAX; ++h) {
            double f0 = ((double)peaks[i].bin * G_BIN_HZ) / (double)h;
            if (f0 >= G_COMPONENT_MIN_HZ-G_BIN_HZ && f0 <= G_COMPONENT_MAX_HZ+G_BIN_HZ) {
                if (f0 < G_COMPONENT_MIN_HZ) f0 = G_COMPONENT_MIN_HZ;
                if (f0 > G_COMPONENT_MAX_HZ) f0 = G_COMPONENT_MAX_HZ;
                if (!candidate_rejected(f0, rejected, rejected_count)) candidates[ncand++] = f0;
            }
        }
    }
    for (i = 0U; i < ncand; ++i) {
        double f0 = candidates[i], score = 0.0, energies[G_MAX_HARMONIC + 1U];
        u32 k1 = (u32)(f0 / G_BIN_HZ + 0.5), hmax = (u32)(G_COMPONENT_MAX_HZ / f0);
        memset(energies, 0, sizeof(energies));
        if (k1 == 0U || k1 > G_FFT_N/2U || near_power(fft, k1) < strongest * 0.000064) continue;
        if (hmax > G_MAX_HARMONIC) hmax = G_MAX_HARMONIC;
        for (h = 1U; h <= hmax; ++h) {
            u32 k = (u32)(((double)h * f0) / G_BIN_HZ + 0.5);
            double p = near_power(fft, k);
            if (p >= strongest * 0.000064) { energies[h] = p; score += p; }
        }
        /* Adjacent low-frequency candidates can explain the same FFT bins via
         * near_power().  For equal explained energy, keep the lower candidate:
         * it is the only one that preserves a real weak fundamental when a
         * much stronger high-order harmonic sits at the upper band edge. */
        if (score > best_score + (fabs(score) + fabs(best_score) + 1.0) * 1e-12 ||
            (best_score >= 0.0 &&
             fabs(score - best_score) <= (fabs(score) + fabs(best_score) + 1.0) * 1e-12 &&
             f0 < *f0_out)) {
            best_score = score; *f0_out = f0; best_hmax = hmax;
            memcpy(best_energy, energies, sizeof(best_energy));
        }
    }
    if (best_score < 0.0 || best_energy[1] <= 0.0) return -2;
    harmonics[best_count++] = 1U;
    while (best_count < G_COMPONENTS_MAX) {
        u32 best_h = 0U; double e = 0.0;
        for (h = 2U; h <= best_hmax; ++h) {
            u32 used = 0U, q;
            for (q = 0U; q < best_count; ++q) if (harmonics[q] == h) used = 1U;
            if (!used && best_energy[h] > e) { e = best_energy[h]; best_h = h; }
        }
        if (!best_h) break;
        harmonics[best_count++] = best_h;
    }
    for (i = 0U; i < best_count; ++i)
        for (h = i+1U; h < best_count; ++h)
            if (harmonics[h] < harmonics[i]) { u32 t=harmonics[i]; harmonics[i]=harmonics[h]; harmonics[h]=t; }
    *harmonic_count = best_count;
    return 0;
}

static double correlation_score(const s32 x[G_FFT_N], double mean, double f0,
                                const u32 harmonics[G_COMPONENTS_MAX], u32 nh)
{
    u32 h, n; double score = 0.0;
    for (h = 0U; h < nh; ++h) {
        double w = 2.0*G_PI*(double)harmonics[h]*f0/G_FS_HZ;
        double cw = cos(w), sw = sin(w), c = 1.0, s = 0.0, sc = 0.0, ss = 0.0;
        for (n = 0U; n < G_FFT_N; ++n) {
            double v = (double)x[n] - mean, next;
            sc += v*c; ss += v*s;
            next = c*cw - s*sw; s = s*cw + c*sw; c = next;
        }
        score += sc*sc + ss*ss;
    }
    return score;
}

static double refine_frequency(const s32 x[G_FFT_N], double mean, double coarse,
                               const u32 h[G_COMPONENTS_MAX], u32 nh)
{
    const u32 points[3] = {33U, 25U, 17U};
    double center = coarse, span = 2.0*G_BIN_HZ;
    u32 pass, i;
    for (pass = 0U; pass < 3U; ++pass) {
        double low = center-span, high = center+span;
        double best = -1.0, best_f = center, step;
        if(low<G_COMPONENT_MIN_HZ)low=G_COMPONENT_MIN_HZ;
        if(high>G_COMPONENT_MAX_HZ)high=G_COMPONENT_MAX_HZ;
        step=(high-low)/(double)(points[pass]-1U);
        for (i = 0U; i < points[pass]; ++i) {
            double f = low + step*(double)i;
            double score = correlation_score(x, mean, f, h, nh);
            if (score > best) { best = score; best_f = f; }
        }
        center = best_f; span = step>0.0?step:span*0.5;
    }
    return center;
}

static int solve(double a[7][8], u32 n, double out[7])
{
    u32 c, r, k, pivot; double tmp, maxv;
    for (c = 0U; c < n; ++c) {
        pivot = c; maxv = fabs(a[c][c]);
        for (r = c+1U; r < n; ++r) if (fabs(a[r][c]) > maxv) { maxv=fabs(a[r][c]); pivot=r; }
        if (maxv < 1e-12) return -1;
        if (pivot != c) for (k = c; k <= n; ++k) { tmp=a[c][k]; a[c][k]=a[pivot][k]; a[pivot][k]=tmp; }
        tmp = a[c][c]; for (k = c; k <= n; ++k) a[c][k] /= tmp;
        for (r = 0U; r < n; ++r) if (r != c) {
            tmp = a[r][c]; for (k = c; k <= n; ++k) a[r][k] -= tmp*a[c][k];
        }
    }
    for (r = 0U; r < n; ++r) out[r] = a[r][n];
    return 0;
}

static int joint_fit(const s32 x[G_FFT_N], double f1, const u32 harmonics[G_COMPONENTS_MAX],
                     u32 nh, double coeff[7], double *residual_rms)
{
    double aug[7][8], basis[7], cw[3], sw[3], c[3], s[3], err2 = 0.0;
    u32 cols=1U+2U*nh, i,j,n,h;
    memset(aug,0,sizeof(aug));
    for(h=0U;h<nh;++h){double w=2.0*G_PI*(double)harmonics[h]*f1/G_FS_HZ;cw[h]=cos(w);sw[h]=sin(w);c[h]=1.0;s[h]=0.0;}
    for(n=0U;n<G_FFT_N;++n){
        basis[0]=1.0;for(h=0U;h<nh;++h){basis[1U+2U*h]=s[h];basis[2U+2U*h]=c[h];}
        for(i=0U;i<cols;++i){for(j=0U;j<cols;++j)aug[i][j]+=basis[i]*basis[j];aug[i][cols]+=basis[i]*(double)x[n];}
        for(h=0U;h<nh;++h){double next=c[h]*cw[h]-s[h]*sw[h];s[h]=s[h]*cw[h]+c[h]*sw[h];c[h]=next;}
    }
    if(solve(aug,cols,coeff))return -1;
    for(h=0U;h<nh;++h){double w=2.0*G_PI*(double)harmonics[h]*f1/G_FS_HZ;cw[h]=cos(w);sw[h]=sin(w);c[h]=1.0;s[h]=0.0;}
    for(n=0U;n<G_FFT_N;++n){double fit=coeff[0],e;for(h=0U;h<nh;++h){fit+=coeff[1U+2U*h]*s[h]+coeff[2U+2U*h]*c[h];}e=(double)x[n]-fit;err2+=e*e;for(h=0U;h<nh;++h){double next=c[h]*cw[h]-s[h]*sw[h];s[h]=s[h]*cw[h]+c[h]*sw[h];c[h]=next;}}
    *residual_rms=sqrt(err2/(double)G_FFT_N);return 0;
}

int GMeasureFrame(const s32 filtered[G_FFT_N], const u64 fft_words[G_FFT_N],
                  const s32 raw[G_INPUT_SAMPLES], const GFrameIdentity *identity,
                  const GCalibration *cal, GMeasurement *out)
{
    u32 harmonics[G_COMPONENTS_MAX], nh=0U, i,n,attempt,rejected_count=0U;
    double rejected[G_CANDIDATE_ATTEMPTS_MAX],coarse=0.0,mean=0.0,coeff[7],fit_residual=0.0;
    double refined, scale, dc_offset, sum2=0.0, model2=0.0, minv=1e300,maxv=-1e300;
    double calibrated_model2=0.0, calibrated_min=1e300, calibrated_max=-1e300;
    s32 raw_min=0x7fffffff,raw_max=(s32)0x80000000U; int calibrated=GCalibrationIsValid(cal);
    if(!filtered||!fft_words||!raw||!identity||!out)return -1;
    memset(out,0,sizeof(*out));out->identity=*identity;out->calibrated=(u32)calibrated;
    for(n=0U;n<G_FFT_N;++n)mean+=(double)filtered[n];
    mean/=(double)G_FFT_N;
    scale=calibrated?cal->mv_per_code:1.0;dc_offset=calibrated?cal->offset_code:0.0;
    memset(rejected,0,sizeof(rejected));
    for(attempt=0U;attempt<G_CANDIDATE_ATTEMPTS_MAX;++attempt){
        double h1_amp,h1_correction,h1_peak_mv;
        nh=0U;
        if(coarse_candidate(fft_words,&coarse,harmonics,&nh,rejected,rejected_count))
            return rejected_count?G_MEASURE_NO_SIGNAL:-2;
        refined=refine_frequency(filtered,mean,coarse,harmonics,nh);
        if(joint_fit(filtered,refined,harmonics,nh,coeff,&fit_residual))return -3;
        h1_amp=hypot(coeff[1],coeff[2]);
        h1_correction=calibrated?GCalibrationGainAt(cal,refined):1.0;
        h1_peak_mv=calibrated?h1_amp*scale*h1_correction:0.0;
        out->candidate_attempts=attempt+1U;
        out->last_candidate_hz=refined;
        out->last_candidate_peak_mv=h1_peak_mv;
        if(refined>=G_COMPONENT_MAX_HZ-G_BIN_HZ){
            out->edge_candidate_attempted=1U;
            out->edge_candidate_peak_mv=h1_peak_mv;
        }
        if(!calibrated||GComponentPeakIsSignal(h1_peak_mv))break;
        rejected[rejected_count++]=refined;
    }
    if(attempt==G_CANDIDATE_ATTEMPTS_MAX)return G_MEASURE_NO_SIGNAL;
    out->f1_hz=refined;out->dc=coeff[0];out->dc_mv=calibrated?(coeff[0]-dc_offset)*scale:0.0;
    for(i=0U;i<nh;++i){
        double sin_c=coeff[1U+2U*i],cos_c=coeff[2U+2U*i];double amp=hypot(sin_c,cos_c);
        double correction=calibrated?GCalibrationGainAt(cal,(double)harmonics[i]*refined):1.0;
        double peak_mv=calibrated?amp*scale*correction:0.0;u32 kept=out->component_count;
        if(calibrated&&!GComponentPeakIsSignal(peak_mv))continue;
        out->component[kept].harmonic=harmonics[i];out->component[kept].frequency_hz=(double)harmonics[i]*refined;
        out->component[kept].peak=amp;out->component[kept].phase_rad=atan2(cos_c,sin_c);
        out->component[kept].correction=correction;out->component[kept].peak_mv=peak_mv;
        model2+=amp*amp/2.0;calibrated_model2+=peak_mv*peak_mv/2.0;++out->component_count;
    }
    if(calibrated&&(out->component_count==0U||out->component[0].harmonic!=1U))return G_MEASURE_NO_SIGNAL;
    for(n=0U;n<4096U;++n){
        double phase=2.0*G_PI*(double)n/4096.0,v=out->dc,calibrated_v=0.0;
        for(i=0U;i<out->component_count;++i){
            double angle=(double)out->component[i].harmonic*phase+out->component[i].phase_rad;
            v+=out->component[i].peak*sin(angle);calibrated_v+=out->component[i].peak_mv*sin(angle);
        }
        if(v<minv)minv=v;
        if(v>maxv)maxv=v;
        if(calibrated_v<calibrated_min)calibrated_min=calibrated_v;
        if(calibrated_v>calibrated_max)calibrated_max=calibrated_v;
    }
    out->upp=maxv-minv;out->urms_model=sqrt(out->dc*out->dc+model2);
    out->upp_mv=calibrated?calibrated_max-calibrated_min:0.0;
    out->urms_mv=calibrated?sqrt(calibrated_model2):0.0;
    for(n=0U;n<G_FFT_N;++n){double raw=(double)filtered[n];double mv=(raw-mean)*scale;sum2+=raw*raw;out->urms_sample_mv+=mv*mv;}
    out->urms_sample=sqrt(sum2/(double)G_FFT_N);
    out->urms_sample_mv=calibrated?sqrt(out->urms_sample_mv/(double)G_FFT_N):0.0;
    for(n=0U;n<G_INPUT_SAMPLES;++n){if(raw[n]<raw_min)raw_min=raw[n];if(raw[n]>raw_max)raw_max=raw[n];}
    out->raw_upp_crosscheck=(double)raw_max-(double)raw_min;
    sum2=0.0;
    for(n=0U;n<G_FFT_N;++n){
        double fit=out->dc,phase=2.0*G_PI*refined*(double)n/G_FS_HZ;
        for(i=0U;i<out->component_count;++i)
            fit+=out->component[i].peak*sin((double)out->component[i].harmonic*phase+out->component[i].phase_rad);
        fit=(double)filtered[n]-fit;sum2+=fit*fit;
    }
    out->residual_rms=sqrt(sum2/(double)G_FFT_N);
    out->raw_upp_crosscheck_mv=calibrated?out->raw_upp_crosscheck*scale:0.0;
    out->residual_rms_mv=calibrated?out->residual_rms*scale:0.0;
    out->model_residual_warning=calibrated?(fabs(out->urms_sample_mv-out->urms_mv)>2.0?1U:0U):(fabs(out->urms_sample-out->urms_model)>2.0?1U:0U);
    out->valid=1U;return 0;
}
