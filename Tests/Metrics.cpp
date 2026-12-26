#include "FrameCore.h"
constexpr bool testExposureAndMovement() {
    const int w=48,h=40,n=w*h;
    uint8_t a[n*4]={}, b[n*4]={}, l0[n]={},l1[n]={};
    for(int i=0;i<n;i++) {
        a[4*i+3]=255;
        for(int c=0;c<4;c++) b[4*i+c]=255;
    }
    auto dark=af_measure(a,w,h,w*4,l0,nullptr,0);
    auto flash=af_measure(b,w,h,w*4,l1,l0,dark.luma);
    if (dark.luma!=0 || flash.luma!=1 || !flash.flash || flash.cut) return false;
    auto cut=af_measure(a,w,h,w*4,l0,l1,flash.luma);
    auto hold=af_measure(a,w,h,w*4,l1,l0,cut.luma);
    if(!cut.cut || hold.difference || hold.dx || hold.zoom) return false;
    if (af_accept_cut(cut,2.01,10,1,2,dark.luma)) return false;
    if (!af_accept_cut(cut,2.5,10,1,2,dark.luma)) return false;
    if (af_accept_cut(cut,1.01,10,1,-1,0)) return false;
    if (af_accept_cut(cut,9.95,10,2,-1,0)) return false;
    for(int y=0;y<h;y++) for(int x=0;x<w;x++) for(int c=0;c<3;c++) {
        int i=y*w+x;
        a[4*i+c]=(x*47+y*17+x*y*9)%240;
        b[4*i+c]=x>=2?a[4*(i-2)+c]:0;
    }
    auto orig=af_measure(a,w,h,w*4,l0,nullptr,0);
    auto moved=af_measure(b,w,h,w*4,l1,l0,orig.luma);
    if (orig.signature==0 || orig.detailArea<0.6 || dark.signature!=0) return false;
    return moved.dx>0.04 && moved.residual<0.01 && !moved.cut && moved.energy>0;
}
static_assert(testExposureAndMovement(),"expected exposure, flash, cut, duplicate and pan");
int main(){return testExposureAndMovement()?0:1;}