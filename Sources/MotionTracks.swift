import Foundation

// All tracks use the active camera's normalized clock. A single mark is a
// work in progress, so it never pins a live person or tripod during playback.
protocol TimedMark {
    var time:Double {get}
    var valid:Bool {get}
}

extension Array where Element:TimedMark {
    var validTrack:Bool {
        allSatisfy(\.valid) && zip(self,dropFirst()).allSatisfy{$0.time<$1.time}
    }
    func markIndex(at time:Double)->Int? {firstIndex{abs($0.time-time)<0.0001}}
    mutating func record(_ mark:Element) {
        guard mark.valid else {return}
        if let i=markIndex(at:mark.time) {self[i]=mark}
        else {insert(mark,at:firstIndex{$0.time>mark.time} ?? count)}
    }
    func segment(at time:Double)->MoveSegment<Element>? {
        guard count>1,let first,let last else {return nil}
        let t=bound(time,first.time,last.time)
        let b=firstIndex{$0.time>=t} ?? count-1
        let a=self[b].time==t ? b:Swift.max(0,b-1)
        return MoveSegment(a:self[a],b:self[b],time:t)
    }
}

struct MoveSegment<Mark:TimedMark> {
    let a:Mark,b:Mark,time:Double
    var u:Double {a.time==b.time ? 0:(time-a.time)/(b.time-a.time)}
    var eased:Double {u*u*(3-2*u)}
    func lerp(_ x:Double,_ y:Double)->Double {x+(y-x)*eased}
    func turn(_ x:Double,_ y:Double)->Double {
        let delta=(y-x)*rad
        let v=x*rad+atan2(sin(delta),cos(delta))*eased
        return atan2(sin(v),cos(v))/rad
    }
}

struct ActorMark:TimedMark,Codable,Equatable,Sendable {
    let time:Double
    var p:P
    let yaw:Double,faceCamera:Bool
    var valid:Bool {
        (0...1).contains(time) && (-0.01...80.01).contains(p.x) && (-0.01...80.01).contains(p.z) && abs(yaw)<=360
    }
}

struct FocusMark:TimedMark,Codable,Equatable,Sendable {
    let time:Double
    let distance:Double? // nil follows the tracked eyes, including a moving subject.
    var valid:Bool {
        (0...1).contains(time) && (distance.map{LensSettings.distances.contains($0)} ?? true)
    }
}

extension Item {
    var marks:[ActorMark] {
        get {actorPath ?? []}
        set {actorPath=newValue.isEmpty ? nil:newValue}
    }
}

extension CameraMove {
    var focusMarks:[FocusMark] {
        get {pull ?? []}
        set {pull=newValue.isEmpty ? nil:newValue}
    }
}

extension Setup {
    var hasMotion:Bool {
        cameraMove.keys.count>1 || (optics.mode != .sharp && cameraMove.focusMarks.count>1) ||
        items.contains{$0.marks.count>1}
    }
    mutating func markActor(_ id:UUID,at time:Double) {
        guard let i=items.firstIndex(where:{$0.id==id && $0.kind.person}) else {return}
        let person=tracking(id)
        let mark=ActorMark(time:time,p:person.actor.p,yaw:person.actorAngle/rad,faceCamera:person.faceCamera)
        items[i].marks.record(mark)
    }
    mutating func markFocus(at time:Double) {
        guard optics.mode != .sharp else {return}
        let mark=FocusMark(time:time,distance:optics.mode == .manual ? optics.manualFeet:nil)
        cameraMove.focusMarks.record(mark)
    }
    mutating func sampleActors(at time:Double) {
        for i in items.indices {
            guard let segment=items[i].marks.segment(at:time) else {continue}
            let a=segment.a,b=segment.b
            let p=a.p+(b.p-a.p)*segment.eased
            items[i].p=P(bound(p.x,0,width),bound(p.z,0,depth))
            let follows=a.faceCamera && b.faceCamera
            let primary=items[i].kind == .actor
            let horizontal=primary ? pose.horizontal:items[i].individualPose?.horizontal==true
            let facing=(cam.p-items[i].p).angle/rad
            let start=a.faceCamera && !horizontal ? facing:a.yaw
            let end=b.faceCamera && !horizontal ? facing:b.yaw
            items[i].yaw=segment.turn(start,end)
            if primary {faceCamera=follows} else {items[i].tracks=follows}
        }
    }
    mutating func sampleFocus(from a:Double?,to b:Double?,fraction:Double) {
        guard optics.mode != .sharp else {return}
        if a==nil && b==nil {changeFocus(.subject);return}
        let eye=bound(eyeFocus,1,160)
        let start=1/(a ?? eye),end=1/(b ?? eye)
        setFocusDistance(bound(1/(start+(end-start)*fraction),1,160))
    }
}

enum MovePreset:String,CaseIterable {
    case push="Push in",pull="Pull back",left="Slide left",right="Slide right",dollyZoom="Dolly zoom"
}

extension Setup {
    // Anchor the first mark at the live tripod. Reject a route through a
    // wall instead of distorting a saved path to fit a smaller set.
    func anchoredMove(_ source:CameraMove)->CameraMove? {
        guard source.keys.count>=2,let first=source.keys.first,source.valid else {return nil}
        var move=source,tripod=cam
        for i in move.keys.indices {
            let key=source.keys[i]
            let p=cam.p+(key.p-first.p)
            let h=cam.h+(key.height-first.height)
            let previous=tripod.p
            tripod.p=p;tripod.h=h
            guard (0.5...min(9,ceiling)).contains(h),
                  let placed=clearOfWalls(tripod,from:previous),(placed.p-p).length<0.001 else {return nil}
            move.keys[i].p=p;move.keys[i].height=h
        }
        return move
    }
    func preset(_ preset:MovePreset)->CameraMove? {
        let travel=min(2,distance*0.25)
        let forward=P(0,1).rotate(aim)
        let right=P(-1,0).rotate(aim)
        let offset:P
        switch preset {
        case .push,.dollyZoom:offset=forward*travel
        case .pull:offset=forward*(-travel)
        case .left:offset=right*(-2)
        case .right:offset=right*2
        }
        // A short built-in move still fits near a wall. Saved paths always
        // keep the original distances between marks.
        for scale in [1.0,0.75,0.5,0.25] {
            guard offset.length*scale>0.01 else {break}
            var end=self
            end.items[0].p=cam.p+offset*scale
            if preset == .dollyZoom {
                let startDepth=axialDepth(headPoint,height:eyes)
                guard startDepth>0.1 else {return nil}
                end.focal=focal*end.axialDepth(headPoint,height:eyes)/startDepth
                let range=Self.zoomRange.contains(focal) ? Self.zoomRange:10...300
                guard range.contains(end.focal) else {continue}
            }
            var move=cameraMove
            move.keys=[CameraKey(self,time:0),CameraKey(end,time:1)]
            if let path=anchoredMove(move) {return path}
        }
        return nil
    }

    var focusLabel:String {
        guard optics.mode != .sharp else {return "All sharp"}
        guard let plane=focusPlane else {return "Out of range"}
        return (optics.mode == .subject ? "AF ":"MF ")+feet(plane.distance)
    }
    var motionCount:Int {
        let camera=cameraMove.keys.count,focus=cameraMove.focusMarks.count
        let cast=items.reduce(0){$0+($1.marks.count>1 ? $1.marks.count:0)}
        return (camera>1 ? camera:0)+(focus>1 && optics.mode != .sharp ? focus:0)+cast
    }
}
