#include "xparameters.h"
#include "xaxidma.h"
#include "xscugic.h"
#include "xil_cache.h"
#include "xil_exception.h"
#include "xil_io.h"
#include "xil_printf.h"
#include "xstatus.h"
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

#define M3_VERSION_EXPECTED 0x00030001U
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

#define CMD_COMMIT      0x01U
#define CMD_START       0x02U
#define CMD_ABORT       0x04U
#define CMD_SOFT_RESET  0x08U
#define CMD_SNAPSHOT    0x10U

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

#define SRC_EXTERNAL    0U
#define SRC_COUNTER     1U
#define SRC_FIXED       2U
#define SRC_PRBS        3U
#define FORMAT_RAW      0U
#define FORMAT_SIGNED   1U

#define M3_MAX_SAMPLES  8192U
#define MAX_WORDS       (M3_MAX_SAMPLES/2U)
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
} snapshot_t;

static XAxiDma Dma;
static XScuGic Gic;
static slot_t Slots[3];
static volatile u32 IrqIoc,IrqErr,IrqUnknown,IrqAck,IrqLast;
static slot_t *LastSlot;
static u32 LastSamples;

static inline void mw(u32 o,u32 v){Xil_Out32(M3_BASE+o,v);}
static inline u32 mr(u32 o){return Xil_In32(M3_BASE+o);}
static inline u32 m2r(u32 o){return Xil_In32(M2_BASE+o);}
static u32 prbs_next(u32 s){return ((s<<1)|(((s>>30)^(s>>27))&1U))&0x7FFFFFFFU;}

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

static int sample_container_valid(u16 v,u32 format)
{
    if(format==FORMAT_RAW)return (v&0xE000U)==0U;
    return ((v&0xF000U)==0U)||((v&0xF000U)==0xF000U);
}

static int slot_verify(slot_t *s,u32 source,u32 format,u32 samples,u32 fixed,u32 seed,int exact)
{
    volatile u32 *p=(volatile u32*)s->base;u32 i,w,fail=0,state=seed?seed:1U;u16 got,exp;u16 minv=0xffffU,maxv=0;uint64_t sum=0;
    Xil_DCacheInvalidateRange((INTPTR)s->base,SLOT_BYTES);
    for(i=0;i<GUARD_WORDS;++i)if(p[i]!=(FRONT_GUARD^i))++fail;
    for(i=0;i<samples;++i){w=p[GUARD_WORDS+(i>>1)];got=(u16)((i&1U)?(w>>16):(w&0xffffU));
        if(!sample_container_valid(got,format))++fail;
        if(exact){u16 raw;if(source==SRC_COUNTER)raw=(u16)(i&0xfffU);else if(source==SRC_FIXED)raw=(u16)(fixed&0xfffU);else {raw=(u16)(state&0xfffU);state=prbs_next(state);}exp=formatted_expected(raw,format);if(got!=exp){if(fail<5U)xil_printf("M3_MISMATCH i=%lu got=%04x exp=%04x\r\n",(unsigned long)i,got,exp);++fail;}}
        if(got<minv)minv=got;
        if(got>maxv)maxv=got;
        sum+=got;
    }
    for(i=samples/2U;i<MAX_WORDS;++i)if(p[GUARD_WORDS+i]!=POISON)++fail;
    for(i=0;i<GUARD_WORDS;++i)if(p[GUARD_WORDS+MAX_WORDS+i]!=(REAR_GUARD^i))++fail;
    xil_printf("M3_DATA_STATS slot=%c samples=%lu min=%u max=%u mean_x1000=%lu exact=%d\r\n",s->name,(unsigned long)samples,minv,maxv,(unsigned long)((sum*1000ULL)/samples),exact);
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
    return XST_SUCCESS;
}

static void print_status(void)
{
    snapshot_t s;if(take_snapshot(&s)!=XST_SUCCESS){xil_printf("M3_STATUS_FAIL snapshot_timeout\r\n");return;}
    xil_printf("M3_STATUS gen=%lu status=%08lx fatal=%08lx ver=%lu src=%lu fmt=%lu count=%lu dma=%lu seq=%lu\r\n",(unsigned long)s.generation,(unsigned long)s.status,(unsigned long)s.fatal,(unsigned long)s.active_ver,(unsigned long)s.source,(unsigned long)s.format,(unsigned long)s.count,(unsigned long)s.dma_source,(unsigned long)s.packet_seq);
    xil_printf("M3_COUNTS seen=%lu enqueued=%lu sent=%lu dropped=%lu level=%lu hwm=%lu wr=%lu rd=%lu ovf=%lu otr=%lu errors=%lu last=%lu\r\n",(unsigned long)s.seen,(unsigned long)s.enqueued,(unsigned long)s.sent,(unsigned long)s.dropped,(unsigned long)s.fifo_level,(unsigned long)s.fifo_hwm,(unsigned long)s.fifo_wr,(unsigned long)s.fifo_rd,(unsigned long)s.fifo_ovf,(unsigned long)s.otr,(unsigned long)s.error_count,(unsigned long)s.last_error);
}

static int wait_idle(void)
{
    u32 i;snapshot_t s;
    for(i=0;i<1000U;++i){if(take_snapshot(&s)==XST_SUCCESS&&(s.status&ST_IDLE)&&(s.status&ST_MMCM_LOCKED)&&!(s.status&(ST_PACKET_BUSY|ST_PRODUCER|ST_FIFO_WR_BUSY|ST_FIFO_RD_BUSY|ST_COMMIT_BUSY))&&!(m2r(0x002cU)&1U)&&!XAxiDma_Busy(&Dma,XAXIDMA_DEVICE_TO_DMA))return XST_SUCCESS;}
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

static int recover_path(void)
{
    u32 i;XAxiDma_IntrDisable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);mw(R_COMMAND,CMD_ABORT);XAxiDma_Reset(&Dma);
    for(i=0;i<WAIT_LIMIT&&!XAxiDma_ResetIsDone(&Dma);++i){}if(i==WAIT_LIMIT)return XST_FAILURE;
    mw(R_ERROR_W1C,0xffffffffU);mw(R_COMMAND,CMD_SOFT_RESET);
    for(i=0;i<1000U;++i)if(wait_idle()==XST_SUCCESS){mw(R_ERROR_W1C,0xffffffffU);return XST_SUCCESS;}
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
    slot_t *slot=free_slot(ordinal);snapshot_t before,after;u32 i,sr,bytes=samples*2U;int rc=XST_FAILURE;
    if(!slot||samples<2U||samples>M3_MAX_SAMPLES||(samples&1U))return XST_FAILURE;
    if(wait_idle()!=XST_SUCCESS)goto fail;
    /* Route ADC to S2MM while every producer is idle, before arming DMA. */
    if(commit_config(source,format,samples,discard,fixed,seed,1U)!=XST_SUCCESS)goto fail;
    mw(R_ERROR_W1C,0xffffffffU);slot_prepare(slot);if(take_snapshot(&before)!=XST_SUCCESS)goto fail;
    IrqIoc=IrqErr=IrqUnknown=IrqAck=IrqLast=0U;XAxiDma_IntrAckIrq(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);
    if(use_irq)XAxiDma_IntrEnable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);else XAxiDma_IntrDisable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);
    if(XAxiDma_SimpleTransfer(&Dma,(UINTPTR)slot->payload,bytes,XAXIDMA_DEVICE_TO_DMA)!=XST_SUCCESS)goto fail;
    if(!XAxiDma_Busy(&Dma,XAXIDMA_DEVICE_TO_DMA))goto fail;
    mw(R_COMMAND,CMD_START);
    for(i=0;i<WAIT_LIMIT;++i){if(mr(R_FATAL)!=0U||IrqErr)goto fail;if(use_irq){if(IrqIoc)break;}else if(!XAxiDma_Busy(&Dma,XAXIDMA_DEVICE_TO_DMA))break;}
    XAxiDma_IntrDisable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);if(i==WAIT_LIMIT||XAxiDma_Busy(&Dma,XAXIDMA_DEVICE_TO_DMA))goto fail;
    sr=XAxiDma_ReadReg(Dma.RegBase,XAXIDMA_RX_OFFSET+XAXIDMA_SR_OFFSET);if(sr&XAXIDMA_ERR_ALL_MASK)goto fail;
    if(use_irq&&(!IrqIoc||IrqErr||IrqUnknown||!(IrqAck&XAXIDMA_IRQ_IOC_MASK)))goto fail;
    if(slot_verify(slot,source,format,samples,fixed,seed,exact)!=XST_SUCCESS)goto fail;
    if(take_snapshot(&after)!=XST_SUCCESS)goto fail;
    if(after.packet_seq!=before.packet_seq+1U||after.seen!=samples||after.enqueued!=samples||after.sent!=samples||after.dropped!=0U||after.fifo_ovf!=0U||after.otr!=0U||after.fatal!=0U||!(after.status&ST_IDLE))goto fail;
    LastSlot=slot;LastSamples=samples;slot->state=SLOT_COMPLETE;
    xil_printf("M3_CAPTURE_PASS slot=%c source=%lu format=%lu samples=%lu mode=%s seq=%lu hwm=%lu\r\n",slot->name,(unsigned long)source,(unsigned long)format,(unsigned long)samples,use_irq?"IRQ":"POLLING",(unsigned long)after.packet_seq,(unsigned long)after.fifo_hwm);
    rc=XST_SUCCESS;
fail:
    if(rc!=XST_SUCCESS){slot->state=SLOT_FAILED;xil_printf("M3_CAPTURE_FAIL slot=%c source=%lu samples=%lu fatal=%08lx dmasr=%08lx\r\n",slot->name,(unsigned long)source,(unsigned long)samples,(unsigned long)mr(R_FATAL),(unsigned long)XAxiDma_ReadReg(Dma.RegBase,XAXIDMA_RX_OFFSET+XAXIDMA_SR_OFFSET));recover_path();}
    else {slot->state=SLOT_FREE;if(commit_config(source,format,samples,discard,fixed,seed,0U)!=XST_SUCCESS)rc=XST_FAILURE;}
    return rc;
}

static int selftest_counter(void){if(capture_once(SRC_COUNTER,FORMAT_RAW,258U,3U,0,1U,0,0,1)!=XST_SUCCESS)return XST_FAILURE;if(capture_once(SRC_COUNTER,FORMAT_SIGNED,4096U,0,0,1U,1,1,1)!=XST_SUCCESS)return XST_FAILURE;xil_printf("M3_SELFTEST_COUNTER_PASS\r\n");return XST_SUCCESS;}
static int selftest_fixed(void){if(capture_once(SRC_FIXED,FORMAT_RAW,258U,0,0x5a5U,1U,0,0,1)!=XST_SUCCESS)return XST_FAILURE;if(capture_once(SRC_FIXED,FORMAT_SIGNED,258U,0,0x055U,1U,1,1,1)!=XST_SUCCESS)return XST_FAILURE;xil_printf("M3_SELFTEST_FIXED_PASS\r\n");return XST_SUCCESS;}
static int selftest_prbs(void){if(capture_once(SRC_PRBS,FORMAT_RAW,4096U,0,0,0x13579U,1,0,1)!=XST_SUCCESS)return XST_FAILURE;xil_printf("M3_SELFTEST_PRBS_PASS\r\n");return XST_SUCCESS;}

static int stress_internal(void)
{
    u32 i;for(i=0;i<100U;++i)if(capture_once(SRC_COUNTER,FORMAT_RAW,4096U,0,0,1U,1,i,1)!=XST_SUCCESS)return XST_FAILURE;
    for(i=0;i<16U;++i)if(capture_once(SRC_COUNTER,FORMAT_RAW,M3_MAX_SAMPLES,0,0,1U,1,i,1)!=XST_SUCCESS)return XST_FAILURE;
    xil_printf("M3_INTERNAL_STRESS_PASS captures=116\r\n");return XST_SUCCESS;
}

static int negative_active_command(u32 command,u32 expected_error_mask)
{
    slot_t *slot=&Slots[2];u32 i;int observed=0;snapshot_t snap;
    if(wait_idle()!=XST_SUCCESS||commit_config(SRC_COUNTER,FORMAT_RAW,M3_MAX_SAMPLES,0,0,1U,1U)!=XST_SUCCESS)return XST_FAILURE;
    mw(R_ERROR_W1C,0xffffffffU);slot_prepare(slot);XAxiDma_IntrDisable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);
    if(XAxiDma_SimpleTransfer(&Dma,(UINTPTR)slot->payload,M3_MAX_SAMPLES*2U,XAXIDMA_DEVICE_TO_DMA)!=XST_SUCCESS)return XST_FAILURE;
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
    if(XAxiDma_SimpleTransfer(&Dma,(UINTPTR)slot->payload,samples*2U-4U,XAXIDMA_DEVICE_TO_DMA)!=XST_SUCCESS)return XST_FAILURE;
    mw(R_COMMAND,CMD_START);for(i=0;i<WAIT_LIMIT&&!IrqErr;++i){}
    XAxiDma_IntrDisable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);
    if(i==WAIT_LIMIT||!IrqErr){recover_path();return XST_FAILURE;}
    if(recover_path()!=XST_SUCCESS)return XST_FAILURE;
    slot->state=SLOT_FREE;return XST_SUCCESS;
}

static int recovery_tests(void)
{
    u32 i;
    if(wait_idle()!=XST_SUCCESS||commit_config(SRC_COUNTER,FORMAT_RAW,3U,0,0,1U,1U)!=XST_SUCCESS)return XST_FAILURE;
    mw(R_COMMAND,CMD_START);for(i=0;i<1000U&&mr(R_FATAL)==0U;++i){} /* odd count must reject */
    if(mr(R_FATAL)==0U||recover_path()!=XST_SUCCESS)return XST_FAILURE;
    if(negative_active_command(CMD_START,0x12U)!=XST_SUCCESS)return XST_FAILURE;
    if(negative_active_command(CMD_COMMIT,0x01U)!=XST_SUCCESS)return XST_FAILURE;
    if(negative_active_command(CMD_ABORT,0U)!=XST_SUCCESS)return XST_FAILURE;
    if(negative_short_btt()!=XST_SUCCESS)return XST_FAILURE;
    if(capture_once(SRC_COUNTER,FORMAT_RAW,258U,0,0,1U,0,0,1)!=XST_SUCCESS)return XST_FAILURE;
    mw(R_COMMAND,CMD_SOFT_RESET);if(recover_path()!=XST_SUCCESS)return XST_FAILURE;
    if(capture_once(SRC_FIXED,FORMAT_RAW,258U,0,0x5a5U,1U,1,1,1)!=XST_SUCCESS)return XST_FAILURE;
    xil_printf("M3_RECOVERY_PASS odd_reject=1 start_busy=1 commit_active=1 abort=1 short_btt=1 soft_reset=1 post_fatal=1\r\n");return XST_SUCCESS;
}

static void dump_last(u32 limit)
{
    volatile u32 *p;u32 i,w;if(!LastSlot){xil_printf("M3_DUMP_EMPTY\r\n");return;}if(limit==0U||limit>LastSamples)limit=LastSamples;p=(volatile u32*)LastSlot->payload;Xil_DCacheInvalidateRange((INTPTR)LastSlot->base,SLOT_BYTES);
    xil_printf("M3_DUMP_BEGIN slot=%c samples=%lu shown=%lu\r\n",LastSlot->name,(unsigned long)LastSamples,(unsigned long)limit);
    for(i=0;i<limit;++i){w=p[i>>1];xil_printf("SAMPLE,%lu,%04x\r\n",(unsigned long)i,(unsigned)((i&1U)?(w>>16):(w&0xffffU)));}xil_printf("M3_DUMP_END\r\n");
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
    xil_printf("COMMANDS: SELFTEST_COUNTER SELFTEST_FIXED SELFTEST_PRBS RAW_SMOKE [samples] RAW_CAPTURE [samples] EXTERNAL_STIMULUS <samples> <tx_hz> <atten_mdB> <mode> <waveform> STRESS RECOVERY DUMP [samples] STATUS\r\n");
}

static void dispatch(char *line)
{
    char *argv[8];u32 argc=0,samples=4096U;int ok=1,rc=XST_FAILURE;char *p=line;
    while(*p&&argc<8U){while(*p==' ')++p;if(!*p)break;argv[argc++]=p;while(*p&&*p!=' ')++p;if(*p)*p++=0;}
    if(!argc)return;
    if(!strcmp(argv[0],"STATUS")){print_status();return;}
    if(!strcmp(argv[0],"DUMP")){if(argc>1)samples=parse_u32(argv[1],&ok);dump_last(ok?samples:0U);return;}
    if(!strcmp(argv[0],"SELFTEST_COUNTER"))rc=selftest_counter();
    else if(!strcmp(argv[0],"SELFTEST_FIXED"))rc=selftest_fixed();
    else if(!strcmp(argv[0],"SELFTEST_PRBS"))rc=selftest_prbs();
    else if(!strcmp(argv[0],"RAW_SMOKE")||!strcmp(argv[0],"RAW_CAPTURE")){if(argc>1)samples=parse_u32(argv[1],&ok);if(ok)rc=capture_once(SRC_EXTERNAL,FORMAT_RAW,samples,32U,0,1U,1,0,0);if(rc==XST_SUCCESS)xil_printf(!strcmp(argv[0],"RAW_SMOKE")?"M3_RAW_SMOKE_DATA_READY AD9361_TX1_STATE=OFF_OR_MAX_ATTENUATION_REQUIRED\r\n":"M3_RAW_CAPTURE_DATA_READY\r\n");}
    else if(!strcmp(argv[0],"EXTERNAL_STIMULUS")){u32 tx,att;int ok_samples,ok_tx,ok_att;if(argc!=6U){xil_printf("M3_EXTERNAL_STIMULUS_REJECTED required=samples,tx_hz,atten_mdB,mode,waveform\r\n");return;}samples=parse_u32(argv[1],&ok_samples);tx=parse_u32(argv[2],&ok_tx);att=parse_u32(argv[3],&ok_att);if(!ok_samples||!ok_tx||!ok_att){xil_printf("M3_EXTERNAL_STIMULUS_REJECTED invalid_numeric_parameter\r\n");return;}xil_printf("AD9361_TX1_FREQUENCY_HZ=%lu AD9361_TX1_ATTENUATION_MDB=%lu AD9361_TX1_MODE=%s AD9361_TX1_WAVEFORM_OR_SOURCE=%s\r\n",(unsigned long)tx,(unsigned long)att,argv[4],argv[5]);rc=capture_once(SRC_EXTERNAL,FORMAT_RAW,samples,32U,0,1U,1,0,0);if(rc==XST_SUCCESS)xil_printf("M3_EXTERNAL_STIMULUS_DATA_READY\r\n");}
    else if(!strcmp(argv[0],"STRESS"))rc=stress_internal();
    else if(!strcmp(argv[0],"RECOVERY"))rc=recovery_tests();
    else {help();return;}
    xil_printf(rc==XST_SUCCESS?"M3_COMMAND_PASS command=%s\r\n":"M3_COMMAND_FAIL command=%s\r\n",argv[0]);
}

int main(void)
{
    XAxiDma_Config *dc;char line[160];
    xil_printf("\r\nM3_SW_BOOT\r\nAD9361_TX1_STATE=UNTOUCHED_BY_SOFTWARE\r\n");Xil_DCacheEnable();
    if(mr(R_VERSION)!=M3_VERSION_EXPECTED||m2r(0x0000U)!=M2_MAGIC_EXPECTED){xil_printf("M3_HW_ID_FAIL m3=%08lx m2=%08lx\r\n",(unsigned long)mr(R_VERSION),(unsigned long)m2r(0x0000U));return 1;}
    if(layout_slots()!=XST_SUCCESS){xil_printf("M3_SLOT_LAYOUT_FAIL\r\n");return 1;}
    dc=XAxiDma_LookupConfig(XPAR_AXIDMA_0_DEVICE_ID);if(!dc||XAxiDma_CfgInitialize(&Dma,dc)!=XST_SUCCESS||XAxiDma_HasSg(&Dma)||irq_setup()!=XST_SUCCESS){xil_printf("M3_PLATFORM_INIT_FAIL\r\n");return 1;}
    XAxiDma_IntrDisable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);mw(R_ERROR_W1C,0xffffffffU);
    xil_printf("M3_PLATFORM_INIT_PASS capability=%08lx max_samples=%u header_words=0 adc_fs_hz=50000000\r\n",(unsigned long)mr(R_CAPABILITY),M3_MAX_SAMPLES);help();
    for(;;){xil_printf("M3> ");if(read_line(line,sizeof(line)))dispatch(line);}
}
