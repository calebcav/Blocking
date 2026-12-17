import Foundation
import CoreGraphics

// Navigation belongs to the editor, never the filming camera or stored shot.
struct Orbit: Equatable, Sendable {
    var yaw=36.0
    var elevation=32.0
    var zoom=1.0
    var pan=CGSize.zero
    var walls=true
    var lit=false
    var direction:P {P(0,1).rotate(yaw*rad)}
    var right:P {P(1,0).rotate(yaw*rad)}
    var sine:Double {sin(elevation*rad)}
    var cosine:Double {cos(elevation*rad)}
    func hides(_ item:Item,in room:Setup)->Bool {
        guard item.hangs || item.kind == .wall else {return false}
        if item.wallMounted {
            if let id=item.wallID,let base=room.items.first(where:{$0.id==id && $0.kind == .wall}) {
                return hides(base,in:room)
            }
            return !walls || P(0,1).rotate(item.yaw*rad).dot(direction)<0
        }
        if room.customPlan && item.hangs {
            let adjacent=room.shell.filter{$0.distance(item.p)<0.26 && abs(cos(item.yaw*rad-$0.angle))>0.99}
            if !adjacent.isEmpty {return !walls || adjacent.allSatisfy{$0.normal.dot(direction)<0}}
        }
        let p=item.p,extent=item.extent
        // Imported perimeter walls and the decorations attached to them
        // should disappear with the corresponding side of the shell.
        if extent.x>extent.z {
            let margin=min(0.55,extent.z+0.21)
            return (p.z<margin && (!walls || direction.z < 0)) ||
                (room.depth-p.z<margin && (!walls || direction.z > 0))
        }
        let margin=min(0.55,extent.x+0.21)
        return (p.x<margin && (!walls || direction.x < 0)) ||
            (room.width-p.x<margin && (!walls || direction.x > 0))
    }
}

struct RoomView:Equatable,Sendable {
    var orbit:Orbit
    var size:CGSize
    var center:P
    var centerY:Double
    var scale:Double
    init(_ room:Setup,_ orbit:Orbit,_ size:CGSize){
        self.orbit=orbit
        self.size=size
        center=P(room.width/2,room.depth/2)
        let top=max(orbit.walls ? room.ceiling:0,room.keys.map{$0.h+$0.fixture.radius}.max() ?? 0,max(room.actor.h,room.bodyHeight),room.cameras.map(\.h).max() ?? room.cam.h)
        centerY=top/2
        let width=abs(orbit.right.x)*room.width+abs(orbit.right.z)*room.depth
        let depth=abs(orbit.direction.x)*room.width+abs(orbit.direction.z)*room.depth
        let height=depth*orbit.sine+top*orbit.cosine
        scale=max(0.01,0.913*orbit.zoom*min(size.width/width,size.height/height))
    }
    var origin:CGPoint {CGPoint(x:size.width/2+orbit.pan.width,y:size.height/2+orbit.pan.height)}
    func project(_ p:P,_ height:Double=0)->CGPoint{
        let v=p-center
        return CGPoint(x:origin.x+v.dot(orbit.right)*scale,
                       y:origin.y+(v.dot(orbit.direction)*orbit.sine+(centerY-height)*orbit.cosine)*scale)
    }
    func floorDelta(_ delta:CGSize)->P{
        orbit.right*(delta.width/scale)+orbit.direction*(delta.height/(scale*orbit.sine))
    }
    func rayOrigin(_ point:CGPoint)->[Double] {
        let dx=(point.x-origin.x)/scale,dy=(point.y-origin.y)/scale
        let p=center+orbit.right*dx+orbit.direction*(200*orbit.cosine+dy*orbit.sine)
        return [p.x,centerY+200*orbit.sine-dy*orbit.cosine,p.z,orbit.yaw*rad+Double.pi,-orbit.elevation*rad]
    }
}

extension Setup {
    func pick(_ point:CGPoint,in view:RoomView)->UUID? {
        let rows=geometry(view.orbit)
        let index=blockingPick(view.rayOrigin(point).map{Float($0)},rows,Int32(rows.count/shapeStride))
        return index<0 ? nil:items[Int(index)].id
    }
    func roomInput(_ view:RoomView,selection:UUID?,resolution:Double,rows:[Float]?=nil)->RoomInput {
        let w=max(1,Int((view.size.width*resolution).rounded()))
        let h=max(1,Int((view.size.height*resolution).rounded()))
        let center=view.rayOrigin(CGPoint(x:view.size.width/2,y:view.size.height/2))
        let selected=items.firstIndex(where:{$0.id==selection}) ?? -1
        var args=center+[1/(view.scale*resolution),Double(selected),view.orbit.lit ? 1.0:0.0]
        if view.orbit.lit {args+=lightParameters()}
        return RoomInput(width:w,height:h,selected:selected,args:args.map{Float($0)},rows:rows ?? geometry(view.orbit))
    }
    func dollhouse(_ view:RoomView,selection:UUID?,resolution:Double,samples:Int)->CGImage {
        let input=roomInput(view,selection:selection,resolution:resolution)
        return makeImage(input.cpu(samples),input.width,input.height)
    }
}

struct RoomInput:Sendable {
    let width:Int,height:Int,selected:Int
    let args:[Float],rows:[Float]
    var count:Int32 {Int32(rows.count/shapeStride)}
    func cpu(_ samples:Int)->[UInt8] {
        var bytes=[UInt8](repeating:0,count:width*height*4)
        blockingRoom(args,rows,count,Int32(width),Int32(height),Int32(samples),&bytes)
        return bytes
    }
}

extension RoomView {
    func ground(_ point:CGPoint)->P {
        let base=project(center)
        return center+floorDelta(CGSize(width:point.x-base.x,height:point.y-base.y))
    }
}

extension Setup {
    // Render just the last item's geometry. A model outside the floor must
    // remain visible even behind the back wall or beyond the clipped stage.
    fileprivate func isolatedRows(_ orbit:Orbit)->[Float] {
        let geometry=geometry(orbit)
        var rows=[Float]()
        for i in stride(from:0,to:geometry.count,by:shapeStride) where geometry[i+13]==Float(items.count-1) {
            rows.append(contentsOf:geometry[i..<i+shapeStride])
        }
        return rows
    }
}

extension Item {
    func floatingModel(orbit:Orbit,scale:Double)->(image:CGImage,size:CGSize,lift:Double) {
        var studio=Setup(),object=self,angle=orbit
        angle.pan = .zero;angle.walls=true;angle.lit=false
        object.p=P(studio.width/2,studio.depth/2)
        if object.hangs {object.yaw=angle.yaw}
        studio.items=Array(studio.items.prefix(3))+[object]
        if kind.aimable {studio.items[studio.actorIndex].p=object.p+P(0,4)}
        let radius=kind == .key ? fixture.radius:0
        let span=max(hypot(w,d),radius*2+1)
        let height=h+radius
        let size=CGSize(width:(span+0.6)*scale,height:(height*angle.cosine+span*angle.sine+0.6)*scale)
        var view=RoomView(studio,angle,size)
        view.scale=scale
        view.centerY=height/2
        if hangs && kind != .door {view.centerY=wallMounted ? studio.elevation(object)+h/2:studio.windowY(object)}
        let input=studio.roomInput(view,selection:nil,resolution:min(2,640/max(size.width,size.height)),
                                   rows:studio.isolatedRows(angle))
        return (studio.makeImage(input.cpu(1),input.width,input.height),size,hangs && kind != .door ? 0:height*angle.cosine/2*scale)
    }
}

extension Kind {
    func thumbnail()->CGImage {
        var s=Setup()
        let o=Item(self,s.width/2,s.depth/2)
        s.items=Array(s.items.prefix(3))+[o]
        if self == .key {s.items[s.actorIndex].p=o.p+P(0,4)}
        let orbit=Orbit(yaw:27,elevation:24,walls:true)
        let rows=s.isolatedRows(orbit)
        let size=CGSize(width:176,height:120)
        var view=RoomView(s,orbit,size)
        view.centerY=o.hangs && self != .door ? 5.1:o.h/2
        if self.requiresWallMount {view.centerY=s.elevation(o)+o.h/2}
        let height=o.h*orbit.cosine+(o.d*orbit.right.x+o.w*orbit.direction.x)*orbit.sine
        view.scale=min(158/(o.w*orbit.right.x+o.d*orbit.direction.x),105/height)
        if self == .key {view.centerY=o.h*0.56;view.scale=13}
        let args=view.rayOrigin(view.origin)+[1/view.scale,-1,0]
        var pixels=[UInt8](repeating:0,count:176*120*4)
        blockingRoom(args.map{Float($0)},rows,Int32(rows.count/shapeStride),176,120,10,&pixels)
        return s.makeImage(pixels,176,120)
    }
}

// Drag in screen coordinates using the projection at mouse-down. The view
// can rescale while a light is lifted above the room's previous upper bound.
struct HeightDrag {
    let item:Item
    let pointsPerFoot:Double
    init(_ item:Item,in view:RoomView){
        self.item=item
        pointsPerFoot=view.scale*view.orbit.cosine
    }
    func apply(_ translation:Double,to scene:inout Setup,snap:Bool){
        guard let limits=item.kind.heightRange,pointsPerFoot>0,
              let i=scene.items.firstIndex(where:{$0.id==item.id}) else {return}
        let y=item.h-translation/pointsPerFoot
        let height=snap ? (y*4).rounded()/4:y
        scene.items[i].h=bound(height,limits.lowerBound,limits.upperBound)
    }
}

// Shared projection for the 2D and 3D placement tools.
struct PlacementPreview:Equatable {
    var item:Item
    let allowed:Bool
    var placed:Item? {allowed ? item:nil}
}

struct StageMap {
    let size:CGSize
    let s:Setup
    let view:RoomView?
    var unit:Double {max(0.01,min((size.width-42)/s.width,(size.height-42)/s.depth))}
    func project(_ p:P,_ y:Double=0)->CGPoint {
        if let view {return view.project(p,y)}
        return CGPoint(x:size.width/2+(p.x-s.width/2)*unit,y:size.height/2+(p.z-s.depth/2)*unit)
    }
    func world(_ point:CGPoint)->P {
        if let view {return view.ground(point)}
        return P((point.x-size.width/2)/unit+s.width/2,(point.y-size.height/2)/unit+s.depth/2)
    }
    // Project the look direction along the floor, including at low orbit angles.
    // A reclining subject's handle is at the head.
    func turnDirection(_ item:Item)->P {
        guard item.kind.person || item.kind.aimable else {return P(0,-1).rotate(item.yaw*rad)}
        let sign=item.kind.person && s.tracking(item.id).pose.horizontal ? -1.0:1.0
        let axis=P(0,sign).rotate(s.rotationDegrees(item)*rad)
        guard let view else {return axis}
        let direction=P(axis.dot(view.orbit.right),axis.dot(view.orbit.direction)*view.orbit.sine)
        return direction*(1/max(0.00001,direction.length))
    }
    func turnDegrees(_ item:Item,offset:P)->Double {
        guard item.kind.person || item.kind.aimable else {return (offset * -1).angle/rad}
        let delta=CGSize(width:offset.x,height:offset.z)
        let axis=view?.floorDelta(delta) ?? offset
        return (axis*(item.kind.person && s.tracking(item.id).pose.horizontal ? -1:1)).angle/rad
    }
    // Intersect the cursor with the mounting plane on each visible wall. Screen X
    // gives the position along that face and screen Y gives the mounting height.
    func wallPanel(_ source:Item,at point:CGPoint,snap:Bool)->Item? {
        var panel=source
        guard let view else {
            panel.p=world(point)
            guard s.contains(panel.p,-0.15) else {return nil}
            if snap {panel.p=P((panel.p.x*4).rounded()/4,(panel.p.z*4).rounded()/4)}
            guard let face=s.panelFace(for:panel) else {return nil}
            return s.mountedPanel(panel,on:face,snap:snap)
        }
        var closest:Item?,depth = -Double.infinity
        for face in s.panelFaces where face.fits(panel) {
            let edge=face.edge
            guard edge.normal.dot(view.orbit.direction)>0.04 else {continue}
            let a=edge.a+edge.normal*(panel.d/2)
            let start=view.project(a),end=view.project(a+edge.axis*edge.length)
            let x=(point.x-start.x)/(end.x-start.x)*edge.length
            guard x >= -0.08,x<=edge.length+0.08 else {continue}
            let hit=a+edge.axis*x
            let y=(view.project(hit).y-point.y)/(view.scale*view.orbit.cosine)
            guard y >= -0.08,y<=face.height+0.08 else {continue}
            let bottom=y-panel.h/2
            panel.p=a+edge.axis*(snap ? (x*4).rounded()/4:x)
            panel.sill=snap ? (bottom*4).rounded()/4:bottom
            guard let candidate=s.mountedPanel(panel,on:face,snap:snap),
                  !view.orbit.hides(candidate,in:s),s.contains(candidate.p,0),s.withinPlan(candidate.p) else {continue}
            let distance=hit.dot(view.orbit.direction)*view.orbit.cosine+y*view.orbit.sine
            if distance>depth {depth=distance;closest=candidate}
        }
        return closest
    }
    // A blocked model follows the pointer without changing the room or being
    // pulled back to the nearest wall. Only a valid placement enters the scene.
    func preview(_ k:Kind,_ point:CGPoint,_ snap:Bool,brush:BuildBrush=BuildBrush(),previous:PlacementPreview?=nil)->PlacementPreview {
        let candidate=CGRect(origin:.zero,size:size).contains(point) ? placed(k,point,snap,brush:brush):nil
        var item=candidate ?? s.buildItem(k,at:world(point),snap:false,brush:brush)
        if let prior=previous?.item,prior.kind==k {
            item.id=prior.id
            if candidate==nil && (item.hangs || k == .mirror) {item.yaw=prior.yaw}
        }
        return PlacementPreview(item:item,allowed:candidate != nil)
    }
    func placed(_ k:Kind,_ point:CGPoint,_ snap:Bool,brush:BuildBrush=BuildBrush())->Item? {
        if view==nil && !s.zones.contains(where:{$0.contains(world(point))}) {return nil}
        if k.requiresWallMount {
            var panel=Item(k,0,0)
            panel.finish=brush.finish
            return wallPanel(panel,at:point,snap:snap)
        }
        var p=world(point)
        // Accept a wall click as well as the matching point on the floor.
        if k.small,let v=view {
            var highest=0.0
            for base in s.items where base.kind.platform {
                let h=s.elevation(base)+base.topLevel
                let target=world(CGPoint(x:point.x,y:point.y+h*v.scale*v.orbit.cosine))
                if h>highest && base.clearance(target)<0.001 {
                    p=target;highest=h
                }
            }
        }
        if (k == .art || k == .window || k == .door),let v=view {
            var best=Double.infinity
            for wall in s.walls {
                let a=wall.a,b=wall.b
                let y=k == .door ? min(s.ceiling,k.size[2])/2:min(5.1,s.ceiling-k.size[2]/2)
                let start=project(a,y)
                let end=project(b,y)
                let edge=P(end.x-start.x,end.y-start.y),delta=P(point.x-start.x,point.y-start.y)
                let t=bound(delta.dot(edge)/max(0.0001,edge.dot(edge)),0,1)
                let d=(delta-edge*t).length
                let candidate=s.placed(k,at:a+(b-a)*t,snap:snap)
                if d<best && !v.orbit.hides(candidate,in:s) {p=a+(b-a)*t;best=d}
            }
            if best>max(38,v.scale*3.5){return nil}
        }
        guard s.contains(p,-0.0001),s.withinPlan(p) || k == .door || k == .art || k == .window else {return nil}
        let item=s.placed(k,at:p,snap:snap,brush:brush)
        return item.hangs || s.insideRoom(item) ? item:nil
    }
}


extension Setup {
    // Project the original grab point onto each reachable surface, highest first.
    func dragPoint(_ o:Item,ground:P,in view:RoomView)->P {
        let slope=view.orbit.direction*(view.orbit.cosine/view.orbit.sine)
        var best=ground,highest=0.0
        for base in items where canCarry(base,o) && base.w*base.d>o.w*o.d*0.6 {
            let y=elevation(base)+base.topLevel
            let point=ground+slope*y
            if y>highest && base.clearance(point)<0.001 {highest=y;best=point}
        }
        return best
    }
}
