// Sosy Edit AI. BGRA8 thumbnail measurements used once for each decoded presentation sample.
#ifndef AF_FRAME_CORE_H
#define AF_FRAME_CORE_H
#include <stdint.h>
#ifdef __cplusplus
#define AFN static constexpr
#else
#define AFN static inline
#endif

typedef struct {
    double luma, contrast, saturation, warmth, energy, sharpness, highlights;
    double dx, dy, zoom, difference, residual, attentionX, attentionY, attentionWeight;
    int cut, flash;
    uint64_t signature;
    double detailArea;
} AFMetrics;

AFN double af_abs(double x) { return x < 0 ? -x : x; }
AFN int af_hi(int a, int b) { return a > b ? a : b; }
AFN int af_lo(int a, int b) { return a < b ? a : b; }
AFN double af_clamp(double x, double hi) { return x < 0 ? 0 : (x > hi ? hi : x); }
AFN double af_root(double x) {
    if (x <= 0) return 0;
    double y = 1;
    for (int i = 0; i < 11; ++i) y = 0.5 * (y + x / y);
    return y;
}

// Find a small similarity transform between adjacent images. The residual after
// motion compensation distinguishes camera motion from a change of content.
AFN double af_cost(const uint8_t *now, const uint8_t *prev, int w, int h, int dx, int dy, int zoom) {
    double score = 0;
    int n = 0;
    int mx = w/8 + 3, my = h/8 + 3;
    for (int y = my; y < h-my; y+=6) {
        int py = y + dy + ((y-h/2)*zoom)/100;
        for (int x = mx; x < w-mx; x+=6) {
            int px = x + dx + ((x-w/2)*zoom)/100;
            if (px<0 || px>=w || py<0 || py>=h) continue;
            double d = af_abs((double)now[y*w+x]-prev[py*w+px]);
            score += af_clamp(d, 96);
            ++n;
        }
    }
    return n ? score / (n*255.0) : 0;
}

AFN AFMetrics af_measure(const uint8_t *pixels, int w, int h, int rowBytes,
                         uint8_t *gray, const uint8_t *prev, double oldMean) {
    AFMetrics m = {0};
    if (!pixels || !gray || w<16 || h<16 || w>512 || h>512 || rowBytes<w*4) return m;
    double sum=0, sum2=0, chroma=0, warm=0, edges=0, light=0, change=0;
    double sx=0, sy=0, weight=0;
    const double area = (double)w*h;
    for(int y=0;y<h;y++) {
        const uint8_t *row=pixels+y*rowBytes;
        for(int x=0;x<w;x++) {
            const int i=y*w+x;
            const int b=row[4*x], g=row[4*x+1], r=row[4*x+2];
            const int v=(54*r+183*g+19*b+128)>>8;
            gray[i]=(uint8_t)v;
            sum+=v; sum2+=v*v;
            chroma+=af_hi(r,af_hi(g,b))-af_lo(r,af_lo(g,b));
            warm+=r-b; light+=(v>=235);
            double edge=0;
            if(x>0 && y>0) edge=af_abs(v-gray[i-1])+af_abs(v-gray[i-w]);
            edges+=edge;
            double d=prev?af_abs(v-prev[i]):0;
            change+=d;
            const double local=af_clamp(edge-20,140)+af_clamp(d-18,96)*1.3;
            sx+=(x+0.5)*local; sy+=(y+0.5)*local; weight+=local;
        }
    }
    m.luma=sum/(area*255.0);
    m.contrast=af_root(sum2/(area*65025.0)-m.luma*m.luma);
    m.saturation=chroma/(area*255.0);
    m.warmth=warm/(area*255.0);
    m.highlights=light/area;
    m.difference=change/(area*255.0);
    m.sharpness=edges/(area*510.0);
    m.attentionX=weight>0?sx/(w*weight):0.5;
    m.attentionY=weight>0?sy/(h*weight):0.5;
    m.attentionWeight=weight/area;
    // A small luminance layout for perceptual matching. Avoid using flat or
    // nearly uniform images to infer that two distinct shots are identical.
    uint64_t sig=0;
    int detailed=0;
    for(int gy=0;gy<8;gy++){
        for(int gx=0;gx<8;gx++){
            int x0=w*gx/8,x1=w*(gx+1)/8;
            int y0=h*gy/8,y1=h*(gy+1)/8;
            unsigned int total=0,number=0,lo=255,hi=0;
            for(int yy=y0;yy<y1;yy+=2){
                for(int xx=x0;xx<x1;xx+=2){
                    unsigned int pixel=gray[yy*w+xx];
                    total+=pixel;number++;
                    if(pixel<lo)lo=pixel;
                    if(pixel>hi)hi=pixel;
                }
            }
            if(number && total>m.luma*255.0*number) sig|=((uint64_t)1<<(gy*8+gx));
            if(hi-lo>=24) detailed++;
        }
    }
    m.detailArea=detailed/64.0;
    m.signature=m.contrast>0.033 ? sig:0;
    if(!prev) return m;
    double best=af_cost(gray,prev,w,h,0,0,0);
    int bx=0,by=0,bz=0;
    if(m.difference>0.002) {
        for(int z=-6;z<=6;z+=6) {
            for(int y=-4;y<=4;y+=2) {
                for(int x=-4;x<=4;x+=2) {
                    double e=af_cost(gray,prev,w,h,x,y,z)+0.0004*(af_abs(x)+af_abs(y)+af_abs(z));
                    if(e+0.0008<best){best=e; bx=x;by=y;bz=z;}
                }
            }
        }
        int ox=bx,oy=by;
        for(int y=oy-1;y<=oy+1;y++) {
            for(int x=ox-1;x<=ox+1;x++) {
                double e=af_cost(gray,prev,w,h,x,y,bz)+0.0004*(af_abs(x)+af_abs(y)+af_abs(bz));
                if(e+0.0008<best){best=e;bx=x;by=y;}
            }
        }
    }
    m.dx=-(double)bx/w; m.dy=-(double)by/h; m.zoom=-(double)bz/100;
    m.residual=best;
    m.flash=(m.luma-oldMean>0.26 && (m.highlights>0.24 || m.luma>0.80));
    m.cut=!m.flash && m.difference>0.155 && best>0.115;
    double displacement=af_abs(m.dx)+af_abs(m.dy)+af_abs(m.zoom);
    m.energy=af_clamp(2.0*m.difference+2.6*displacement+1.6*m.sharpness,1);
    return m;
}
// A white flash often produces a second, large difference as the image returns.
// Keep all measurements, but only an accepted cut starts a new edit interval.
AFN int af_accept_cut(AFMetrics m, double t, double duration, double lastCut,
                      double flashAt, double preFlashLight) {
    if (!m.cut || t-lastCut<=0.105 || duration-t<=0.08) return 0;
    if (t>=flashAt && t-flashAt<=0.135 && af_abs(m.luma-preFlashLight)<0.115) return 0;
    return 1;
}
#if defined(__APPLE__) && defined(__OBJC__)
#import <CoreMedia/CoreMedia.h>
// Count presentation samples. A packet marked decode-only is not a displayed frame.
static inline int af_visible_samples(CMSampleBufferRef sb) {
    CMItemCount count=CMSampleBufferGetNumSamples(sb);
    CFArrayRef a=CMSampleBufferGetSampleAttachmentsArray(sb, false);
    if(!a) return (int)count;
    int shown=0;
    for(CMItemCount i=0;i<count;i++){
        CFDictionaryRef dict = i<CFArrayGetCount(a) ? (CFDictionaryRef)CFArrayGetValueAtIndex(a,i):NULL;
        if(!dict || CFDictionaryGetValue(dict,kCMSampleAttachmentKey_DoNotDisplay)!=kCFBooleanTrue) shown++;
    }
    return shown;
}
#endif
#undef AFN
#endif
