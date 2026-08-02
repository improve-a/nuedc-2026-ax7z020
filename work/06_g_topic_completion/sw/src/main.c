#include "xparameters.h"
#include "xaxidma.h"
#include "xaxivdma.h"
#include "xgpio.h"
#include "xil_cache.h"
#include "xil_io.h"
#include "xil_printf.h"
#include "xstatus.h"
#include "xtime_l.h"
#include "xuartps_hw.h"
#include "sleep.h"
#include "display_ctrl/display_ctrl.h"
#include "g_build_identity.h"
#include "g_calibration.h"
#include "g_measurement.h"
#include "g_ui.h"
#include "m4_regs.h"
#include <stdio.h>
#include <string.h>

#if defined(XPAR_M3_TOP_0_S_AXI_BASEADDR)
# define M3_BASE XPAR_M3_TOP_0_S_AXI_BASEADDR
#else
# define M3_BASE XPAR_M3_TOP_0_BASEADDR
#endif
#if defined(XPAR_AXI_DMA_RAW_DEVICE_ID)
# define DMA_RAW_ID XPAR_AXI_DMA_RAW_DEVICE_ID
# define DMA_FILTER_ID XPAR_AXI_DMA_FILTER_DEVICE_ID
# define DMA_FFT_ID XPAR_AXI_DMA_FFT_DEVICE_ID
#else
# define DMA_RAW_ID XPAR_AXIDMA_0_DEVICE_ID
# define DMA_FILTER_ID XPAR_AXIDMA_1_DEVICE_ID
# define DMA_FFT_ID XPAR_AXIDMA_2_DEVICE_ID
#endif
#if defined(XPAR_AXI_VDMA_DISPLAY_DEVICE_ID)
# define VDMA_ID XPAR_AXI_VDMA_DISPLAY_DEVICE_ID
#else
# define VDMA_ID XPAR_AXIVDMA_0_DEVICE_ID
#endif
#if defined(XPAR_V_TC_0_DEVICE_ID)
# define VTC_ID XPAR_V_TC_0_DEVICE_ID
#else
# define VTC_ID XPAR_VTC_0_DEVICE_ID
#endif
#if defined(XPAR_AXI_DYNCLK_0_S00_AXI_BASEADDR)
# define DYNCLK_BASE XPAR_AXI_DYNCLK_0_S00_AXI_BASEADDR
#else
# define DYNCLK_BASE XPAR_AXI_DYNCLK_0_BASEADDR
#endif
#if defined(XPAR_AXI_GPIO_KEYS_DEVICE_ID)
# define KEY_GPIO_ID XPAR_AXI_GPIO_KEYS_DEVICE_ID
#else
# define KEY_GPIO_ID XPAR_GPIO_0_DEVICE_ID
#endif
#if defined(XPAR_PS7_UART_1_BASEADDR)
# define UART_BASE XPAR_PS7_UART_1_BASEADDR
#else
# define UART_BASE XPAR_PS7_UART_0_BASEADDR
#endif

#define R_VERSION       0x0000U
#define R_SOURCE        0x0010U
#define R_FORMAT        0x0014U
#define R_SAMPLE_COUNT  0x0018U
#define R_DISCARD       0x001CU
#define R_FIXED         0x0020U
#define R_PRBS          0x0024U
#define R_DMA_SOURCE    0x0028U
#define R_COMMAND       0x0030U
#define R_ERROR_W1C     0x0034U
#define R_STATUS        0x0040U
#define R_FATAL         0x0044U
#define R_ACTIVE_VER    0x0048U
#define R_PACKET_SEQ    0x005CU
#define R_SEEN          0x0060U
#define R_SENT          0x0068U
#define R_DROPPED       0x006CU
#define R_FIFO_OVF      0x0080U
#define R_SNAPSHOT_GEN  0x00B0U
#define CMD_COMMIT      0x01U
#define CMD_START       0x02U
#define CMD_ABORT       0x04U
#define CMD_SOFT_RESET  0x08U
#define CMD_SNAPSHOT    0x10U
#define ST_IDLE         0x001U
#define ST_CONFIG_VALID 0x080U
#define SRC_EXTERNAL    0U
#define FORMAT_SIGNED   1U
#define DMA_SOURCE_ADC  1U
#define WAIT_LIMIT      100000000U
#define FRAME0_ADDR     0x11000000U
#define FRAME1_ADDR     0x11300000U
#define RAW_ADDR        0x10000000U
#define FILTER_ADDR     0x10100000U
#define FFT_ADDR        0x10200000U
#define DMA_ERRORS      XAXIDMA_ERR_ALL_MASK

typedef struct {u32 generation,status,fatal,active_version,packet_sequence,seen,sent,dropped,fifo_overflow;} M3Snapshot;
typedef enum {KEY_NONE=0,KEY_PAGE,KEY_PERIOD,KEY_MEASURE,KEY_DIAGNOSTIC} KeyEvent;

static XAxiDma DmaRaw,DmaFilter,DmaFft;
static XAxiVdma VideoDma;
static XGpio Keys;
static DisplayCtrl Display;
static u8 *Frames[DISPLAY_NUM_FRAMES]={(u8*)FRAME0_ADDR,(u8*)FRAME1_ADDR};
static GMeasurement Measurement;
static u32 CaptureId=0x47000000U, DrawFrame=1U, Periods=1U;
static GPage Page=G_PAGE_TIME;
static double LastElapsedMs=0.0;
static const char *UiStatus="BOOT";

static inline void mw(u32 o,u32 v){Xil_Out32(M3_BASE+o,v);}static inline u32 mr(u32 o){return Xil_In32(M3_BASE+o);}
static double elapsed_ms(XTime a,XTime b){return (double)(b-a)*1000.0/(double)COUNTS_PER_SECOND;}

static int snapshot(M3Snapshot *s)
{
    u32 before=mr(R_SNAPSHOT_GEN),i;mw(R_COMMAND,CMD_SNAPSHOT);
    for(i=0U;i<1000000U;++i)if(mr(R_SNAPSHOT_GEN)!=before){s->generation=mr(R_SNAPSHOT_GEN);s->status=mr(R_STATUS);s->fatal=mr(R_FATAL);s->active_version=mr(R_ACTIVE_VER);s->packet_sequence=mr(R_PACKET_SEQ);s->seen=mr(R_SEEN);s->sent=mr(R_SENT);s->dropped=mr(R_DROPPED);s->fifo_overflow=mr(R_FIFO_OVF);return XST_SUCCESS;}
    return XST_FAILURE;
}

static int m4_raw_mode(void)
{
    u32 i;m4_write(M4_R_SHADOW_CONTROL,M4_MODE_RAW);m4_write(M4_R_COMMAND,M4_CMD_COMMIT);
    for(i=0U;i<1000000U;++i)if((m4_read(M4_R_ACTIVE_CONTROL)&3U)==M4_MODE_RAW && !(m4_read(M4_R_STATUS)&M4_ST_CONTROL_BUSY))return XST_SUCCESS;
    return XST_FAILURE;
}

static int commit_capture(M3Snapshot *active)
{
    M3Snapshot before;u32 i;if(snapshot(&before)!=XST_SUCCESS)return XST_FAILURE;
    mw(R_SOURCE,SRC_EXTERNAL);mw(R_FORMAT,FORMAT_SIGNED);mw(R_SAMPLE_COUNT,G_INPUT_SAMPLES);mw(R_DISCARD,0U);mw(R_FIXED,0U);mw(R_PRBS,1U);mw(R_DMA_SOURCE,DMA_SOURCE_ADC);mw(R_COMMAND,CMD_COMMIT);
    for(i=0U;i<1000000U;++i)if(snapshot(active)==XST_SUCCESS&&active->active_version!=before.active_version&&(active->status&ST_CONFIG_VALID))return XST_SUCCESS;
    return XST_FAILURE;
}

static int reset_dma(XAxiDma *d){u32 i;XAxiDma_Reset(d);for(i=0U;i<WAIT_LIMIT;++i)if(XAxiDma_ResetIsDone(d))return XST_SUCCESS;return XST_FAILURE;}
static int recover_all(void){mw(R_COMMAND,CMD_ABORT);if(reset_dma(&DmaRaw)||reset_dma(&DmaFilter)||reset_dma(&DmaFft))return XST_FAILURE;mw(R_ERROR_W1C,0xffffffffU);mw(R_COMMAND,CMD_SOFT_RESET);usleep(1000U);mw(R_ERROR_W1C,0xffffffffU);return XST_SUCCESS;}
static int dma_error(XAxiDma *d){return (XAxiDma_ReadReg(d->RegBase,XAXIDMA_RX_OFFSET+XAXIDMA_SR_OFFSET)&DMA_ERRORS)!=0U;}

static int acquire_frame(M3Snapshot *active,M3Snapshot *after,u32 *fail_stage)
{
    u32 i;
    if(!active||!after||!fail_stage)return XST_FAILURE;
    *fail_stage=0U;
    if(snapshot(active)!=XST_SUCCESS||!(active->status&ST_IDLE)||active->fatal||m4_raw_mode()!=XST_SUCCESS||commit_capture(active)!=XST_SUCCESS){*fail_stage=1U;return XST_FAILURE;}
    mw(R_ERROR_W1C,0xffffffffU);m4_write(M4_R_COMMAND,M4_CMD_STATUS_CLEAR);
    Xil_DCacheFlushRange(RAW_ADDR,G_INPUT_SAMPLES*4U);Xil_DCacheFlushRange(FILTER_ADDR,G_FFT_N*4U);Xil_DCacheFlushRange(FFT_ADDR,G_FFT_N*8U);
    if(XAxiDma_SimpleTransfer(&DmaRaw,RAW_ADDR,G_INPUT_SAMPLES*4U,XAXIDMA_DEVICE_TO_DMA)!=XST_SUCCESS){*fail_stage=2U;return XST_FAILURE;}
    if(XAxiDma_SimpleTransfer(&DmaFilter,FILTER_ADDR,G_FFT_N*4U,XAXIDMA_DEVICE_TO_DMA)!=XST_SUCCESS){*fail_stage=3U;return XST_FAILURE;}
    if(XAxiDma_SimpleTransfer(&DmaFft,FFT_ADDR,G_FFT_N*8U,XAXIDMA_DEVICE_TO_DMA)!=XST_SUCCESS){*fail_stage=4U;return XST_FAILURE;}
    mw(R_COMMAND,CMD_START);
    for(i=0U;i<WAIT_LIMIT;++i){if(mr(R_FATAL)||dma_error(&DmaRaw)||dma_error(&DmaFilter)||dma_error(&DmaFft)){*fail_stage=12U;return XST_FAILURE;}if(!XAxiDma_Busy(&DmaRaw,XAXIDMA_DEVICE_TO_DMA)&&!XAxiDma_Busy(&DmaFilter,XAXIDMA_DEVICE_TO_DMA)&&!XAxiDma_Busy(&DmaFft,XAXIDMA_DEVICE_TO_DMA))break;}
    if(i==WAIT_LIMIT){*fail_stage=5U;return XST_FAILURE;}
    if(snapshot(after)!=XST_SUCCESS){*fail_stage=6U;return XST_FAILURE;}
    if(after->packet_sequence!=active->packet_sequence+1U){*fail_stage=7U;return XST_FAILURE;}
    if(after->seen!=G_INPUT_SAMPLES||after->sent!=G_INPUT_SAMPLES){*fail_stage=8U;return XST_FAILURE;}
    if(after->dropped||after->fifo_overflow||after->fatal){*fail_stage=9U;return XST_FAILURE;}
    if(m4_read(M4_R_INPUT_SAMPLE_COUNT)!=G_INPUT_SAMPLES||m4_read(M4_R_OUTPUT_SAMPLE_COUNT)!=G_INPUT_SAMPLES){*fail_stage=10U;return XST_FAILURE;}
    if(m4_read(M4_R_INPUT_OVERFLOW_COUNT)||m4_read(M4_R_INPUT_DROP_COUNT)||(m4_read(M4_R_ERROR_STICKY)&~M4_ERR_REALTIME_VIOLATION)){*fail_stage=11U;return XST_FAILURE;}
    Xil_DCacheInvalidateRange(RAW_ADDR,G_INPUT_SAMPLES*4U);Xil_DCacheInvalidateRange(FILTER_ADDR,G_FFT_N*4U);Xil_DCacheInvalidateRange(FFT_ADDR,G_FFT_N*8U);
    return XST_SUCCESS;
}

static int capture_and_measure(void)
{
    M3Snapshot active={0},after={0};GFrameIdentity id;XTime start,finish;u32 i,fail_stage=0U;int rc;
    XTime_GetTime(&start);UiStatus="MEASURING";
    if(acquire_frame(&active,&after,&fail_stage)!=XST_SUCCESS)goto fail;
    if(m4_read(M4_R_INPUT_STALL_CYCLES))printf("G_BACKPRESSURE_INFO stall_cycles=%lu no_loss=1\r\n",(unsigned long)m4_read(M4_R_INPUT_STALL_CYCLES));
    id.capture_id=++CaptureId;id.frame_id=after.packet_sequence;id.config_version=after.active_version;
    rc=GMeasureFrame((const s32*)FILTER_ADDR,(const u64*)FFT_ADDR,(const s32*)RAW_ADDR,&id,&GCalibrationTable,&Measurement);
    if(rc==G_MEASURE_NO_SIGNAL){XTime_GetTime(&finish);LastElapsedMs=elapsed_ms(start,finish);UiStatus="NO SIGNAL <4.5MV";printf("G_NO_SIGNAL capture_id=%lu frame_id=%lu threshold_mvpk=%.3f elapsed_ms=%.3f candidate_attempts=%lu edge_attempted=%lu edge_peak_mv=%.3f last_candidate_hz=%.3f last_candidate_peak_mv=%.3f\r\n",(unsigned long)id.capture_id,(unsigned long)id.frame_id,G_COMPONENT_MIN_PEAK_MV,LastElapsedMs,(unsigned long)Measurement.candidate_attempts,(unsigned long)Measurement.edge_candidate_attempted,Measurement.edge_candidate_peak_mv,Measurement.last_candidate_hz,Measurement.last_candidate_peak_mv);return XST_SUCCESS;}
    if(rc)goto algorithm_fail;
    XTime_GetTime(&finish);LastElapsedMs=elapsed_ms(start,finish);UiStatus=Measurement.calibrated?"CALIBRATED":"UNCALIBRATED";
    printf("G_RESULT capture_id=%lu frame_id=%lu config_version=%lu calibrated=%lu f1_hz=%.3f upp=%.3f urms_sample=%.3f urms_model=%.3f components=%lu elapsed_ms=%.3f status=%s dc_code=%.6f cal_valid=%lu cal_version=%s cal_crc=%08lX upp_mv=%.3f urms_mv=%.3f\r\n",(unsigned long)id.capture_id,(unsigned long)id.frame_id,(unsigned long)id.config_version,(unsigned long)Measurement.calibrated,Measurement.f1_hz,Measurement.upp,Measurement.urms_sample,Measurement.urms_model,(unsigned long)Measurement.component_count,LastElapsedMs,UiStatus,Measurement.dc,(unsigned long)GCalibrationIsValid(&GCalibrationTable),GCalibrationTable.version,(unsigned long)GCalibrationTable.crc32,Measurement.upp_mv,Measurement.urms_mv);
    for(i=0U;i<Measurement.component_count;++i)printf("G_COMPONENT capture_id=%lu h=%lu frequency_hz=%.3f peak=%.3f phase_rad=%.6f unit=codepk peak_mv=%.3f correction=%.10f cal_valid=%lu\r\n",(unsigned long)id.capture_id,(unsigned long)Measurement.component[i].harmonic,Measurement.component[i].frequency_hz,Measurement.component[i].peak,Measurement.component[i].phase_rad,Measurement.component[i].peak_mv,Measurement.component[i].correction,(unsigned long)Measurement.calibrated);
    return XST_SUCCESS;
algorithm_fail:
    xil_printf("G_ALGORITHM_FAIL rc=%d capture_id=%lu frame_id=%lu\r\n",rc,(unsigned long)id.capture_id,(unsigned long)id.frame_id);UiStatus="ALGORITHM ERROR";return XST_FAILURE;
fail:
    XTime_GetTime(&finish);LastElapsedMs=elapsed_ms(start,finish);UiStatus="CAPTURE ERROR";printf("G_CAPTURE_FAIL stage=%lu status=%08lx fatal=%08lx raw_sr=%08lx filter_sr=%08lx fft_sr=%08lx elapsed_ms=%.3f\r\n",(unsigned long)fail_stage,(unsigned long)mr(R_STATUS),(unsigned long)mr(R_FATAL),(unsigned long)XAxiDma_ReadReg(DmaRaw.RegBase,XAXIDMA_RX_OFFSET+XAXIDMA_SR_OFFSET),(unsigned long)XAxiDma_ReadReg(DmaFilter.RegBase,XAXIDMA_RX_OFFSET+XAXIDMA_SR_OFFSET),(unsigned long)XAxiDma_ReadReg(DmaFft.RegBase,XAXIDMA_RX_OFFSET+XAXIDMA_SR_OFFSET),LastElapsedMs);printf("G_CAPTURE_DIAG active_seq=%lu after_seq=%lu seen=%lu sent=%lu dropped=%lu fifo_ovf=%lu m4_status=%08lx m4_err=%08lx m4_in=%lu m4_out=%lu m4_ovf=%lu m4_drop=%lu m4_stall=%lu\r\n",(unsigned long)active.packet_sequence,(unsigned long)after.packet_sequence,(unsigned long)after.seen,(unsigned long)after.sent,(unsigned long)after.dropped,(unsigned long)after.fifo_overflow,(unsigned long)m4_read(M4_R_STATUS),(unsigned long)m4_read(M4_R_ERROR_STICKY),(unsigned long)m4_read(M4_R_INPUT_SAMPLE_COUNT),(unsigned long)m4_read(M4_R_OUTPUT_SAMPLE_COUNT),(unsigned long)m4_read(M4_R_INPUT_OVERFLOW_COUNT),(unsigned long)m4_read(M4_R_INPUT_DROP_COUNT),(unsigned long)m4_read(M4_R_INPUT_STALL_CYCLES));recover_all();return XST_FAILURE;
}

static int capture_zero_calibration(void)
{
    M3Snapshot active={0},after={0};XTime start,finish;u32 n,fail_stage=0U;double sum=0.0;
    XTime_GetTime(&start);UiStatus="CAL ZERO";
    if(acquire_frame(&active,&after,&fail_stage)!=XST_SUCCESS){
        XTime_GetTime(&finish);LastElapsedMs=elapsed_ms(start,finish);UiStatus="CAL ZERO ERROR";
        printf("G_CAL_ZERO_FAIL stage=%lu status=%08lx fatal=%08lx elapsed_ms=%.3f\r\n",(unsigned long)fail_stage,(unsigned long)mr(R_STATUS),(unsigned long)mr(R_FATAL),LastElapsedMs);
        recover_all();return XST_FAILURE;
    }
    for(n=0U;n<G_FFT_N;++n)sum+=(double)((const s32*)FILTER_ADDR)[n];
    XTime_GetTime(&finish);LastElapsedMs=elapsed_ms(start,finish);UiStatus="CAL ZERO READY";
    printf("G_CAL_ZERO offset_code=%.9f samples=%lu capture_id=%lu frame_id=%lu config_version=%lu elapsed_ms=%.3f\r\n",sum/(double)G_FFT_N,(unsigned long)G_FFT_N,(unsigned long)++CaptureId,(unsigned long)after.packet_sequence,(unsigned long)after.active_version,LastElapsedMs);
    return XST_SUCCESS;
}

static int init_dma(XAxiDma *d,u16 id){XAxiDma_Config *c=XAxiDma_LookupConfig(id);if(!c||XAxiDma_CfgInitialize(d,c)!=XST_SUCCESS||XAxiDma_HasSg(d))return XST_FAILURE;XAxiDma_IntrDisable(d,XAXIDMA_IRQ_ALL_MASK,XAXIDMA_DEVICE_TO_DMA);return XST_SUCCESS;}
static int init_display(void){XAxiVdma_Config *c=XAxiVdma_LookupConfig(VDMA_ID);if(!c||XAxiVdma_CfgInitialize(&VideoDma,c,c->BaseAddress)!=XST_SUCCESS)return XST_FAILURE;memset((void*)FRAME0_ADDR,0,G_UI_FRAME_BYTES);memset((void*)FRAME1_ADDR,0,G_UI_FRAME_BYTES);Xil_DCacheFlushRange(FRAME0_ADDR,G_UI_FRAME_BYTES);Xil_DCacheFlushRange(FRAME1_ADDR,G_UI_FRAME_BYTES);if(DisplayInitialize(&Display,&VideoDma,VTC_ID,DYNCLK_BASE,Frames,G_UI_STRIDE)!=XST_SUCCESS)return XST_FAILURE;if(DisplaySetMode(&Display,&VMODE_1280x720)!=XST_SUCCESS)return XST_FAILURE;return DisplayStart(&Display);}
static void redraw(void){GUiRender(Frames[DrawFrame],&Measurement,Page,Periods,UiStatus,GCalibrationIsValid(&GCalibrationTable)?GCalibrationTable.version:"UNCALIBRATED",LastElapsedMs);if(DisplayChangeFrame(&Display,DrawFrame)==XST_SUCCESS)DrawFrame^=1U;}

static KeyEvent key_release_event(u32 index,double held_ms)
{
    if(index==0U)return held_ms<900.0?KEY_PAGE:KEY_NONE;
    if(index==1U)return held_ms<900.0?KEY_PERIOD:KEY_DIAGNOSTIC;
    if(index==2U)return held_ms<900.0?KEY_MEASURE:KEY_NONE;
    return KEY_NONE;
}

static KeyEvent key_poll(void)
{
    static u32 stable=0U,last_raw=0U,debounce[3]={0U,0U,0U},down=0U;static XTime pressed[3];
    XTime now;u32 i,raw=(~XGpio_DiscreteRead(&Keys,1))&7U;KeyEvent event=KEY_NONE;XTime_GetTime(&now);
    for(i=0U;i<3U;++i){
        u32 mask=1U<<i,changed=(raw^last_raw)&mask;
        if(changed)debounce[i]=0U;else if(debounce[i]<5U)++debounce[i];
        if(debounce[i]==5U&&((raw^stable)&mask)){
            stable^=mask;
            if(stable&mask){down|=mask;pressed[i]=now;}
            else if(down&mask){double ms=elapsed_ms(pressed[i],now);down&=~mask;if(event==KEY_NONE)event=key_release_event(i,ms);}
        }
    }
    last_raw=raw;return event;
}

static void handle_key(KeyEvent e){if(e==KEY_PAGE)Page=(Page==G_PAGE_TIME)?G_PAGE_SPECTRUM:G_PAGE_TIME;else if(e==KEY_PERIOD)Periods=(Periods==1U)?3U:1U;else if(e==KEY_MEASURE)capture_and_measure();else if(e==KEY_DIAGNOSTIC)Page=G_PAGE_DIAGNOSTIC;if(e!=KEY_NONE)redraw();}
static int uart_line(char *line,u32 size)
{
    static char b[96]; static u32 n=0U;
    if(!line||size==0U)return 0;
    while(XUartPs_IsReceiveData(UART_BASE)){
        char c=(char)XUartPs_ReadReg(UART_BASE,XUARTPS_FIFO_OFFSET);
        if(c=='\r'||c=='\n'){
            if(n){
                u32 copy=(n<size-1U)?n:size-1U;
                memcpy(line,b,copy);line[copy]='\0';n=0U;return 1;
            }
        }else if(n<sizeof(b)-1U)b[n++]=c;
    }
    return 0;
}
static void handle_command(const char *s)
{
    if(!strcmp(s,"MEASURE")){
        int rc=capture_and_measure();redraw();
        xil_printf(rc==XST_SUCCESS?"G_COMMAND_PASS command=MEASURE\r\n":"G_COMMAND_FAIL command=MEASURE\r\n");
    }else if(!strcmp(s,"CAL ZERO")){
        int rc=capture_zero_calibration();redraw();
        xil_printf(rc==XST_SUCCESS?"G_COMMAND_PASS command=CAL_ZERO\r\n":"G_COMMAND_FAIL command=CAL_ZERO\r\n");
    }else if(!strcmp(s,"PAGE TIME")){
        Page=G_PAGE_TIME;redraw();xil_printf("G_COMMAND_PASS command=PAGE_TIME\r\n");
    }else if(!strcmp(s,"PAGE SPECTRUM")){
        Page=G_PAGE_SPECTRUM;redraw();xil_printf("G_COMMAND_PASS command=PAGE_SPECTRUM\r\n");
    }else if(!strcmp(s,"PERIOD 1")){
        Periods=1U;redraw();xil_printf("G_COMMAND_PASS command=PERIOD_1\r\n");
    }else if(!strcmp(s,"PERIOD 3")){
        Periods=3U;redraw();xil_printf("G_COMMAND_PASS command=PERIOD_3\r\n");
    }else if(!strcmp(s,"STATUS")){
        printf("G_STATUS status=%s calibrated=%lu cal_version=%s page=%lu periods=%lu last_ms=%.3f cal_valid=%lu cal_crc=%08lX\r\n",UiStatus,(unsigned long)GCalibrationIsValid(&GCalibrationTable),GCalibrationIsValid(&GCalibrationTable)?GCalibrationTable.version:"UNCALIBRATED",(unsigned long)Page,(unsigned long)Periods,LastElapsedMs,(unsigned long)GCalibrationIsValid(&GCalibrationTable),(unsigned long)GCalibrationTable.crc32);
    }else xil_printf("G_COMMAND_ERROR command=%s\r\n",s);
}

int main(void)
{
    char command[96];memset(&Measurement,0,sizeof(Measurement));
    xil_printf("G_BOOT run_id=%s git=%s\r\n",G_BUILD_RUN_ID,G_BUILD_GIT_HEAD);
    printf("G_CALIBRATION cal_valid=%lu cal_version=%s cal_crc=%08lX\r\n",(unsigned long)GCalibrationIsValid(&GCalibrationTable),GCalibrationIsValid(&GCalibrationTable)?GCalibrationTable.version:"UNCALIBRATED",(unsigned long)GCalibrationTable.crc32);
    if(mr(R_VERSION)!=0x00030002U||m4_read(M4_R_VERSION)!=M4_VERSION_EXPECTED||init_dma(&DmaRaw,DMA_RAW_ID)||init_dma(&DmaFilter,DMA_FILTER_ID)||init_dma(&DmaFft,DMA_FFT_ID)){xil_printf("G_PLATFORM_INIT_FAIL m3=%08lx m4=%08lx\r\n",(unsigned long)mr(R_VERSION),(unsigned long)m4_read(M4_R_VERSION));return 1;}
    if(XGpio_Initialize(&Keys,KEY_GPIO_ID)!=XST_SUCCESS){xil_printf("G_KEY_INIT_FAIL\r\n");return 1;}XGpio_SetDataDirection(&Keys,1,7U);
    if(init_display()!=XST_SUCCESS){xil_printf("G_HDMI_INIT_FAIL\r\n");return 1;}xil_printf("G_HDMI_INIT_PASS mode=1280x720 buffers=2\r\n");
    redraw();capture_and_measure();redraw();xil_printf("G_READY commands=MEASURE|CAL_ZERO|STATUS|PAGE_TIME|PAGE_SPECTRUM|PERIOD_1|PERIOD_3 key1=short_page key2=short_period,long_diag key3=short_measure\r\n");
    for(;;){KeyEvent e=key_poll();if(e!=KEY_NONE)handle_key(e);if(uart_line(command,sizeof(command)))handle_command(command);usleep(5000U);}return 0;
}
