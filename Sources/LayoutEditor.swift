import SwiftUI

struct LayoutEditor:View {
    @Environment(\.dismiss) var dismiss
    @LocalState private var draft:Setup
    @LocalState private var rooms:[Zone]
    @LocalState private var path=[P]()
    @LocalState private var cursor:P?
    @LocalState private var active:UUID?
    @LocalState private var previous:Zone?
    @LocalState private var previousIndex=0
    @LocalState private var movingCorner:Int?
    @LocalState private var message=""
    @LocalState private var step=0.5
    @LocalState private var widthValid=true
    @LocalState private var depthValid=true
    let apply:(Setup)->Void
    init(_ scene:Setup,apply:@escaping (Setup)->Void) {
        self.apply=apply
        _draft=LocalState(initialValue:scene)
        _rooms=LocalState(initialValue:scene.rooms ?? [])
    }
    func layout(_ zones:[Zone])->Setup {
        var copy=draft
        copy.rooms=zones.isEmpty ? nil:zones
        return copy
    }
    func closeRoom(){
        guard path.count>=3 else {return}
        var zone=previous ?? Zone(name:"Room \(rooms.count+1)",points:[])
        zone.points=path
        guard zone.simple else {message="Check for crossing walls or short edges. Use 3–64 corners.";return}
        guard !rooms.contains(where:{zone.overlaps($0)}) else {message="Rooms can share a wall. Their floors overlap here.";return}
        guard layout(rooms+[zone]).layoutValid else {message="Keep rooms inside the grid, up to 24 rooms and 192 corners.";return}
        rooms.insert(zone,at:previous==nil ? rooms.count:min(previousIndex,rooms.count))
        active=zone.id;previous=nil;path=[];message=""
    }
    func cancelDrawing(){
        if let previous {rooms.insert(previous,at:min(previousIndex,rooms.count))}
        path=[];previous=nil;message=""
    }
    func draw(_ ctx:inout GraphicsContext,size:CGSize,origin:CGPoint,unit:Double) {
        func pos(_ p:P)->CGPoint {CGPoint(x:origin.x+unit*p.x,y:origin.y+unit*p.z)}
        func dot(_ p:P,_ color:Color,_ r:Double){
            let c=pos(p)
            ctx.fill(Path(ellipseIn:CGRect(x:c.x-r,y:c.y-r,width:2*r,height:2*r)),with:.color(color))
        }
        let box=CGRect(origin:origin,size:CGSize(width:draft.width*unit,height:draft.depth*unit))
        ctx.fill(Path(box),with:.color(raised))
        var grid=Path()
        for n in 0...Int(draft.width) {
            grid.move(to:pos(P(Double(n),0)));grid.addLine(to:pos(P(Double(n),draft.depth)))
        }
        for n in 0...Int(draft.depth) {
            grid.move(to:pos(P(0,Double(n))));grid.addLine(to:pos(P(draft.width,Double(n))))
        }
        ctx.stroke(grid,with:.color(.white.opacity(0.105)),lineWidth:0.7)
        ctx.stroke(Path(box),with:.color(soft),lineWidth:1)
        for room in rooms {
            let chosen=active==room.id
            var shape=Path()
            shape.addLines(room.points.map(pos));shape.closeSubpath()
            ctx.fill(shape,with:.color((chosen ? butter:aqua).opacity(0.17)))
            ctx.stroke(shape,with:.color(chosen ? butter:aqua),lineWidth:2)
            ctx.draw(Text(room.name).font(.headline).foregroundColor(.white),at:pos(room.center))
            for p in room.points {dot(p,chosen ? butter:aqua,3)}
        }
        for o in draft.items {
            dot(o.p,o.kind.rig ? o.kind.color:soft.opacity(0.5),o.kind.rig ? 4:2)
        }
        if let first=path.first {
            var line=Path()
            line.addLines(path.map(pos))
            if movingCorner != nil && path.count>=3 {line.closeSubpath()}
            else if let cursor {line.addLine(to:pos(cursor))}
            ctx.stroke(line,with:.color(butter),lineWidth:2)
            for p in path {dot(p,butter,4)}
            dot(first,ink,7);dot(first,butter,5)
            let pts=path+(movingCorner != nil ? [first]:(cursor.map{[$0]} ?? []))
            for (a,b) in zip(pts,pts.dropFirst()) where a != b {
                let p=pos((a+b)*0.5)
                ctx.draw(Text(LengthInput.display((a-b).length)).font(.caption.monospacedDigit()).foregroundColor(butter),at:CGPoint(x:p.x,y:p.y-12))
            }
        }
        if let cursor {dot(cursor,.white,3)}
    }
    var grid:some View {
        GeometryReader { proxy in
            let size=proxy.size
            let unit=min((size.width-48)/draft.width,(size.height-48)/draft.depth)
            let origin=CGPoint(x:(size.width-draft.width*unit)/2,y:(size.height-draft.depth*unit)/2)
            let snap:(CGPoint)->P = {spot in
                let x=(spot.x-origin.x)/unit,z=(spot.y-origin.y)/unit
                let raw=P(x,z)
                let corners=(movingCorner == nil ? (self.path.first.map{[$0]} ?? []):[])+rooms.flatMap(\.points)
                if let best=corners.min(by:{($0-raw).length<($1-raw).length}),(best-raw).length*unit<min(7,step*unit*0.45) {return best}
                return P(snapLength(x,step:step,limit:draft.width),snapLength(z,step:step,limit:draft.depth))
            }
            Canvas{ctx,_ in draw(&ctx,size:size,origin:origin,unit:unit)}
                .contentShape(Rectangle())
                .onContinuousHover{phase in
                    if case .active(let p)=phase {cursor=snap(p)} else {cursor=nil}
                }
                .gesture(DragGesture(minimumDistance:3).onChanged {event in
                    if movingCorner==nil {
                        let spot=event.startLocation
                        let start=P((spot.x-origin.x)/unit,(spot.y-origin.y)/unit)
                        guard let i=path.indices.min(by:{(path[$0]-start).length<(path[$1]-start).length}),
                              (path[i]-start).length*unit<10 else {return}
                        movingCorner=i
                    }
                    if let i=movingCorner,path.indices.contains(i){path[i]=snap(event.location);message=""}
                }.onEnded{_ in movingCorner=nil})
                .onTapGesture {p in
                    let point=snap(p)
                    message=""
                    if path.first==point {closeRoom()}
                    else if path.last != point {path.append(point)}
                }
        }.background(canvasBlack,in:RoundedRectangle(cornerRadius:14))
    }
    func dimension(_ label:String,_ size:Binding<Double>,_ valid:Binding<Bool>)->some View {
        HStack(spacing:6) {
            Text(label).foregroundStyle(soft)
            Spacer(minLength:0)
            LengthField(label:label,value:size,limits:3...80,previewValid:valid)
            Stepper(label,value:size,in:3...80,step:1.0/12).labelsHidden().help("Adjust by one inch")
        }
    }
    var list:some View {
        VStack(alignment:.leading,spacing:12){
            LabelCap("Apartment size")
            dimension("Width",$draft.width,$widthValid)
            dimension("Depth",$draft.depth,$depthValid)
            Picker("Snap",selection:$step){
                Text("1″").tag(1.0/12);Text("3″").tag(0.25);Text("6″").tag(0.5);Text("1′").tag(1.0)
            }.pickerStyle(.segmented)
            Divider()
            LabelCap("Rooms")
            if rooms.isEmpty {
                Text("The full rectangle is your floor until you close your first room.").font(.callout).foregroundStyle(soft)
            }
            ScrollView {
                VStack(spacing:8){
                    ForEach($rooms){ $room in
                        HStack {
                            TextField("Room",text:$room.name).textFieldStyle(.plain)
                            Text("\(Int(abs(room.area).rounded())) ft²").foregroundStyle(soft).font(.caption)
                            Button{
                                guard let i=rooms.firstIndex(where:{$0.id==room.id}) else {return}
                                previousIndex=i;previous=rooms[i];path=rooms[i].points;rooms.remove(at:i)
                            }label:{Image(systemName:"pencil")}.disabled(!path.isEmpty || previous != nil).help("Edit outline and drag corners")
                            Button{let id=room.id;rooms.removeAll{$0.id==id}}label:{Image(systemName:"trash")}.disabled(previous != nil)
                        }.buttonStyle(.plain).padding(9).background(active==room.id ? butter.opacity(0.14):raised,in:RoundedRectangle(cornerRadius:9))
                        .onTapGesture{active=room.id}
                    }
                }
            }
            if !widthValid || !depthValid {Text("Enter 3′ 0″ to 80′ 0″. Try 12 6 for 12′ 6″.").foregroundStyle(amber).font(.caption)}
            else if !message.isEmpty {Text(message).foregroundStyle(amber)}
            else if previous != nil {Text("Drag the gold corners, then close the room to keep changes.").foregroundStyle(butter).font(.caption)}
            else if !layout(rooms).layoutValid {Text("Expand the grid to fit every room.").foregroundStyle(amber)}
            else if let cursor {Text("X  "+LengthInput.display(cursor.x)+"   Z  "+LengthInput.display(cursor.z)).font(.caption.monospacedDigit()).foregroundStyle(soft)}
            HStack {
                Button("Undo point"){path.removeLast();message=""}.disabled(path.isEmpty).keyboardShortcut("z")
                Button("Discard"){cancelDrawing()}.disabled(path.isEmpty && previous==nil)
            }
            Button{closeRoom()} label:{Text("Close room").frame(maxWidth:.infinity)}.buttonStyle(StudioButton(active:true)).disabled(path.count<3)
        }.frame(width:218)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:16){
            HStack {
                Label("Draw rooms",systemImage:"square.dashed").font(.title2.bold())
                Spacer()
                Button("Cancel"){dismiss()}.keyboardShortcut(.cancelAction)
                Button("Apply layout"){
                    var next=layout(rooms)
                    next.fit()
                    for i in next.items.indices where next.items[i].hangs {let item=next.mounted(next.items[i]);next.items[i]=item}
                    apply(next);dismiss()
                }.keyboardShortcut(.defaultAction).disabled(!widthValid || !depthValid || !path.isEmpty || previous != nil || !layout(rooms).layoutValid)
            }
            Text("Click corners to draw. Drag a corner to adjust it. Click the first point to close, then draw the next room.").foregroundStyle(soft)
            HStack(spacing:18){grid;list}
        }.padding(22).frame(width:890,height:580).background(ink)
    }
}
