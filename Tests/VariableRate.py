"""Variable-rate presentation test. Needs Python 3, FFmpeg with libx264 and GCC 11+."""
import subprocess, json, collections
from pathlib import Path
header=(Path(__file__).resolve().parents[1]/"FrameCore.h").read_text()
def run(args, input=None):
 p=subprocess.run(args,input=input,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
 if p.returncode:raise RuntimeError(p.stderr.decode()[-1200:])
 return p.stdout
ff=['ffmpeg','-v','error','-nostdin','-threads','1']
src=("color=c=black:s=32x32:r=60:d=3.45,drawbox=color=0x888888:t=fill:enable='gte(n,60)',"
     "drawbox=color=white:t=fill:enable='eq(n,105)',settb=1/600,"
     "setpts='40*floor(N/3)+if(eq(mod(N,3),0),0,if(eq(mod(N,3),1),20,30))'")
movie=run(ff+['-f','lavfi','-i',src,'-an','-c:v','libx264','-qp','0','-enc_time_base','1/600','-fps_mode','passthrough','-g','90','-f','matroska','-'])
pts=json.loads(run(['ffprobe','-loglevel','error','-select_streams','v:0','-show_entries','frame=pts_time','-of','json','-i','pipe:0'],movie))['frames']
data=[float(x['pts_time']) for x in pts]
expected=[(i//3*40+[0,20,30][i%3])/600 for i in range(207)]
assert len(data)==len(expected) and max(abs(a-b) for a,b in zip(data,expected))<0.001
raw=run(ff+['-i','pipe:0','-an','-fps_mode','passthrough','-vf','scale=24:24:flags=area','-pix_fmt','bgra','-f','rawvideo','pipe:1'],movie)
frames=[raw[i:i+24*24*4] for i in range(0,len(raw),24*24*4)]
assert len(frames)==207
samples=list(dict.fromkeys(frames))
assert len(samples)==3
ids=[samples.index(x) for x in frames]
print("VFR",len(data),len(frames),"max timestamp delta",max(abs(a-b) for a,b in zip(data,expected)),flush=True)
code=header+"\nconstexpr double pts[207]={"+",".join(map(str,data))+"};\nconstexpr unsigned char levels[207]={"+",".join(map(str,ids))+"};\n"
code+="constexpr uint8_t pixels[3][2304]={"+",".join("{"+",".join(map(str,s))+"}" for s in samples)+"};\n"+r"""
constexpr bool check(int a,int b){
   uint8_t f[24*24]={},g[24*24]={};
   double mean=0;
   if(a>0)mean=af_measure(pixels[levels[a-1]],24,24,96,g,nullptr,0).luma;
   for(int j=a;j<b;j++){
       const auto m=af_measure(pixels[levels[j]],24,24,96,f,j>0?g:nullptr,mean);
       mean=m.luma;
       if((m.flash!=0)!=(j==105))return false;
       if(m.cut!=(j==60 || j==106))return false;
       if(af_accept_cut(m,pts[j],4.6,j>60?pts[60]:0., j>=105?pts[105]:-1.,0.533)!=(j==60)) return false;
       for(int k=0;k<24*24;k++)g[k]=f[k];
   }
   return true;
}
"""
for i in range(0,207,40):code+=f"static_assert(check({i},{min(207,i+40)}));\n"
run(['g++','-std=c++20','-x','c++','-fconstexpr-ops-limit=60000000','-fsyntax-only','-'],code.encode())
print("PASS 207/207 VFR frames, cut #60, one flash #105 and no false cut on return.")
