#include "xparameters.h"
#include "xaxidma.h"
#include "xscugic.h"
#include "xil_cache.h"
#include "xil_exception.h"
#include "xil_io.h"
#include "xil_printf.h"
#include "xstatus.h"
#include "m3_build_identity.h"
#include "m4_regs.h"
#include <stdint.h>
#include <string.h>

#if defined(XPAR_M3_TOP_0_S_AXI_BASEADDR)
# define M3_BASE XPAR_M3_TOP_0_S_AXI_BASEADDR
#elif defined(XPAR_M3_TOP_0_BASEADDR)
# define M3_BASE XPAR_M3_TOP_0_BASEADDR
#else
# error "Generated M3 control base macro missing"
#endif
#if defined(XPAR_M2_STREAM_SUBSYSTEM_0_S_AXI_BASEADDR)
# define M2_BASE XPAR_M2_STREAM_SUBSYSTEM_0_S_AXI_BASEADDR
#elif defined(XPAR_M2_STREAM_SUBSYSTEM_0_BASEADDR)
# define M2_BASE XPAR_M2_STREAM_SUBSYSTEM_0_BASEADDR
#else
# error "Generated frozen M2 control base macro missing"
#endif
#if !defined(XPAR_AXIDMA_0_DEVICE_ID)
# error "Generated AXI DMA device ID missing"
#endif
#if defined(XPAR_FABRIC_AXI_DMA_0_S2MM_INTROUT_INTR)
# define DMA_IRQ_ID XPAR_FABRIC_AXI_DMA_0_S2MM_INTROUT_INTR
#elif defined(XPAR_FABRIC_AXI_DMA_0_S2MM_INTROUT_VEC_ID)
# define DMA_IRQ_ID XPAR_FABRIC_AXI_DMA_0_S2MM_INTROUT_VEC_ID
#else
# error "Generated AXI DMA S2MM IRQ macro missing"
#endif

#define M3_VERSION_EXPECTED 0x00030002U
#define M2_MAGIC_EXPECTED   0x4D325A30U

#define R_VERSION       0x0000U
#define R_CAPABILITY    0x0004U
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
#define R_ACTIVE_SOURCE 0x004CU
#define R_ACTIVE_FORMAT 0x0050U
#define R_ACTIVE_COUNT  0x0054U
#define R_ACTIVE_DMA    0x0058U
#define R_PACKET_SEQ    0x005CU
#define R_SEEN          0x0060U
#define R_ENQUEUED      0x0064U
#define R_SENT          0x0068U
#define R_DROPPED       0x006CU
#define R_FIFO_LEVEL    0x0070U
#define R_FIFO_HWM      0x0074U
#define R_FIFO_WR       0x0078U
#define R_FIFO_RD       0x007CU
#define R_FIFO_OVF      0x0080U
#define R_OTR           0x0084U
#define R_ERROR_COUNT   0x0088U
#define R_LAST_ERROR    0x008CU
#define R_FIRST_LO      0x0090U
#define R_FIRST_HI      0x0094U
#define R_SAMPLE_LO     0x0098U
#define R_SAMPLE_HI     0x009CU
#define R_START_LO      0x00A0U
#define R_START_HI      0x00A4U
#define R_END_LO        0x00A8U
#define R_END_HI        0x00ACU
#define R_SNAPSHOT_GEN  0x00B0U
#define R_DAC_MODE      0x0100U
#define R_DAC_FIXED     0x0104U
#define R_DAC_LOW       0x0108U
#define R_DAC_HIGH      0x010CU
#define R_DAC_HALF      0x0110U
#define R_DAC_RAMP_MIN  0x0114U
#define R_DAC_RAMP_MAX  0x0118U
#define R_DAC_RAMP_STEP 0x011CU
#define R_DAC_RAMP_DIV  0x0120U
#define R_DAC_SINE_AMP  0x0124U
#define R_DAC_PHASE     0x0128U
#define R_DAC_STATUS    0x0140U
#define R_DAC_ACTIVE_MODE 0x0144U
#define R_DAC_ACTIVE_CODE 0x0148U
#define R_DAC_CONFIG_VER  0x014CU
#define R_DAC_UPDATES     0x0150U
#define R_DAC_ERRORS      0x0154U

#define CMD_COMMIT      0x01U
#define CMD_START       0x02U
#define CMD_ABORT       0x04U
#define CMD_SOFT_RESET  0x08U
#define CMD_SNAPSHOT    0x10U
#define CMD_DAC_COMMIT  0x0100U
#define CMD_DAC_START   0x0200U
#define CMD_DAC_STOP    0x0400U
#define CMD_DAC_FORCE_MID 0x0800U

#define ST_IDLE         0x001U
#define ST_PACKET_BUSY  0x002U
#define ST_PRODUCER     0x004U
#define ST_DONE         0x008U
#define ST_MMCM_LOCKED  0x010U
#define ST_FIFO_WR_BUSY 0x020U
#define ST_FIFO_RD_BUSY 0x040U
#define ST_CONFIG_VALID 0x080U
#define ST_COMMIT_BUSY  0x100U
#define ST_MUX_ADC      0x200U
#define ST_SOFT_RESET   0x1000U

#define SRC_EXTERNAL    0U
#define SRC_COUNTER     1U
#define SRC_FIXED       2U
#define SRC_PRBS        3U
#define FORMAT_RAW      0U
#define FORMAT_SIGNED   1U

#define DAC_MODE_FIXED_MID 0U
#define DAC_MODE_TWO_LEVEL 1U
#define DAC_MODE_RAMP      2U
#define DAC_MODE_SINE_LUT  3U
#define DAC_SAFE_MIN       0x1F00U
#define DAC_MID            0x2000U
#define DAC_SAFE_MAX       0x2100U
#define DAC_UPDATE_HZ      50000000U
#define DAC_DEFAULT_HALF_PERIOD 5000U
#define DAC_DEFAULT_RAMP_DIVIDER 5000U
#define DAC_DEFAULT_PHASE_STEP   85899U

#define DAC_ST_INIT_DONE  0x01U
#define DAC_ST_SAFE_MID   0x02U
#define DAC_ST_RUNNING    0x04U
#define DAC_ST_DYNAMIC    0x08U
#define DAC_ST_COMMIT_BUSY 0x10U

#define M3_MAX_SAMPLES  8192U
#define MAX_WORDS       M3_MAX_SAMPLES
#define GUARD_WORDS     16U
#define SLOT_WORDS      (GUARD_WORDS+MAX_WORDS+GUARD_WORDS)
#define SLOT_BYTES      (SLOT_WORDS*4U)
#define TOP_MARGIN      (1024U*1024U)
#define FRONT_GUARD     0x13579BDFU
#define REAR_GUARD      0x2468ACE0U
#define POISON          0xDEADBEEFU
#define WAIT_LIMIT      40000000U
#define SNAP_WAIT       1000000U
#define IRQ_ALL         (XAXIDMA_IRQ_IOC_MASK|XAXIDMA_IRQ_ERROR_MASK)

typedef enum { SLOT_FREE=0, SLOT_ARMED, SLOT_COMPLETE, SLOT_FAILED } slot_state_t;
typedef struct { uintptr_t base, payload; slot_state_t state; char name; } slot_t;
typedef struct {
    u32 generation,status,fatal,active_ver,source,format,count,dma_source,packet_seq;
    u32 seen,enqueued,sent,dropped,fifo_level,fifo_hwm,fifo_wr,fifo_rd,fifo_ovf,otr;
    u32 error_count,last_error,first_lo,first_hi,sample_lo,sample_hi,start_lo,start_hi,end_lo,end_hi;
    u32 dac_status,dac_mode,dac_code,dac_config_ver,dac_updates,dac_errors;
} snapshot_t;

static XAxiDma Dma;
static XScuGic Gic;
static slot_t Slots[3];
static volatile u32 IrqIoc,IrqErr,IrqUnknown,IrqAck,IrqLast;
static slot_t *LastSlot;
static u32 LastSamples;
static u32 ActiveM4Mode;

static inline void mw(u32 o,u32 v){Xil_Out32(M3_BASE+o,v);}
static inline u32 mr(u32 o){return Xil_In32(M3_BASE+o);}
static inline u32 m2r(u32 o){return Xil_In32(M2_BASE+o);}
static const char *m4_mode_name(u32 mode)
{
    static const char *names[4]={"RAW","DC_ONLY","FIR_ONLY","DC_FIR"};
    return (mode<4U)?names[mode]:"INVALID";
}

static int m4_wait_idle(void)
{
    u32 i;
    for(i=0;i<100000U;++i)if((m4_read(M4_R_STATUS)&(M4_ST_IDLE|M4_ST_CONTROL_BUSY))==M4_ST_IDLE)return XST_SUCCESS;
    return XST_FAILURE;
}

static int m4_set_mode(u32 mode)
{
    u32 before,before_active,i,active;
    if(mode>3U||m4_wait_idle()!=XST_SUCCESS)return XST_FAILURE;
    before=m4_read(M4_R_CONFIG_VERSION);
    before_active=m4_read(M4_R_ACTIVE_CONTROL)&3U;
    m4_write(M4_R_SHADOW_CONTROL,mode);
    m4_write(M4_R_COMMAND,M4_CMD_COMMIT);
    for(i=0;i<100000U;++i){
        active=m4_read(M4_R_ACTIVE_CONTROL)&3U;
        if(active==mode){
            if(mode==before_active||m4_read(M4_R_CONFIG_VERSION)!=before){
                ActiveM4Mode=mode;
                xil_printf("M4_MODE_COMMIT_PASS mode=%s config_version=%lu\r\n",m4_mode_name(mode),(unsigned long)m4_read(M4_R_CONFIG_VERSION));
                return XST_SUCCESS;
            }
        }
    }
    xil_printf("M4_MODE_COMMIT_FAIL requested=%s active=%lu status=%08lx errors=%08lx rejects=%lu\r\n",
        m4_mode_name(mode),(unsigned long)(m4_read(M4_R_ACTIVE_CONTROL)&3U),
        (unsigned long)m4_read(M4_R_STATUS),(unsigned long)m4_read(M4_R_ERROR_STICKY),
        (unsigned long)m4_read(M4_R_COMMIT_REJECT_COUNT));
    return XST_FAILURE;
}
static u32 prbs_next(u32 s){return ((s<<1)|(((s>>30)^(s>>27))&1U))&0x7FFFFFFFU;}
static u32 isqrt_u64(uint64_t value)
{
    uint64_t bit=1ULL<<62,result=0;
    while(bit>value)bit>>=2;
    while(bit){if(value>=result+bit){value-=result+bit;result=(result>>1)+bit;}else result>>=1;bit>>=2;}
    return (u32)result;
}

static int layout_slots(void)
{
    uint64_t lo=(uint64_t)XPAR_PS7_DDR_0_S_AXI_BASEADDR;
    uint64_t hi=(uint64_t)XPAR_PS7_DDR_0_S_AXI_HIGHADDR;
    uint64_t end=hi+1ULL,a;
    u32 i;
    if(end<=lo+TOP_MARGIN+3ULL*SLOT_BYTES)return XST_FAILURE;
    a=(end-TOP_MARGIN-3ULL*SLOT_BYTES)&~63ULL;
    if(a<lo||a+3ULL*SLOT_BYTES-1ULL>hi)return XST_FAILURE;
    for(i=0;i<3U;++i){Slots[i].base=(uintptr_t)(a+(uint64_t)i*SLOT_BYTES);Slots[i].payload=Slots[i].base+GUARD_WORDS*4U;Slots[i].state=SLOT_FREE;Slots[i].name=(i<2U)?(char)('A'+i):'S';}
    xil_printf("M3_DDR_SLOTS A=%08lx B=%08lx SACRIFICIAL=%08lx BYTES=%lu\r\n",(unsigned long)Slots[0].base,(unsigned long)Slots[1].base,(unsigned long)Slots[2].base,(unsigned long)SLOT_BYTES);
    return XST_SUCCESS;
}

static void slot_prepare(slot_t *s)
{
    volatile u32 *p=(volatile u32*)s->base;u32 i;
    for(i=0;i<GUARD_WORDS;++i)p[i]=FRONT_GUARD^i;
    for(i=0;i<MAX_WORDS;++i)p[GUARD_WORDS+i]=POISON;
    for(i=0;i<GUARD_WORDS;++i)p[GUARD_WORDS+MAX_WORDS+i]=REAR_GUARD^i;
    Xil_DCacheFlushRange((INTPTR)s->base,SLOT_BYTES);s->state=SLOT_ARMED;
}

static u16 formatted_expected(u16 raw,u32 format)
{
    if(format==FORMAT_SIGNED)return (u16)(int16_t)((int)raw-2048);
    return raw;
}

static int sample_container_valid(u32 v)
{
    return ((v&0xFFFC0000U)==0U)||((v&0xFFFC0000U)==0xFFFC0000U);
}

static int slot_verify(slot_t *s,u32 source,u32 format,u32 samples,u32 fixed,u32 seed,int exact)
{
    volatile u32 *p=(volatile u32*)s->base;u32 i,w,fail=0,state=seed?seed:1U,got18,exp18;u16 exp;
    int32_t sample_value,minv=131071,maxv=-131072;int64_t sum=0;uint64_t sumsq=0;u32 rms;
    Xil_DCacheInvalidateRange((INTPTR)s->base,SLOT_BYTES);
    for(i=0;i<GUARD_WORDS;++i)if(p[i]!=(FRONT_GUARD^i))++fail;
    for(i=0;i<samples;++i){w=p[GUARD_WORDS+i];got18=w&0x3ffffU;
        if(!sample_container_valid(w))++fail;
        if(exact){u16 raw;if(source==SRC_COUNTER)raw=(u16)(i&0xfffU);else if(source==SRC_FIXED)raw=(u16)(fixed&0xfffU);else {raw=(u16)(state&0xfffU);state=prbs_next(state);}exp=formatted_expected(raw,format);exp18=((u32)(int32_t)(int16_t)exp)&0x3ffffU;if(got18!=exp18){if(fail<5U)xil_printf("M4_MISMATCH i=%lu got=%05lx exp=%05lx\r\n",(unsigned long)i,(unsigned long)got18,(unsigned long)exp18);++fail;}}
        sample_value=(got18&0x20000U)?(int32_t)(got18|0xfffc0000U):(int32_t)got18;
        if(sample_value<minv)minv=sample_value;
        if(sample_value>maxv)maxv=sample_value;
        sum+=sample_value;sumsq+=(uint64_t)((int64_t)sample_value*(int64_t)sample_value);
    }
    for(i=samples;i<MAX_WORDS;++i)if(p[GUARD_WORDS+i]!=POISON)++fail;
    for(i=0;i<GUARD_WORDS;++i)if(p[GUARD_WORDS+MAX_WORDS+i]!=(REAR_GUARD^i))++fail;
    rms=isqrt_u64(sumsq/samples);
    xil_printf("M3_DATA_STATS slot=%c samples=%lu min=%ld max=%ld mean_x1000=%ld RMS_code=%lu peak_to_peak=%lu FFT_peak=HOST_ANALYZER_REQUIRED exact=%d guard_result=%s\r\n",
        s->name,(unsigned long)samples,(long)minv,(long)maxv,(long)((sum*1000LL)/(int64_t)samples),
        (unsigned long)rms,(unsigned long)(maxv-minv),exact,fail?"FAIL":"PASS");
    s->state=fail?SLOT_FAILED:SLOT_COMPLETE;return fail?XST_FAILURE:XST_SUCCESS;
}

static int take_snapshot(snapshot_t *s)
{
    u32 before=mr(R_SNAPSHOT_GEN),i;
    mw(R_COMMAND,CMD_SNAPSHOT);
    for(i=0;i<SNAP_WAIT&&mr(R_SNAPSHOT_GEN)==before;++i){}
    if(i==SNAP_WAIT)return XST_FAILURE;
    s->generation=mr(R_SNAPSHOT_GEN);s->status=mr(R_STATUS);s->fatal=mr(R_FATAL);s->active_ver=mr(R_ACTIVE_VER);
    s->source=mr(R_ACTIVE_SOURCE);s->format=mr(R_ACTIVE_FORMAT);s->count=mr(R_ACTIVE_COUNT);s->dma_source=mr(R_ACTIVE_DMA);s->packet_seq=mr(R_PACKET_SEQ);
    s->seen=mr(R_SEEN);s->enqueued=mr(R_ENQUEUED);s->sent=mr(R_SENT);s->dropped=mr(R_DROPPED);s->fifo_level=mr(R_FIFO_LEVEL);s->fifo_hwm=mr(R_FIFO_HWM);
    s->fifo_wr=mr(R_FIFO_WR);s->fifo_rd=mr(R_FIFO_RD);s->fifo_ovf=mr(R_FIFO_OVF);s->otr=mr(R_OTR);s->error_count=mr(R_ERROR_COUNT);s->last_error=mr(R_LAST_ERROR);
    s->first_lo=mr(R_FIRST_LO);s->first_hi=mr(R_FIRST_HI);s->sample_lo=mr(R_SAMPLE_LO);s->sample_hi=mr(R_SAMPLE_HI);s->start_lo=mr(R_START_LO);s->start_hi=mr(R_START_HI);s->end_lo=mr(R_END_LO);s->end_hi=mr(R_END_HI);
    s->dac_status=mr(R_DAC_STATUS);s->dac_mode=mr(R_DAC_ACTIVE_MODE);s->dac_code=mr(R_DAC_ACTIVE_CODE);
    s->dac_config_ver=mr(R_DAC_CONFIG_VER);s->dac_updates=mr(R_DAC_UPDATES);s->dac_errors=mr(R_DAC_ERRORS);
    return XST_SUCCESS;
}

static void print_status(void)
{
    snapshot_t s;if(take_snapshot(&s)!=XST_SUCCESS){xil_printf("M3_STATUS_FAIL snapshot_timeout\r\n");return;}
    xil_printf("M3_STATUS gen=%lu status=%08lx fatal=%08lx ver=%lu src=%lu fmt=%lu count=%lu dma=%lu seq=%lu\r\n",(unsigned long)s.generation,(unsigned long)s.status,(unsigned long)s.fatal,(unsigned long)s.active_ver,(unsigned long)s.source,(unsigned long)s.format,(unsigned long)s.count,(unsigned long)s.dma_source,(unsigned long)s.packet_seq);
    xil_printf("M3_COUNTS seen=%lu enqueued=%lu sent=%lu dropped=%lu level=%lu hwm=%lu wr=%lu rd=%lu ovf=%lu otr=%lu errors=%lu last=%lu\r\n",(unsigned long)s.seen,(unsigned long)s.enqueued,(unsigned long)s.sent,(unsigned long)s.dropped,(unsigned long)s.fifo_level,(unsigned long)s.fifo_hwm,(unsigned long)s.fifo_wr,(unsigned long)s.fifo_rd,(unsigned long)s.fifo_ovf,(unsigned long)s.otr,(unsigned long)s.error_count,(unsigned long)s.last_error);
    xil_printf("DAC_STATUS=%08lx DAC_MODE=%lu DAC_ACTIVE_CODE=%04lx DAC_CONFIG_VERSION=%lu DAC_UPDATE_COUNTER=%lu DAC_ERROR_STATUS=%08lx DAC_UPDATE_HZ=%u\r\n",
        (unsigned long)s.dac_status,(unsigned long)s.dac_mode,(unsigned long)s.dac_code,
        (unsigned long)s.dac_config_ver,(unsigned long)s.dac_updates,(unsigned long)s.dac_errors,DAC_UPDATE_HZ);
    xil_printf("M4_STATUS version=%08lx capability=%08lx mode=%s status=%08lx config_version=%lu errors=%08lx in=%lu out=%lu stalls=%lu max_stall=%lu sat_pos=%lu sat_neg=%lu debug_drop=%lu\r\n",
        (unsigned long)m4_read(M4_R_VERSION),(unsigned long)m4_read(M4_R_CAPABILITY),
        m4_mode_name(m4_read(M4_R_ACTIVE_CONTROL)&3U),(unsigned long)m4_read(M4_R_STATUS),
        (unsigned long)m4_read(M4_R_CONFIG_VERSION),(unsigned long)m4_read(M4_R_ERROR_STICKY),
        (unsigned long)m4_read(M4_R_INPUT_SAMPLE_COUNT),(unsigned long)m4_read(M4_R_OUTPUT_SAMPLE_COUNT),
        (unsigned long)m4_read(M4_R_INPUT_STALL_CYCLES),(unsigned long)m4_read(M4_R_MAX_STALL),
        (unsigned long)m4_read(M4_R_SAT_POS_COUNT),(unsigned long)m4_read(M4_R_SAT_NEG_COUNT),
        (unsigned long)m4_read(M4_R_DEBUG_DROP_COUNT));
}

static int wait_idle(void)
{
    u32 i,sr;snapshot_t s;
    for(i=0;i<1000U;++i){
        sr=XAxiDma_ReadReg(Dma.RegBase,XAXIDMA_RX_OFFSET+XAXIDMA_SR_OFFSET);
        if(take_snapshot(&s)==XST_SUCCESS&&s.fatal==0U&&(s.status&ST_IDLE)&&(s.status&ST_MMCM_LOCKED)&&
            !(s.status&(ST_PACKET_BUSY|ST_PRODUCER|ST_FIFO_WR_BUSY|ST_FIFO_RD_BUSY|ST_COMMIT_BUSY|ST_SOFT_RESET))&&
            !(m2r(0x002cU)&1U)&&!(sr&XAXIDMA_ERR_ALL_MASK)&&
            (sr&(XAXIDMA_IDLE_MASK|XAXIDMA_HALTED_MASK)))return XST_SUCCESS;
    }
    return XST_FAILURE;
}

static int commit_config(u32 source,u32 format,u32 samples,u32 discard,u32 fixed,u32 seed,u32 dma_source)
{
    snapshot_t b,a;u32 i;
    if(take_snapshot(&b)!=XST_SUCCESS)return XST_FAILURE;
    mw(R_SOURCE,source);mw(R_FORMAT,format);mw(R_SAMPLE_COUNT,samples);mw(R_DISCARD,discard);mw(R_FIXED,fixed);mw(R_PRBS,seed?seed:1U);mw(R_DMA_SOURCE,dma_source);mw(R_COMMAND,CMD_COMMIT);
    for(i=0;i<1000U;++i)if(take_snapshot(&a)==XST_SUCCESS&&a.active_ver!=b.active_ver&&a.source==source&&a.format==format&&a.count==samples&&a.dma_source==dma_source&&(a.status&ST_CONFIG_VALID))return XST_SUCCESS;
    return XST_FAILURE;
}

static int dac_wait(u32 required,u32 forbidden,snapshot_t *result)
{
    u32 i;snapshot_t s;
    for(i=0;i<1000U;++i){
        if(take_snapshot(&s)==XST_SUCCESS&&(s.dac_status&required)==required&&!(s.dac_status&forbidden)){
            if(result){*result=s;}
            return XST_SUCCESS;
        }
    }
    return XST_FAILURE;
}

static int dac_force_mid(void)
{
    snapshot_t s;mw(R_COMMAND,CMD_DAC_FORCE_MID);
    if(dac_wait(DAC_ST_INIT_DONE|DAC_ST_SAFE_MID,DAC_ST_RUNNING|DAC_ST_DYNAMIC|DAC_ST_COMMIT_BUSY,&s)!=XST_SUCCESS){
        xil_printf("DAC_FORCE_MID_FAIL\r\n");return XST_FAILURE;
    }
    xil_printf("DAC_FORCE_MID_PASS DAC_FIXED_CODE=%04x DAC_ACTIVE_CODE=%04lx\r\n",DAC_MID,(unsigned long)s.dac_code);
    return XST_SUCCESS;
}

static int dac_configure(u32 mode,u32 fixed,u32 low,u32 high,u32 half,u32 rmin,u32 rmax,u32 rstep,u32 rdiv,u32 amp,u32 phase)
{
    snapshot_t before,after;u32 i;
    if(mode>DAC_MODE_SINE_LUT||fixed!=DAC_MID||low<DAC_SAFE_MIN||high>DAC_SAFE_MAX||low>=high||half==0U||
       rmin<DAC_SAFE_MIN||rmax>DAC_SAFE_MAX||rmin>=rmax||rstep==0U||rstep>(rmax-rmin)||rdiv==0U||amp>0x100U||phase==0U)
        return XST_FAILURE;
    if(dac_force_mid()!=XST_SUCCESS||take_snapshot(&before)!=XST_SUCCESS)return XST_FAILURE;
    mw(R_DAC_MODE,mode);mw(R_DAC_FIXED,fixed);mw(R_DAC_LOW,low);mw(R_DAC_HIGH,high);mw(R_DAC_HALF,half);
    mw(R_DAC_RAMP_MIN,rmin);mw(R_DAC_RAMP_MAX,rmax);mw(R_DAC_RAMP_STEP,rstep);mw(R_DAC_RAMP_DIV,rdiv);
    mw(R_DAC_SINE_AMP,amp);mw(R_DAC_PHASE,phase);mw(R_COMMAND,CMD_DAC_COMMIT);
    for(i=0;i<1000U;++i){
        if(take_snapshot(&after)==XST_SUCCESS&&after.dac_config_ver!=before.dac_config_ver&&after.dac_mode==mode&&
           !(after.dac_status&(DAC_ST_RUNNING|DAC_ST_DYNAMIC|DAC_ST_COMMIT_BUSY))){
            xil_printf("DAC_CONFIG_PASS DAC_MODE=%lu DAC_LOW_CODE=%04lx DAC_HIGH_CODE=%04lx DAC_FIXED_CODE=%04lx DAC_HALF_PERIOD=%lu DAC_PHASE_STEP=%lu\r\n",
                (unsigned long)mode,(unsigned long)low,(unsigned long)high,(unsigned long)fixed,(unsigned long)half,(unsigned long)phase);
            return XST_SUCCESS;
        }
    }
    xil_printf("DAC_CONFIG_FAIL mode=%lu\r\n",(unsigned long)mode);dac_force_mid();return XST_FAILURE;
}

static int dac_start_safe(u32 mode,u32 low,u32 high)
{
    snapshot_t s;u32 expected_hz;
    if(dac_configure(mode,DAC_MID,low,high,DAC_DEFAULT_HALF_PERIOD,DAC_SAFE_MIN,DAC_SAFE_MAX,1U,
        DAC_DEFAULT_RAMP_DIVIDER,0x10U,DAC_DEFAULT_PHASE_STEP)!=XST_SUCCESS)return XST_FAILURE;
    if(mode==DAC_MODE_FIXED_MID)return dac_force_mid();
    mw(R_COMMAND,CMD_DAC_START);
    if(dac_wait(DAC_ST_INIT_DONE|DAC_ST_RUNNING|DAC_ST_DYNAMIC,DAC_ST_COMMIT_BUSY,&s)!=XST_SUCCESS){dac_force_mid();return XST_FAILURE;}
    if(mode==DAC_MODE_TWO_LEVEL)expected_hz=DAC_UPDATE_HZ/(2U*DAC_DEFAULT_HALF_PERIOD);
    else if(mode==DAC_MODE_SINE_LUT)expected_hz=1000U;
    else expected_hz=19U;
    xil_printf("DAC_START_PASS DAC_MODE=%lu DAC_UPDATE_HZ=%u DAC_LOW_CODE=%04lx DAC_HIGH_CODE=%04lx DAC_FIXED_CODE=%04x DAC_HALF_PERIOD=%u DAC_PHASE_STEP=%u DAC_EXPECTED_WAVE_HZ=%lu\r\n",
        (unsigned long)mode,DAC_UPDATE_HZ,(unsigned long)low,(unsigned long)high,DAC_MID,DAC_DEFAULT_HALF_PERIOD,
        DAC_DEFAULT_PHASE_STEP,(unsigned long)expected_hz);
    return XST_SUCCESS;
}

static int recover_path(void)
{
    u32 i;XAxiDma_IntrDisable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);mw(R_COMMAND,CMD_DAC_FORCE_MID|CMD_ABORT);XAxiDma_Reset(&Dma);
    for(i=0;i<WAIT_LIMIT&&!XAxiDma_ResetIsDone(&Dma);++i){}if(i==WAIT_LIMIT)return XST_FAILURE;
    mw(R_ERROR_W1C,0xffffffffU);mw(R_COMMAND,CMD_SOFT_RESET);
    for(i=0;i<1000U;++i){
        if(wait_idle()==XST_SUCCESS){
            mw(R_ERROR_W1C,0xffffffffU);
            if(wait_idle()==XST_SUCCESS)return dac_force_mid();
        }
        mw(R_ERROR_W1C,0xffffffffU);
    }
    return XST_FAILURE;
}

static void dma_isr(void *ref)
{
    XAxiDma *d=(XAxiDma*)ref;u32 irq=XAxiDma_IntrGetIrq(d,XAXIDMA_DEVICE_TO_DMA);IrqLast=irq;IrqAck=irq&IRQ_ALL;XAxiDma_IntrAckIrq(d,IrqAck,XAXIDMA_DEVICE_TO_DMA);
    if(irq&XAXIDMA_IRQ_ERROR_MASK)IrqErr=1U;else if(irq&XAXIDMA_IRQ_IOC_MASK)IrqIoc=1U;if(irq&~IRQ_ALL)IrqUnknown=1U;
}

static int irq_setup(void)
{
    XScuGic_Config *c=XScuGic_LookupConfig(XPAR_SCUGIC_SINGLE_DEVICE_ID);if(!c||XScuGic_CfgInitialize(&Gic,c,c->CpuBaseAddress)!=XST_SUCCESS)return XST_FAILURE;
    Xil_ExceptionInit();Xil_ExceptionRegisterHandler(XIL_EXCEPTION_ID_INT,(Xil_ExceptionHandler)XScuGic_InterruptHandler,&Gic);
    if(XScuGic_Connect(&Gic,DMA_IRQ_ID,(Xil_ExceptionHandler)dma_isr,&Dma)!=XST_SUCCESS)return XST_FAILURE;
    XScuGic_Enable(&Gic,DMA_IRQ_ID);Xil_ExceptionEnable();return XST_SUCCESS;
}

static slot_t *free_slot(u32 ordinal){slot_t *s=&Slots[ordinal&1U];if(s->state==SLOT_ARMED)return 0;s->state=SLOT_FREE;return s;}

static int capture_once(u32 source,u32 format,u32 samples,u32 discard,u32 fixed,u32 seed,int use_irq,u32 ordinal,int exact)
{
    slot_t *slot=free_slot(ordinal);snapshot_t before,after;u32 i,sr,bytes=samples*4U,stage=0U;int rc=XST_FAILURE;
    if(!slot||samples<2U||samples>M3_MAX_SAMPLES||(samples&1U))return XST_FAILURE;
    stage=1U;
    if(wait_idle()!=XST_SUCCESS)goto fail;
    /* Route ADC to S2MM while every producer is idle, before arming DMA. */
    stage=2U;
    if(commit_config(source,format,samples,discard,fixed,seed,1U)!=XST_SUCCESS)goto fail;
    m4_write(M4_R_COMMAND,M4_CMD_STATUS_CLEAR);
    if(m4_read(M4_R_INPUT_SAMPLE_COUNT)!=0U||m4_read(M4_R_OUTPUT_SAMPLE_COUNT)!=0U)goto fail;
    stage=3U;
    mw(R_ERROR_W1C,0xffffffffU);slot_prepare(slot);if(take_snapshot(&before)!=XST_SUCCESS)goto fail;
    IrqIoc=IrqErr=IrqUnknown=IrqAck=IrqLast=0U;XAxiDma_IntrAckIrq(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);
    if(use_irq)XAxiDma_IntrEnable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);else XAxiDma_IntrDisable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);
    stage=4U;
    if(XAxiDma_SimpleTransfer(&Dma,(UINTPTR)slot->payload,bytes,XAXIDMA_DEVICE_TO_DMA)!=XST_SUCCESS)goto fail;
    if(!XAxiDma_Busy(&Dma,XAXIDMA_DEVICE_TO_DMA))goto fail;
    stage=5U;
    mw(R_COMMAND,CMD_START);
    for(i=0;i<WAIT_LIMIT;++i){if(mr(R_FATAL)!=0U||IrqErr)goto fail;if(use_irq){if(IrqIoc)break;}else if(!XAxiDma_Busy(&Dma,XAXIDMA_DEVICE_TO_DMA))break;}
    XAxiDma_IntrDisable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);if(i==WAIT_LIMIT||XAxiDma_Busy(&Dma,XAXIDMA_DEVICE_TO_DMA))goto fail;
    stage=6U;
    sr=XAxiDma_ReadReg(Dma.RegBase,XAXIDMA_RX_OFFSET+XAXIDMA_SR_OFFSET);if(sr&XAXIDMA_ERR_ALL_MASK)goto fail;
    if(use_irq&&(!IrqIoc||IrqErr||IrqUnknown||!(IrqAck&XAXIDMA_IRQ_IOC_MASK)))goto fail;
    stage=7U;
    if(slot_verify(slot,source,format,samples,fixed,seed,exact)!=XST_SUCCESS)goto fail;
    stage=8U;
    if(take_snapshot(&after)!=XST_SUCCESS)goto fail;
    if(after.packet_seq!=before.packet_seq+1U||after.seen!=samples||after.enqueued!=samples||after.sent!=samples||after.dropped!=0U||after.fifo_ovf!=0U||after.otr!=0U||after.fatal!=0U||!(after.status&ST_IDLE))goto fail;
    if(m4_read(M4_R_INPUT_SAMPLE_COUNT)!=samples||m4_read(M4_R_OUTPUT_SAMPLE_COUNT)!=samples||
       m4_read(M4_R_INPUT_OVERFLOW_COUNT)!=0U||m4_read(M4_R_INPUT_DROP_COUNT)!=0U||
       m4_read(M4_R_DEBUG_DROP_COUNT)!=0U||m4_read(M4_R_ERROR_STICKY)!=0U)goto fail;
    LastSlot=slot;LastSamples=samples;slot->state=SLOT_COMPLETE;
    xil_printf("M3_CAPTURE_PASS slot=%c source=%lu format=%lu samples=%lu mode=%s seq=%lu hwm=%lu samples_seen=%lu samples_enqueued=%lu samples_sent=%lu samples_dropped=%lu FIFO_high_water=%lu OTR_count=%lu DMA_status=%08lx guard_result=PASS\r\n",
        slot->name,(unsigned long)source,(unsigned long)format,(unsigned long)samples,use_irq?"IRQ":"POLLING",
        (unsigned long)after.packet_seq,(unsigned long)after.fifo_hwm,(unsigned long)after.seen,
        (unsigned long)after.enqueued,(unsigned long)after.sent,(unsigned long)after.dropped,
        (unsigned long)after.fifo_hwm,(unsigned long)after.otr,(unsigned long)sr);
    rc=XST_SUCCESS;
fail:
    if(rc!=XST_SUCCESS){slot->state=SLOT_FAILED;xil_printf("M3_CAPTURE_FAIL slot=%c source=%lu samples=%lu stage=%lu fatal=%08lx last_error=%08lx status=%08lx dmasr=%08lx irq_last=%08lx irq_err=%lu\r\n",slot->name,(unsigned long)source,(unsigned long)samples,(unsigned long)stage,(unsigned long)mr(R_FATAL),(unsigned long)mr(R_LAST_ERROR),(unsigned long)mr(R_STATUS),(unsigned long)XAxiDma_ReadReg(Dma.RegBase,XAXIDMA_RX_OFFSET+XAXIDMA_SR_OFFSET),(unsigned long)IrqLast,(unsigned long)IrqErr);recover_path();}
    else {slot->state=SLOT_FREE;if(commit_config(source,format,samples,discard,fixed,seed,0U)!=XST_SUCCESS)rc=XST_FAILURE;}
    return rc;
}

static int selftest_counter(void){if(m4_set_mode(M4_MODE_RAW)!=XST_SUCCESS)return XST_FAILURE;if(capture_once(SRC_COUNTER,FORMAT_RAW,258U,3U,0,1U,0,0,1)!=XST_SUCCESS)return XST_FAILURE;if(capture_once(SRC_COUNTER,FORMAT_SIGNED,4096U,0,0,1U,1,1,1)!=XST_SUCCESS)return XST_FAILURE;xil_printf("M3_SELFTEST_COUNTER_PASS\r\n");return XST_SUCCESS;}
static int selftest_fixed(void){if(m4_set_mode(M4_MODE_RAW)!=XST_SUCCESS)return XST_FAILURE;if(capture_once(SRC_FIXED,FORMAT_RAW,258U,0,0x5a5U,1U,0,0,1)!=XST_SUCCESS)return XST_FAILURE;if(capture_once(SRC_FIXED,FORMAT_SIGNED,258U,0,0x055U,1U,1,1,1)!=XST_SUCCESS)return XST_FAILURE;xil_printf("M3_SELFTEST_FIXED_PASS\r\n");return XST_SUCCESS;}
static int selftest_prbs(void){if(m4_set_mode(M4_MODE_RAW)!=XST_SUCCESS)return XST_FAILURE;if(capture_once(SRC_PRBS,FORMAT_RAW,4096U,0,0,0x13579U,1,0,1)!=XST_SUCCESS)return XST_FAILURE;xil_printf("M3_SELFTEST_PRBS_PASS\r\n");return XST_SUCCESS;}

static int m4_capture_mode(u32 mode,u32 source,u32 samples,u32 ordinal)
{
    u32 format=(source==SRC_FIXED)?FORMAT_RAW:FORMAT_SIGNED;
    u32 fixed=(source==SRC_FIXED)?0x800U:0U;
    int exact=(mode==M4_MODE_RAW);
    if(m4_set_mode(mode)!=XST_SUCCESS)return XST_FAILURE;
    if(capture_once(source,format,samples,0U,fixed,0x13579U,1,ordinal,exact)!=XST_SUCCESS)return XST_FAILURE;
    xil_printf("M4_CAPTURE_PASS mode=%s source=%lu samples=%lu in=%lu out=%lu stalls=%lu max_stall=%lu sat_pos=%lu sat_neg=%lu errors=%08lx\r\n",
        m4_mode_name(mode),(unsigned long)source,(unsigned long)samples,
        (unsigned long)m4_read(M4_R_INPUT_SAMPLE_COUNT),(unsigned long)m4_read(M4_R_OUTPUT_SAMPLE_COUNT),
        (unsigned long)m4_read(M4_R_INPUT_STALL_CYCLES),(unsigned long)m4_read(M4_R_MAX_STALL),
        (unsigned long)m4_read(M4_R_SAT_POS_COUNT),(unsigned long)m4_read(M4_R_SAT_NEG_COUNT),
        (unsigned long)m4_read(M4_R_ERROR_STICKY));
    return XST_SUCCESS;
}

static int m4_board_digital(void)
{
    if(dac_force_mid()!=XST_SUCCESS)return XST_FAILURE;
    if(m4_capture_mode(M4_MODE_RAW,SRC_COUNTER,4096U,0U)!=XST_SUCCESS)return XST_FAILURE;
    if(m4_capture_mode(M4_MODE_DC_ONLY,SRC_FIXED,4096U,1U)!=XST_SUCCESS)return XST_FAILURE;
    if(m4_capture_mode(M4_MODE_FIR_ONLY,SRC_COUNTER,4096U,0U)!=XST_SUCCESS)return XST_FAILURE;
    if(m4_capture_mode(M4_MODE_DC_FIR,SRC_PRBS,4096U,1U)!=XST_SUCCESS)return XST_FAILURE;
    if(dac_force_mid()!=XST_SUCCESS)return XST_FAILURE;
    xil_printf("M4_BOARD_DIGITAL_PASS modes=4 DAC_SAFE_MID=1\r\n");return XST_SUCCESS;
}

static int stress_internal(void)
{
    u32 i;if(m4_set_mode(M4_MODE_RAW)!=XST_SUCCESS)return XST_FAILURE;for(i=0;i<100U;++i)if(capture_once(SRC_COUNTER,FORMAT_RAW,4096U,0,0,1U,1,i,1)!=XST_SUCCESS)return XST_FAILURE;
    for(i=0;i<16U;++i)if(capture_once(SRC_COUNTER,FORMAT_RAW,M3_MAX_SAMPLES,0,0,1U,1,i,1)!=XST_SUCCESS)return XST_FAILURE;
    xil_printf("M3_INTERNAL_STRESS_PASS captures=116\r\n");return XST_SUCCESS;
}

static int negative_active_command(u32 command,u32 expected_error_mask)
{
    slot_t *slot=&Slots[2];u32 i;int observed=0;snapshot_t snap;
    if(wait_idle()!=XST_SUCCESS||commit_config(SRC_COUNTER,FORMAT_RAW,M3_MAX_SAMPLES,0,0,1U,1U)!=XST_SUCCESS)return XST_FAILURE;
    mw(R_ERROR_W1C,0xffffffffU);slot_prepare(slot);XAxiDma_IntrDisable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);
    if(XAxiDma_SimpleTransfer(&Dma,(UINTPTR)slot->payload,M3_MAX_SAMPLES*4U,XAXIDMA_DEVICE_TO_DMA)!=XST_SUCCESS)return XST_FAILURE;
    mw(R_COMMAND,CMD_START);mw(R_COMMAND,command);
    if(expected_error_mask!=0U){for(i=0;i<SNAP_WAIT&&(mr(R_FATAL)&expected_error_mask)==0U;++i){}observed=(i!=SNAP_WAIT);}
    else {for(i=0;i<1000U;++i)if(take_snapshot(&snap)==XST_SUCCESS&&(snap.status&ST_IDLE)){observed=1;break;}}
    if(!observed){recover_path();return XST_FAILURE;}
    if(recover_path()!=XST_SUCCESS)return XST_FAILURE;
    slot->state=SLOT_FREE;return XST_SUCCESS;
}

static int negative_short_btt(void)
{
    const u32 samples=258U;slot_t *slot=&Slots[2];u32 i;
    if(wait_idle()!=XST_SUCCESS||commit_config(SRC_COUNTER,FORMAT_RAW,samples,0,0,1U,1U)!=XST_SUCCESS)return XST_FAILURE;
    mw(R_ERROR_W1C,0xffffffffU);slot_prepare(slot);IrqIoc=IrqErr=IrqUnknown=0;XAxiDma_IntrAckIrq(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);XAxiDma_IntrEnable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);
    if(XAxiDma_SimpleTransfer(&Dma,(UINTPTR)slot->payload,samples*4U-4U,XAXIDMA_DEVICE_TO_DMA)!=XST_SUCCESS)return XST_FAILURE;
    mw(R_COMMAND,CMD_START);for(i=0;i<WAIT_LIMIT&&!IrqErr;++i){}
    XAxiDma_IntrDisable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);
    if(i==WAIT_LIMIT||!IrqErr){recover_path();return XST_FAILURE;}
    if(recover_path()!=XST_SUCCESS)return XST_FAILURE;
    slot->state=SLOT_FREE;return XST_SUCCESS;
}

static int recovery_tests(void)
{
    u32 i;
    if(m4_set_mode(M4_MODE_RAW)!=XST_SUCCESS)return XST_FAILURE;
    if(wait_idle()!=XST_SUCCESS||commit_config(SRC_COUNTER,FORMAT_RAW,3U,0,0,1U,1U)!=XST_SUCCESS)return XST_FAILURE;
    mw(R_COMMAND,CMD_START);for(i=0;i<1000U&&mr(R_FATAL)==0U;++i){} /* odd count must reject */
    if(mr(R_FATAL)==0U||recover_path()!=XST_SUCCESS)return XST_FAILURE;
    if(negative_active_command(CMD_START,0x12U)!=XST_SUCCESS)return XST_FAILURE;
    if(negative_active_command(CMD_COMMIT,0x01U)!=XST_SUCCESS)return XST_FAILURE;
    if(negative_active_command(CMD_ABORT,0U)!=XST_SUCCESS)return XST_FAILURE;
    if(negative_short_btt()!=XST_SUCCESS)return XST_FAILURE;
    if(capture_once(SRC_COUNTER,FORMAT_RAW,258U,0,0,1U,0,0,1)!=XST_SUCCESS)return XST_FAILURE;
    if(recover_path()!=XST_SUCCESS)return XST_FAILURE;
    if(capture_once(SRC_FIXED,FORMAT_RAW,258U,0,0x5a5U,1U,1,1,1)!=XST_SUCCESS)return XST_FAILURE;
    xil_printf("M3_RECOVERY_PASS odd_reject=1 start_busy=1 commit_active=1 abort=1 short_btt=1 soft_reset=1 post_fatal=1\r\n");return XST_SUCCESS;
}

static void dump_last(u32 limit)
{
    volatile u32 *p;u32 i,w;if(!LastSlot){xil_printf("M3_DUMP_EMPTY\r\n");return;}if(limit==0U||limit>LastSamples)limit=LastSamples;p=(volatile u32*)LastSlot->payload;Xil_DCacheInvalidateRange((INTPTR)LastSlot->base,SLOT_BYTES);
    xil_printf("M3_DUMP_BEGIN slot=%c samples=%lu shown=%lu\r\n",LastSlot->name,(unsigned long)LastSamples,(unsigned long)limit);
    for(i=0;i<limit;++i){w=p[i];xil_printf("SAMPLE,%lu,%08lx\r\n",(unsigned long)i,(unsigned long)w);}xil_printf("M3_DUMP_END\r\n");
}

static u32 parse_u32(const char *s,int *ok)
{
    u32 v=0,base=10U,d;*ok=0;if(!s||!*s)return 0;if(s[0]=='0'&&(s[1]=='x'||s[1]=='X')){base=16U;s+=2;}while(*s){if(*s>='0'&&*s<='9')d=(u32)(*s-'0');else if(*s>='a'&&*s<='f')d=(u32)(*s-'a'+10);else if(*s>='A'&&*s<='F')d=(u32)(*s-'A'+10);else return 0;if(d>=base)return 0;v=v*base+d;++s;}*ok=1;return v;
}

static int read_line(char *buf,u32 n)
{
    u32 k=0;char c;for(;;){c=(char)inbyte();if(c=='\r'||c=='\n'){if(k){buf[k]=0;xil_printf("\r\n");return 1;}continue;}if((c==8||c==127)&&k){--k;xil_printf("\b \b");continue;}if(k+1U<n){buf[k++]=c;outbyte(c);}}
}

static void help(void)
{
    xil_printf("COMMANDS: STATUS M4_MODE_RAW M4_MODE_DC_ONLY M4_MODE_FIR_ONLY M4_MODE_DC_FIR M4_CAPTURE_RAW [samples] M4_CAPTURE_DC_ONLY [samples] M4_CAPTURE_FIR_ONLY [samples] M4_CAPTURE_DC_FIR [samples] M4_BOARD_DIGITAL DAC_STATUS DAC_MID DAC_TWO_LEVEL_1 DAC_TWO_LEVEL_2 DAC_TWO_LEVEL_3 DAC_RAMP_SAFE DAC_SINE_SAFE DAC_STOP DAC_FORCE_MID LOOPBACK_CAPTURE [samples] SELFTEST_COUNTER SELFTEST_FIXED SELFTEST_PRBS RAW_SMOKE [samples] RAW_CAPTURE [samples] STRESS RECOVERY DUMP [samples]\r\n");
}

static void dispatch(char *line)
{
    char *argv[8];u32 argc=0,samples=4096U;int ok=1,rc=XST_FAILURE;char *p=line;
    while(*p&&argc<8U){while(*p==' ')++p;if(!*p)break;argv[argc++]=p;while(*p&&*p!=' ')++p;if(*p)*p++=0;}
    if(!argc)return;
    if(!strcmp(argv[0],"STATUS")||!strcmp(argv[0],"DAC_STATUS")){print_status();return;}
    if(!strcmp(argv[0],"DUMP")){if(argc>1)samples=parse_u32(argv[1],&ok);dump_last(ok?samples:0U);return;}
    if(!strcmp(argv[0],"M4_MODE_RAW"))rc=m4_set_mode(M4_MODE_RAW);
    else if(!strcmp(argv[0],"M4_MODE_DC_ONLY"))rc=m4_set_mode(M4_MODE_DC_ONLY);
    else if(!strcmp(argv[0],"M4_MODE_FIR_ONLY"))rc=m4_set_mode(M4_MODE_FIR_ONLY);
    else if(!strcmp(argv[0],"M4_MODE_DC_FIR"))rc=m4_set_mode(M4_MODE_DC_FIR);
    else if(!strcmp(argv[0],"M4_CAPTURE_RAW")){if(argc>1)samples=parse_u32(argv[1],&ok);if(ok)rc=m4_capture_mode(M4_MODE_RAW,SRC_COUNTER,samples,0U);}
    else if(!strcmp(argv[0],"M4_CAPTURE_DC_ONLY")){if(argc>1)samples=parse_u32(argv[1],&ok);if(ok)rc=m4_capture_mode(M4_MODE_DC_ONLY,SRC_FIXED,samples,0U);}
    else if(!strcmp(argv[0],"M4_CAPTURE_FIR_ONLY")){if(argc>1)samples=parse_u32(argv[1],&ok);if(ok)rc=m4_capture_mode(M4_MODE_FIR_ONLY,SRC_COUNTER,samples,0U);}
    else if(!strcmp(argv[0],"M4_CAPTURE_DC_FIR")){if(argc>1)samples=parse_u32(argv[1],&ok);if(ok)rc=m4_capture_mode(M4_MODE_DC_FIR,SRC_PRBS,samples,0U);}
    else if(!strcmp(argv[0],"M4_BOARD_DIGITAL"))rc=m4_board_digital();
    else if(!strcmp(argv[0],"DAC_MID")||!strcmp(argv[0],"DAC_FORCE_MID"))rc=dac_force_mid();
    else if(!strcmp(argv[0],"DAC_STOP")){mw(R_COMMAND,CMD_DAC_STOP);rc=dac_wait(DAC_ST_INIT_DONE|DAC_ST_SAFE_MID,DAC_ST_RUNNING|DAC_ST_DYNAMIC|DAC_ST_COMMIT_BUSY,0);if(rc!=XST_SUCCESS)rc=dac_force_mid();}
    else if(!strcmp(argv[0],"DAC_TWO_LEVEL_1"))rc=dac_start_safe(DAC_MODE_TWO_LEVEL,0x1FF0U,0x2010U);
    else if(!strcmp(argv[0],"DAC_TWO_LEVEL_2"))rc=dac_start_safe(DAC_MODE_TWO_LEVEL,0x1FC0U,0x2040U);
    else if(!strcmp(argv[0],"DAC_TWO_LEVEL_3"))rc=dac_start_safe(DAC_MODE_TWO_LEVEL,0x1F00U,0x2100U);
    else if(!strcmp(argv[0],"DAC_RAMP_SAFE"))rc=dac_start_safe(DAC_MODE_RAMP,DAC_SAFE_MIN,DAC_SAFE_MAX);
    else if(!strcmp(argv[0],"DAC_SINE_SAFE"))rc=dac_start_safe(DAC_MODE_SINE_LUT,DAC_SAFE_MIN,DAC_SAFE_MAX);
    else if(!strcmp(argv[0],"LOOPBACK_CAPTURE")){
        if(argc>1)samples=parse_u32(argv[1],&ok);
        xil_printf("STIMULUS_SOURCE=AN9767_DAC1 DAC_CONNECTOR=J20 ACTIVE_ADC_INPUT=AN9238_AD1 ADC_FS_HZ=50000000 ADC_CAPTURE_PHASE=0 SAMPLES_PER_PKT=%lu PACKET_COUNT=1\r\n",(unsigned long)samples);
        if(ok&&dac_start_safe(DAC_MODE_TWO_LEVEL,0x1FF0U,0x2010U)==XST_SUCCESS)
            rc=capture_once(SRC_EXTERNAL,FORMAT_RAW,samples,32U,0,1U,1,0,0);
        if(dac_force_mid()!=XST_SUCCESS)rc=XST_FAILURE;
    }
    else if(!strcmp(argv[0],"SELFTEST_COUNTER"))rc=selftest_counter();
    else if(!strcmp(argv[0],"SELFTEST_FIXED"))rc=selftest_fixed();
    else if(!strcmp(argv[0],"SELFTEST_PRBS"))rc=selftest_prbs();
    else if(!strcmp(argv[0],"RAW_SMOKE")||!strcmp(argv[0],"RAW_CAPTURE")){if(argc>1)samples=parse_u32(argv[1],&ok);if(ok)rc=capture_once(SRC_EXTERNAL,FORMAT_RAW,samples,32U,0,1U,1,0,0);if(rc==XST_SUCCESS)xil_printf(!strcmp(argv[0],"RAW_SMOKE")?"M3_RAW_SMOKE_DATA_READY DAC_SAFE_MID_REQUIRED\r\n":"M3_RAW_CAPTURE_DATA_READY\r\n");}
    else if(!strcmp(argv[0],"STRESS"))rc=stress_internal();
    else if(!strcmp(argv[0],"RECOVERY"))rc=recovery_tests();
    else {help();return;}
    xil_printf(rc==XST_SUCCESS?"M3_COMMAND_PASS command=%s\r\n":"M3_COMMAND_FAIL command=%s\r\n",argv[0]);
}

int main(void)
{
    XAxiDma_Config *dc;char line[160];
    xil_printf("\r\nM3_SW_BOOT RUN_ID=%s Git_HEAD=%s source_manifest_hash=%s\r\nSTIMULUS_SOURCE=AN9767_DAC1 DAC_CONNECTOR=J20 ACTIVE_ADC_INPUT=AN9238_AD1\r\n",M3_BUILD_RUN_ID,M3_BUILD_GIT_HEAD,M3_BUILD_SOURCE_MANIFEST_HASH);Xil_DCacheEnable();
    if(mr(R_VERSION)!=M3_VERSION_EXPECTED||m2r(0x0000U)!=M2_MAGIC_EXPECTED||m4_read(M4_R_VERSION)!=M4_VERSION_EXPECTED){xil_printf("M3_HW_ID_FAIL m3=%08lx m2=%08lx m4=%08lx\r\n",(unsigned long)mr(R_VERSION),(unsigned long)m2r(0x0000U),(unsigned long)m4_read(M4_R_VERSION));return 1;}
    if(layout_slots()!=XST_SUCCESS){xil_printf("M3_SLOT_LAYOUT_FAIL\r\n");return 1;}
    dc=XAxiDma_LookupConfig(XPAR_AXIDMA_0_DEVICE_ID);if(!dc||XAxiDma_CfgInitialize(&Dma,dc)!=XST_SUCCESS||XAxiDma_HasSg(&Dma)||irq_setup()!=XST_SUCCESS){xil_printf("M3_PLATFORM_INIT_FAIL\r\n");return 1;}
    XAxiDma_IntrDisable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);mw(R_ERROR_W1C,0xffffffffU);
    if(dac_force_mid()!=XST_SUCCESS){xil_printf("M3_DAC_SAFE_BOOT_FAIL\r\n");return 1;}
    ActiveM4Mode=m4_read(M4_R_ACTIVE_CONTROL)&3U;
    if(m4_set_mode(M4_MODE_RAW)!=XST_SUCCESS){xil_printf("M4_SAFE_RAW_BOOT_FAIL\r\n");return 1;}
    xil_printf("M3_PLATFORM_INIT_PASS capability=%08lx max_samples=%u header_words=0 adc_fs_hz=50000000\r\n",(unsigned long)mr(R_CAPABILITY),M3_MAX_SAMPLES);help();
    for(;;){xil_printf("M3> ");if(read_line(line,sizeof(line)))dispatch(line);}
}
