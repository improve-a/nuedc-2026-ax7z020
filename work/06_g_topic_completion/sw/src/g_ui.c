#include "g_ui.h"
#include "xil_cache.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define RGB(r,g,b) (((u32)(r)<<16)|((u32)(g)<<8)|(u32)(b))
#define C_BG RGB(8,15,28)
#define C_PANEL RGB(17,31,51)
#define C_GRID RGB(42,63,82)
#define C_TEXT RGB(224,235,242)
#define C_ACCENT RGB(41,182,246)
#define C_GREEN RGB(102,187,106)
#define C_WARN RGB(255,183,77)
#define C_RED RGB(239,83,80)
#define PI 3.14159265358979323846
/* Display-only estimate from the 50 mVpp / 41.780-code H4 setpoint observation. */
#define G_UI_EST_MV_PER_CODE 1.1967448539971277

static void pixel(u8 *f,int x,int y,u32 c){u32 o;if(x<0||y<0||x>=(int)G_UI_WIDTH||y>=(int)G_UI_HEIGHT)return;o=(u32)y*G_UI_STRIDE+(u32)x*3U;f[o]=(u8)c;f[o+1U]=(u8)(c>>8);f[o+2U]=(u8)(c>>16);}
static void fill(u8 *f,int x,int y,int w,int h,u32 c){int yy,xx;for(yy=y;yy<y+h;++yy)for(xx=x;xx<x+w;++xx)pixel(f,xx,yy,c);}
static void line(u8 *f,int x0,int y0,int x1,int y1,u32 c){int dx=abs(x1-x0),sx=x0<x1?1:-1,dy=-abs(y1-y0),sy=y0<y1?1:-1,e=dx+dy,e2;for(;;){pixel(f,x0,y0,c);if(x0==x1&&y0==y1)break;e2=2*e;if(e2>=dy){e+=dy;x0+=sx;}if(e2<=dx){e+=dx;y0+=sy;}}}

static const u8 *glyph(char ch)
{
    static const u8 blank[5]={0,0,0,0,0};
    static const u8 punct[12][5]={{0,0x60,0x60,0,0},{0,0x36,0x36,0,0},{0x08,0x08,0x08,0x08,0x08},{0x20,0x10,0x08,0x04,0x02},{0x14,0x14,0x14,0x14,0x14},{0,0x41,0x7f,0,0},{0x08,0x08,0x3e,0x08,0x08},{0x40,0x40,0x40,0x40,0x40},{0x23,0x13,0x08,0x64,0x62},{0x14,0x7f,0x14,0x7f,0x14},{0,0x06,0x09,0x09,0x06},{0x01,0x01,0x01,0x01,0x01}};
    static const u8 digit[10][5]={{0x3e,0x51,0x49,0x45,0x3e},{0,0x42,0x7f,0x40,0},{0x42,0x61,0x51,0x49,0x46},{0x21,0x41,0x45,0x4b,0x31},{0x18,0x14,0x12,0x7f,0x10},{0x27,0x45,0x45,0x45,0x39},{0x3c,0x4a,0x49,0x49,0x30},{0x01,0x71,0x09,0x05,0x03},{0x36,0x49,0x49,0x49,0x36},{0x06,0x49,0x49,0x29,0x1e}};
    static const u8 upper[26][5]={{0x7e,0x11,0x11,0x11,0x7e},{0x7f,0x49,0x49,0x49,0x36},{0x3e,0x41,0x41,0x41,0x22},{0x7f,0x41,0x41,0x22,0x1c},{0x7f,0x49,0x49,0x49,0x41},{0x7f,0x09,0x09,0x09,0x01},{0x3e,0x41,0x49,0x49,0x7a},{0x7f,0x08,0x08,0x08,0x7f},{0,0x41,0x7f,0x41,0},{0x20,0x40,0x41,0x3f,0x01},{0x7f,0x08,0x14,0x22,0x41},{0x7f,0x40,0x40,0x40,0x40},{0x7f,0x02,0x0c,0x02,0x7f},{0x7f,0x04,0x08,0x10,0x7f},{0x3e,0x41,0x41,0x41,0x3e},{0x7f,0x09,0x09,0x09,0x06},{0x3e,0x41,0x51,0x21,0x5e},{0x7f,0x09,0x19,0x29,0x46},{0x46,0x49,0x49,0x49,0x31},{0x01,0x01,0x7f,0x01,0x01},{0x3f,0x40,0x40,0x40,0x3f},{0x1f,0x20,0x40,0x20,0x1f},{0x3f,0x40,0x38,0x40,0x3f},{0x63,0x14,0x08,0x14,0x63},{0x07,0x08,0x70,0x08,0x07},{0x61,0x51,0x49,0x45,0x43}};
    if(ch>='a'&&ch<='z')ch=(char)(ch-'a'+'A');
    if(ch>='0'&&ch<='9')return digit[ch-'0'];
    if(ch>='A'&&ch<='Z')return upper[ch-'A'];
    switch(ch){case '.':return punct[0];case ':':return punct[1];case '-':return punct[2];case '/':return punct[3];case '=':return punct[4];case '!':return punct[5];case '+':return punct[6];case '_':return punct[7];case '%':return punct[8];case '#':return punct[9];case '(':case ')':return punct[10];case '*':return punct[11];default:return blank;}
}
static void text(u8 *f,int x,int y,const char *s,int scale,u32 c){int col,row,xx,yy;const u8 *g;while(*s){g=glyph(*s++);for(col=0;col<5;++col)for(row=0;row<7;++row)if(g[col]&(1U<<row))for(yy=0;yy<scale;++yy)for(xx=0;xx<scale;++xx)pixel(f,x+col*scale+xx,y+row*scale+yy,c);x+=6*scale;}}
static void axes(u8 *f,int x,int y,int w,int h){int i;fill(f,x,y,w,h,C_PANEL);for(i=0;i<=10;++i)line(f,x+i*w/10,y,x+i*w/10,y+h,C_GRID);for(i=0;i<=6;++i)line(f,x,y+i*h/6,x+w,y+i*h/6,C_GRID);line(f,x,y+h/2,x+w,y+h/2,C_TEXT);}
static double display_mv(const GMeasurement *m,double code_value,double mv_value){return m&&m->calibrated?mv_value:code_value*G_UI_EST_MV_PER_CODE;}
static const char *display_unit(const GMeasurement *m){return m&&m->calibrated?"MV":"MV EST";}
static void common(u8 *f,const GMeasurement *m,const char *status,const char *cal,double ms){char b[96];u32 c=m&&m->calibrated?C_GREEN:C_WARN;text(f,36,24,"G TOPIC PERIODIC SIGNAL ANALYZER",3,C_TEXT);text(f,36,62,status?status:"BOOT",2,c);snprintf(b,sizeof(b),"CAL: %s",cal?cal:"UNCALIBRATED");text(f,520,62,b,2,c);snprintf(b,sizeof(b),"LAST: %.1f MS",ms);text(f,1000,62,b,2,C_ACCENT);if(m&&m->valid){snprintf(b,sizeof(b),"F1: %.3f KHZ",m->f1_hz/1000.0);text(f,930,145,b,2,C_TEXT);snprintf(b,sizeof(b),"UPP: %.3f %s",display_mv(m,m->upp,m->upp_mv),display_unit(m));text(f,930,185,b,2,C_TEXT);snprintf(b,sizeof(b),"URMS: %.3f %s",display_mv(m,m->urms_model,m->urms_mv),display_unit(m));text(f,930,225,b,2,C_TEXT);snprintf(b,sizeof(b),"CAPTURE: %lu",(unsigned long)m->identity.capture_id);text(f,930,285,b,2,C_TEXT);snprintf(b,sizeof(b),"FRAME: %lu",(unsigned long)m->identity.frame_id);text(f,930,320,b,2,C_TEXT);snprintf(b,sizeof(b),"CONFIG: %lu",(unsigned long)m->identity.config_version);text(f,930,355,b,2,C_TEXT);if(m->model_residual_warning)text(f,930,410,"MODEL RESIDUAL WARNING",2,C_WARN);}}

void GUiRender(u8 *f,const GMeasurement *m,GPage page,u32 periods,const char *status,const char *cal,double ms)
{
    char b[96];u32 i;int x0=48,y0=125,w=830,h=500;fill(f,0,0,G_UI_WIDTH,G_UI_HEIGHT,C_BG);common(f,m,status,cal,ms);
    if(!m||!m->valid){text(f,360,330,"WAITING FOR VALID FRAME",3,C_WARN);Xil_DCacheFlushRange((INTPTR)f,G_UI_FRAME_BYTES);return;}
    if(page==G_PAGE_TIME){
        text(f,48,96,"TIME PAGE",2,C_ACCENT);axes(f,x0,y0,w,h);snprintf(b,sizeof(b),"%lu PERIOD%s",(unsigned long)periods,periods==1U?"":"S");text(f,700,640,b,2,C_TEXT);
        {double peak=0.0;int px,py,prevx=x0,prevy=y0+h/2;for(i=0;i<m->component_count;++i)peak+=m->calibrated?m->component[i].peak_mv:m->component[i].peak;if(peak<1e-9)peak=1.0;for(px=0;px<w;++px){double ph=2.0*PI*(double)periods*(double)px/(double)(w-1),v=0.0;for(i=0;i<m->component_count;++i)v+=(m->calibrated?m->component[i].peak_mv:m->component[i].peak)*sin((double)m->component[i].harmonic*ph+m->component[i].phase_rad);py=y0+h/2-(int)(v*(double)(h-40)/(2.0*peak));if(px)line(f,prevx,prevy,x0+px,py,C_ACCENT);prevx=x0+px;prevy=py;}}
    }else if(page==G_PAGE_SPECTRUM){
        text(f,48,96,"SPECTRUM PAGE - POSITIVE FREQUENCY",2,C_ACCENT);axes(f,x0,y0,w,h);text(f,x0,640,"0 KHZ",2,C_TEXT);text(f,x0+w-90,640,"500 KHZ",2,C_TEXT);
        {double maxa=1e-9;for(i=0;i<m->component_count;++i){double a=display_mv(m,m->component[i].peak,m->component[i].peak_mv);if(a>maxa)maxa=a;}for(i=0;i<m->component_count;++i){double a=display_mv(m,m->component[i].peak,m->component[i].peak_mv);int x=x0+(int)(m->component[i].frequency_hz/500000.0*(double)w),bh=(int)(a/maxa*(double)(h-35));fill(f,x-10,y0+h-bh,20,bh,C_GREEN);snprintf(b,sizeof(b),"H%lu %.1f KHZ %.2f %s",(unsigned long)m->component[i].harmonic,m->component[i].frequency_hz/1000.0,a,m->calibrated?"MVPK":"MVPK EST");text(f,930,455+(int)i*45,b,2,C_TEXT);}}
    }else{
        text(f,48,96,"DIAGNOSTIC PAGE",2,C_ACCENT);snprintf(b,sizeof(b),"FFT N: %u  FS: %.1f KHZ  BIN: %.3f HZ",G_FFT_N,G_FS_HZ/1000.0,G_BIN_HZ);text(f,80,180,b,2,C_TEXT);snprintf(b,sizeof(b),"RAW UPP CROSSCHECK: %.3f %s",display_mv(m,m->raw_upp_crosscheck,m->raw_upp_crosscheck_mv),display_unit(m));text(f,80,230,b,2,C_TEXT);snprintf(b,sizeof(b),"URMS SAMPLE: %.3f  MODEL: %.3f %s",display_mv(m,m->urms_sample,m->urms_sample_mv),display_mv(m,m->urms_model,m->urms_mv),display_unit(m));text(f,80,280,b,2,C_TEXT);snprintf(b,sizeof(b),"RESIDUAL RMS: %.3f %s",display_mv(m,m->residual_rms,m->residual_rms_mv),display_unit(m));text(f,80,330,b,2,C_TEXT);text(f,80,410,"KEY1 SHORT PAGE  KEY2 SHORT PERIOD/LONG DIAG  KEY3 SHORT MEASURE",2,C_TEXT);
    }
    Xil_DCacheFlushRange((INTPTR)f,G_UI_FRAME_BYTES);
}
