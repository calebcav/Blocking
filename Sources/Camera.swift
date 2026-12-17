import Foundation

enum FrameRatio:String,CaseIterable,Codable,Sendable {
    case video="16:9",scope="2.39:1",flat="1.85:1",classic="4:3",square="1:1",portrait="4:5",vertical="9:16"
    case gate133="2.36:1",gate150="2.67:1",gate200="3.56:1"
    var value:Double {
        switch self {
        case .video:return 16.0/9
        case .scope:return 2.39
        case .flat:return 1.85
        case .classic:return 4.0/3
        case .square:return 1
        case .portrait:return 0.8
        case .vertical:return 9.0/16
        case .gate133:return FrameRatio.video.value*1.33
        case .gate150:return FrameRatio.video.value*1.5
        case .gate200:return FrameRatio.video.value*2
        }
    }
    var widthFraction:Double {min(1,value/FrameRatio.video.value)}
    func pixels(edge:Int)->(width:Int,height:Int) {
        let long=max(1,edge)
        func even(_ n:Double)->Int {max(2,Int((n/2).rounded())*2)}
        if self == .video {return (long,max(1,long*9/16))}
        return value>=1 ? (long,even(Double(long)/value)):(even(Double(long)*value),long)
    }
    func fit(_ size:CGSize)->CGRect {
        let w=min(size.width,size.height*value),h=w/value
        return CGRect(x:(size.width-w)/2,y:(size.height-h)/2,width:w,height:h)
    }
    func sensorPoint(_ point:CGPoint,in size:CGSize)->CGPoint? {
        let area=fit(size)
        guard area.width>0,area.height>0,area.contains(point) else {return nil}
        return CGPoint(x:(point.x-area.minX)/area.width,y:(point.y-area.minY)/area.height)
    }
}

enum Anamorphic:Double,CaseIterable,Codable,Sendable {
    case x133=1.33,x150=1.5,x200=2
    var label:String {String(format:"%g×",rawValue)}
    var native:FrameRatio {
        switch self {case .x133:return .gate133;case .x150:return .gate150;case .x200:return .gate200}
    }
}

struct Framing:Codable,Equatable,Sendable {
    var ratio=FrameRatio.video
    var center=false,safe=false
    var matte=false
    var squeeze:Anamorphic?
    var cube:ColorCube?
    // Desqueeze the full 16:9 gate first, then center-crop to delivery.
    var horizontalScale:Double {min(squeeze?.rawValue ?? 1,ratio.value/FrameRatio.video.value)}
    var ratios:[FrameRatio] {
        var choices:[FrameRatio]=[.video,.scope,.flat,.classic,.square,.portrait,.vertical]
        if let squeeze {choices.append(squeeze.native)}
        return choices
    }
    mutating func selectSqueeze(_ lens:Anamorphic?) {
        if ratio == .video || ratio==squeeze?.native {ratio=lens?.native ?? .video}
        squeeze=lens
    }
    var lensLabel:String {ratio.rawValue+(squeeze.map{"  ·  "+$0.label} ?? "")}
    private(set) var cinema:Bool?
    private(set) var resolution:OutputSize?
    var cinematic:Bool {
        get {cinema ?? false}
        set {cinema=newValue ? true:nil}
    }
    var output:OutputSize {
        get {resolution ?? .hd}
        set {resolution=newValue == .hd ? nil:newValue}
    }
    var matted:Bool {matte && ratio != .video}
    var exportSize:(width:Int,height:Int) {
        (matted ? FrameRatio.video:ratio).pixels(edge:output.rawValue)
    }
}

// Pose lives on the actual tripod item. Park the other controls with that
// item while a different R6 is in slot zero, just as older projects expect.
struct CameraProfile:Codable,Equatable,Sendable {
    var focal:Double,sensor:Double,pan:Double,tilt:Double
    var grids:Bool
    var lens:LensSettings?
    var exposure:ExposureSettings?
    var valid:Bool {
        (10...300).contains(focal) && (40...100).contains(sensor) && abs(pan)<=180 && abs(tilt)<=90 &&
        lens?.valid != false && exposure?.valid != false
    }
}
extension Item {
    var cameraLetter:String {
        let n=slot ?? 0
        return (0..<26).contains(n) ? String(UnicodeScalar(65+n)!):String(n)
    }
}

extension Setup {
    var cameras:[Item] {items.filter{$0.kind == .camera}.sorted{($0.slot ?? 0)<($1.slot ?? 0)}}
    var canAddCamera:Bool {items.count<180}
    var cameraProfile:CameraProfile {
        get {CameraProfile(focal:focal,sensor:sensor,pan:pan,tilt:tilt,grids:grids,lens:lens,exposure:exposure)}
        set {
            focal=newValue.focal;sensor=newValue.sensor;pan=newValue.pan;tilt=newValue.tilt
            grids=newValue.grids;lens=newValue.lens;exposure=newValue.exposure
        }
    }
    var framing:Framing {
        get {cam.framing ?? Framing()}
        set {items[0].framing=newValue==Framing() ? nil:newValue}
    }
    var cameraMove:CameraMove {
        get {cam.motion ?? CameraMove()}
        set {items[0].motion=newValue==CameraMove() ? nil:newValue}
    }
    var camerasValid:Bool {
        var slots=Set<Int>()
        for (i,o) in items.enumerated() {
            if o.kind != .camera {
                guard o.slot==nil,o.inactive==nil,o.framing==nil,o.motion==nil else {return false}
                continue
            }
            let slot=o.slot ?? 0
            guard (0..<180).contains(slot),slots.insert(slot).inserted,
                  i==0 ? o.inactive==nil:o.inactive?.valid==true,
                  o.framing?.cube?.valid != false,o.motion?.valid != false else {return false}
        }
        return cameraProfile.valid
    }
    mutating func activateCamera(_ id:UUID) {
        guard id != cam.id,let i=items.firstIndex(where:{$0.id==id && $0.kind == .camera}),
              let incoming=items[i].inactive else {return}
        let outgoing=cameraProfile
        items[0].inactive=outgoing
        items[i].inactive=nil
        items.swapAt(0,i)
        // Keep inactive tripods in a stable order even after cycling A → B → C → A.
        let indices=items.indices.filter{$0 != 0 && items[$0].kind == .camera}
        let parked=indices.map{items[$0]}.sorted{($0.slot ?? 0)<($1.slot ?? 0)}
        for (position,gear) in zip(indices,parked) {items[position]=gear}
        cameraProfile=incoming
    }
    @discardableResult mutating func addCamera(at point:P?=nil)->UUID? {
        guard canAddCamera else {return nil}
        let existing=cameras
        let slots=Set(existing.map{$0.slot ?? 0})
        var next=cam
        next.id=UUID()
        next.slot=(0..<180).first{!slots.contains($0)}
        next.motion=nil
        next.inactive=cameraProfile
        next.manualTilt=nil
        next.yaw=0
        next.inactive?.pan=0
        next.inactive?.tilt=0
        if let point {
            next.p=point
        } else {
            let stands=existing+keys
            let direction=(cam.p-headPoint).angle
            var clear:P?
            for scale in [1.0,0.75,1.25,0.5] {
                for a in [45.0,-45,75,-75,105,-105,135,-135,180,0] {
                    let pt=headPoint+P(0,max(distance,3)*scale).rotate(direction+a*rad)
                    next.p=pt
                    if standIssue(next)==nil && obstruction(from:pt,height:next.h)==nil &&
                        stands.allSatisfy({($0.p-pt).length >= ($0.w+next.w)/2}) {clear=pt;break}
                }
                if clear != nil {break}
            }
            next.p=clear ?? placed(.camera,at:cam.p+P(cam.p.x>width/2 ? -2.5:2.5,0),snap:false).p
        }
        items.append(next)
        activateCamera(next.id)
        return next.id
    }
    mutating func removeCamera(_ id:UUID) {
        guard let other=cameras.first(where:{$0.id != id}),
              items.contains(where:{$0.kind == .camera && $0.id==id}) else {return}
        if id==cam.id {activateCamera(other.id)}
        items.removeAll{$0.id==id}
    }
}

enum MoveStyle:String,Codable,CaseIterable,Sendable {
    case smooth="Smooth",handheld="Handheld"
}
struct CameraKey:TimedMark,Codable,Equatable,Sendable {
    var time:Double // Normalized, so changing duration retimes the entire move.
    var p:P,height:Double,yaw:Double,pitch:Double,focal:Double
    var following:Bool,pan:Double,tilt:Double
    var focus:Double?
    init(_ s:Setup,time:Double) {
        self.time=time;p=s.cam.p;height=s.cam.h
        yaw=s.rotationDegrees(s.cam);pitch=bound(s.pitch/rad,-90,90)
        focal=s.focal;following=s.cam.manualTilt==nil;pan=s.pan;tilt=s.tilt
        focus=s.optics.mode == .manual ? s.optics.manualFeet:nil
    }
    var valid:Bool {
        (0...1).contains(time) && (-0.01...80.01).contains(p.x) && (-0.01...80.01).contains(p.z) &&
        (0.02...120).contains(height) && abs(yaw)<=180.001 && abs(pitch)<=90 &&
        (10...300).contains(focal) && abs(pan)<=180 && abs(tilt)<=90 &&
        (focus.map{LensSettings.distances.contains($0)} ?? true)
    }
}

struct CameraMove:Codable,Equatable,Sendable {
    var seconds=5.0
    var style=MoveStyle.smooth
    var keys=[CameraKey]()
    var pull:[FocusMark]?
    var valid:Bool {
        (1...30).contains(seconds) && keys.validTrack && focusMarks.validTrack
    }
    func index(at time:Double)->Int? {keys.markIndex(at:time)}
    mutating func mark(_ scene:Setup,at time:Double) {
        keys.record(CameraKey(scene,time:time))
    }
    mutating func remove(at time:Double){
        if let i=index(at:time){keys.remove(at:i)}
    }
}

extension Setup {
    mutating func markCamera(at time:Double) {
        var move=cameraMove
        move.mark(self,at:time)
        cameraMove=move
    }
    // Preview from immutable keyframes. A playback tick never edits the live set.
    func frame(at time:Double)->Setup {
        let move=cameraMove
        var s=self
        let camera=move.keys.segment(at:time)
        if let camera {s.sampleCamera(camera)}
        s.sampleActors(at:time)
        // Resolve tracking and focus only after both ends of the sight line move.
        if let pull=move.focusMarks.segment(at:time) {
            s.sampleFocus(from:pull.a.distance,to:pull.b.distance,fraction:pull.eased)
        } else if let camera {
            s.sampleFocus(from:camera.a.focus,to:camera.b.focus,fraction:camera.eased)
        }
        return s
    }
    private mutating func sampleCamera(_ segment:MoveSegment<CameraKey>) {
        let move=cameraMove
        let a=segment.a,b=segment.b,u=segment.u
        let lerp=segment.lerp,turn=segment.turn
        let elapsed=segment.time*move.seconds
        let shake=move.style == .handheld ? sin(.pi*u):0
        func drift(_ f:Double)->Double {
            shake*(sin(elapsed*f)+0.3*sin(elapsed*f*2.53+1.2))
        }
        let x=lerp(a.p.x,b.p.x)+0.023*drift(4.3)
        items[0].p=P(bound(x,0,width),bound(lerp(a.p.z,b.p.z)+0.019*drift(3.2),0,depth))
        items[0].h=bound(lerp(a.height,b.height)+0.017*drift(5.4),0.02,120)
        focal=lerp(a.focal,b.focal)
        pan=a.pan==b.pan ? a.pan:turn(a.pan,b.pan)
        tilt=lerp(a.tilt,b.tilt)
        if a.following && b.following {
            items[0].yaw=0;items[0].manualTilt=nil
            pan=bound(pan+0.41*drift(3.68),-180,180)
            tilt=bound(tilt+0.31*drift(4.75),-90,90)
        } else {
            items[0].turn(turn(a.yaw,b.yaw)+0.41*drift(3.68),snap:false)
            items[0].manualTilt=bound(lerp(a.pitch,b.pitch)+0.31*drift(4.75),-90,90)
        }
    }
}
