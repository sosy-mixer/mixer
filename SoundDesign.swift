import Foundation

let mixRate=48000
struct EnergyGrid {
    var full=[(t:Double,v:Double)]()
    var low=[(t:Double,v:Double)]()
    var wave=[Float]()
    var peak=0.0
    private var sum=0.0, bass=0.0, energy=0.0
    private var x=0.0,y=0.0,prev=0.0,oldBass=0.0
    private var frames=0
    mutating func add(_ l:Float,_ r:Float) {
        let left=Double(l),right=Double(r),v=0.5*(left+right)
        let a=1.0-exp(-2.0*Double.pi*145.0/Double(mixRate))
        x+=a*(v-x);y+=a*(x-y)
        let top=max(abs(left),abs(right))
        peak=max(peak,top);energy=max(energy,top)
        sum+=(left*left+right*right)*0.5;bass+=y*y
        frames+=1
        if frames%960==0 {
            let t=Double(frames-960)/Double(mixRate)
            let level=sqrt(sum/960),lo=sqrt(bass/960)
            full.append((t,max(0,level-prev)))
            low.append((t,max(0,lo-oldBass)))
            wave.append(Float(min(1,energy)))
            prev=level;oldBass=lo;sum=0;bass=0;energy=0
        }
    }
    static func tempo(_ hits:[Double])->Double {
        guard hits.count>=3 else{return 0}
        var votes=[Int:Double]()
        for i in 1..<hits.count {
            for j in max(0,i-5)..<i {
                let span=hits[i]-hits[j]
                guard span>0.09,span.isFinite else{continue}
                var tempo=60.0*Double(i-j)/span
                while tempo>185 {tempo*=0.5}
                while tempo<68 {tempo*=2}
                let center=Int(tempo.rounded())
                for k in -2...2 {votes[center+k,default:0]+=Double(3-abs(k))/sqrt(Double(i-j))}
            }
        }
        return Double(votes.max(by:{$0.value<$1.value})?.key ?? 0)
    }
    mutating func finish(_ source:inout Source) {
        source.wave=wave;source.waveStep=0.02;source.peak=peak
        source.beats=AudioPulse.peaks(full)
        source.bass=AudioPulse.peaks(low)
        source.bpm=Self.tempo(source.beats)
        let values=wave.map{Double($0)}
        var sums=[0.0]
        for v in values {sums.append(sums.last!+v)}
        func mean(_ lo:Int,_ hi:Int)->Double {
            let a=lo.clamped(0,values.count),b=hi.clamped(0,values.count)
            return b>a ? (sums[b]-sums[a])/Double(b-a):0
        }
        var drops=[(Int,Double)]()
        for time in source.bass {
            let i=Int((time*50).rounded())
            guard i>=12,i+5<wave.count else{continue}
            let quiet=mean(i-60,i-3),loud=mean(i,i+24)
            let rise=low[i].v
            guard loud>0.035,rise>0.012,loud>quiet*1.24+0.018 else {continue}
            let score=(loud-quiet)*0.72+rise*0.28
            if let last=drops.last,i-last.0<75 {
                if last.1<score {drops[drops.count-1]=(i,score)}
            }else{drops.append((i,score))}
        }
        source.drops=drops.map{Double($0.0)/50.0}
    }
}

private struct Biquad {
    let b0,b1,b2,a1,a2:Double
    var z1=0.0,z2=0.0
    init(_ hz:Double,_ db:Double,q:Double=1.38) {
        let w=2*Double.pi*hz/Double(mixRate),g=pow(10,db/40),alpha=sin(w)/(2*q),c=cos(w)
        let a0=1+alpha/g
        b0=(1+alpha*g)/a0;b1=(-2*c)/a0;b2=(1-alpha*g)/a0
        a1=b1;a2=(1-alpha/g)/a0
    }
    mutating func sample(_ x:Double)->Double {
        let out=x*b0+z1
        z1=x*b1+z2-out*a1;z2=x*b2-out*a2
        return out
    }
}
// The bands telescope back to the input at unity. Each follows the minimum
// of recent short-window powers and releases gradually instead of muting pauses.
private struct NoiseBand {
    var energy=0.0,minimum=Double.infinity,previous=Double.infinity
    var gain=1.0,target=1.0
    mutating func filtered(_ x:Double,intensity:Double,boundary:Bool,roll:Bool)->Double {
        energy+=x*x
        if boundary {
            let level=energy/480
            energy=0
            minimum=min(minimum,level)
            let bed=min(0.00024,minimum,previous)
            let fraction=min(1.0,1.22*bed/max(1e-13,level))
            target=1.0-0.82*intensity*fraction
            if roll {
                previous=minimum;minimum=Double.infinity
            }
        }
        // Let attacks through even before the next 10 ms analysis boundary.
        let open=abs(x)>0.047 ? 1.0:target
        gain+=(open-gain)*(open>gain ? 0.018:0.00062)
        return x*gain
    }
}
private struct AdaptiveDenoise {
    static let factors=[160.0,630,2400,7200].map{1-exp(-2*Double.pi*$0/Double(mixRate))}
    private var lp=[Double](repeating:0,count:4)
    private var bands=[NoiseBand](repeating:NoiseBand(),count:5)
    private var frames=0
    mutating func process(_ sample:Double,_ intensity:Double)->Double {
        frames+=1
        let boundary=frames%480==0,roll=frames%24000==0
        var last=0.0,output=0.0
        for i in 0..<4 {
            let current=lp[i]+Self.factors[i]*(sample-lp[i])
            lp[i]=current
            output+=bands[i].filtered(current-last,intensity:intensity,boundary:boundary,roll:roll)
            last=current
        }
        return output+bands[4].filtered(sample-last,intensity:intensity,boundary:boundary,roll:roll)
    }
}
struct Dynamics {
    private var denoise=AdaptiveDenoise()
    static let centers:[Double]=[31.25,62.5,125,250,500,1000,2000,4000,8000,16000]
    private var filters=[Biquad]()
    private var envelope=0.0
    private let config:Sound
    private let gain:Double
    private let threshold:Double
    private let limit:Double
    init(_ settings:Sound,peak:Double=1) {
        config=settings
        for (i,db) in settings.bands.enumerated() where abs(db)>0.001 && Self.centers.indices.contains(i) {
            filters.append(Biquad(Self.centers[i],db))
        }
        if settings.bass>0 {filters.append(Biquad(92,settings.bass*13,q:0.67))}
        threshold=pow(10,(-10-settings.compressor*17)/20)
        gain=settings.volume*(settings.normalize && peak>0.00001 ? min(16,0.94/peak):1)
        limit=pow(10,min(0,settings.ceiling)/20)
    }
    mutating func process(_ sample:Float,seconds:Double,length:Double)->Float {
        let input=sample.isFinite ? Double(sample):0
        var x=(config.noise>0 ? denoise.process(input,config.noise):input)*gain
        for i in filters.indices {x=filters[i].sample(x)}
        let magnitude=abs(x)
        envelope+=(magnitude-envelope)*(magnitude>envelope ? 0.015:0.00031)
        if config.compressor>0 && envelope>threshold {
            x*=pow(envelope/threshold,-config.compressor*0.88)*pow(1.42,config.compressor)
        }
        if config.fadeIn>0 {x*=min(1,max(0,seconds/config.fadeIn))}
        if config.fadeOut>0 {x*=min(1,max(0,(length-seconds)/config.fadeOut))}
        return x.isFinite ? Float(x.clamped(-limit,limit)):0
    }
}

// Maps output samples to input PTS. For pitch-safe playback, join short waveform-matched
// stereo grains at native rate, using a shared offset for the left and right channels.
struct SampleClock {
    let length:Int
    let curve:[Key]
    let fixed:Bool
    let pitch:Bool
    // Editor selections are half-open. Neither a WSOLA search nor an
    // interpolation tap may inspect audio from the adjacent cut.
    private let lowerSample:Int
    private let upperSample:Int
    private let hop=960
    private var grain = -1
    private var g0=0.0,g1=0.0,d0=1.0,d1=1.0
    private var origin=0.0
    let native:Bool
    init(_ clip:Clip,fps:Int) {
        length=clip.frames*mixRate/fps;curve=clip.map;pitch=clip.sound.preservePitch
        let bounds=clip.map.map(\.v)
        lowerSample=max(0,Int(ceil((bounds.min() ?? 0)*Double(mixRate)-1e-7)))
        upperSample=max(0,Int(ceil((bounds.max() ?? 0)*Double(mixRate)-1e-7)))
        let a=curve.first?.v ?? 0,b=curve.last?.v ?? 0
        fixed=curve.allSatisfy{abs($0.v-a)<1e-8}
        native=curve.count==2 && curve[0].curve.type == .linear && abs(abs(b-a)*Double(mixRate)-Double(length))<1.01
        origin=a*Double(mixRate)
    }
    func position(_ i:Int)->Double {curve.at(Double(i)/Double(max(1,length)))*Double(mixRate)}
    private func direction(_ i:Int)->Double {
        position(min(length,i+hop))-position(max(0,i-hop))>=0 ? 1: -1
    }
    private mutating func anchor(_ i:Int,_ pcm:UnsafeBufferPointer<Float>) {
        let index=i/hop
        guard index != grain else{return}
        let at=index*hop
        if index==0 || index != grain+1 {g0=position(at);d0=direction(at)}
        else {g0=g1;d0=d1}
        grain=index
        let goal=position(min(length,at+hop))
        d1=direction(min(length,at+hop))
        let expected=g0+d0*Double(hop)
        g1=goal
        if abs(expected-goal)<0.25 {return}
        var best=Double.infinity
        for delay in stride(from:-288,through:288,by:4) {
            var diff=0.0
            for k in stride(from:-320,to:240,by:12) {
                let a=Int(expected+Double(k)*d0)*2
                let b=Int(goal+Double(delay)+Double(k)*d1)*2
                if a<2*lowerSample || b<2*lowerSample || a>=2*upperSample || b>=2*upperSample ||
                    a>=pcm.count || b>=pcm.count {diff+=1;continue}
                let z=Double(pcm[a]-pcm[b])
                diff+=z*z
            }
            diff+=Double(delay*delay)*0.000000006
            if diff<best {best=diff;g1=goal+Double(delay)}
        }
    }
    private func read(_ pos:Double,_ pcm:UnsafeBufferPointer<Float>)->(Float,Float) {
        let s=Int(floor(pos)),i=s*2
        guard s>=lowerSample,s<upperSample,i+1<pcm.count else{return (0,0)}
        let u=Float(pos-Double(s))
        if s+1>=upperSample || i+3>=pcm.count {return (pcm[i],pcm[i+1])}
        return (pcm[i]+(pcm[i+2]-pcm[i])*u,pcm[i+1]+(pcm[i+3]-pcm[i+1])*u)
    }
    mutating func stereo(_ i:Int,_ pcm:UnsafeBufferPointer<Float>)->(Float,Float) {
        if fixed {return (0,0)}
        if native {return read(origin+(curve[1].v>curve[0].v ? Double(i): -Double(i+1)),pcm)}
        if !pitch {return read(min(position(i),position(i+1)),pcm)}
        anchor(i,pcm)
        let k=i%hop,u=Float(k)/Float(hop)
        let mix=u*u*(3-2*u)
        let a=read(g0+Double(k)*d0,pcm)
        let b=read(g1+Double(k-hop)*d1,pcm)
        return (a.0+(b.0-a.0)*mix,a.1+(b.1-a.1)*mix)
    }
}
