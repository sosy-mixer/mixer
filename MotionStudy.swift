import Foundation

struct FrameAnalysis {
    let scans:[UUID:Footage]
    func point(_ clip:Clip,_ time:Double)->SamplePoint? {
        guard let id=clip.asset,let track=scans[id],!track.points.isEmpty else{return nil}
        return track.point(time)
    }
    // Fit position versus actual PTS in a short window. Evaluating the line at
    // the centre gives the local offset while preserving intentional camera pans.
    // Discontinuities, flashes and poor matches cannot move the next shot.
    func antiShake(_ clip:Clip,_ time:Double)->XY {
        guard let id=clip.asset,let track=scans[id],!track.points.isEmpty else{return XY(0,0)}
        return Self.displacement(track.points,at:track.pointIndex(time))
    }

    static func displacement(_ points:[SamplePoint],at i:Int)->XY {
        guard points.indices.contains(i),points[i].m.flash==0 else{return XY(0,0)}
        let origin=points[i].t
        var mass=1.0,timeSum=0.0,time2=0.0
        var total=XY(0,0),moments=XY(0,0)
        var count=1
        for sign in [-1,1] {
            var dx=0.0,dy=0.0
            var previous=origin
            for k in 1...48 {
                let n=i+k*sign
                guard points.indices.contains(n) else{break}
                let point=points[n]
                let delta=points[sign>0 ? n:n+1]
                let time=point.t-origin
                let dt=abs(point.t-previous)
                guard abs(time)<0.29,dt>1e-6,dt<0.12,
                      !delta.cut,point.m.flash==0,delta.m.residual<0.115 else {break}
                previous=point.t
                dx+=delta.m.dx*Double(sign)
                dy+=delta.m.dy*Double(sign)
                let quality=1.0-min(0.90,delta.m.residual*7)
                let w=exp(-time*time/0.0162)*quality*min(2.5,dt*60)
                mass+=w;timeSum+=time*w;time2+=time*time*w
                total.x+=dx*w;total.y+=dy*w
                moments.x+=dx*time*w;moments.y+=dy*time*w
                count+=1
            }
        }
        let d=mass*time2-timeSum*timeSum
        guard count>2,d>0.0000001 else{return XY(0,0)}
        let x=(time2*total.x-timeSum*moments.x)/d
        let y=(time2*total.y-timeSum*moments.y)/d
        return XY(x.clamped(-0.055,0.055),y.clamped(-0.055,0.055))
    }
}

// Crop, aspect and stabilization use the same geometry for pixels and for
// projected titles/masks. Stabilization is relative to the full input, and
// fitting retains a stationary matte rather than moving the letterbox edges.
struct CameraFrame {
    let cropX:Double, cropY:Double, cropW:Double, cropH:Double
    let ratio:Double, x:Double, y:Double
    let matteW:Double, matteH:Double
    init(_ clip:Clip,phase u:Double,source:XY,canvas:XY,focus:SamplePoint?,offset:XY,bypass:Bool=false) {
        let sw=max(1,source.x),sh=max(1,source.y)
        let cw=sw*(bypass ? 1:clip.get("cropW",u)),ch=sh*(bypass ? 1:clip.get("cropH",u))
        let cx=(sw*clip.get("cropX",u)-cw/2).clamped(0,sw-cw)
        let cy=(sh*clip.get("cropY",u)-ch/2).clamped(0,sh-ch)
        cropX=cx;cropY=cy;cropW=cw;cropH=ch
        let fit=clip.fit || bypass
        let stable=bypass ? 0:clip.get("stabilize",u)
        let base=fit ? min(canvas.x/cw,canvas.y/ch):max(canvas.x/cw,canvas.y/ch)
        let scale=base*(1+0.13*stable)
        ratio=scale
        let mw=fit ? cw*base:canvas.x
        let mh=fit ? ch*base:canvas.y
        matteW=mw;matteH=mh
        let fx=clip.trackSubject && !bypass ? focus?.x ?? 0.5:0.5
        let fy=clip.trackSubject && !bypass ? focus?.y ?? 0.5:0.5
        let x0=fit ? cw/2:sw*fx-cx
        let y0=fit ? ch/2:sh*fy-cy
        let dx=canvas.x/2+(stable*offset.x*sw-x0)*scale
        let dy=canvas.y/2+(stable*offset.y*sh-y0)*scale
        x=dx.clamped((canvas.x+mw)/2-cw*scale,(canvas.x-mw)/2)
        y=dy.clamped((canvas.y+mh)/2-ch*scale,(canvas.y-mh)/2)
    }
}
extension Clip {
    func projectPoint(_ xy:XY,at u:Double,source:Source,size:(Int,Int),point:SamplePoint?,stability:XY)->XY {
        let w=Double(size.0),h=Double(size.1),sw=Double(source.pixelsX),sh=Double(source.pixelsY)
        let box=CameraFrame(self,phase:u,source:XY(sw,sh),canvas:XY(w,h),focus:point,offset:stability)
        let scale=get("scale",u)*(1+0.32*get("punch",u)),a=get("rotation",u)*Double.pi/180
        let dx=((sw*xy.x-box.cropX)*box.ratio+box.x-w/2)*scale
        let dy=((sh*xy.y-box.cropY)*box.ratio+box.y-h/2)*scale
        return XY(0.5+get("x",u)+(dx*cos(a)-dy*sin(a))/w,0.5+get("y",u)+(dx*sin(a)+dy*cos(a))/h)
    }
}
