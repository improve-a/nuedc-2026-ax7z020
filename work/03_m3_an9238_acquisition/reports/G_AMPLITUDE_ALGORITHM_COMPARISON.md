# G Amplitude Algorithm Comparison

RUN_ID: `g_adc_20260729_091527_6dc23e9`

No single-tone algorithm rerun was performed in this continuation. Each new composite capture records two independent analyses:

1. Hann-window FFT with coherent-gain correction and local log-parabolic frequency interpolation;
2. simultaneous joint multi-sine least-squares fitting at all programmed component frequencies.

The formal component-amplitude gate uses the fitted peak coefficient because the G-problem sine expression defines component amplitude as peak, not Vpp or RMS. Vpp, RMS and phase are still retained for every component in every capture JSON. The strong-interference reference removes the jointly fitted interference component and reports desired amplitude before and after separation.
