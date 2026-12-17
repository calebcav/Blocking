import Foundation

struct Mesh:Codable,Equatable,Sendable {
    // Triangles in a normalized, Y-up unit box. Quantized for small portable shots.
    let coordinates:Data
    var count:Int {coordinates.count/18}
    var valid:Bool {coordinates.count%18==0 && (1...20000).contains(count)}
    static func read(_ source:String,name:String,at point:P)throws->Item {
        let bad=CocoaError(.fileReadCorruptFile)
        var vertices=[SIMD3<Double>](),faces=[Int]()
        for line in source.split(whereSeparator: { $0.isNewline }) {
            let words=line.prefix(while:{$0 != "#"}).split(whereSeparator:{$0.isWhitespace})
            guard let op=words.first else {continue}
            if op=="v" {
                let nums=words.dropFirst().prefix(3).compactMap{Double($0)}
                guard nums.count==3,nums.allSatisfy({$0.isFinite && abs($0)<1e8}),vertices.count<200000 else {throw bad}
                vertices.append(SIMD3(nums[0],nums[1],nums[2]))
            } else if op=="f" {
                guard words.count>=4,faces.count+(words.count-3)*3<=60000 else {throw bad}
                var indices=[Int]()
                for w in words.dropFirst() {
                    guard let k=Int(w.prefix(while:{$0 != "/"})),k != 0 else {throw bad}
                    let j=k>0 ? k-1:vertices.count+k
                    guard vertices.indices.contains(j) else {throw bad}
                    indices.append(j)
                }
                for j in 2..<indices.count {
                    let a=vertices[indices[0]],u=vertices[indices[j-1]]-a,v=vertices[indices[j]]-a
                    if u.x*v.y != u.y*v.x || u.y*v.z != u.z*v.y || u.z*v.x != u.x*v.z {
                        faces += [indices[0],indices[j-1],indices[j]]
                    }
                }
            }
        }
        guard let first=faces.first else {throw bad}
        var lo=vertices[first],hi=lo
        for i in faces {for j in 0..<3 {lo[j]=min(lo[j],vertices[i][j]);hi[j]=max(hi[j],vertices[i][j])}}
        let span=hi-lo
        let size=max(span.x,span.y,span.z)
        guard size>1e-8 else {throw bad}
        var data=Data()
        for i in faces {
            for j in 0..<3 {
                let v=span[j]>0 ? (vertices[i][j]-lo[j])/span[j]:0.5
                let n=Int((bound(v,0,1)*65535).rounded())
                data.append(UInt8(n%256));data.append(UInt8(n/256))
            }
        }
        var o=Item(.custom,point.x,point.z)
        o.label=String(name.prefix(60))
        o.mesh=Mesh(coordinates:data)
        o.w=max(0.02,span.x*3/size);o.d=max(0.02,span.z*3/size);o.h=max(0.02,span.y*3/size)
        return o
    }
}
enum Hair:String,Codable,CaseIterable,Sendable {case swept="Swept",crop="Cropped",bun="Bun",curls="Curls",bob="Bob",none="Bald"}
enum Outfit:String,Codable,CaseIterable,Sendable {case sweater="Sweater",tee="T-shirt",jacket="Jacket"}
enum Tone:String,Codable,CaseIterable,Sendable {
    case ivory,peach,tan,brown,umber
    var rgb:Int {switch self {
    case .ivory:return 0xFFDBC0
    case .peach:return 0xE4A47B
    case .tan:return 0xC48255
    case .brown:return 0x925233
    case .umber:return 0x613928
    }}
}
struct Look:Equatable,Codable,Sendable {
    var skin=Tone.peach,hair=Hair.swept,outfit=Outfit.sweater
    var gesture:ArmPose?,glasses:Bool?
    var top:Finish?,bottom:Finish?,hairColor:Finish?
}
enum Surface:String,CaseIterable,Codable,Sendable {case natural="Default",grain="Grain",linen="Linen",stone="Stone",tiles="Tiles",check="Gingham",stripe="Stripes",parquet="Parquet"}
extension Kind {
    var person:Bool {self == .actor || self == .extra}
    var platform:Bool {[Kind.table,.coffee,.dining,.console,.island,.shelf,.desk,.counter,.bench,.books,.crate,.fridge,.custom].contains(self)}
    var small:Bool {[Kind.vase,.speaker,.recordPlayer,.succulent,.mug,.books,.lamp,.monitor,.laptop,.microwave,.custom,.crate,.plant].contains(self)}
}
extension Item {
    var title:String { if let label,!label.isEmpty {return label};return kind.rawValue }
    var topLevel:Double {h}
}
extension Setup {
    var actorIDs:[UUID] {items.filter{$0.kind.person}.map(\.id)}
    // The primary position is retained for v1 files. Swapping preserves each rig.
    mutating func focus(_ id:UUID) {
        guard let i=items.firstIndex(where:{$0.id==id}),items[i].kind == .extra else {return}
        let next=items[i].individualPose ?? .standing,tracks=items[i].tracks ?? true
        let primary=actorIndex
        items[primary].individualPose=pose;items[primary].tracks=faceCamera
        items[primary].kind = .extra;items[i].kind = .actor
        items.swapAt(primary,i)
        storedPose=next.horizontal ? next:nil
        seated=next == .sitting;faceCamera=tracks
        items[primary].individualPose=nil;items[primary].tracks=nil
    }
    func tracking(_ id:UUID)->Setup {var copy=self;copy.focus(id);return copy}
    func elevation(_ o:Item)->Double {
        if o.wallMounted {return bound(o.sill ?? 3,0,max(0,ceiling-o.h))}
        var p=o,y=0.0
        for _ in 0..<items.count {
            guard let id=p.parent,let base=items.first(where:{$0.id==id}) else {break}
            y+=base.topLevel;p=base
        }
        return y
    }
    func canCarry(_ base:Item,_ o:Item)->Bool{
        guard base.kind.platform,o.kind.small,base.id != o.id else {return false}
        var ancestor=base
        for _ in 0..<items.count {
            guard let id=ancestor.parent else {return true}
            guard id != o.id,let next=items.first(where:{$0.id==id}) else {return false}
            ancestor=next
        }
        return false
    }
    func resting(_ o:Item)->Item {
        guard o.kind.small else {return o}
        var copy=o
        let options=items.filter{canCarry($0,o) && $0.clearance(o.p)<0.001 && $0.w*$0.d>o.w*o.d*0.6}
        copy.parent=options.max{elevation($0)+$0.h<elevation($1)+$1.h}?.id
        return copy
    }
    mutating func settle(from previous:Setup){
        let old=Dictionary(uniqueKeysWithValues:previous.items.map{($0.id,$0)})
        // A door always remains parallel to its wall, even after numeric edits.
        for i in items.indices where items[i].kind == .door {
            let o=items[i]
            if let prior=old[o.id],o.p != prior.p || o.w != prior.w {
                let adjusted=mounted(o)
                items[i]=adjusted
            }
        }
        for i in items.indices where items[i].wallMounted {
            let panel=items[i]
            var next=panel
            if let prior=old[panel.id],prior.wallMounted,prior.p==panel.p {
                // Follow a moved or turned divider, even when its new position
                // is closer to a different wall.
                if let id=panel.wallID,let before=old[id],let after=items.first(where:{$0.id==id}) {
                    let turn=after.yaw-before.yaw
                    next.p=after.p+(panel.p-before.p).rotate(turn*rad)
                    next.turn(panel.yaw+turn,snap:false)
                } else if !customPlan && !previous.customPlan {
                    if abs(panel.yaw+90)<0.01 {next.p.x+=width-previous.width}
                    if abs(panel.yaw)>179.99 {next.p.z+=depth-previous.depth}
                }
            }
            let adjusted=mounted(next)
            items[i]=adjusted
        }
        // Keep seated actors with a seat that is carried or turned. Dragging
        // an actor away still takes priority, and no extra relation is saved.
        if items.contains(where:{now in
            guard now.kind.seat || now.kind == .bed,let seat=old[now.id] else {return false}
            return now.p != seat.p || now.yaw != seat.yaw
        }) {
            for i in items.indices where items[i].kind.person {
                let item=items[i]
                guard old[item.id]?.p==item.p else {continue}
                let rig=previous.tracking(item.id)
                guard rig.actor.id==item.id,rig.pose == .sitting,let seat=rig.support,
                      let next=items.first(where:{$0.id==seat.id}) else {continue}
                let delta=next.yaw-seat.yaw
                let mark=next.p+(item.p-seat.p).rotate(delta*rad)
                guard contains(mark,0) else {continue}
                items[i].p=mark
                items[i].turn(item.yaw+delta,snap:false)
            }
        }
        var pending=Set(items.compactMap{$0.parent != nil ? $0.id:nil})
        while !pending.isEmpty {
            let before=pending.count
            for i in items.indices where pending.contains(items[i].id) {
                guard let id=items[i].parent,!pending.contains(id) else {continue}
                let child=items[i]
                pending.remove(child.id)
                guard let base=items.first(where:{$0.id==id}) else {items[i].parent=nil;continue}
                if let start=old[id],let last=old[child.id],last.parent==id,child.p==last.p,
                   base.p != start.p || base.yaw != start.yaw {
                    let delta=base.yaw-start.yaw
                    let p=base.p+(last.p-start.p).rotate(delta*rad)
                    items[i].p=P(bound(p.x,0,width),bound(p.z,0,depth))
                    items[i].turn(last.yaw+delta,snap:false)
                }
            }
            if before==pending.count {break}
        }
    }
    func placementValid()->Bool {
        guard items.reduce(0,{$0+($1.mesh?.count ?? 0)})<=60000 else {return false}
        for o in items {
            if let path=o.actorPath, !o.kind.person || !path.validTrack {return false}
            if o.kind == .custom && o.mesh?.valid != true {return false}
            if let id=o.parent {
                guard let b=items.first(where:{$0.id==id}),canCarry(b,o) else {return false}
            }
            if let sill=o.sill,!(0...25).contains(sill){return false}
            if o.kind != .corner && o.rightArm != nil {return false}
            if o.kind != .door && o.doorStyle != nil || o.kind != .window && o.panes != nil {return false}
            if let swing=o.swing,!(-110...110).contains(swing){return false}
        }
        return true
    }
}
func surfaceCode(_ material:Surface?,fallback:Double)->Double {
    switch material ?? .natural {
    case .natural:return fallback
    case .grain:return 1
    case .linen:return 3
    case .stone:return 4
    case .tiles:return 5
    case .check:return 8
    case .stripe:return 9
    case .parquet:return 10
    }
}

extension P {
    func cross(_ q:P)->Double {x*q.z-z*q.x}
}
struct Edge {
    let a:P,b:P
    init(_ a:P,_ b:P){self.a=a;self.b=b}
    var length:Double {(b-a).length}
    var axis:P {(b-a)*(1/max(length,0.00001))}
    var normal:P {P(-axis.z,axis.x)}
    var angle:Double {normal.angle}
    func closest(_ p:P,margin:Double=0)->P {
        let inset=min(margin,length/2)
        return a+axis*bound((p-a).dot(axis),inset,length-inset)
    }
    func distance(_ p:P)->Double {(closest(p)-p).length}
    func intersects(_ o:Edge)->Bool {
        let p=b-a,q=o.b-o.a
        let det=p.cross(q)
        if abs(det)<0.000001 {
            return min(distance(o.a),distance(o.b),o.distance(a),o.distance(b))<0.00001
        }
        let t=(o.a-a).cross(q)/det,u=(o.a-a).cross(p)/det
        return (0...1).contains(t) && (0...1).contains(u)
    }
}
struct Zone:Codable,Identifiable,Equatable,Sendable {
    var id=UUID()
    var name:String
    var points:[P]
    var area:Double {points.indices.reduce(0){$0+points[$1].cross(points[($1+1)%points.count])}*0.5}
    var outline:[P] {area<0 ? points.reversed():points}
    var edges:[Edge] {let p=outline;return p.indices.map{Edge(p[$0],p[($0+1)%p.count])}}
    func contains(_ p:P)->Bool {
        var inside=false
        for edge in edges {
            let a=edge.a,b=edge.b
            if edge.distance(p)<0.0001 {return true}
            if (a.z>p.z) != (b.z>p.z),p.x<a.x+(p.z-a.z)*(b.x-a.x)/(b.z-a.z){inside.toggle()}
        }
        return inside
    }
    // Ear clipping supports recesses and diagonal walls in either drawing direction.
    var triangles:[[P]] {
        var remaining=outline,result=[[P]]()
        while remaining.count>=3 {
            let n=remaining.count
            var clipped=false
            for i in remaining.indices {
                let prev=(i+n-1)%n,next=(i+1)%n
                let a=remaining[prev],b=remaining[i],c=remaining[next]
                let turn=(b-a).cross(c-b)
                if turn < -0.000001 {continue}
                if turn>0.000001 {
                    let blocked=remaining.indices.contains{j in
                        guard j != i && j != prev && j != next else {return false}
                        let q=remaining[j]
                        return min((b-a).cross(q-a),(c-b).cross(q-b),(a-c).cross(q-c)) >= -0.000001
                    }
                    if blocked {continue}
                    result.append([a,b,c])
                }
                remaining.remove(at:i);clipped=true;break
            }
            if !clipped {return []}
        }
        return result
    }
    var center:P {
        let avg=points.reduce(P(0,0),+)*(1/Double(max(1,points.count)))
        if contains(avg){return avg}
        guard let t=triangles.first else {return avg}
        return t.reduce(P(0,0),+)*(1/3)
    }
    var simple:Bool {
        guard (3...64).contains(points.count),abs(area)>0.2 else {return false}
        let e=edges
        for i in e.indices {
            if e[i].length<0.1 || e[i].axis.dot(e[(i+1)%e.count].axis) < -0.999999 {return false}
            for j in e.indices.dropFirst(i+2) where i != 0 || j != e.count-1 {
                if e[i].intersects(e[j]) {return false}
            }
        }
        return !triangles.isEmpty
    }
    // A shared edge is allowed. Interiors must be disjoint.
    func overlaps(_ other:Zone)->Bool {
        let right=other.triangles
        for a in triangles {for b in right {
            var separate=false
            for t in [a,b] {for i in 0..<3 {
                let axis=Edge(t[i],t[(i+1)%3]).normal
                let x=a.map{$0.dot(axis)},y=b.map{$0.dot(axis)}
                if min(x.max()!,y.max()!)-max(x.min()!,y.min()!)<=0.00001 {separate=true;break}
            }}
            if !separate {return true}
        }}
        return false
    }
}
extension Item {
    var segment:Edge {
        let v=P(w/2,0).rotate(yaw*rad)
        return Edge(p-v,p+v)
    }
    var leaf:Item {
        if doorStyle == .passage {return self}
        var o=self
        o.turn(yaw-(swing ?? 0),snap:false)
        o.w=w*0.94;o.d=min(d,0.13)
        o.p=p-P(o.w/2,0).rotate(yaw*rad)+P(o.w/2,0).rotate(o.yaw*rad)
        return o
    }
}
extension Setup {
    var customPlan:Bool {rooms?.isEmpty==false}
    var zones:[Zone] {customPlan ? rooms!:[Zone(name:"Room",points:[P(0,0),P(width,0),P(width,depth),P(0,depth)])]}
    var shell:[Edge] {zones.flatMap(\.edges)}
    var walls:[Edge] {shell+items.filter{$0.kind == .wall}.map(\.segment)}
    var layoutValid:Bool {
        guard let rooms else {return true}
        guard rooms.count<=24,Set(rooms.map(\.id)).count==rooms.count,rooms.reduce(0,{$0+$1.points.count})<=192 else {return false}
        for (i,room) in rooms.enumerated(){
            guard room.points.allSatisfy({contains($0,-0.0001)}),room.simple,
                  !rooms.prefix(i).contains(where:{room.overlaps($0)}) else {return false}
        }
        return true
    }
    func withinPlan(_ p:P)->Bool {customPlan ? zones.contains{$0.contains(p)}:contains(p,-0.05)}
    func mounted(_ source:Item)->Item {
        if source.wallMounted {
            if let face=panelFace(for:source) {return face.mounted(source)}
            // Preserve the panel size and project validity when the room becomes too small.
            var panel=source
            panel.p=P(bound(panel.p.x,0,width),bound(panel.p.z,0,depth))
            panel.wallID=nil
            return panel
        }
        guard source.hangs,let edge=walls.min(by:{$0.distance(source.p)<$1.distance(source.p)}) else {return source}
        var o=source
        let normal=edge.normal
        o.w=min(o.w,edge.length)
        o.h=min(o.h,ceiling)
        o.p=edge.closest(o.p,margin:o.w/2)+normal*(o.kind == .door ? 0:0.12)
        o.turn(edge.angle/rad,snap:false)
        o.p=P(bound(o.p.x,0,width),bound(o.p.z,0,depth))
        return o
    }
    func windowY(_ o:Item)->Double {bound(o.sill.map{$0+o.h/2} ?? 5.1,min(o.h,ceiling)/2,ceiling-o.h/2)}
    // Return one panel per span plus a short lintel over each opening.
    func panels(_ edge:Edge,height:Double,thickness:Double)->[(Item,Double)] {
        var cuts=[(Double,Double,Double)]()
        for door in items where door.kind == .door && edge.distance(door.p)<thickness/2+0.16 && abs(cos(door.yaw*rad-edge.angle))>0.999 {
            let x=(door.p-edge.a).dot(edge.axis)
            cuts.append((max(0,x-door.w/2),min(edge.length,x+door.w/2),min(height,door.h)))
        }
        var panels=[(Item,Double)]()
        func panel(_ l:Double,_ r:Double,_ bottom:Double){
            guard r-l>0.001,height-bottom>0.001 else {return}
            let p=edge.a+edge.axis*((l+r)/2)
            var o=Item(.wall,p.x,p.z,edge.angle/rad)
            o.d=thickness;o.w=r-l;o.h=height-bottom
            panels.append((o,bottom))
        }
        var cursor=0.0
        for (l,r,h) in cuts.sorted(by:{$0.0<$1.0}){
            panel(cursor,l,0);panel(max(cursor,l),r,h);cursor=max(cursor,r)
        }
        panel(cursor,edge.length,0)
        return panels
    }
    var barriers:[(Item,Double)] {
        var result=[(Item,Double)]()
        if customPlan {for e in shell {result+=panels(e,height:ceiling,thickness:0.16)}}
        for o in items where o.blocks {
            if o.kind == .wall {result+=panels(o.segment,height:o.h,thickness:o.d)}
            else if o.kind == .extra {
                let rig=tracking(o.id)
                var shape=rig.subjectFootprint;shape.h=rig.bodyHeight-rig.surfaceHeight
                result.append((shape,rig.surfaceHeight))
            } else {result.append((o.kind == .door ? o.leaf:o,elevation(o)))}
        }
        return result
    }
}

extension Setup {
    // Acquisition of the camera target is separate from which way the person faces.
    func rotationDegrees(_ item:Item)->Double {
        if item.kind.person {return tracking(item.id).actorAngle/rad}
        if item.kind.aimable && item.manualTilt==nil {
            let angle=heading(item)
            return atan2(sin(angle),cos(angle))/rad
        }
        return item.yaw
    }
    mutating func setFollowing(_ i:Int,_ follow:Bool) {
        guard items.indices.contains(i),items[i].kind.aimable else {return}
        if follow {
            items[i].manualTilt=nil
            items[i].yaw=0
        } else if items[i].manualTilt==nil {
            // Capture both axes before either value changes, including camera offsets.
            let gear=items[i]
            let yaw=rotationDegrees(gear),pitch=tiltAngle(gear)/rad
            items[i].yaw=yaw
            items[i].manualTilt=bound(pitch,-90,90)
        }
    }
    mutating func aimVertically(_ i:Int,degrees:Double) {
        guard items.indices.contains(i),items[i].kind.aimable else {return}
        setFollowing(i,false)
        items[i].manualTilt=bound(degrees,-90,90)
    }
    mutating func recenterCamera() {
        setFollowing(0,true)
        pan=0;tilt=0
    }
    mutating func setFaceCamera(_ enabled:Bool) {
        if faceCamera && !enabled && !pose.horizontal {
            let heading=actorAngle/rad
            items[actorIndex].turn(heading,snap:false)
        }
        faceCamera=enabled
    }
    mutating func rotate(_ i:Int,_ angle:Double,snap:Bool) {
        guard items.indices.contains(i),items[i].rotatable else {return}
        if items[i].kind.aimable {setFollowing(i,false)}
        // Lying subjects track the camera with the head independently of body rotation.
        if items[i].kind == .actor && !pose.horizontal {faceCamera=false}
        if items[i].kind == .extra && !(items[i].individualPose?.horizontal ?? false) {
            items[i].tracks=false
        }
        items[i].turn(angle,snap:snap)
    }
    mutating func quarterTurn(_ i:Int) {
        guard items.indices.contains(i) else {return}
        let start=rotationDegrees(items[i])
        rotate(i,start+90,snap:false)
    }
    func canDuplicate(_ o:Item)->Bool {
        if o.kind == .wallCabinet {return adjacentCabinet(o) != nil}
        return !o.kind.fixed && items.count<180 && items.reduce(o.mesh?.count ?? 0,{$0+($1.mesh?.count ?? 0)})<=60000
    }
    mutating func duplicate(_ o:Item)->UUID? {
        if o.kind == .wallCabinet {
            guard let next=adjacentCabinet(o) else {return nil}
            items.append(next)
            return next.id
        }
        guard canDuplicate(o) else {return nil}
        if o.kind == .key {return addKey(copying:o)}
        var copy=o
        copy.id=UUID()
        copy.actorPath=nil
        let delta=o.hangs ? P(o.w+0.25,0).rotate(o.yaw*rad):P(0.5,0.5)
        copy.p=copy.p+delta
        if o.hangs {copy=mounted(copy)}
        if o.kind.small {copy=resting(copy)}
        items.append(copy);fit()
        return copy.id
    }
}

// Each face points into the room it serves. Mounts can go on either side of a divider.
struct PanelFace {
    var edge:Edge
    var height:Double
    var wallID:UUID?
    func fits(_ panel:Item)->Bool {edge.length>=panel.w && height>=panel.h}
    func mounted(_ source:Item)->Item {
        var panel=source
        panel.parent=nil
        panel.wallID=wallID
        panel.p=edge.closest(source.p,margin:panel.w/2)+edge.normal*(panel.d/2)
        panel.turn(edge.angle/rad,snap:false)
        panel.sill=bound(panel.sill ?? 3,0,max(0,height-panel.h))
        return panel
    }
}

extension Setup {
    var panelFaces:[PanelFace] {
        let outline=shell
        var faces=[PanelFace]()
        for e in outline {
            // The facing room's wall projects into this room at a shared boundary.
            let shared=customPlan && outline.contains {other in
                other.normal.dot(e.normal) < -0.9999 &&
                    (other.distance((e.a+e.b)*0.5)<0.001 || e.distance((other.a+other.b)*0.5)<0.001)
            }
            let offset=e.normal*(shared ? 0.16:0)
            faces.append(PanelFace(edge:Edge(e.a+offset,e.b+offset),height:ceiling))
        }
        for wall in items where wall.kind == .wall {
            let segment=wall.segment
            for e in [segment,Edge(segment.b,segment.a)] {
                let offset=e.normal*(wall.d/2)
                let face=Edge(e.a+offset,e.b+offset)
                faces.append(PanelFace(edge:face,height:min(ceiling,wall.h),wallID:wall.id))
            }
        }
        return faces
    }
    func panelFace(for panel:Item)->PanelFace? {
        var closest:PanelFace?,best=Double.infinity
        for face in panelFaces where face.fits(panel) {
            let mounted=face.mounted(panel)
            guard contains(mounted.p,0),withinPlan(mounted.p) else {continue}
            let distance=(mounted.p-panel.p).length
            if distance<best {best=distance;closest=face}
        }
        return closest
    }
    // A wall cabinet can share a footprint with a base cabinet. Test the
    // actual vertical intervals so an opening or a tall appliance still blocks it.
    func cabinetFits(_ panel:Item)->Bool {
        let bottom=elevation(panel),top=bottom+panel.h
        var footprint=panel
        // Allow for the stored wall angle rounding to a hundredth of a degree.
        let tolerance=hypot(panel.w,panel.d)*0.005*rad
        footprint.w=max(0,footprint.w-tolerance)
        footprint.d=max(0,footprint.d-tolerance)
        guard coversFloor(footprint) else {return false}
        for other in items where other.id != panel.id && other.id != panel.wallID {
            guard other.hangs || other.kind.floorPiece || other.kind.small || other.kind == .wall else {continue}
            guard panel.overlaps(other) else {continue}
            let y=(other.kind == .window || other.kind == .art) ? windowY(other)-other.h/2:elevation(other)
            if y<top-0.005 && y+other.h>bottom+0.005 {return false}
        }
        return true
    }
    func mountedPanel(_ source:Item,on face:PanelFace,snap:Bool)->Item? {
        let panel=face.mounted(source)
        guard panel.kind == .wallCabinet else {return panel}
        if snap {
            let edge=face.edge
            var best:Item?,distance=0.42
            // Prefer the cabinet beside us over a competing countertop edge.
            let neighbors=items.filter{$0.kind == .wallCabinet && $0.id != panel.id}
            for other in neighbors+items.filter({$0.kind.counterUnit}) {
                let upper=other.kind == .wallCabinet
                guard cos(other.yaw*rad-edge.angle)>0.99999,
                      abs((other.p-edge.a).dot(edge.normal)-other.d/2)<0.18 else {continue}
                let bottom=upper ? elevation(other):other.worktopHeight+1.5
                for side in [-1.0,1.0] {
                    // Join upper doors side to side or line up with an outer
                    // edge of the countertop directly below.
                    let span=upper ? other.w+panel.w:other.w-panel.w
                    let shift=(other.p-panel.p).dot(edge.axis)+side*span/2
                    guard abs(shift)<distance else {continue}
                    var next=panel
                    next.p=panel.p+edge.axis*shift
                    if abs(elevation(panel)-bottom)<0.42 {next.sill=bottom}
                    let mounted=face.mounted(next)
                    guard (mounted.p-next.p).length<0.001,cabinetFits(mounted) else {continue}
                    best=mounted;distance=abs(shift)
                }
            }
            if let best {return best}
        }
        return cabinetFits(panel) ? panel:nil
    }
    func adjacentCabinet(_ base:Item,side:Double?=nil)->Item? {
        guard base.kind == .wallCabinet,items.count<180,let face=panelFace(for:base) else {return nil}
        for direction in side.map({[$0]}) ?? [1.0,-1.0] {
            var copy=base
            copy.id=UUID()
            copy.p=base.p+face.edge.axis*(direction*base.w)
            let next=face.mounted(copy)
            if (next.p-copy.p).length<0.001 && cabinetFits(next) {return next}
        }
        return nil
    }
    // The depth of a freestanding mirror includes the feet. Keep the
    // frame size and finish unchanged when lifting it onto the nearest wall.
    func panelPlacement(_ source:Item,onWall:Bool)->Item? {
        if source.kind != .mirror {return tvPlacement(source,onWall:onWall)}
        guard onWall != source.wallMounted else {return source}
        var mirror=source
        if onWall {
            mirror.sill=max(0,(ceiling-mirror.h)/2)
            mirror.d*=Item.mirrorThickness
            return panelFace(for:mirror)?.mounted(mirror)
        }
        mirror.sill=nil
        mirror.wallID=nil
        mirror.d=min(120,mirror.d/Item.mirrorThickness)
        mirror.p=source.p+P(0,(mirror.d-source.d)/2).rotate(source.yaw*rad)
        let inset=P(min(width/2,mirror.extent.x),min(depth/2,mirror.extent.z))
        mirror.p=P(bound(mirror.p.x,inset.x,width-inset.x),bound(mirror.p.z,inset.z,depth-inset.z))
        return mirror
    }
    // The standing TV includes the foot and stem. Keep the screen size when switching mounts.
    func tvPlacement(_ source:Item,onWall:Bool)->Item? {
        var tv=source
        if onWall && tv.kind == .monitor {
            tv.kind = .wallTV
            if tv.sill==nil {tv.sill=max(3,elevation(source)+0.25)}
            tv.h*=0.887;tv.d*=0.2
            return panelFace(for:tv)?.mounted(tv)
        }
        if !onWall && tv.kind == .wallTV {
            tv.kind = .monitor
            tv.h=min(120,tv.h/0.887);tv.d=min(120,tv.d/0.2)
            tv.wallID=nil
            tv.p=tv.p+P(0,tv.d*0.4).rotate(tv.yaw*rad)
            tv.p=P(bound(tv.p.x,0,width),bound(tv.p.z,0,depth))
            return resting(tv)
        }
        return tv
    }
}
