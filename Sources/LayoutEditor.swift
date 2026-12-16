import SwiftUI

struct LayoutEditor:View {
    @Environment(\.dismiss) var dismiss
    let original:Setup
    let apply:(Setup)->Void
    @LocalState private var draft:RoomOutline
    @LocalState private var past=[RoomOutline]()
    @LocalState private var future=[RoomOutline]()
    @LocalState private var beforeDrag:RoomOutline?
    @LocalState private var commandAtPress:Bool?
    @LocalState private var commandDown=false
    @LocalState private var cursor:P?
    @LocalState private var step=0.5
    @LocalState private var widthValid=true
    @LocalState private var depthValid=true
    @LocalState private var xValid=true
    @LocalState private var yValid=true
    @LocalState private var lengthValid=true
    @LocalState private var typingLength=false
    @FocusState private var gridFocused:Bool

    init(_ scene:Setup,apply:@escaping (Setup)->Void) {
        self.original=scene;self.apply=apply
        _draft=LocalState(initialValue:RoomOutline(scene))
    }

    private func remember(_ old:RoomOutline) {
        guard old != draft else {return}
        past.append(old)
        if past.count>100 {past.removeFirst()}
        future.removeAll()
    }
    private func edit(_ change:(inout RoomOutline)->Void) {
        typingLength=false
        let old=draft
        change(&draft)
        remember(old)
    }
    private func deletePoint(at index:Int?=nil) {
        guard beforeDrag==nil,draft.canRemoveCorner else {return}
        edit{$0.removeCorner(at:index)}
        cursor=nil
        gridFocused=true
    }
    private func restore(redo:Bool) {
        typingLength=false
        if redo {
            guard let next=future.popLast() else {return}
            past.append(draft);draft=next
        } else {
            guard let last=past.popLast() else {return}
            future.append(draft);draft=last
        }
        cursor=nil
    }
    private var fieldsValid:Bool {widthValid && depthValid && xValid && yValid && lengthValid}
    private func header(valid:Bool)->some View {
        HStack(spacing:8){
            Label("Room shape",systemImage:"pentagon").font(.system(size:20,weight:.bold,design:.rounded))
            Divider().frame(height:19).padding(.horizontal,6)
            ToolIcon(icon:"arrow.uturn.backward",title:"Undo layout edit"){restore(redo:false)}
                .keyboardShortcut("z").disabled(past.isEmpty)
            ToolIcon(icon:"arrow.uturn.forward",title:"Redo layout edit"){restore(redo:true)}
                .keyboardShortcut("z",modifiers:[.command,.shift]).disabled(future.isEmpty)
            Spacer()
            Button("Cancel"){dismiss()}.buttonStyle(StudioButton(bold:true)).keyboardShortcut(.cancelAction)
            Button("Apply layout"){
                guard let next=draft.result(original) else {return}
                apply(next);dismiss()
            }.buttonStyle(StudioButton(active:true)).keyboardShortcut(.defaultAction)
                .disabled(!valid || draft.drawing || beforeDrag != nil)
        }
    }

    private var templates:some View {
        HStack(spacing:6) {
            ForEach(RoomShape.allCases,id:\.self){shape in
                Button {edit{$0.preset(shape,step:step)}}label:{
                    VStack(spacing:5) {
                        Canvas{ctx,size in
                            var icon=Path()
                            icon.addLines(shape.outline.map{CGPoint(x:1+$0.x*(size.width-2),y:1+$0.z*(size.height-2))})
                            icon.closeSubpath()
                            ctx.fill(icon,with:.color(aqua.opacity(0.23)))
                            ctx.stroke(icon,with:.color(aqua),style:StrokeStyle(lineWidth:1.6,lineJoin:.round))
                        }.frame(width:33,height:24)
                        Text(shape.rawValue).font(.caption.weight(.medium)).foregroundStyle(soft)
                    }.frame(maxWidth:.infinity,minHeight:64)
                        .background(raised,in:RoundedRectangle(cornerRadius:10))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(shape.outline.count>draft.limit)
                    .help("Use "+shape.rawValue+" for the selected room")
            }
            Button {edit{$0.begin()}}label:{
                VStack(spacing:5){
                    Image(systemName:"pencil.and.outline").font(.system(size:20)).frame(height:24)
                    Text("Draw").font(.caption.bold())
                }.foregroundStyle(ink).frame(maxWidth:.infinity,minHeight:64)
                    .background(butter,in:RoundedRectangle(cornerRadius:10))
            }.buttonStyle(.plain).help("Trace a custom outline for the selected room")
        }.disabled(draft.drawing).opacity(draft.drawing ? 0.55:1)
    }

    private func dimension(_ label:String,_ size:Binding<Double>,_ valid:Binding<Bool>)->some View {
        HStack(spacing:6) {
            Text(label).foregroundStyle(soft)
            Spacer(minLength:0)
            LengthField(label:label,value:size,limits:3...80,previewValid:valid)
            Stepper(label,value:size,in:3...80,step:1.0/12).labelsHidden().help("Adjust by one inch")
        }
    }
    private func roomRow(_ room:Zone,_ i:Int)->some View {
        let selected=draft.selected==i && !draft.adding
        return HStack(spacing:6){
            Button {draft.select(i)}label:{
                Image(systemName:selected ? "checkmark.circle.fill":"circle").foregroundStyle(selected ? butter:soft)
            }.buttonStyle(.plain).accessibilityLabel("Edit "+room.name)
            TextField("Room",text:Binding(get:{draft.rooms.first(where:{$0.id==room.id})?.name ?? room.name},set:{name in
                guard let index=draft.rooms.firstIndex(where:{$0.id==room.id}) else {return}
                edit{$0.select(index);$0.rename(index,name)}
            })).textFieldStyle(.plain).simultaneousGesture(TapGesture().onEnded{draft.select(i)})
            Text("\(Int(abs(room.area).rounded())) ft²").foregroundStyle(soft).font(.caption.monospacedDigit())
            if !draft.implicit {
                Button {edit{$0.removeRoom(i)}}label:{Image(systemName:"trash").foregroundStyle(soft)}
                    .buttonStyle(.plain).help("Remove this outline")
            }
        }.padding(9).background(selected ? butter.opacity(0.12):raised,in:RoundedRectangle(cornerRadius:9))
        .contentShape(Rectangle()).onTapGesture{draft.select(i)}
    }
    private func coordinate(_ i:Int,horizontal:Bool)->Binding<Double> {
        Binding(get:{
            guard draft.points.indices.contains(i) else {return 0}
            return horizontal ? draft.points[i].x:draft.points[i].z
        },set:{value in
            guard draft.corner==i,draft.points.indices.contains(i) else {return}
            var p=draft.points[i]
            if horizontal {p.x=value} else {p.z=value}
            edit{$0.move(i,to:p)}
        })
    }
    private var deleteButton:some View {
        Button {deletePoint()}label:{
            HStack(spacing:5) {
                Image(systemName:"trash")
                Text(draft.corner==nil ? "Delete last":"Delete point")
                Image(systemName:"delete.left")
            }.font(.system(size:12,weight:.semibold,design:.rounded))
                .padding(.horizontal,9).frame(height:28)
                .foregroundStyle(Color(hex:0xFFAAA2))
                .background(Color.red.opacity(0.12),in:RoundedRectangle(cornerRadius:8))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(beforeDrag != nil)
    }
    private func previewLength(_ value:Double,wall i:Int) {
        guard draft.wall==i else {return}
        // Recompute from the original wall for each digit. Temporary values
        // must not permanently expand the grid or leave extra undo steps.
        if typingLength,let start=past.last,start.wall==i,start.movingEnd==draft.movingEnd {
            var next=start
            next.setLength(value)
            draft=next
            if draft==start {past.removeLast();typingLength=false}
        } else {
            let start=draft
            edit{$0.setLength(value)}
            typingLength=draft != start
        }
    }
    private func wallDetails(_ i:Int,_ edge:Edge)->some View {
        let length=Binding<Double>(get:{draft.selectedWall?.length ?? edge.length},set:{value in
            previewLength(value,wall:i)
        })
        return VStack(alignment:.leading,spacing:10) {
            HStack {
                LabelCap("Wall \(i+1)")
                Spacer()
                Text("⌘-click to add a point").font(.caption).foregroundStyle(aqua)
            }
            HStack {
                Text("Length").foregroundStyle(soft)
                Spacer()
                LengthField(label:"Wall length",value:length,limits:0.125...max(0.125,draft.maxLength),
                            previewValid:$lengthValid,onEndEditing:{typingLength=false})
                    .id(i)
            }
            HStack(spacing:6) {
                Text("Move end").foregroundStyle(soft)
                Spacer()
                ForEach(RoomOutline.End.allCases,id:\.self) {end in
                    Button {typingLength=false;draft.movingEnd=end}label:{
                        Text(end.rawValue).font(.callout.bold()).frame(width:48,height:26)
                            .foregroundStyle(draft.movingEnd==end ? ink:soft)
                            .background(draft.movingEnd==end ? aqua:raised,in:RoundedRectangle(cornerRadius:7))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).help("Change the length by moving end "+end.rawValue)
                }
            }
        }
    }
    @ViewBuilder private var cornerDetails:some View {
        if let i=draft.wall,let edge=draft.selectedWall {
            wallDetails(i,edge)
        } else if let i=draft.corner,draft.points.indices.contains(i) {
            HStack {
                LabelCap("Corner \(i+1)")
                Spacer()
                if draft.canRemoveCorner {deleteButton}
                else {Text("3 points minimum").font(.caption).foregroundStyle(soft)}
            }
            HStack {
                Text("From left").foregroundStyle(soft);Spacer()
                LengthField(label:"From left",value:coordinate(i,horizontal:true),limits:0...draft.width,previewValid:$xValid)
            }
            HStack {
                Text("From top").foregroundStyle(soft);Spacer()
                LengthField(label:"From top",value:coordinate(i,horizontal:false),limits:0...draft.depth,previewValid:$yValid)
            }
        } else if draft.drawing {
            if draft.canRemoveCorner {deleteButton}
            Text("Click to add corners. Click the first point to close the outline.").foregroundStyle(soft)
        } else {
            LabelCap("Edit outline")
            Text("Click a wall to edit its length. Drag the wall to move it. ⌘-click to add a point.").foregroundStyle(soft)
        }
    }
    private func controls(valid:Bool)->some View {
        VStack(alignment:.leading,spacing:11) {
            LabelCap("Grid size")
            dimension("Width",Binding(get:{draft.width},set:{n in edit{$0.resize(width:n,depth:$0.depth)}}),$widthValid)
            dimension("Depth",Binding(get:{draft.depth},set:{n in edit{$0.resize(width:$0.width,depth:n)}}),$depthValid)
            Picker("Snap",selection:$step){
                Text("1″").tag(1.0/12);Text("3″").tag(0.25);Text("6″").tag(0.5);Text("1′").tag(1.0)
            }.pickerStyle(.segmented)
            Divider()
            HStack {
                LabelCap("Rooms")
                Spacer()
                Button {edit{$0.begin(adding:true)}}label:{Label("Room",systemImage:"plus")}
                    .buttonStyle(StudioButton(bold:true)).disabled(draft.drawing || !draft.canAdd)
                    .help(draft.implicit ? "Draw the first room":"Add an outline in the unused part of the grid")
            }
            ScrollView {
                VStack(spacing:5){
                    ForEach(Array(draft.rooms.enumerated()),id:\.element.id){i,room in roomRow(room,i)}
                }
            }.disabled(draft.drawing).frame(minHeight:44,maxHeight:.infinity)
            Divider()
            cornerDetails
            if draft.drawing {
                HStack {
                    Button("Discard"){edit{$0.discard()}}.buttonStyle(StudioButton(bold:true))
                    Button {edit{_=$0.close()}}label:{Text("Close room").frame(maxWidth:.infinity)}
                        .buttonStyle(StudioButton(active:true)).disabled(!valid)
                }
            } else {
                HStack {
                    Button{edit{$0.flip(horizontal:true)}}label:{Label("Flip X",systemImage:"arrow.left.and.right").frame(maxWidth:.infinity)}
                    Button{edit{$0.flip(horizontal:false)}}label:{Label("Flip Y",systemImage:"arrow.up.and.down").frame(maxWidth:.infinity)}
                }.buttonStyle(StudioButton(bold:true)).disabled(draft.implicit)
            }
        }.padding(14).frame(width:249).background(shelfColor,in:RoundedRectangle(cornerRadius:15))
    }

    private func guidance(_ issue:String?)->some View {
        let outside=draft.drawing || issue != nil ? 0:outsideCount
        return HStack(spacing:8) {
            if !lengthValid {
                Label("Use a length that fits the grid. The maximum grid is 80′ × 80′.",systemImage:"exclamationmark.triangle").foregroundStyle(amber)
            } else if !fieldsValid {
                Label("Enter a distance inside the grid. Grid sizes run from 3′ to 80′.",systemImage:"exclamationmark.triangle").foregroundStyle(amber)
            } else if draft.drawing && draft.points.count<3 {
                Text(draft.adding ? "Draw the next room in the unused grid.":"Draw your own shape, one corner at a time.").foregroundStyle(butter)
            } else if let issue {
                Label(issue,systemImage:"exclamationmark.triangle").foregroundStyle(amber)
            } else if outside>0 {
                Label(outside==1 ? "1 item is outside the floor. Move it after applying.":"\(outside) items are outside the floor. Move them after applying.",systemImage:"exclamationmark.triangle").foregroundStyle(amber)
            } else if draft.wall != nil {
                Text("Drag A or B to change length. Drag the line to move the wall.").foregroundStyle(aqua)
            } else {
                Text(draft.drawing ? "Close the room to keep this outline.":"Pick a starting shape or draw your own.").foregroundStyle(soft)
            }
            Spacer(minLength:0)
            if draft.points.count>=3,issue==nil {
                Text(String(format:"%.1f ft²",abs(Zone(name:"",points:draft.points).area)))
                    .foregroundStyle(butter).monospacedDigit().fixedSize()
            }
            Text("\(draft.points.count) / \(draft.limit) corners").foregroundStyle(soft).monospacedDigit().fixedSize()
        }.font(.callout).lineLimit(2).frame(height:34)
    }
    private var outsideCount:Int {
        original.items.filter{item in !item.hangs && !draft.rooms.contains{$0.contains(item.p+draft.offset)}}.count
    }

    var body:some View {
        let issue=draft.problem
        let valid=fieldsValid && issue==nil
        VStack(spacing:15){
            header(valid:valid)
            HStack(spacing:16){
                VStack(spacing:10){templates;grid(invalid:issue != nil);guidance(issue)}
                controls(valid:valid)
            }
        }.padding(20).frame(width:930,height:604).background(ink)
            .onChange(of:draft.corner){xValid=true;yValid=true}
            .onChange(of:draft.wall){lengthValid=true;typingLength=false}
            .onModifierKeysChanged(mask:.command){_,keys in commandDown=keys.contains(.command)}
    }
}

private struct OutlineGrid {
    let unit:Double,origin:CGPoint,box:CGRect
    init(_ size:CGSize,_ draft:RoomOutline) {
        let scale=max(0.01,min((size.width-96)/draft.width,(size.height-76)/draft.depth))
        let width=draft.width*scale,depth=draft.depth*scale
        unit=scale
        origin=CGPoint(x:(size.width-width)/2,y:(size.height-depth)/2)
        box=CGRect(origin:origin,size:CGSize(width:width,height:depth))
    }
    func pos(_ p:P)->CGPoint {CGPoint(x:origin.x+unit*p.x,y:origin.y+unit*p.z)}
    func point(_ spot:CGPoint)->P {P((spot.x-origin.x)/unit,(spot.y-origin.y)/unit)}
}

extension LayoutEditor {
    private func draw(_ ctx:inout GraphicsContext,_ map:OutlineGrid,invalid:Bool) {
        let pos=map.pos
        func dot(_ p:P,_ color:Color,_ r:Double){
            let c=pos(p)
            ctx.fill(Path(ellipseIn:CGRect(x:c.x-r,y:c.y-r,width:2*r,height:2*r)),with:.color(color))
        }
        func polygon(_ p:[P])->Path {
            var shape=Path()
            shape.addLines(p.map(pos));shape.closeSubpath()
            return shape
        }
        func label(_ value:String,_ p:CGPoint,_ color:Color){
            let text=ctx.resolve(Text(value).font(.system(size:11,weight:.semibold,design:.rounded)).monospacedDigit().foregroundColor(color))
            let size=text.measure(in:CGSize(width:128,height:18))
            let box=CGRect(x:p.x-size.width/2-4,y:p.y-9,width:size.width+8,height:18)
            ctx.fill(Path(roundedRect:box,cornerRadius:5),with:.color(ink.opacity(0.9)))
            ctx.draw(text,at:p)
        }
        func length(_ edge:Edge,_ color:Color,_ side:Double=1) {
            let center=pos((edge.a+edge.b)*0.5)
            let n=edge.normal
            let offset=abs(n.x)>0.72 ? 29.0:17.0
            label(LengthInput.display(edge.length),CGPoint(x:center.x-n.x*offset*side,y:center.y-n.z*offset*side),color)
        }
        ctx.fill(Path(map.box),with:.color(shelfColor))
        var grid=Path()
        for n in 0...Int(draft.width) {
            grid.move(to:pos(P(Double(n),0)));grid.addLine(to:pos(P(Double(n),draft.depth)))
        }
        for n in 0...Int(draft.depth) {
            grid.move(to:pos(P(0,Double(n))));grid.addLine(to:pos(P(draft.width,Double(n))))
        }
        ctx.stroke(grid,with:.color(.white.opacity(0.1)),lineWidth:0.7)
        ctx.stroke(Path(map.box),with:.color(soft.opacity(0.45)),style:StrokeStyle(lineWidth:1,dash:[4,5]))
        for (index,room) in draft.rooms.enumerated() where draft.adding || index != draft.selected {
            let shape=polygon(room.points)
            ctx.fill(shape,with:.color(aqua.opacity(0.16)))
            ctx.stroke(shape,with:.color(aqua),lineWidth:2)
            label(room.name,pos(room.center),aqua)
            for p in room.points {dot(p,aqua,3)}
        }
        let p=draft.points
        let zone=Zone(name:"",points:p)
        let color=invalid && p.count>=3 ? Color(hex:0xFF9187):butter
        if p.count>=3 {
            ctx.fill(polygon(p),with:.color(color.opacity(0.135)))
        }
        for o in original.items {
            let location=o.p+draft.offset
            let outside = !o.hangs && !draft.drawing && !draft.rooms.contains{$0.contains(location)}
            let mark=P(bound(location.x,0,draft.width),bound(location.z,0,draft.depth))
            dot(mark,outside ? amber:o.kind.rig ? o.kind.color:soft.opacity(0.55),o.kind.rig ? 4:2.5)
        }
        guard let first=p.first else {return}
        var line=Path()
        line.addLines(p.map(pos))
        if !draft.drawing {line.closeSubpath()}
        ctx.stroke(line,with:.color(color),style:StrokeStyle(lineWidth:2.5,lineJoin:.round))
        let hover=beforeDrag==nil ? cursor:nil
        let hoveredWall=hover.flatMap{point in
            corner(at:point,unit:map.unit)==nil ? wall(at:point,unit:map.unit):nil
        }
        if draft.drawing,let last=p.last {
            var guide=Path()
            guide.move(to:pos(last))
            if let hover,hoveredWall==nil,!commandDown,corner(at:hover,unit:map.unit)==nil {
                let next=draft.snap(hover,step:step,unit:map.unit)
                if next != last {
                    guide.addLine(to:pos(next))
                    length(Edge(last,next),.white)
                    dot(next,.white,3)
                }
            }
            if p.count>=2 {guide.addLine(to:pos(first))}
            ctx.stroke(guide,with:.color(color.opacity(0.76)),style:StrokeStyle(lineWidth:1.6,dash:[5,4]))
        }
        for (i,edge) in draft.segments.enumerated() {
            let pixels=edge.length*map.unit
            let adjacent=i==draft.corner || (i+1)%p.count==draft.corner
            let selected=draft.wall==i
            if selected || i==hoveredWall {
                var segment=Path()
                segment.move(to:pos(edge.a));segment.addLine(to:pos(edge.b))
                ctx.stroke(segment,with:.color(selected ? aqua:.white.opacity(0.7)),style:StrokeStyle(lineWidth:selected ? 5:3,lineCap:.round))
            }
            if pixels>52 || adjacent || selected {length(edge,selected ? aqua:color,zone.area<0 ? -1:1)}
            if i==hoveredWall,commandDown,let hover,p.count<draft.limit {
                let q=insertionPoint(hover,on:edge,unit:map.unit)
                dot(q,ink,10);dot(q,aqua,8)
                ctx.draw(Text("+").font(.system(size:14,weight:.bold)).foregroundColor(ink),at:pos(q))
            }
        }
        for i in p.indices {
            let active=draft.corner==i || (draft.drawing && i==0)
            dot(p[i],ink,active ? 10:7)
            dot(p[i],color,active ? 8:5)
            if active {dot(p[i],ink,3)}
        }
        if let i=draft.wall,let edge=draft.selectedWall {
            let dots=handles(draft,unit:map.unit)
            let j=(i+1)%dots.count
            if dots[i] != edge.a {
                var leads=Path()
                leads.move(to:pos(dots[i]));leads.addLine(to:pos(dots[j]))
                ctx.stroke(leads,with:.color(aqua),style:StrokeStyle(lineWidth:1.5,dash:[3,2]))
            }
            for end in RoomOutline.End.allCases {
                let q=end == .a ? dots[i]:dots[j]
                let active=end==draft.movingEnd
                dot(q,ink,12);dot(q,aqua,10)
                if !active {dot(q,ink,8)}
                ctx.draw(Text(end.rawValue).font(.system(size:11,weight:.bold)).foregroundColor(active ? ink:aqua),at:pos(q))
            }
        }
    }

    // Give short selected walls room for both labels without changing their
    // real endpoints. Drawing, dragging and context menus use the same dots.
    private func handles(_ scene:RoomOutline,unit:Double)->[P] {
        var p=scene.points
        if let i=scene.wall,let edge=scene.selectedWall,edge.length*unit<36 {
            let extra=edge.axis*((36/unit-edge.length)/2)
            p[i]=edge.a-extra;p[(i+1)%p.count]=edge.b+extra
        }
        return p
    }
    private func corner(at point:P,unit:Double,in scene:RoomOutline?=nil)->Int? {
        let p=handles(scene ?? draft,unit:unit)
        guard let i=p.indices.min(by:{(p[$0]-point).length<(p[$1]-point).length}) else {return nil}
        let nearest=p.indices.filter{$0 != i}.map{(p[$0]-p[i]).length*unit}.min() ?? 40
        return (p[i]-point).length*unit<bound(nearest/3,1,11) ? i:nil
    }
    private func wall(at point:P,unit:Double,in scene:RoomOutline?=nil)->Int? {
        let edges=(scene ?? draft).segments
        guard let i=edges.indices.min(by:{edges[$0].distance(point)<edges[$1].distance(point)}),
              edges[i].distance(point)*unit<9 else {return nil}
        return i
    }
    private func insertionPoint(_ p:P,on edge:Edge,unit:Double)->P {
        let mid=(edge.a+edge.b)*0.5
        if (mid-p).length*unit<8 {return mid}
        let q=edge.closest(draft.snap(p,step:step,unit:unit))
        return min((q-edge.a).length,(q-edge.b).length)<0.1 ? edge.closest(p):q
    }
    private func tap(_ p:P,map:OutlineGrid,command:Bool=false) {
        let unit=map.unit
        if let index=corner(at:p,unit:unit) {
            if index==0,draft.drawing,draft.points.count>=3,!command {edit{_=$0.close()}}
            else {draft.corner=index}
        } else if let edge=wall(at:p,unit:unit) {
            if command {
                let target=insertionPoint(p,on:draft.segments[edge],unit:unit)
                edit{$0.split(edge,at:target)}
            } else {draft.selectWall(edge)}
        } else if command {return}
        else if draft.drawing {
            guard map.box.insetBy(dx:-6,dy:-6).contains(map.pos(p)) else {return}
            let point=draft.snap(p,step:step,unit:unit)
            if point==draft.points.first && draft.points.count>=3 {edit{_=$0.close()}}
            else {edit{$0.append(point)}}
        } else {draft.select(draft.rooms.firstIndex(where:{$0.contains(p)}) ?? draft.selected)}
    }
    private func drag(from p:P,by delta:P,unit:Double) {
        guard var next=beforeDrag else {return}
        if let i=corner(at:p,unit:unit,in:next) {
            if let wall=next.wall,i==wall || i==(wall+1)%next.points.count {
                next.dragWall(by:delta,end:i==wall ? .a:.b,step:step)
            } else {
                next.move(i,to:next.snap(p+delta,step:step,unit:unit))
            }
        } else if let i=wall(at:p,unit:unit,in:next) {
            next.selectWall(i)
            next.dragWall(by:delta,end:nil,step:step)
        }
        draft=next
    }

    private func grid(invalid:Bool)->some View {
        GeometryReader {proxy in
            let map=OutlineGrid(proxy.size,draft)
            Canvas{ctx,_ in draw(&ctx,map,invalid:invalid)}
                .overlay {
                    // Target the clicked dot, including the starting dot that
                    // would close the path on an ordinary click.
                    ForEach(Array(handles(draft,unit:map.unit).enumerated()),id:\.offset){i,p in
                        Circle().fill(.clear).frame(width:22,height:22).contentShape(Circle())
                            .contextMenu {
                                Button("Delete Point",role:.destructive){deletePoint(at:i)}
                                    .disabled(!draft.canRemoveCorner)
                            }
                            .position(map.pos(p))
                    }
                }
                .contentShape(Rectangle())
                .focusable().focusEffectDisabled().focused($gridFocused)
                .onKeyPress(keys:[.delete,.deleteForward,"\u{7F}"],phases:.down) {key in
                    guard draft.wall==nil,key.modifiers.intersection([.command,.option,.control]).isEmpty,
                          draft.drawing || draft.corner != nil else {return .ignored}
                    deletePoint()
                    return .handled
                }
                .onContinuousHover{phase in
                    if case .active(let p)=phase,beforeDrag==nil,map.box.insetBy(dx:-9,dy:-9).contains(p) {
                        cursor=map.point(p)
                    } else {cursor=nil}
                }
                .gesture(DragGesture(minimumDistance:0).onChanged {event in
                    if !gridFocused {gridFocused=true}
                    if commandAtPress==nil {
                        typingLength=false
                        commandAtPress=NSEvent.modifierFlags.contains(.command)
                    }
                    guard beforeDrag != nil || hypot(event.translation.width,event.translation.height)>3 else {return}
                    if beforeDrag==nil {beforeDrag=draft;cursor=nil}
                    guard commandAtPress != true,let beforeDrag else {return}
                    // Convert the entire gesture with its initial scale even if
                    // extending the wall makes the visible grid grow.
                    let start=OutlineGrid(proxy.size,beforeDrag)
                    drag(from:start.point(event.startLocation),
                         by:P(event.translation.width,event.translation.height)*(1/start.unit),unit:start.unit)
                }.onEnded {event in
                    if let beforeDrag {remember(beforeDrag);self.beforeDrag=nil}
                    else {tap(map.point(event.startLocation),map:map,command:commandAtPress ?? commandDown)}
                    commandAtPress=nil
                })
        }.background(canvasBlack,in:RoundedRectangle(cornerRadius:14)).clipped()
    }
}
