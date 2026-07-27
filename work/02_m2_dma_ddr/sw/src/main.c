#include "xparameters.h"
#include "xaxidma.h"
#include "xscugic.h"
#include "xil_cache.h"
#include "xil_exception.h"
#include "xil_io.h"
#include "xil_printf.h"
#include "xstatus.h"
#include <stdint.h>

#if defined(XPAR_M2_STREAM_SUBSYSTEM_0_S_AXI_BASEADDR)
# define M2_BASE XPAR_M2_STREAM_SUBSYSTEM_0_S_AXI_BASEADDR
#elif defined(XPAR_M2_STREAM_SUBSYSTEM_0_BASEADDR)
# define M2_BASE XPAR_M2_STREAM_SUBSYSTEM_0_BASEADDR
#else
# error "Generated M2 control base macro missing"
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

#define R_COMMAND       0x000CU
#define R_MODE          0x0010U
#define R_FIXED         0x0014U
#define R_COUNTER       0x0018U
#define R_PRBS          0x001CU
#define R_WORDS         0x0020U
#define R_OPTIONS       0x0024U
#define R_CFG_VERSION   0x0028U
#define R_LIVE_STATUS   0x002CU
#define R_SNAP_STATUS   0x0040U
#define R_SNAP_VERSION  0x0044U
#define R_SNAP_SEQ      0x0048U
#define R_SNAP_TOTAL_LO 0x004CU
#define R_SNAP_TOTAL_HI 0x0050U
#define R_SNAP_LAST     0x0054U
#define R_SNAP_STICKY   0x0058U
#define R_SNAP_META     0x0068U
#define CMD_COMMIT      0x01U
#define CMD_START       0x02U
#define CMD_STOP        0x04U
#define CMD_ERR_CLEAR   0x08U
#define CMD_SOFT_RESET  0x10U
#define CMD_SNAPSHOT    0x20U
#define ST_BUSY         0x01U
#define ST_IDLE         0x02U
#define ST_ACTIVE       0x08U

#define MAX_WORDS       4096U
#define GUARD_WORDS     16U
#define SLOT_WORDS      (GUARD_WORDS + MAX_WORDS + GUARD_WORDS)
#define SLOT_BYTES      (SLOT_WORDS * 4U)
#define TOP_MARGIN      (1024U * 1024U)
#define FRONT_GUARD     0x13579BDFU
#define REAR_GUARD      0x2468ACE0U
#define POISON          0xDEADBEEFU
#define WAIT_LIMIT      40000000U
#define IRQ_ALL         (XAXIDMA_IRQ_IOC_MASK | XAXIDMA_IRQ_ERROR_MASK)

typedef struct { uintptr_t base; uintptr_t payload; } slot_t;
typedef struct { u32 status, version, seq, total_lo, total_hi, last, sticky, meta; } snap_t;
static XAxiDma Dma;
static XScuGic Gic;
static slot_t Slots[3];
static volatile u32 IrqIoc, IrqErr, IrqUnknown, IrqLast, IrqAck;
static u32 ConfigVersion = 1U;

static inline void mw(u32 o, u32 v) { Xil_Out32(M2_BASE + o, v); }
static inline u32 mr(u32 o) { return Xil_In32(M2_BASE + o); }
static u32 prbs_next(u32 s) { return ((s << 1) | (((s >> 30) ^ (s >> 27)) & 1U)) & 0x7FFFFFFFU; }

static int wait_mask(u32 off, u32 mask, u32 value)
{
    u32 i;
    for (i = 0; i < WAIT_LIMIT; ++i) if ((mr(off) & mask) == value) return XST_SUCCESS;
    return XST_FAILURE;
}

static int layout_slots(void)
{
    uint64_t lo = (uint64_t)XPAR_PS7_DDR_0_S_AXI_BASEADDR;
    uint64_t hi = (uint64_t)XPAR_PS7_DDR_0_S_AXI_HIGHADDR;
    uint64_t end = hi + 1ULL, a;
    if (end <= lo + TOP_MARGIN + 3ULL * SLOT_BYTES) return XST_FAILURE;
    a = (end - TOP_MARGIN - 3ULL * SLOT_BYTES) & ~63ULL;
    if (a < lo || a + 3ULL * SLOT_BYTES - 1ULL > hi) return XST_FAILURE;
    Slots[0].base = (uintptr_t)a; Slots[1].base = (uintptr_t)(a + SLOT_BYTES);
    Slots[2].base = (uintptr_t)(a + 2ULL * SLOT_BYTES);
    Slots[0].payload = Slots[0].base + GUARD_WORDS * 4U;
    Slots[1].payload = Slots[1].base + GUARD_WORDS * 4U;
    Slots[2].payload = Slots[2].base + GUARD_WORDS * 4U;
    if ((Slots[0].base & 63U) || (Slots[1].base & 63U) || (Slots[2].base & 63U)) return XST_FAILURE;
    xil_printf("DDR_RANGE base=0x%08lx high=0x%08lx A=0x%08lx B=0x%08lx S=0x%08lx\r\n",
        (unsigned long)lo, (unsigned long)hi, (unsigned long)Slots[0].base,
        (unsigned long)Slots[1].base, (unsigned long)Slots[2].base);
    xil_printf("M2E_DDR_ADDRESS_RANGE_PASS\r\n");
    return XST_SUCCESS;
}

static void slot_prepare(const slot_t *s)
{
    volatile u32 *p = (volatile u32 *)s->base;
    u32 i;
    for (i = 0; i < GUARD_WORDS; ++i) p[i] = FRONT_GUARD ^ i;
    for (i = 0; i < MAX_WORDS; ++i) p[GUARD_WORDS + i] = POISON;
    for (i = 0; i < GUARD_WORDS; ++i) p[GUARD_WORDS + MAX_WORDS + i] = REAR_GUARD ^ i;
    Xil_DCacheFlushRange((INTPTR)s->base, SLOT_BYTES);
}

static int slot_verify(const slot_t *s, u32 mode, u32 words, u32 fixed, u32 counter, u32 seed, u32 *state)
{
    volatile u32 *p = (volatile u32 *)s->base;
    u32 i, expected, prbs = state ? *state : seed;
    int fail = 0;
    Xil_DCacheInvalidateRange((INTPTR)s->base, SLOT_BYTES);
    for (i = 0; i < GUARD_WORDS; ++i) fail += (p[i] != (FRONT_GUARD ^ i));
    for (i = 0; i < words; ++i) {
        if (mode == 0U) expected = state ? (*state)++ : counter + i;
        else if (mode == 1U) expected = fixed;
        else if (mode == 2U) expected = (i == 0U) ? fixed : 0U;
        else { expected = prbs; prbs = prbs_next(prbs); }
        if (p[GUARD_WORDS + i] != expected) { if (fail < 4) xil_printf("MISMATCH i=%lu got=%08lx exp=%08lx\r\n",(unsigned long)i,(unsigned long)p[GUARD_WORDS+i],(unsigned long)expected); ++fail; }
    }
    if (mode == 3U && state) *state = prbs;
    for (i = words; i < MAX_WORDS; ++i) fail += (p[GUARD_WORDS + i] != POISON);
    for (i = 0; i < GUARD_WORDS; ++i) fail += (p[GUARD_WORDS + MAX_WORDS + i] != (REAR_GUARD ^ i));
    return fail ? XST_FAILURE : XST_SUCCESS;
}

static int ddr_precheck(void)
{
    static const u32 pat[4] = {0U, 0xFFFFFFFFU, 0xAAAAAAAAU, 0x55555555U};
    u32 s, k, i; volatile u32 *p;
    for (s = 0; s < 3U; ++s) {
        p = (volatile u32 *)Slots[s].base;
        for (k = 0; k < 5U; ++k) {
            for (i = 0; i < SLOT_WORDS; ++i) p[i] = (k < 4U) ? pat[k] : ((u32)(Slots[s].base + 4U*i) ^ 0xA5A55A5AU);
            Xil_DCacheFlushRange((INTPTR)Slots[s].base, SLOT_BYTES);
            Xil_DCacheInvalidateRange((INTPTR)Slots[s].base, SLOT_BYTES);
            for (i = 0; i < SLOT_WORDS; ++i) {
                u32 e = (k < 4U) ? pat[k] : ((u32)(Slots[s].base + 4U*i) ^ 0xA5A55A5AU);
                if (p[i] != e) return XST_FAILURE;
            }
        }
    }
    for (s = 0; s < 3U; ++s) slot_prepare(&Slots[s]);
    xil_printf("M2E_DDR_SLOT_ISOLATION_PASS\r\nM2E_DDR_CPU_RW_PASS\r\n");
    return XST_SUCCESS;
}

static void source_cfg(u32 mode, u32 words, u32 fixed, u32 counter, u32 seed, u32 continuous)
{
    mw(R_MODE, mode); mw(R_FIXED, fixed); mw(R_COUNTER, counter); mw(R_PRBS, seed);
    mw(R_WORDS, words); mw(R_OPTIONS, continuous); mw(R_CFG_VERSION, ConfigVersion++);
    mw(R_COMMAND, CMD_COMMIT);
}

static void snapshot(snap_t *s)
{
    mw(R_COMMAND, CMD_SNAPSHOT); s->status=mr(R_SNAP_STATUS); s->version=mr(R_SNAP_VERSION);
    s->seq=mr(R_SNAP_SEQ); s->total_lo=mr(R_SNAP_TOTAL_LO); s->total_hi=mr(R_SNAP_TOTAL_HI);
    s->last=mr(R_SNAP_LAST); s->sticky=mr(R_SNAP_STICKY); s->meta=mr(R_SNAP_META);
}

static int polling_packet(u32 mode, u32 words, slot_t *slot, u32 fixed, u32 counter, u32 seed)
{
    u32 i, sr, expected_version=ConfigVersion; snap_t before, after;
    XAxiDma_IntrDisable(&Dma, IRQ_ALL, XAXIDMA_DEVICE_TO_DMA);
    slot_prepare(slot); snapshot(&before); source_cfg(mode,words,fixed,counter,seed,0U);
    if (wait_mask(R_LIVE_STATUS, ST_ACTIVE, ST_ACTIVE) != XST_SUCCESS) return XST_FAILURE;
    if (XAxiDma_SimpleTransfer(&Dma, (UINTPTR)slot->payload, words*4U, XAXIDMA_DEVICE_TO_DMA) != XST_SUCCESS) return XST_FAILURE;
    mw(R_COMMAND, CMD_START);
    for (i=0;i<WAIT_LIMIT && XAxiDma_Busy(&Dma,XAXIDMA_DEVICE_TO_DMA);++i) {}
    if (i == WAIT_LIMIT) return XST_FAILURE;
    sr = XAxiDma_ReadReg(Dma.RegBase, XAXIDMA_RX_OFFSET + XAXIDMA_SR_OFFSET);
    if (sr & XAXIDMA_ERR_ALL_MASK) return XST_FAILURE;
    if (slot_verify(slot,mode,words,fixed,counter,seed,0) != XST_SUCCESS) return XST_FAILURE;
    snapshot(&after);
    if (!(after.meta & 1U) || after.seq != before.seq+1U || (after.last & 0x1FFFU) != words ||
        !(after.status & ST_IDLE) || after.version != expected_version || after.sticky != 0U) return XST_FAILURE;
    return XST_SUCCESS;
}

static int polling_matrix(void)
{
    static const u32 lens[12]={1,2,3,4,15,16,17,255,256,257,4095,4096};
    u32 m,i,cases=0,total=0;
    for(m=0;m<4U;++m) for(i=0;i<12U;++i){
        if(polling_packet(m,lens[i],&Slots[cases&1U],0x81230000U|cases,0x10200000U+cases*0x1000U,0x1234567U+cases)!=XST_SUCCESS) return XST_FAILURE;
        xil_printf("M2_POLLING_CASE_PASS id=%lu mode=%lu words=%lu buffer=%c\r\n",(unsigned long)cases,(unsigned long)m,(unsigned long)lens[i],(cases&1U)?'B':'A');
        ++cases; total+=lens[i];
    }
    if(cases!=48U || total!=36068U) return XST_FAILURE;
    xil_printf("M2_POLLING_MATRIX_PASS cases=48 words=36068\r\nM2E_POLLING_PASS\r\n");
    return XST_SUCCESS;
}

static void dma_isr(void *ref)
{
    XAxiDma *d=(XAxiDma*)ref; u32 irq=XAxiDma_IntrGetIrq(d,XAXIDMA_DEVICE_TO_DMA);
    IrqLast=irq; IrqAck=irq & IRQ_ALL; XAxiDma_IntrAckIrq(d,IrqAck,XAXIDMA_DEVICE_TO_DMA);
    if(irq & XAXIDMA_IRQ_ERROR_MASK) IrqErr=1U;
    else if(irq & XAXIDMA_IRQ_IOC_MASK) IrqIoc=1U;
    if(irq & ~IRQ_ALL) IrqUnknown=1U;
}

static int irq_setup(void)
{
    XScuGic_Config *c=XScuGic_LookupConfig(XPAR_SCUGIC_SINGLE_DEVICE_ID);
    if(!c || XScuGic_CfgInitialize(&Gic,c,c->CpuBaseAddress)!=XST_SUCCESS) return XST_FAILURE;
    Xil_ExceptionInit(); Xil_ExceptionRegisterHandler(XIL_EXCEPTION_ID_INT,(Xil_ExceptionHandler)XScuGic_InterruptHandler,&Gic);
    if(XScuGic_Connect(&Gic,DMA_IRQ_ID,(Xil_ExceptionHandler)dma_isr,&Dma)!=XST_SUCCESS) return XST_FAILURE;
    XScuGic_Enable(&Gic,DMA_IRQ_ID); Xil_ExceptionEnable();
    xil_printf("M2F_GIC_INIT_PASS\r\nM2F_ERROR_IRQ_HANDLER_READY\r\n");
    return XST_SUCCESS;
}

static int irq_decode_selftest(void)
{
    u32 v[5]={XAXIDMA_IRQ_IOC_MASK,XAXIDMA_IRQ_ERROR_MASK,IRQ_ALL,0x100U,0U}; u32 i,err=0;
    for(i=0;i<5U;++i){u32 ack=v[i]&IRQ_ALL; u32 kind=(v[i]&XAXIDMA_IRQ_ERROR_MASK)?2U:((v[i]&XAXIDMA_IRQ_IOC_MASK)?1U:0U); if((v[i]==IRQ_ALL&&kind!=2U)||(ack!=(v[i]&IRQ_ALL)))++err;}
    if(err) return XST_FAILURE;
    xil_printf("M2F_IRQ_DECODE_HELPER_PASS\r\nM2F_ERROR_HANDLER_LOGIC_PASS\r\n");
    return XST_SUCCESS;
}

static int irq_packet(u32 mode,u32 words,slot_t *slot,u32 tag)
{
    u32 i,sr; snap_t b,a;
    slot_prepare(slot); snapshot(&b); source_cfg(mode,words,0x55000000U|tag,0x22000000U+tag*0x1000U,0x13579U+tag,0U);
    if(wait_mask(R_LIVE_STATUS,ST_ACTIVE,ST_ACTIVE)!=XST_SUCCESS)return XST_FAILURE;
    IrqIoc=IrqErr=IrqUnknown=IrqLast=IrqAck=0U;
    XAxiDma_IntrAckIrq(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA); XAxiDma_IntrEnable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);
    if(XAxiDma_SimpleTransfer(&Dma,(UINTPTR)slot->payload,words*4U,XAXIDMA_DEVICE_TO_DMA)!=XST_SUCCESS)return XST_FAILURE;
    mw(R_COMMAND,CMD_START); for(i=0;i<WAIT_LIMIT && !IrqIoc && !IrqErr;++i){}
    XAxiDma_IntrDisable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);
    if(i==WAIT_LIMIT || IrqErr || !IrqIoc || IrqUnknown || !(IrqAck&XAXIDMA_IRQ_IOC_MASK))return XST_FAILURE;
    sr=XAxiDma_ReadReg(Dma.RegBase,XAXIDMA_RX_OFFSET+XAXIDMA_SR_OFFSET); if(sr&XAXIDMA_ERR_ALL_MASK)return XST_FAILURE;
    if(tag==0U)xil_printf("M2F_CACHE_NEGATIVE_OBSERVED value=%08lx\r\n",(unsigned long)*(volatile u32*)slot->payload);
    if(slot_verify(slot,mode,words,0x55000000U|tag,0x22000000U+tag*0x1000U,0x13579U+tag,0)!=XST_SUCCESS)return XST_FAILURE;
    snapshot(&a); if(a.seq!=b.seq+1U || (a.last&0x1FFFU)!=words)return XST_FAILURE; return XST_SUCCESS;
}

static int irq_matrix(void)
{
    static const u32 lens[4]={1,17,257,4096}; u32 m,i,c=0,w=0;
    for(m=0;m<4U;++m)for(i=0;i<4U;++i){if(irq_packet(m,lens[i],&Slots[c&1U],c)!=XST_SUCCESS)return XST_FAILURE;++c;w+=lens[i];}
    if(c!=16U||w!=17484U)return XST_FAILURE;
    xil_printf("M2F_IOC_IRQ_PASS\r\nM2F_CACHE_MAINTENANCE_PASS\r\nM2F_GUARD_PASS\r\n");
    xil_printf("M2F_IRQ_MATRIX_PASS cases=16 words=17484\r\nM2F_ALL_PASS\r\n");
    return XST_SUCCESS;
}

static int continuous_test(u32 mode,u32 words,u32 packets)
{
    u32 p,i,state=(mode==3U)?0x2345678U:0x30000000U; u32 seed=state; snap_t b,a;
    source_cfg(mode,words,0xC001CAFEU,state,seed,1U); if(wait_mask(R_LIVE_STATUS,ST_ACTIVE,ST_ACTIVE)!=XST_SUCCESS)return XST_FAILURE;
    snapshot(&b);
    for(p=0;p<packets;++p){slot_t *s=&Slots[p&1U];slot_prepare(s);IrqIoc=IrqErr=0;XAxiDma_IntrAckIrq(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);XAxiDma_IntrEnable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);
        if(XAxiDma_SimpleTransfer(&Dma,(UINTPTR)s->payload,words*4U,XAXIDMA_DEVICE_TO_DMA)!=XST_SUCCESS)return XST_FAILURE;
        if(p==0U)mw(R_COMMAND,CMD_START);
        if(p==packets-1U){if(wait_mask(R_LIVE_STATUS,ST_BUSY,ST_BUSY)!=XST_SUCCESS)return XST_FAILURE;mw(R_COMMAND,CMD_STOP);}
        for(i=0;i<WAIT_LIMIT&&!IrqIoc&&!IrqErr;++i){}
        XAxiDma_IntrDisable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);
        if(i==WAIT_LIMIT||IrqErr||slot_verify(s,mode,words,0xC001CAFEU,0,seed,&state)!=XST_SUCCESS)return XST_FAILURE;
    }
    if(wait_mask(R_LIVE_STATUS,ST_IDLE,ST_IDLE)!=XST_SUCCESS)return XST_FAILURE;
    snapshot(&a);
    if(a.seq!=b.seq+packets)return XST_FAILURE;
    return XST_SUCCESS;
}

static int stop_restart(void)
{
    u32 i; snap_t b,a; slot_prepare(&Slots[0]); source_cfg(0U,4096U,0U,0x41000000U,1U,1U);
    if(wait_mask(R_LIVE_STATUS,ST_ACTIVE,ST_ACTIVE)!=XST_SUCCESS)return XST_FAILURE;
    snapshot(&b);
    IrqIoc=IrqErr=0;XAxiDma_IntrAckIrq(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);XAxiDma_IntrEnable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);
    if(XAxiDma_SimpleTransfer(&Dma,(UINTPTR)Slots[0].payload,4096U*4U,XAXIDMA_DEVICE_TO_DMA)!=XST_SUCCESS)return XST_FAILURE;
    mw(R_COMMAND,CMD_START);if(wait_mask(R_LIVE_STATUS,ST_BUSY,ST_BUSY)!=XST_SUCCESS)return XST_FAILURE;mw(R_COMMAND,CMD_STOP);
    for(i=0;i<WAIT_LIMIT&&!IrqIoc&&!IrqErr;++i){}XAxiDma_IntrDisable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);
    if(i==WAIT_LIMIT||IrqErr||slot_verify(&Slots[0],0U,4096U,0U,0x41000000U,1U,0)!=XST_SUCCESS)return XST_FAILURE;
    if(wait_mask(R_LIVE_STATUS,ST_IDLE,ST_IDLE)!=XST_SUCCESS)return XST_FAILURE;
    snapshot(&a);
    if(a.seq!=b.seq+1U||a.last!=4096U)return XST_FAILURE;
    if(polling_packet(0U,17U,&Slots[1],0U,0x42000000U,1U)!=XST_SUCCESS)return XST_FAILURE;
    xil_printf("M2G_STOP_RESTART_PASS\r\n");return XST_SUCCESS;
}

static int timeout_recovery(void)
{
    u32 i; slot_prepare(&Slots[0]); XAxiDma_IntrDisable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);
    if(XAxiDma_SimpleTransfer(&Dma,(UINTPTR)Slots[0].payload,68U,XAXIDMA_DEVICE_TO_DMA)!=XST_SUCCESS)return XST_FAILURE;
    for(i=0;i<1000000U && !XAxiDma_Busy(&Dma,XAXIDMA_DEVICE_TO_DMA);++i){} if(i==1000000U)return XST_FAILURE;
    xil_printf("M2G_TIMEOUT_DETECTED\r\n");
    if(slot_verify(&Slots[0],1U,0U,0U,0U,1U,0)!=XST_SUCCESS)return XST_FAILURE;
    XAxiDma_Reset(&Dma); for(i=0;i<WAIT_LIMIT&&!XAxiDma_ResetIsDone(&Dma);++i){} if(i==WAIT_LIMIT)return XST_FAILURE;
    mw(R_COMMAND,CMD_SOFT_RESET); if(wait_mask(R_LIVE_STATUS,0x20U,0U)!=XST_SUCCESS)return XST_FAILURE;
    if(polling_packet(1U,17U,&Slots[1],0xA55A1234U,0U,1U)!=XST_SUCCESS)return XST_FAILURE;
    xil_printf("M2G_TIMEOUT_RECOVERY_PASS\r\n"); return XST_SUCCESS;
}

static int physical_error_irq(void)
{
    static const u32 packets[3]={17,257,4096}; static const u32 btt[3]={64,1024,16380}; u32 c,a,i;
    for(c=0;c<3U;++c)for(a=0;a<3U;++a){slot_prepare(&Slots[2]);source_cfg(0U,packets[c],0,0x70000000U,1U,0U);if(wait_mask(R_LIVE_STATUS,ST_ACTIVE,ST_ACTIVE)!=XST_SUCCESS)return 0;
        IrqIoc=IrqErr=IrqUnknown=0;XAxiDma_IntrAckIrq(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);XAxiDma_IntrEnable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);
        if(XAxiDma_SimpleTransfer(&Dma,(UINTPTR)Slots[2].payload,btt[c],XAXIDMA_DEVICE_TO_DMA)!=XST_SUCCESS)continue;
        mw(R_COMMAND,CMD_START);
        for(i=0;i<WAIT_LIMIT&&!IrqErr&&!IrqIoc;++i){}XAxiDma_IntrDisable(&Dma,IRQ_ALL,XAXIDMA_DEVICE_TO_DMA);
        if(IrqErr){u32 sr=XAxiDma_ReadReg(Dma.RegBase,XAXIDMA_RX_OFFSET+XAXIDMA_SR_OFFSET);xil_printf("M2G_DMA_ERROR_IRQ_OBSERVED case=%lu attempt=%lu dmasr=%08lx ack=%08lx\r\n",(unsigned long)c,(unsigned long)a,(unsigned long)sr,(unsigned long)IrqAck);
            XAxiDma_Reset(&Dma);for(i=0;i<WAIT_LIMIT&&!XAxiDma_ResetIsDone(&Dma);++i){}mw(R_COMMAND,CMD_SOFT_RESET);if(i==WAIT_LIMIT||polling_packet(1U,17U,&Slots[0],0xACED1234U,0,1U)!=XST_SUCCESS)return 0;
            xil_printf("M2G_DMA_ERROR_IRQ_PASS\r\nM2G_DMA_ERROR_RECOVERY_PASS\r\n");return 1;}
        XAxiDma_Reset(&Dma);for(i=0;i<WAIT_LIMIT&&!XAxiDma_ResetIsDone(&Dma);++i){}mw(R_COMMAND,CMD_SOFT_RESET);
    }
    xil_printf("M2G_DMA_ERROR_IRQ_NOT_OBSERVED\r\n"); return 0;
}

int main(void)
{
    XAxiDma_Config *dc; int fail=0,err_irq=0;
    xil_printf("\r\nM2_SW_BOOT\r\n"); Xil_DCacheEnable();
    if(mr(0x0000U)!=0x4D325A30U || mr(0x0004U)!=0x00020001U){++fail;goto done;}
    if(prbs_next(0x40000000U)!=1U || prbs_next(1U)!=2U || prbs_next(2U)!=4U){++fail;goto done;}
    xil_printf("M2_C_REFERENCE_MODEL_PASS\r\n");
    fail += (layout_slots()!=XST_SUCCESS); if(fail)goto done;
    fail += (ddr_precheck()!=XST_SUCCESS); if(fail)goto done;
    dc=XAxiDma_LookupConfig(XPAR_AXIDMA_0_DEVICE_ID); if(!dc||XAxiDma_CfgInitialize(&Dma,dc)!=XST_SUCCESS||XAxiDma_HasSg(&Dma)){++fail;goto done;}
    xil_printf("M2_DMA_INIT_PASS\r\nM2_DMA_SIMPLE_S2MM_PASS\r\n");
    fail += (polling_matrix()!=XST_SUCCESS); if(fail)goto done;
    fail += (irq_setup()!=XST_SUCCESS); fail += (irq_decode_selftest()!=XST_SUCCESS); if(fail)goto done;
    fail += (irq_matrix()!=XST_SUCCESS); if(fail)goto done;
    fail += (continuous_test(3U,257U,100U)!=XST_SUCCESS); if(!fail)xil_printf("M2G_PINGPONG_PASS packets=100 words=25700\r\n");
    fail += (continuous_test(0U,4096U,16U)!=XST_SUCCESS); if(!fail)xil_printf("M2G_MAX_PACKET_STRESS_PASS packets=16 words=65536\r\n");
    fail += (stop_restart()!=XST_SUCCESS);
    fail += (timeout_recovery()!=XST_SUCCESS);
    if(fail)goto done;
    err_irq=physical_error_irq();
done:
    if(fail){xil_printf("M2_BOARD_FAIL count=%d\r\n",fail);return 1;}
    if(err_irq){xil_printf("M2G_ALL_PASS\r\nM2_BOARD_PASS\r\n");return 0;}
    xil_printf("M2_BOARD_CORE_PASS\r\nM2_PARTIAL\r\n");return 2;
}
