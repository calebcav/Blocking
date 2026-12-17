import Foundation

enum RoomShape:String,CaseIterable {
    case rectangle="Rectangle",ell="L shape",tee="T shape",horseshoe="U shape",bay="Bay",octagon="Octagon"

    // The buttons and the actual floor both use these outlines. Positive Y in
    // the plan goes down the screen and corresponds to Z in the room.
    var outline:[P] {
        let a=P(0,0),b=P(1,0),c=P(1,1),d=P(0,1)
        switch self {
        case .rectangle:return [a,b,c,d]
        case .ell:return [a,b,P(1,0.55),P(0.6,0.55),P(0.6,1),d]
        case .tee:return [a,b,P(1,0.46),P(0.72,0.46),P(0.72,1),P(0.28,1),P(0.28,0.46),P(0,0.46)]
        case .horseshoe:return [a,b,c,P(0.7,1),P(0.7,0.45),P(0.3,0.45),P(0.3,1),d]
        case .bay:return [P(0,0.22),P(0.29,0.22),P(0.38,0),P(0.62,0),P(0.71,0.22),P(1,0.22),c,d]
        case .octagon:return [P(0,0.25),P(0.25,0),P(0.75,0),P(1,0.25),P(1,0.75),P(0.75,1),P(0.25,1),P(0,0.75)]
        }
    }

    func points(from start:P,to end:P,step:Double)->[P] {
        func scale(_ u:Double,_ a:Double,_ b:Double)->Double {
            if u==0 {return a}
            if u==1 {return b}
            // Do not collapse small bays on a coarse grid.
            let v=a+u*(b-a)
            let rounded=(v/step).rounded()*step
            return min(v-a,b-v)>step && b-a>=step*8 ? rounded:v
        }
        let scaled=outline.map{P(scale($0.x,start.x,end.x),scale($0.z,start.z,end.z))}
        if Zone(name:"",points:scaled).simple {return scaled}
        return outline.map{P(start.x+$0.x*(end.x-start.x),start.z+$0.z*(end.z-start.z))}
    }
}

// A value-type draft keeps the live set, mounted artwork and undo history
// unchanged until the user applies the entire floor plan.
struct RoomOutline:Equatable {
    enum End:String,CaseIterable {case a="A",b="B"}
    private enum Selection:Equatable {case point(Int),wall(Int)}
    var width:Double,depth:Double
    var rooms:[Zone]
    var selected=0
    private var selection:Selection?
    var corner:Int? {
        get {if case let .point(i)=selection {return i};return nil}
        set {selection=newValue.map{.point($0)}}
    }
    var wall:Int? {if case let .wall(i)=selection {return i};return nil}
    var movingEnd:End = .b
    private(set) var offset=P(0,0)
    private(set) var implicit:Bool
    private(set) var path:[P]?
    private(set) var adding=false

    init(_ setup:Setup) {
        width=setup.width;depth=setup.depth
        implicit = !setup.customPlan
        rooms=setup.zones
    }
    var drawing:Bool {path != nil}
    var points:[P] {path ?? rooms[selected].points}
    var limit:Int {
        let others=rooms.reduce(0){$0+$1.points.count}-(adding ? 0:rooms[selected].points.count)
        return min(64,192-others)
    }
    var canAdd:Bool {rooms.count<24 && rooms.reduce(0){$0+$1.points.count}<=189}
    var visibleRooms:[Zone] {
        guard drawing && !adding else {return rooms}
        var rest=rooms;rest.remove(at:selected);return rest
    }
    private var extent:P {P(width,depth)}
    mutating func resize(width:Double,depth:Double) {
        self.width=width;self.depth=depth
        if implicit {rooms[0].points=RoomShape.rectangle.points(from:P(0,0),to:extent,step:1)}
    }
    mutating func select(_ index:Int) {
        guard !drawing,rooms.indices.contains(index) else {return}
        selected=index;corner=nil
    }
    mutating func removeRoom(_ index:Int) {
        guard !drawing,rooms.indices.contains(index) else {return}
        rooms.remove(at:index)
        if rooms.isEmpty {
            implicit=true
            rooms=[Zone(name:"Room",points:RoomShape.rectangle.points(from:P(0,0),to:extent,step:1))]
        }
        selected=min(selected-(index<selected ? 1:0),rooms.count-1);corner=nil
    }
    mutating func rename(_ index:Int,_ name:String) {
        guard rooms.indices.contains(index) else {return}
        rooms[index].name=name
        if name != "Room" {implicit=false}
    }
    mutating func preset(_ shape:RoomShape,step:Double) {
        guard !drawing,shape.outline.count<=limit else {return}
        let p=points
        let start=rooms.count==1 ? P(0,0):P(p.map(\.x).min()!,p.map(\.z).min()!)
        let end=rooms.count==1 ? extent:P(p.map(\.x).max()!,p.map(\.z).max()!)
        rooms[selected].points=shape.points(from:start,to:end,step:step)
        implicit=rooms.count==1 && shape == .rectangle && rooms[0].name=="Room"
        corner=nil
    }
    mutating func flip(horizontal:Bool) {
        guard !drawing,!implicit else {return}
        let values=points.map{horizontal ? $0.x:$0.z}
        let low=values.min()!,high=values.max()!
        func mirror(_ value:Double)->Double {value==high ? low:high-(value-low)}
        rooms[selected].points=points.map{horizontal ? P(mirror($0.x),$0.z):P($0.x,mirror($0.z))}
    }
    mutating func begin(adding new:Bool=false) {
        guard !drawing,!new || canAdd else {return}
        adding=new && !implicit;path=[];corner=nil
    }
    mutating func discard() {path=nil;adding=false;corner=nil}
    mutating func append(_ p:P) {
        guard let path,path.count<limit,path.last != p else {return}
        self.path?.append(p);corner=nil
    }
    @discardableResult mutating func close()->Bool {
        guard let path,path.count>=3 else {return false}
        var next=self
        if adding {
            next.selected=rooms.count
            next.rooms.append(Zone(name:"Room \(rooms.count+1)",points:path))
        } else {next.rooms[selected].points=path}
        next.implicit=false;next.discard()
        guard next.problem==nil else {return false}
        self=next;return true
    }
    var problem:String? {
        if let path {
            guard path.count>=3 else {return "Choose at least three corners."}
            let zone=Zone(name:"",points:path)
            if let issue=issue(zone) {return issue}
            if visibleRooms.contains(where:{zone.overlaps($0)}) {return "The outline overlaps another room."}
        }
        let existing=visibleRooms
        for (i,room) in existing.enumerated() {
            if let issue=issue(room) {return issue}
            if existing.prefix(i).contains(where:{room.overlaps($0)}) {return "Rooms may share walls but their floors overlap here."}
        }
        return nil
    }
    private func issue(_ zone:Zone)->String? {
        if zone.points.contains(where:{$0.x<0 || $0.z<0 || $0.x>width || $0.z>depth}) {return "Enlarge the grid to fit the outline."}
        if !zone.simple {return "Separate crossing walls or corners that are too close."}
        return nil
    }

    // Preserve the original drawing order, even for a clockwise outline.
    // Zone.edges normalizes winding for rendering and cannot index these points.
    var segments:[Edge] {
        let p=points
        guard p.count>=2 else {return []}
        return (0..<(drawing ? p.count-1:p.count)).map{Edge(p[$0],p[($0+1)%p.count])}
    }
    var selectedWall:Edge? {
        guard let wall else {return nil}
        let edges=segments
        return edges.indices.contains(wall) ? edges[wall]:nil
    }
    mutating func selectWall(_ i:Int) {
        guard segments.indices.contains(i) else {return}
        if wall != i {movingEnd = .b}
        selection = .wall(i)
    }

    // How far a point can travel along a ray. A finished wall can grow the
    // grid on any side. A drawing stays inside its grid until it is closed.
    private func travel(_ p:P,_ direction:P)->Double {
        func distance(_ x:Double,_ dx:Double,_ size:Double)->Double {
            if abs(dx)<1e-10 {return .infinity}
            let maxSize=drawing ? size:80
            return ((dx>0 ? maxSize:size-maxSize)-x)/dx
        }
        return max(0,min(distance(p.x,direction.x,width),distance(p.z,direction.z,depth)))
    }
    var maxLength:Double {
        guard let edge=selectedWall,edge.length>0 else {return 0}
        return movingEnd == .a ? travel(edge.b,edge.axis * -1):travel(edge.a,edge.axis)
    }
    mutating func setLength(_ length:Double) {
        guard let edge=selectedWall,edge.length>0,length.isFinite else {return}
        let value=bound(length,0.125,maxLength)
        guard abs(value-edge.length)>1e-8 else {return}
        let line=edge.axis*value
        replaceWall(movingEnd == .a ? Edge(edge.b-line,edge.b):Edge(edge.a,edge.a+line))
    }
    mutating func dragWall(by delta:P,end:End?,step:Double) {
        guard let edge=selectedWall,edge.length>0 else {return}
        func snapped(_ d:Double)->Double {(d/step).rounded()*step}
        if let end {
            movingEnd=end
            setLength(edge.length+snapped(delta.dot(edge.axis))*(end == .a ? -1:1))
        } else {
            let d=snapped(delta.dot(edge.normal))
            guard d != 0 else {return}
            let direction=edge.normal*(d<0 ? -1:1)
            let shift=direction*min(abs(d),travel(edge.a,direction),travel(edge.b,direction))
            if shift.length>0 {replaceWall(Edge(edge.a+shift,edge.b+shift))}
        }
    }
    private mutating func replaceWall(_ edge:Edge) {
        guard let i=wall else {return}
        let j=(i+1)%points.count
        if drawing {
            path?[i]=edge.a;path?[j]=edge.b
            return
        }
        implicit=false
        rooms[selected].points[i]=edge.a;rooms[selected].points[j]=edge.b
        // Keep the existing scene in place relative to the other walls when
        // the grid's origin moves to the left or up.
        let shift=P(-min(0,edge.a.x,edge.b.x),-min(0,edge.a.z,edge.b.z))
        width=min(80,max(width,edge.a.x,edge.b.x)+shift.x)
        depth=min(80,max(depth,edge.a.z,edge.b.z)+shift.z)
        if shift != P(0,0) {
            offset=offset+shift
            for i in rooms.indices {rooms[i].points=rooms[i].points.map{$0+shift}}
        }
    }
    mutating func split(_ edge:Int,at p:P) {
        guard points.count<limit,segments.indices.contains(edge) else {return}
        let wall=segments[edge],q=wall.closest(p)
        guard min((q-wall.a).length,(q-wall.b).length)>=0.1 else {return}
        if drawing {path?.insert(q,at:edge+1)}
        else {rooms[selected].points.insert(q,at:edge+1);implicit=false}
        corner=edge+1
    }
    mutating func move(_ index:Int,to p:P) {
        guard points.indices.contains(index) else {return}
        let q=P(bound(p.x,0,width),bound(p.z,0,depth))
        if drawing {path?[index]=q}
        else {rooms[selected].points[index]=q;implicit=false}
        corner=index
    }
    var canRemoveCorner:Bool {drawing ? !points.isEmpty:points.count>3}
    // An open path can be backed up to its start. A closed room always
    // requires an explicit target, even after removing a previous selection.
    mutating func removeCorner(at index:Int?=nil) {
        guard canRemoveCorner,let target=index ?? corner ?? path?.indices.last,
              points.indices.contains(target) else {return}
        if drawing {path?.remove(at:target)}
        else {
            rooms[selected].points.remove(at:target);implicit=false
        }
        corner=nil
    }
    func snap(_ point:P,step:Double,unit:Double)->P {
        var candidates=[P]()
        if drawing,let first=points.first,points.count>=3 {candidates.append(first)}
        for (i,room) in rooms.enumerated() where adding || i != selected {candidates+=room.points}
        if let nearest=candidates.min(by:{($0-point).length<($1-point).length}),
           (nearest-point).length*unit<min(9,unit*0.32) {return nearest}
        return P(snapLength(point.x,step:step,limit:width),snapLength(point.z,step:step,limit:depth))
    }

    func result(_ original:Setup)->Setup? {
        guard !drawing,problem==nil else {return nil}
        var next=original
        next.width=width;next.depth=depth;next.rooms=implicit ? nil:rooms
        guard next.layoutValid else {return nil}
        if offset != P(0,0) {
            for i in next.items.indices {
                next.items[i].p=next.items[i].p+offset
                if var move=next.items[i].motion {
                    for k in move.keys.indices {
                        let p=move.keys[k].p+offset
                        move.keys[k].p=P(min(80,p.x),min(80,p.z))
                    }
                    next.items[i].motion=move
                }
            }
        }
        if next==original {return original}
        next.fit()
        for i in next.items.indices where next.items[i].actorPath != nil {
            var marks=next.items[i].marks
            for k in marks.indices {
                let p=marks[k].p+offset
                marks[k].p=P(bound(p.x,0,width),bound(p.z,0,depth))
            }
            next.items[i].marks=marks
        }
        for i in next.items.indices where next.items[i].hangs {
            let item=next.mounted(next.items[i])
            next.items[i]=item
        }
        return next
    }
}
