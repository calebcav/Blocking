import Foundation

let rad = Double.pi / 180
func bound(_ v: Double,_ a: Double,_ b: Double) -> Double { min(max(a,v),b) }
func feet(_ v: Double) -> String {
    let inch = Int((v*12).rounded())
    return "\(inch/12)′ \(abs(inch%12))″"
}

// Projects and geometry stay in feet. Only editable measurements need sub-inch precision.
enum LengthInput {
    static func display(_ value:Double)->String {
        let total=Int((value*1200).rounded())
        let remainder=total%1200
        let fraction=remainder%100
        var inches=String(remainder/100)
        if fraction != 0 {
            inches+="."+(fraction<10 ? "0":"")+String(fraction%10==0 ? fraction/10:fraction)
        }
        return "\(total/1200)′ \(inches)″"
    }

    // Accept tape-measure notation, two numbers separated by a space, or decimal feet.
    static func parse(_ input:String)->Double? {
        guard input.count<=64 else {return nil}
        var text=input.lowercased().trimmingCharacters(in:.whitespacesAndNewlines)
        for unit in ["feet","foot","ft","′","’","‘"] {text=text.replacingOccurrences(of:unit,with:"'")}
        for unit in ["inches","inch","in","″","”","“"] {text=text.replacingOccurrences(of:unit,with:"\"")}
        let inchMark=text.last=="\""
        if inchMark {text.removeLast()}
        func number(_ field:Substring)->Double? {
            guard field.allSatisfy({$0.isNumber || $0=="." || $0==","}),
                  let v=Double(field.replacingOccurrences(of:",",with:".")),v.isFinite else {return nil}
            return v
        }
        func inchValue(_ words:[Substring])->Double? {
            guard let last=words.last else {return nil}
            if !last.contains("/") {return words.count==1 ? number(last):nil}
            let pair=last.split(separator:"/",omittingEmptySubsequences:false)
            guard pair.count==2,let n=number(pair[0]),let d=number(pair[1]),d>0 else {return nil}
            if words.count==1 {return n/d}
            guard words.count==2,let whole=number(words[0]) else {return nil}
            return whole+n/d
        }
        let parts=text.split(separator:"'",omittingEmptySubsequences:false)
        if parts.count==2 {
            let left=parts[0].split(whereSeparator:{$0.isWhitespace})
            guard left.count==1,let whole=number(left[0]) else {return nil}
            let right=parts[1].split(whereSeparator:{$0.isWhitespace})
            if right.isEmpty {return inchMark ? nil:whole}
            guard let inches=inchValue(right) else {return nil}
            return whole+inches/12
        }
        guard parts.count==1 else {return nil}
        let words=text.split(whereSeparator:{$0.isWhitespace})
        if inchMark || text.contains("/") {return inchValue(words).map{$0/12}}
        guard let first=words.first,let whole=number(first) else {return nil}
        if words.count==1 {return whole}
        guard words.count==2,let inches=number(words[1]) else {return nil}
        return whole+inches/12
    }
}

// Include the far wall even when a room ends between grid lines.
func snapLength(_ value:Double,step:Double,limit:Double)->Double {
    let grid=bound((value/step).rounded()*step,0,limit)
    return abs(value-limit)<abs(value-grid) ? limit:grid
}

struct P: Equatable, Codable, Sendable {
    var x: Double
    var z: Double
    init(_ x: Double,_ z: Double){ self.x=x; self.z=z }
    static func +(a:P,b:P)->P { P(a.x+b.x,a.z+b.z) }
    static func -(a:P,b:P)->P { P(a.x-b.x,a.z-b.z) }
    static func *(a:P,b:Double)->P { P(a.x*b,a.z*b) }
    var length: Double { hypot(x,z) }
    var angle: Double { atan2(x,z) }
    func rotate(_ a: Double) -> P { P(x*cos(a)+z*sin(a),z*cos(a)-x*sin(a)) }
    func dot(_ v:P) -> Double { x*v.x+z*v.z }
}

enum Kind: String, Codable, CaseIterable, Sendable {
    case camera="Canon R6",key="FS-300B",actor="Subject",sofa="Sofa",chair="Chair",table="Table",shelf="Cabinet",bed="Bed",wall="Wall",window="Window",rug="Rug",plant="Plant",art="Artwork",flag="Black flag"
    case reflector="Reflector",diffusion="Diffusion",mirror="Mirror"
    case extra="Person",door="Door",custom="OBJ model",bench="Bench",desk="Side table",counter="Counter",fridge="Fridge",microwave="Microwave",oven="Range",lamp="Lamp",mug="Mug",books="Books",vase="Vase",crate="Box",monitor="TV",wallTV="Wall TV",laptop="Laptop",curtain="Curtains"
    case lounge="Armchair",section="Sofa seat",corner="Corner",chaise="Chaise",pouf="Ottoman",stool="Stool"
    case coffee="Coffee table",dining="Round table",console="TV console",bookcase="Bookcase"
    case recordPlayer="Turntable",speaker="Speaker",succulent="Succulent",floorLamp="Floor lamp"
    case island="Island",sink="Sink",wallCabinet="Wall cabinet",screen="Slat divider"
    var size: [Double] {
        switch self {
        case .lounge:return [3.25,3,3]
        case .section,.corner:return [3,3,2.85]
        case .chaise:return [3,5.25,2.85]
        case .pouf:return [2.25,2.25,1.45]
        case .stool:return [1.45,1.45,2]
        case .coffee:return [3.9,2.1,1.32]
        case .dining:return [3.75,3.75,2.5]
        case .console:return [5.5,1.45,1.85]
        case .bookcase:return [3.6,1.17,6.4]
        case .recordPlayer:return [1.5,1.2,0.35]
        case .speaker:return [0.72,0.71,1.22]
        case .succulent:return [0.72,0.72,0.76]
        case .floorLamp:return [1.58,1.58,5.65]
        case .island:return [5.75,3,3]
        case .sink:return [3.5,2,4]
        case .wallCabinet:return [2.5,1,2.5]
        case .screen:return [4,0.55,7.2]
        case .extra:return [1.5,1.2,5.8]
        case .door:return [3,0.19,6.8]
        case .custom:return [2,2,2]
        case .bench:return [4,1.6,1.65]
        case .desk:return [2,2,1.93]
        case .counter:return [5,2,3]
        case .fridge:return [2.8,2.45,6.25]
        case .microwave:return [1.66,1.22,0.99]
        case .oven:return [2.5,2.26,3.05]
        case .lamp:return [1.12,1.12,1.68]
        case .mug:return [0.39,0.30,0.35]
        case .books:return [0.88,0.61,0.34]
        case .vase:return [0.61,0.61,1.1]
        case .crate:return [1.3,1.2,0.94]
        case .monitor:return [4.2,0.78,2.58]
        case .wallTV:return [4.2,0.78*0.2,2.58*0.887]
        case .laptop:return [1.2,0.87,0.82]
        case .curtain:return [4.8,0.28,6.8]
        case .camera: return [2.3,2.3,4.8]
        case .key: return [2,2,6.7]
        case .actor: return [1.5,1.2,5.8]
        case .sofa: return [7,2.8,2.9]
        case .chair: return [1.7,1.8,3]
        case .table: return [4,2.4,2.5]
        case .shelf: return [3.5,1.4,4]
        case .bed: return [5,6.7,2.1]
        case .wall: return [5,0.25,8]
        case .mirror: return [2.5,1,6]
        case .window: return [5,0.15,4]
        case .rug: return [7,5,0.04]
        case .plant: return [1.6,1.6,4.8]
        case .art: return [3.2,0.12,2.3]
        case .reflector,.diffusion:return [3.25,0.11,5.2]
        case .flag: return [3,0.12,6]
        }
    }
    var fixed: Bool { self == .camera || self == .actor }
    var rig:Bool {fixed || self == .key}
    var aimable:Bool {self == .camera || self == .key}
    var heightRange:ClosedRange<Double>? {
        switch self {
        case .camera:return 0.5...9
        case .key:return 1...12
        default:return nil
        }
    }
    var symbol:String {
        switch self {
        case .camera: return "video.fill"
        case .key: return "sun.max.fill"
        case .actor,.extra: return "person.fill"
        case .door:return "door.left.hand.open"
        case .monitor,.wallTV:return "tv"
        case .sofa,.section,.corner,.chaise: return "sofa"
        case .lounge,.stool,.pouf:return "chair"
        case .speaker:return "hifispeaker"
        case .recordPlayer:return "record.circle"
        case .console,.bookcase,.wallCabinet:return "cabinet"
        case .floorLamp:return "lamp.floor"
        case .succulent:return "leaf"
        case .coffee,.dining:return "table.furniture"
        case .chair: return "chair"
        case .bed: return "bed.double"
        case .plant: return "leaf"
        case .window: return "window.vertical.closed"
        case .art: return "photo"
        case .mirror:return "rectangle.portrait"
        case .wall: return "rectangle.split.3x1"
        case .table: return "table.furniture"
        case .flag: return "flag"
        default: return "rectangle"
        }
    }
}

enum LightTone:String,Codable,CaseIterable,Sendable {
    case amber="Warm",neutral="Neutral",blue="Cool",rose="Rose",cyan="Cyan",violet="Violet"
    var rgb:Int {switch self {
        case .amber:return 0xFFBF78
        case .neutral:return 0xFFF6E8
        case .blue:return 0x94C7FF
        case .rose:return 0xFF6180
        case .cyan:return 0x52FFF3
        case .violet:return 0xBD8AFF
    }}
    var linear:[Double] {
        [16,8,0].map{let c=Double((rgb >> $0)&255)/255;return c*c}
    }
}
struct PracticalLight:Codable,Equatable,Sendable {
    var on=true
    var dimmer=55.0
    var tone:LightTone
    var level:Double {on ? dimmer/100:0}
}
extension Kind {
    var isLamp:Bool {self == .lamp || self == .floorLamp}
    var luminous:Bool {isLamp || self == .wallTV || self == .monitor}
    var defaultLight:PracticalLight {PracticalLight(tone:isLamp ? .amber:.blue)}
}

struct KeyLight:Codable,Equatable,Sendable {
    var rgb:RGBLight?
    var reading:LightReading?
    var loss:Double?
    var power=55.0,kelvin=4300.0,diameter=36.0
    var radius:Double {diameter/24}
    var valid:Bool {
        rgb?.valid != false && reading?.valid != false && (0...5).contains(loss ?? 0) &&
        (loss==nil || (rgb==nil && reading==nil)) && (0...100).contains(power) && (2700...6500).contains(kelvin) && (1...100).contains(diameter)
    }
}

struct Item: Codable, Identifiable, Equatable, Sendable {
    var id=UUID()
    var kind: Kind
    var p: P
    var w: Double, d: Double, h: Double
    var yaw: Double
    // A manual tilt pairs with yaw to hold the head in world space.
    // Absent in older projects and when following the subject.
    var manualTilt:Double?
    var finish:Finish?
    var daylight:Double?
    var shade:WindowTreatment?,opening:Double?,modifier:Double?
    var label:String?,mesh:Mesh?,parent:UUID?,texture:Surface?
    var look:Look?,individualPose:Pose?,tracks:Bool?
    var swing:Double?,sill:Double?
    var doorStyle:DoorStyle?,panes:WindowPanes?
    var rightArm:Bool?
    var wallID:UUID?
    // Missing means legacy decorative glow. Preserve those frames until explicitly enabled.
    var practical:PracticalLight?
    var slot:Int?,inactive:CameraProfile?,framing:Framing?,motion:CameraMove?
    var actorPath:[ActorMark]?
    var response:SurfaceResponse?
    var keyLight:KeyLight?
    var fixture:KeyLight {
        get {keyLight ?? KeyLight()}
        set {keyLight=newValue}
    }
    init(_ kind:Kind,_ x:Double,_ z:Double,_ yaw:Double=0){
        self.kind=kind; p=P(x,z); self.yaw=yaw
        if kind == .wallCabinet {sill=4.5}
        if kind.luminous {practical=kind.defaultLight}
        if kind == .key {keyLight=KeyLight()}
        if kind == .flag {modifier=85}
        let a=kind.size; w=a[0]; d=a[1]; h=a[2]
    }
    func clearance(_ point:P) -> Double {
        let q=(point-p).rotate(-yaw*rad)
        return hypot(max(abs(q.x)-w/2,0),max(abs(q.z)-d/2,0))
    }
    var blocks:Bool { doorStyle != .passage && !kind.rig && ![.rug,.art,.window].contains(kind) }
    var extent:P {
        let c=abs(cos(yaw*rad)),s=abs(sin(yaw*rad))
        return P(w*c+d*s,d*c+w*s)*0.5
    }
}

struct Setup: Codable, Equatable, Sendable {
    var rooms:[Zone]?
    var flooring:Finish?, paint:Finish?
    var flooringTexture:Surface?,wallTexture:Surface?
    var floorResponse:SurfaceResponse?,wallResponse:SurfaceResponse?
    var width=15.0, depth=12.0, ceiling=9.0
    var items=[Item(.camera,7.5,10.25),Item(.key,3.5,7.25),Item(.actor,7.5,4.25),
               Item(.sofa,7.1,1.5),Item(.art,5.35,0.1),Item(.plant,12.35,1.45),Item(.window,0.1,4,90),Item(.rug,7.5,6.3)]
    var focal=40.0, sensor=94.0, pan=0.0, tilt=0.0
    // Version 1 and earlier version 2 projects had a pinhole camera.
    // A missing optional decodes as nil so those shots keep their original look.
    var lens:LensSettings?=LensSettings()
    // Missing in older files. Their fixed development is the reference look.
    var exposure:ExposureSettings?
    var atmosphere:LightingSettings?
    var ambient=22.0
    var storedPose:Pose?
    var seated=false, faceCamera=true, grids=true
    var cam:Item { items[0] }
    var keys:[Item] {items.filter{$0.kind == .key}}
    // The camera and tracked person are required. A light can occupy any other slot.
    var actorIndex:Int {items.firstIndex(where:{$0.kind == .actor})!}
    var actor:Item {items[actorIndex]}
    func name(_ item:Item)->String {
        if item.kind == .camera && cameras.count>1 {return "Camera "+item.cameraLetter}
        guard item.kind == .key,let index=keys.firstIndex(where:{$0.id==item.id}) else {return item.title}
        return (item.fixture.rgb==nil ? "Key ":"RGB ")+String(index+1)
    }
    var headRest:Double {
        guard pose.horizontal,let o=support else {return 0}
        let local=(actor.p+P(0,-2.425*actorScale).rotate(actorAngle)-o.p).rotate(-o.yaw*rad)
        if o.kind == .sofa && abs(local.x)>o.w*0.32 {return min(0.19*o.h,0.50*actorScale)}
        if o.kind == .bed && local.z < -0.24*o.d {return 0.07*o.h}
        return 0
    }
    var eyes:Double {
        switch pose {
        case .standing:return actor.h*0.922
        case .sitting:return surfaceHeight+2.79*actorScale
        case .back,.prone:return surfaceHeight+0.51*actorScale+headRest
        }
    }
    // Shared by the stage handles, plan cones, 3D models and camera renderer.
    // Headings start at +Z. Positive tilt points above the horizon.
    func heading(_ gear:Item)->Double {
        if gear.manualTilt != nil {return gear.yaw*rad}
        return (headPoint-gear.p).angle+(gear.kind == .camera ? (gear.inactive?.pan ?? pan)*rad:0)
    }
    func tiltAngle(_ gear:Item)->Double {
        if let manual=gear.manualTilt {return manual*rad}
        if gear.kind == .key {return atan2(eyes-gear.h,(headPoint-gear.p).length)}
        return atan2(eyes-(pose.horizontal ? 0.0:0.43)-gear.h,max(0.01,(headPoint-gear.p).length))+(gear.inactive?.tilt ?? tilt)*rad
    }
    var aim:Double {heading(cam)}
    var fov:Double { 2*atan(35.9*sensor/200/focal*framing.horizontalScale) }
    var distance:Double { (headPoint-cam.p).length }
    var span: Double { 2*distance*tan(fov/2) }
    func lightDistance(_ key:Item)->Double { hypot((headPoint-key.p).length,eyes-key.h) }
    func keyAngle(_ key:Item)->Double {
        let a=(cam.p-headPoint).angle-(key.p-headPoint).angle
        return acos(bound(cos(a),-1,1))/rad
    }
    var pitch:Double {tiltAngle(cam)}
    func contains(_ p:P,_ radius:Double)->Bool {
        min(p.x,p.z,width-p.x,depth-p.z)>=radius
    }
    func obstruction(from point:P, height:Double)->Item? {
        let delta=headPoint-point
        let restingOn=support?.id,eyeLevel=eyes
        return barriers.first { o,base in
            guard o.id != restingOn else {return false}
            let a=(point-o.p).rotate(-o.yaw*rad),v=delta.rotate(-o.yaw*rad)
            var near=0.0,far=0.999
            for (start,dir,half) in [(a.x,v.x,o.w/2),(a.z,v.z,o.d/2),(height-base-o.h/2,eyeLevel-height,o.h/2)] {
                if abs(dir)<0.00001 { if abs(start)>half {return false};continue }
                let t=(-half-start)/dir,u=(half-start)/dir
                near=max(near,min(t,u));far=min(far,max(t,u))
            }
            return near<=far
        }?.0
    }
    func standIssue(_ o: Item)->String? {
        let r=o.w/2
        if !withinPlan(o.p) || !contains(o.p,r) {return "too close to a wall"}
        if let f=barriers.first(where:{$0.1<o.h && $0.0.clearance(o.p)<r})?.0 {return "overlaps "+f.kind.rawValue.lowercased()}
        if pose == .standing ? (o.p-headPoint).length<r+0.6:subjectFootprint.clearance(o.p)<r {return "too close to subject"}
        return nil
    }
    var issues:[String] {
        var result=[String]()
        let lights=keys,tripods=cameras,stands=tripods+lights
        for o in stands {
            let name=o.kind == .camera ? (tripods.count==1 ? "Tripod":self.name(o)):(lights.count==1 ? "Light stand":self.name(o))
            if let issue=standIssue(o){result.append(name+" "+issue)}
            if o.manualTilt==nil,let f=obstruction(from:o.p,height:o.h){result.append(name+" sightline blocked by "+f.kind.rawValue.lowercased())}
        }
        if stands.indices.contains(where:{i in
            let a=stands[i]
            return stands.dropFirst(i+1).contains{(a.p-$0.p).length<(a.w+$0.w)/2}
        }) {result.append("Stand footprints overlap")}
        let obstacles=barriers
        for key in lights {
            let r=key.fixture.radius
            if !contains(key.p,r) || key.h+r>ceiling || key.h<r || obstacles.contains(where:{$0.1+$0.0.h>key.h-r && $0.1<key.h+r && $0.0.clearance(key.p)<r}) {
                result.append(lights.count==1 ? "Check softbox clearance":"Check "+name(key)+" softbox clearance")
            }
        }
        if tripods.contains(where:{$0.h>ceiling}) || bodyHeight>ceiling {result.append("Check ceiling height")}
        let restingOn=support?.id,level=eyes
        if obstacles.contains(where:{$0.0.id != restingOn && $0.0.h+$0.1>=level && $0.1<=level && $0.0.clearance(headPoint)<0.35}){result.append("Subject inside furniture or wall")}
        if pose.horizontal {
            let r=subjectFootprint.extent
            if min(actor.p.x,width-actor.p.x)<r.x || min(actor.p.z,depth-actor.p.z)<r.z {result.append("Subject extends past a wall")}
        }
        for o in items where o.wallMounted && panelFace(for:o)==nil {
            let message=o.kind == .mirror ? "Check mirror size against wall":o.kind == .wallCabinet ? "Check cabinet size against wall":"Check TV size against wall"
            if !result.contains(message){result.append(message)}
        }
        if customPlan && items.contains(where:{!withinPlan($0.p)}) {result.append("Objects outside the floor plan")}
        if cam.manualTilt==nil && abs(pan)*rad>fov/2 {result.append("Subject outside frame")}
        return result
    }
    // Sample the circle giving a desired horizontal span at the subject.
    func candidates(span wanted:Double)->[P] {
        let radius=wanted/(2*tan(fov/2)),lights=keys+cameras.filter{$0.id != cam.id}
        return (0..<72).compactMap { n in
            let p=headPoint+P(0,radius).rotate(Double(n)*5*rad)
            var test=cam; test.p=p
            guard standIssue(test)==nil,obstruction(from:p,height:cam.h)==nil else {return nil}
            for key in lights {
                guard (p-key.p).length>(cam.w+key.w)/2 else {return nil}
                let offset=(key.p-p).rotate(-(headPoint-p).angle)
                if offset.z>0 && abs(offset.x)<offset.z*tan(fov/2)+(key.kind == .camera ? key.w/2:key.fixture.radius) {return nil}
            }
            return p
        }
    }
    mutating func fit(){
        for i in items.indices {
            items[i].p=P(bound(items[i].p.x,0,width),bound(items[i].p.z,0,depth))
        }
    }
    var valid:Bool {
        guard (3...80).contains(width),(3...80).contains(depth),(3...25).contains(ceiling),
              (2...180).contains(items.count),cam.kind == .camera,
              items.filter({$0.kind == .actor}).count==1,
              Set(items.map(\.id)).count==items.count,(10...300).contains(focal),(40...100).contains(sensor),
              abs(pan)<=180,abs(tilt)<=90,(0...100).contains(ambient) else {return false}
        guard environment.valid,camerasValid,layoutValid,placementValid() else {return false}
        return items.allSatisfy { i in
            (i.manualTilt==nil || (i.kind.aimable && abs(i.manualTilt ?? 0)<=90 && abs(i.yaw)<=180)) &&
            (i.kind == .key ? i.keyLight?.valid==true:i.keyLight==nil) &&
            i.lightingValid && (i.practical==nil || i.kind.luminous) && (0...100).contains(i.practical?.dimmer ?? 0) &&
            (0...100).contains(i.daylight ?? 0) && min(i.w,i.d,i.h)>0 && max(i.w,i.d,i.h)<=120 && abs(i.yaw)<=360 && contains(i.p,-0.01)
        }
    }
}
struct Shot: Codable, Identifiable, Equatable, Sendable {
    var id=UUID()
    var name: String
    var setup:Setup
    var sceneID:UUID?
    var notes:String?
    var duration:Double?
    var filmed:Bool?
    var reference:ShotReference?
    var takeLog:TakeLog?
}
struct SavedRoom: Codable, Identifiable, Equatable, Sendable {
    var id=UUID()
    var name:String
    var setup:Setup
}
struct Project: Codable, Equatable, Sendable {
    var version=2
    var live=Setup()
    var shots:[Shot]=[]
    var scenes:[ShootScene]?
    var inventory:Inventory?
    var savedRooms:[SavedRoom]?
    static func read(_ data:Data) throws -> Project {
        let decoder=JSONDecoder()
        var p=try decoder.decode(Project.self,from:data)
        if p.version==1 {
            // The original format kept the single fixture's settings on each setup.
            struct Legacy:Decodable {
                struct OldShot:Decodable {let setup:KeyLight}
                let live:KeyLight,shots:[OldShot]
            }
            let legacy=try decoder.decode(Legacy.self,from:data)
            func migrate(_ scene:inout Setup,_ light:KeyLight)throws {
                guard scene.items.count>=3,scene.items[1].kind == .key,scene.items[2].kind == .actor,
                      scene.keys.count==1 else {throw CocoaError(.fileReadCorruptFile)}
                scene.items[1].fixture=light
            }
            try migrate(&p.live,legacy.live)
            for i in p.shots.indices {try migrate(&p.shots[i].setup,legacy.shots[i].setup)}
            p.version=2
        }
        let rooms=p.savedRooms ?? []
        guard p.version==2,p.planValid,p.live.valid,p.shots.allSatisfy({$0.setup.valid}),
              Set(p.shots.map(\.id)).count==p.shots.count,
              Set(rooms.map(\.id)).count==rooms.count,
              Set(rooms.map{$0.name.lowercased()}).count==rooms.count,
              rooms.allSatisfy({!$0.name.isEmpty && $0.name==$0.name.trimmingCharacters(in:.whitespacesAndNewlines) && $0.setup.valid})
        else {throw CocoaError(.fileReadCorruptFile)}
        return p
    }
}

extension Project {
    var liveIsSaved:Bool {
        shots.contains{$0.setup==live} || savedRooms?.contains{$0.setup==live}==true
    }

    // The room picker confirms unsaved changes itself and leaves the shoot plan alone.
    mutating func use(_ setup:Setup,backup:Bool=true) {
        if backup && setup != live && !liveIsSaved {
            shots.append(Shot(name:"Previous setup",setup:live))
        }
        live=setup
    }

    func roomNameAvailable(_ name:String,except id:UUID?=nil)->Bool {
        let clean=name.trimmingCharacters(in:.whitespacesAndNewlines)
        return !clean.isEmpty && savedRooms?.contains{$0.id != id && $0.name.lowercased()==clean.lowercased()} != true
    }

    @discardableResult mutating func saveRoom(_ name:String)->UUID? {
        guard roomNameAvailable(name),live.valid else {return nil}
        let room=SavedRoom(name:name.trimmingCharacters(in:.whitespacesAndNewlines),setup:live)
        savedRooms=[room]+(savedRooms ?? [])
        return room.id
    }

    mutating func renameRoom(_ id:UUID,to name:String) {
        guard roomNameAvailable(name,except:id),let i=savedRooms?.firstIndex(where:{$0.id==id}) else {return}
        savedRooms?[i].name=name.trimmingCharacters(in:.whitespacesAndNewlines)
    }

    mutating func updateRoom(_ id:UUID) {
        guard live.valid,let i=savedRooms?.firstIndex(where:{$0.id==id}) else {return}
        savedRooms?[i].setup=live
    }

    mutating func removeRoom(_ id:UUID) {
        savedRooms?.removeAll{$0.id==id}
        if savedRooms?.isEmpty==true {savedRooms=nil}
    }

    // Preserve local edits and make importing the same project twice a no-op.
    mutating func mergeRooms(_ incoming:[SavedRoom]) {
        guard !incoming.isEmpty else {return}
        var rooms=savedRooms ?? []
        importing: for var room in incoming {
            let original=room.name
            var suffix=2
            while let existing=rooms.first(where:{$0.name.lowercased()==room.name.lowercased()}) {
                if existing.setup==room.setup {continue importing}
                room.name="\(original) (\(suffix))"
                suffix+=1
            }
            if rooms.contains(where:{$0.id==room.id}) {room.id=UUID()}
            rooms.append(room)
        }
        savedRooms=rooms
    }
}

extension Setup {
    // Angle is relative to the camera, positive toward screen right.
    // Prefer the current throw and test nearby distances in 3-inch increments.
    func keyPlacement(_ key:Item,degrees:Double)->P? {
        guard distance>0.1 else {return nil}
        let forward=(cam.p-headPoint)*(1/distance)
        let direction=forward.rotate(degrees*rad)
        let wanted=bound((key.p-headPoint).length,2,12)
        let ranges=(8...48).map{Double($0)/4}.sorted{abs($0-wanted)<abs($1-wanted)}
        let r=key.fixture.radius,others=keys.filter{$0.id != key.id}
        guard key.h+r<=ceiling else {return nil}
        for length in ranges {
            let p=headPoint+direction*length
            var test=key;test.p=p
            if standIssue(test) != nil || !contains(p,r) || cameras.contains(where:{(p-$0.p).length<(key.w+$0.w)/2}) {continue}
            if others.contains(where:{($0.p-p).length<max(($0.w+key.w)/2,r+$0.fixture.radius)}) {continue}
            if barriers.contains(where:{$0.0.h+$0.1>key.h-r && $0.1<key.h+r && $0.0.clearance(p)<r}) {continue}
            if obstruction(from:p,height:key.h) != nil {continue}
            let local=(p-cam.p).rotate(-aim)
            if local.z>0 && abs(local.x)<local.z*tan(fov/2)+r {continue}
            return p
        }
        return nil
    }
}

extension Setup {
    static let zoomRange=24.0...105.0
    mutating func adjustHeight(_ id:UUID,inches:Double){
        guard let i=items.firstIndex(where:{$0.id==id}),let range=items[i].kind.heightRange else {return}
        items[i].h=bound(items[i].h+inches/12,range.lowerBound,range.upperBound)
    }
    mutating func move(_ id:UUID,to p:P,snap:Bool){
        guard let i=items.firstIndex(where:{$0.id==id}) else {return}
        func quant(_ x:Double)->Double {snap ? (x*4).rounded()/4:x}
        var target=items[i]
        target.p=P(bound(quant(p.x),0,width),bound(quant(p.z),0,depth))
        if target.kind == .wallCabinet {
            guard let face=panelFace(for:target),let next=mountedPanel(target,on:face,snap:snap) else {return}
            items[i]=next
            return
        }
        if (target.hangs && snap) || target.kind == .door || target.wallMounted {target=mounted(target)}
        if snap && target.kind.floorPiece {
            // Evaluate the join at the reachable center when the cursor is
            // against a wall, just as we do for a fresh shelf drop.
            if target.kind.counterUnit {target=clampedToRoom(target)}
            target=snappedFurniture(target).item
        }
        guard let next=clearOfWalls(target,from:items[i].p) else {return}
        items[i]=resting(next)
    }
}

// Retain the original single-string JSON representation. Custom swatches
// are stored in sRGB so a project looks the same on another Mac.
struct Finish:RawRepresentable,Hashable,CaseIterable,Codable,Sendable {
    let rawValue:String
    let rgb:Int
    private init(_ name:String,_ color:Int) {rawValue=name;rgb=color}
    static let birch=Finish("birch",0xEAD1A6),oak=Finish("oak",0xBE8650),walnut=Finish("walnut",0x744735)
    static let cream=Finish("cream",0xF8E9D0),sage=Finish("sage",0x96AE91),lagoon=Finish("lagoon",0x407D82)
    static let clay=Finish("clay",0xC87056),honey=Finish("honey",0xEBB749),slate=Finish("slate",0x454858)
    static let allCases=[birch,oak,walnut,cream,sage,lagoon,clay,honey,slate]
    static func custom(_ rgb:Int)->Self {
        let value=rgb & 0xFFFFFF
        return Finish(String(format:"#%06X",value),value)
    }
    init?(rawValue:String) {
        if let preset=Self.allCases.first(where:{$0.rawValue==rawValue}) {self=preset;return}
        guard rawValue.first=="#",rawValue.utf8.count==7,rawValue.dropFirst().allSatisfy(\.isHexDigit),
              let value=Int(rawValue.dropFirst(),radix:16) else {return nil}
        self = .custom(value)
    }
    var wood:Bool {self == .birch || self == .oak || self == .walnut}
}

extension Item {
    static let mirrorThickness=0.16
    // A mirror has a bottom height only while attached to a wall.
    var wallMounted:Bool {kind.requiresWallMount || (kind == .mirror && sill != nil)}
    var hangs:Bool {kind == .window || kind == .art || kind == .door || wallMounted}
    var rotatable:Bool {kind != .door && !wallMounted}
    mutating func turn(_ degrees:Double,snap:Bool){
        let d=snap ? (degrees/15).rounded()*15:degrees
        yaw=atan2(sin(d*rad),cos(d*rad))/rad
        yaw=(yaw*100).rounded()/100
    }
}

extension Setup {
    // Add at the first clear angle. If the room is crowded leave the new
    // light selectable so it can still be positioned by hand.
    mutating func addKey(copying original:Item?=nil)->UUID? {
        guard items.count<180 else {return nil}
        let base=original?.p ?? actor.p+P(-4,3)
        var key=original ?? placed(.key,at:base,snap:false)
        key.id=UUID()
        // Start on the unlit side when a second light is added.
        let other=original ?? keys.first
        let side=other.map{($0.p-headPoint).rotate(-(cam.p-headPoint).angle).x<0 ? 1.0 : -1.0} ?? -1.0
        let angles=other==nil ? [45.0,-45,90,-90,110,-110,135,-135]:[90.0,45,110,135,-90,-45,-110,-135]
        for angle in angles {
            if let p=keyPlacement(key,degrees:angle*side) {
                key.p=p
                items.append(key)
                return key.id
            }
        }
        let candidates=[base,P(width/2,depth/2),P(2,2),P(width-2,2),P(2,depth-2),P(width-2,depth-2)]+zones.map(\.center)
        let occupied=keys+cameras+[actor]
        let points=candidates.map{placed(.key,at:$0,snap:false).p}.filter{withinPlan($0)}
        func space(_ p:P)->Double {occupied.map{($0.p-p).length}.min() ?? 0}
        if let point=points.max(by:{space($0)<space($1)}) {key.p=point}
        items.append(key)
        return key.id
    }
    func buildItem(_ kind:Kind,at point:P,snap:Bool,brush:BuildBrush)->Item {
        var item=Item(kind,point.x,point.z)
        if kind == .wall {item.h=ceiling}
        if kind == .key {item.h=min(item.h,ceiling-item.fixture.radius)}
        if kind == .window {item.daylight=Item.defaultDaylight}
        if snap {item.p=P((point.x*4).rounded()/4,(point.z*4).rounded()/4)}
        if kind == .mirror {item.turn((cam.p-item.p).angle/rad,snap:snap)}
        if kind.takesPaint {item.finish=brush.finish}
        if kind.canTurnBeforePlacement,brush.turns != 0 {item.turn(item.yaw+Double(brush.turns)*90,snap:false)}
        if kind == .extra,brush.turns != 0 {item.tracks=false}
        return item
    }
    private func clampedToRoom(_ source:Item)->Item {
        var item=source
        let dx=min(width/2,item.extent.x),dz=min(depth/2,item.extent.z)
        item.p=P(bound(item.p.x,dx,width-dx),bound(item.p.z,dz,depth-dz))
        return item
    }
    func placed(_ kind:Kind,at point:P,snap:Bool,brush:BuildBrush=BuildBrush())->Item {
        var item=buildItem(kind,at:point,snap:snap,brush:brush)
        if item.kind == .wallCabinet,let face=panelFace(for:item),let panel=mountedPanel(item,on:face,snap:snap) {return panel}
        if item.hangs {return mounted(item)}
        item=clampedToRoom(item)
        if snap && kind.floorPiece {item=snappedFurniture(item).item}
        return resting(clearOfWalls(item) ?? item)
    }
}

// The history is transient. A continuous drag or slider change is one edit.
struct History {
    var past=[Project](),future=[Project]()
    private var restoring:Project?
    private var lastTime = -Double.infinity
    private var lastField:String?
    mutating func record(_ old:Project,_ new:Project,now:Double,gesture:Bool){
        if restoring==new {restoring=nil;return}
        restoring=nil
        guard old != new else {return}
        let sameObjects=old.live.items.map(\.id)==new.live.items.map(\.id)
        var field:String?
        if sameObjects && old.shots==new.shots && old.scenes==new.scenes && old.inventory==new.inventory && old.savedRooms==new.savedRooms && gesture {
            let parents=zip(old.live.items,new.live.items).filter{$0 != $1 && $1.parent==nil}
            if parents.count==1,let root=parents.first,root.0.p != root.1.p || root.0.yaw != root.1.yaw {
                field=root.0.id.uuidString+(root.0.p != root.1.p ? "move":"turn")
            }
            let changes=zip(old.live.items,new.live.items).filter{$0 != $1}
            if let (a,b)=changes.first,changes.count==1 {
                let key=a.p != b.p ? "move":a.yaw != b.yaw ? "turn":a.finish != b.finish ? "paint":"size"
                field=a.id.uuidString+key
            } else if changes.isEmpty {field="scene"}
        }
        if field==nil || field != lastField || now-lastTime>0.48 {
            past.append(old)
            if past.count>60 {past.removeFirst()}
        }
        future=[];lastField=field;lastTime=now
    }
    mutating func restore(_ current:Project,redo:Bool)->Project {
        let next=redo ? future.popLast():past.popLast()
        guard let next else {return current}
        if redo {past.append(current)} else {future.append(current)}
        restoring=next;lastField=nil
        return next
    }
}

extension Item {
    static let defaultDaylight=55.0
    var daylightLevel:Double {
        kind == .window ? (daylight ?? Self.defaultDaylight):0
    }
}

enum MonitorMix:String,CaseIterable {
    case all="All lights",windows="Windows only",without="No daylight"
}

extension Setup {
    // Audition lighting changes without modifying a shot, the 3D editor or an export.
    func monitor(_ mix:MonitorMix,mutePracticals:Bool=false)->Setup {
        guard mix != .all || mutePracticals else {return self}
        var scene=self
        if mix == .windows {
            scene.ambient=0
            for i in items.indices where items[i].kind == .key {scene.items[i].fixture.power=0}
        }
        if mutePracticals || mix == .windows {
            for i in items.indices where items[i].kind.luminous {
                var lamp=items[i].practical ?? items[i].kind.defaultLight
                lamp.on=false
                scene.items[i].practical=lamp
            }
        }
        if mix == .without {
            for i in items.indices where items[i].kind == .window {scene.items[i].daylight=0}
        }
        return scene
    }

    // Scans can put a window at the center of a solid wall with its normal
    // pointing outdoors. Derive a common interior plane for glass and light.
    func mountedWindow(_ item:Item)->Item {
        guard item.kind == .window else {return item}
        var pane=item
        let inward=P(width/2,depth/2)-item.p
        var normal=P(0,1).rotate(item.yaw*rad)
        let perimeter=(abs(normal.x)>0.97 && min(item.p.x,width-item.p.x)<0.65) ||
                      (abs(normal.z)>0.97 && min(item.p.z,depth-item.p.z)<0.65)
        let walls=items.filter {o in
            guard o.kind == .wall,abs(cos((item.yaw-o.yaw)*rad))>0.99 else {return false}
            let local=(item.p-o.p).rotate(-o.yaw*rad)
            return abs(local.x)<=o.w/2 && abs(local.z)<=o.d/2+0.14
        }
        if !customPlan && (perimeter || !walls.isEmpty) && normal.dot(inward)<0 {
            pane.turn(item.yaw+180,snap:false)
            normal=normal*(-1)
        }
        for wall in walls {
            let shift=wall.d/2+pane.d*0.27+0.01-(pane.p-wall.p).dot(normal)
            if shift>0 {pane.p=pane.p+normal*shift}
        }
        return pane
    }
}

enum Pose:String,Codable,CaseIterable,Sendable {
    case standing="Standing",sitting="Sitting",prone="Prone",back="On back"
    var horizontal:Bool {self == .back || self == .prone}
}

extension Setup {
    // Keep the original seated field readable by older shot files.
    var pose:Pose {
        get { storedPose ?? (seated ? .sitting:.standing) }
        set {
            if newValue.horizontal && !pose.horizontal && faceCamera {
                items[actorIndex].yaw=90
            }
            storedPose=newValue.horizontal ? newValue:nil
            seated=newValue == .sitting
        }
    }
    var actorScale:Double {actor.h/5.8}
    var supports:[Item] {
        items.filter{canRest(on:$0)}
    }
    func canRest(on o:Item)->Bool {
        switch pose {
        case .standing:return false
        case .sitting:return o.kind.seat || o.kind == .bed
        case .back,.prone:return o.kind == .bed || o.kind == .sofa
        }
    }
    var support:Item? {
        guard pose != .standing else {return nil}
        return items.last {canRest(on:$0) && $0.clearance(actor.p)<0.001}
    }
    var surfaceHeight:Double {
        if let o=support {
            switch o.kind {
            case .bench,.stool,.pouf:return o.topLevel
            case .lounge,.section,.corner,.chaise:return o.h*0.52
            case .bed:return o.h*0.827
            case .chair:return o.h*0.59
            case .sofa:return o.h*0.53
            default:break
            }
        }
        return items.filter{$0.kind == .rug && $0.clearance(actor.p)<0.001}.map(\.h).max() ?? 0
    }
    var actorAngle:Double {
        if pose.horizontal {return actor.yaw*rad}
        return faceCamera ? (cam.p-actor.p).angle:actor.yaw*rad
    }
    var torsoLift:Double {
        asin(bound((headRest/actorScale+0.105)/2.5,0,0.55))
    }
    var headPoint:P {
        pose.horizontal ? actor.p+P(0,(0.075-2.5*cos(torsoLift))*actorScale).rotate(actorAngle):actor.p
    }
    var headTurn:Double {
        guard pose.horizontal else {return 0}
        let side=(cam.p-headPoint).rotate(-actorAngle).x
        let sign=side<0 ? -1.0:1.0
        if pose == .prone {return .pi+(faceCamera ? -sign:1)*1.38}
        return faceCamera ? sign*0.46:0
    }
    var bodyHeight:Double {
        pose.horizontal ? surfaceHeight+1.06*actorScale+headRest:eyes+0.52*actorScale
    }
    mutating func positionSubject(on prop:Item){
        guard canRest(on:prop) else {return}
        let offset:Double
        if pose.horizontal {
            offset=prop.kind == .sofa ? prop.d*0.13:0
            items[actorIndex].yaw=prop.yaw
            if prop.kind == .sofa {items[actorIndex].turn(prop.yaw+90,snap:false)}
        } else {
            offset=prop.kind == .bed || prop.kind == .chaise ? max(0,prop.d/2-0.89*actorScale):prop.d*0.11
            items[actorIndex].yaw=prop.yaw;faceCamera=false
        }
        let side=prop.kind == .corner ? prop.w*(prop.rightArm==true ? -0.11:0.11):0
        items[actorIndex].p=prop.p+P(side,offset).rotate(prop.yaw*rad)
        fit()
    }
    var subjectFootprint:Item {
        var o=actor
        o.yaw=actorAngle/rad
        o.w=1.8*actorScale
        o.d=pose.horizontal ? actor.h:actor.d
        if pose == .sitting {
            o.d=(support == nil ? 3.57:2.47)*actorScale
            o.p=o.p+P(0,o.d/2-0.47*actorScale).rotate(actorAngle)
        }
        return o
    }
}

enum FocusMode:String,Codable,CaseIterable,Sendable {
    case subject="Subject",manual="Manual",sharp="All sharp"
}
struct LensSettings:Codable,Equatable,Sendable {
    static let stops:[Double]=[1.4,1.8,2,2.8,4,5.6,7.1,8,11,16,22]
    static let distances=1.0...160.0
    var aperture=4.0
    var mode=FocusMode.subject
    var manualFeet=6.0
    var valid:Bool {Self.stops.contains(aperture) && Self.distances.contains(manualFeet)}
    static func label(_ f:Double)->String {String(format:f.rounded()==f ? "f/%.0f":"f/%.1f",f)}
}

struct FocusPlane:Equatable,Sendable {
    let distance:Double,radius:Double,near:Double,far:Double?
    init(distance:Double,focalMM:Double,aperture:Double,crop:Double) {
        self.distance=distance
        // Thin lens with fixed framing. Scale the entrance pupil by the
        // conjugate distance ratio to retain the original angle of view.
        let f=focalMM/304.8
        radius=f/(2*aperture)*distance/(distance-f)
        // Approximate acceptable blur for the same output size at each crop.
        let tolerance=0.03*crop/304.8
        let t=aperture*tolerance*(distance-f)/(f*f)
        near=distance/(1+t)
        far=t<1 ? distance/(1-t):nil
    }
    var rangeLabel:String {feet(near)+" – "+(far.map(feet) ?? "∞")}
}

extension Setup {
    var optics:LensSettings {
        get {lens ?? LensSettings(mode:.sharp)}
        set {lens=newValue}
    }
    func axialDepth(_ p:P,height:Double)->Double {
        (p-cam.p).dot(P(0,1).rotate(aim))*cos(pitch)+(height-cam.h)*sin(pitch)
    }
    // The eye marks on the head are forward of the actor's pivot. Follow
    // the nearer eye, including the head turn and torso lift in lying poses.
    var eyeFocus:Double {
        let lying=pose.horizontal,scale=actorScale
        let lift=lying ? torsoLift:0
        let depths=[-0.167,0.167].map {x in
            let local=P(x,0.392).rotate(headTurn)
            let planar=P(local.x,lying ? local.z*sin(lift):local.z)
            let p=headPoint+planar.rotate(actorAngle)*scale
            let h=eyes+(lying ? local.z*cos(lift)*scale:0)
            return axialDepth(p,height:h)
        }
        return min(depths[0],depths[1])
    }
    var focusPlane:FocusPlane? {
        guard optics.mode != .sharp else {return nil}
        let depth=optics.mode == .subject ? eyeFocus:optics.manualFeet
        guard LensSettings.distances.contains(depth) else {return nil}
        return FocusPlane(distance:depth,focalMM:focal,aperture:optics.aperture,crop:sensor/100*framing.ratio.widthFraction)
    }
    mutating func changeFocus(_ mode:FocusMode) {
        if mode == optics.mode {return}
        var value=optics
        if mode == .manual,let plane=focusPlane {value.manualFeet=plane.distance}
        value.mode=mode
        optics=value
    }
    mutating func setFocusDistance(_ feet:Double){
        guard LensSettings.distances.contains(feet) else {return}
        var value=optics
        value.manualFeet=feet
        value.mode = .manual
        optics=value
    }
    mutating func setAperture(_ stop:Double,keepSharp:Bool=false){
        guard LensSettings.stops.contains(stop) else {return}
        var value=optics
        if value.mode == .sharp && !keepSharp {value.mode = .subject}
        value.aperture=stop
        optics=value
    }
}

// Camera gain is relative to the original monitor look.
struct ExposureSettings:Codable,Equatable,Sendable {
    static let sensitivities=[100,125,160,200,250,320,400,500,640,800,1000,1250,1600,2000,2500,3200,4000,5000,6400,8000,10000,12800,16000,20000,25600]
    static let shutters=[24,25,30,40,48,50,60,80,100,120,125,160,200,240,250,320,400,500,640,800,1000,1250,1600,2000]
    static let temperatures=2500...7500
    var manual=false
    var iso=800
    var shutter=50 // denominator in seconds
    var kelvin=5600
    var valid:Bool {
        Self.sensitivities.contains(iso) && Self.shutters.contains(shutter) &&
        Self.temperatures.contains(kelvin) && kelvin%100==0
    }
    func multiplier(at aperture:Double)->Double {
        guard manual else {return 1}
        let ratio=4/aperture
        return Double(iso)/800 * (50/Double(shutter)) * ratio*ratio
    }
    func stopLabel(at aperture:Double)->String {
        guard manual else {return "Fixed"}
        let stops=log2(multiplier(at:aperture))
        return abs(stops)<0.05 ? "0.0":String(format:"%+.1f",stops)
    }
    // Use the same approximate source colors as the key. White balance applies
    // the inverse color shift to every source, normalized for source luminance.
    static func sourceRGB(_ temperature:Double)->SIMD3<Double> {
        let t=(temperature-2700)/3800
        return SIMD3(1.12-t*0.31,0.49+t*0.47,0.20+t*0.94)
    }
    var whiteBalance:SIMD3<Double> {
        if kelvin==5600 {return SIMD3(repeating:1)}
        func normalized(_ rgb:SIMD3<Double>)->SIMD3<Double> {
            rgb/(0.2126*rgb.x+0.7152*rgb.y+0.0722*rgb.z)
        }
        return normalized(Self.sourceRGB(5600))/normalized(Self.sourceRGB(Double(kelvin)))
    }
}

extension Setup {
    var cameraSettings:ExposureSettings {
        get {exposure ?? ExposureSettings()}
        set {exposure=newValue == ExposureSettings() ? nil:newValue}
    }
    var cameraGain:SIMD3<Float> {
        SIMD3<Float>(cameraSettings.whiteBalance*cameraSettings.multiplier(at:optics.aperture))
    }
    var exposureLabel:String {cameraSettings.stopLabel(at:optics.aperture)}
    // The sensor sees the same rays when only development or guides change.
    var captureScene:Setup {
        var copy=self
        copy.exposure=nil
        copy.grids=false
        for i in copy.items.indices {
            copy.items[i].actorPath=nil
            guard copy.items[i].kind == .camera else {continue}
            copy.items[i].motion=nil
            if i==0 {
                var frame=Framing(ratio:framing.ratio)
                frame.squeeze=framing.squeeze
                frame.cinematic=framing.cinematic
                copy.framing=frame
            }
        }
        if optics.mode == .sharp {copy.lens=nil}
        return copy
    }
}

extension Setup {
    mutating func resetCameraResponse() {
        let manual=cameraSettings.manual
        cameraSettings=ExposureSettings(manual:manual)
        if optics.aperture != 4 {setAperture(4,keepSharp:true)}
    }
}
