"""Full presentation-frame test. Needs Python 3, FFmpeg with libx264 and GCC 11+."""
import subprocess, json, collections
from pathlib import Path
header=(Path(__file__).resolve().parents[1]/"FrameCore.h").read_text()
def run(args, input=None):
 p=subprocess.run(args,input=input,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
 if p.returncode:raise RuntimeError(p.stderr.decode()[-1200:])
 return p.stdout
ff=['ffmpeg','-v','error','-nostdin','-threads','1']
src="color=c=black:s=32x32:r=60:d=30,drawbox=color=0x888888:t=fill:enable='between(n,700,1300)',drawbox=color=white:t=fill:enable='eq(n,771)'"
movie=run(ff+['-f','lavfi','-i',src,'-an','-c:v','libx264','-qp','0','-g','90','-f','matroska','-'])
packets=json.loads(run(['ffprobe','-loglevel','error','-select_streams','v:0','-show_entries','packet=pts_time','-of','json','-i','pipe:0'],movie))['packets']
raw=run(ff+['-i','pipe:0','-an','-fps_mode','passthrough','-vf','scale=24:24:flags=area','-pix_fmt','bgra','-f','rawvideo','pipe:1'],movie)
frames=[raw[i:i+24*24*4] for i in range(0,len(raw),24*24*4)]
assert len(packets)==len(frames)==1800 and all(len(x)==2304 for x in frames)
assert len(set(float(x['pts_time']) for x in packets))==1800
samples=list(dict.fromkeys(frames))
assert len(samples)==3
ids=[samples.index(x) for x in frames]
print("H.264 synthetic 30s @ 60 fps",len(packets),len(frames),"frames per pattern",collections.Counter(ids),flush=True)
code=header+"\nconstexpr unsigned char levels[1800]={"+",".join(map(str,ids))+"};\n"
code+="constexpr uint8_t pixels[3][2304]={"+",".join("{"+",".join(map(str,s))+"}" for s in samples)+"};\n"+r"""
constexpr bool check(int a,int b){
   uint8_t f[24*24]={},g[24*24]={};
   double mean=0;
   if(a>0)mean=af_measure(pixels[levels[a-1]],24,24,96,g,nullptr,0).luma;
   for(int j=a;j<b;j++){
       const auto m=af_measure(pixels[levels[j]],24,24,96,f,j>0?g:nullptr,mean);
       mean=m.luma;
       if((m.flash!=0)!=(j==771))return false;
       if(m.cut!=(j==700||j==772||j==1301))return false;
       const bool realCut=af_accept_cut(m,j/60.,30.,j>700?700./60.:0.,j>=771?771./60.:-1.,0.533);
       if (realCut!=(j==700||j==1301)) return false;
       if(j && j!=700 && j!=771 && j!=772 && j!=1301 && m.difference>0.0)return false;
       for(int k=0;k<24*24;k++)g[k]=f[k];
   }
   return true;
}
"""
for i in range(0,1800,50):code+=f"static_assert(check({i},{i+50}));\n"
run(['g++','-std=c++20','-x','c++','-fconstexpr-ops-limit=60000000','-fsyntax-only','-'],code.encode())
print("PASS: real FrameCore.h invoked on 1800/1800 decoded test frames. Flash at zero-based 771 only. Only cuts at 700 and 1301. No false cut at 772.")
