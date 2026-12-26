import Foundation

// A transferable trace stores timing and motion only. It never contains reference media.
struct MotionTrace:Codable {
    let start:Double
    let span:Double
    var frameCount=0
    var flashPositions=[Double]()
    var shakePositions=[Double]()
    private var zoomSum=0.0
    private var motionSum=0.0
    private var sums=[Double](repeating:0,count:4)
    private var counts=[Int](repeating:0,count:4)
    private var priorX=0.0, priorY=0.0
    private var lastShake = -1.0

    init(start:Double,span:Double) {
        self.start=start
        self.span=max(span,0.00001)
    }
    mutating func record(_ time:Double,energy:Double,zoom:Double,dx:Double,dy:Double,flash:Bool) {
        let u=min(1,max(0,(time-start)/span))
        let bucket=min(3,Int(u*4))
        frameCount+=1
        motionSum+=energy
        sums[bucket]+=energy;counts[bucket]+=1
        if flash {flashPositions.append(u)}
        if (priorX*dx < -0.00022 || priorY*dy < -0.00022) && time-lastShake>0.09 {
            shakePositions.append(u);lastShake=time
        }
        zoomSum+=zoom
        priorX=dx;priorY=dy
    }
    var mean:Double {motionSum/Double(max(1,frameCount))}
    var zoom:Double {min(0.16,max(-0.16,zoomSum))}
    var widths:[Double] {
        // Use more source frames in high-motion quarters of the output.
        let weights=(0..<4).map { i -> Double in
            let local=counts[i]>0 ? sums[i]/Double(counts[i]):mean
            return max(0.60,min(1.6,1+(local-mean)*2.2))
        }
        let total=weights.reduce(0,+)
        return weights.map{$0/total}
    }
    static func intervals(duration:Double,cuts:[Double]) -> [MotionTrace] {
        guard duration>0,duration.isFinite else{return []}
        var marks=[0.0]
        for t in cuts where t.isFinite && t-(marks.last ?? 0)>=0.16 && duration-t>=0.16 {marks.append(t)}
        marks.append(duration)
        var output=[MotionTrace]()
        for i in 1..<marks.count {
            let delta=marks[i]-marks[i-1]
            let pieces=max(1,Int(ceil(delta/4.8)))
            let span=delta/Double(pieces)
            for j in 0..<pieces {output.append(MotionTrace(start:marks[i-1]+Double(j)*span,span:span))}
        }
        return output
    }
    static func impulses(_ times:[Double],at t:Double,falloff:Double)->Double {
        var lo=0,hi=times.count
        while lo<hi {
            let i=(lo+hi)/2
            if times[i]<=t {lo=i+1} else {hi=i}
        }
        guard lo>0 else{return 0}
        return min(1,max(0,1-(t-times[lo-1])/max(0.001,falloff)))
    }
    static func flashes(_ cues:[Double],start:Double,duration:Double,last:inout Double)->[Double] {
        var kept=[Double]()
        for position in cues {
            let delay=max(0,min(duration-0.04,position*duration))
            guard start+delay-last>=0.36 else{continue}
            kept.append(delay)
            last=start+delay
        }
        return kept
    }
}
