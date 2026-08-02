#include "g_measurement.h"
#include <stdio.h>
#include <stdlib.h>

int main(int argc,char **argv)
{
    s32 *raw,*filtered;u64 *fft;FILE *f;GMeasurement m;GFrameIdentity id={0x47000001U,1U,1U};int rc;u32 i;
    if(argc!=4)return 2;
    raw=(s32*)malloc(G_INPUT_SAMPLES*sizeof(s32));filtered=(s32*)malloc(G_FFT_N*sizeof(s32));fft=(u64*)malloc(G_FFT_N*sizeof(u64));if(!raw||!filtered||!fft)return 3;
    f=fopen(argv[1],"rb");if(!f||fread(raw,sizeof(s32),G_INPUT_SAMPLES,f)!=G_INPUT_SAMPLES)return 4;fclose(f);
    f=fopen(argv[2],"rb");if(!f||fread(filtered,sizeof(s32),G_FFT_N,f)!=G_FFT_N)return 5;fclose(f);
    f=fopen(argv[3],"rb");if(!f||fread(fft,sizeof(u64),G_FFT_N,f)!=G_FFT_N)return 6;fclose(f);
    rc=GMeasureFrame(filtered,fft,raw,&id,&GCalibrationTable,&m);if(rc){printf("FAIL rc=%d\n",rc);return 10;}
    printf("f1=%.9f upp=%.9f urms_sample=%.9f urms_model=%.9f n=%u attempts=%u edge_attempted=%u edge_peak_mv=%.9f",m.f1_hz,m.upp,m.urms_sample,m.urms_model,m.component_count,m.candidate_attempts,m.edge_candidate_attempted,m.edge_candidate_peak_mv);
    for(i=0;i<m.component_count;++i)printf(" h%u=%.9f mvh%u=%.9f",m.component[i].harmonic,m.component[i].peak,m.component[i].harmonic,m.component[i].peak_mv);printf("\n");
    free(raw);free(filtered);free(fft);return 0;
}
