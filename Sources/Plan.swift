import SwiftUI

private let planFloor=Color(light:0xFCFCFE,dark:Color(white:0.145))
private let planActor=Color(light:0x24283C,dark:Color(white:0.97))
private let planExtra=Color(light:0x9A4326,dark:Color(hex:0xFFB58C))
private let planMirror=Color(light:0x326984,dark:Color(hex:0x98D5EA))
private let planProp=Color(light:0x737B91,dark:Color(white:0.63))
private let markerText=Color(light:0xFFFFFF,dark:.black)

extension Kind {
    var color:Color {
        switch self {
        case .camera:return aqua
        case .key:return amber
        case .extra:return planExtra
        case .actor:return planActor
        case .plant,.wallCabinet:return mint
        case .wall:return .gray
        case .window:return .blue
        case .mirror:return planMirror
        case .wallTV:return aqua
        default:return planProp
        }
    }
}

extension Item {
    func drawPlan(in ctx:GraphicsContext,at here:CGPoint,unit:Double,chosen:Bool,hasChildren:Bool=false) {
        let o=self
        let tint=o.finish.map{Color(hex:$0.rgb)} ?? o.kind.color
        var f=ctx
        f.translateBy(x:here.x,y:here.y)
        f.rotate(by:.degrees(-o.yaw))
        let w=o.w*unit,d=o.d*unit
        let box=CGRect(x:-w/2,y:-d/2,width:w,height:d)
        let path=Path(roundedRect:box,cornerRadius:min(5,d/5))
        let opacity=ctx.environment.colorScheme == .light ? 0.36:0.55
        f.fill(path,with:.color(tint.opacity(o.kind == .rug ? 0.17:opacity)))
        f.stroke(path,with:.color(chosen ? aqua:o.kind.color),lineWidth:chosen ? 2:1)
        if o.kind == .wallTV || o.kind == .mirror {
            var front=Path()
            front.move(to:CGPoint(x:-w*0.12,y:d/2))
            front.addLine(to:CGPoint(x:0,y:d/2+6))
            front.addLine(to:CGPoint(x:w*0.12,y:d/2))
            front.closeSubpath()
            f.fill(front,with:.color(chosen ? butter:aqua))
        }
        if o.kind == .wallCabinet {
            f.fill(Path(CGRect(x:-w/2,y:d*0.28,width:w,height:d*0.22)),with:.color(ink.opacity(0.6)))
            for side in [-1.0,1.0] {
                f.fill(Path(roundedRect:CGRect(x:w*0.08*side-w*0.025,y:d*0.32,width:w*0.05,height:d*0.14),cornerRadius:1),with:.color(butter))
            }
        } else if o.kind == .sink {
            let basin=Path(roundedRect:box.insetBy(dx:w*0.16,dy:d*0.2),cornerRadius:min(w,d)*0.09)
            f.fill(basin,with:.color(ink.opacity(0.5)))
            f.stroke(basin,with:.color(studioText.opacity(0.55)),lineWidth:1.5)
        }
        if o.kind.seat || o.kind == .bed {
            f.fill(Path(CGRect(x:-w/2,y:-d/2,width:w,height:d*0.18)),with:.color(studioText.opacity(0.25)))
        }
        if w>46 && d>21 && (!hasChildren || d>53 || chosen) {
            if cos(o.yaw*rad)<0 {f.rotate(by:.degrees(180))}
            let label=String(o.title.prefix(max(1,Int((w-8)/6))))
            f.draw(Text(label).font(.caption).foregroundColor(studioText),at:CGPoint(x:0,y:hasChildren ? d/2-11:0))
        }
    }
}

struct Plan: View {
    @Binding var s:Setup
    @Binding var selection:UUID?
    @Binding var search:Double
    @Binding var pending:Kind?
    let brush:BuildBrush
    var snap:Bool
    let moves:MoveTransport?
    @LocalState private var drag:(UUID,P)?
    @LocalState private var ghost:PlacementPreview?
    private var displayed:Setup {
        var copy=s
        if let item=ghost?.placed {copy.items.append(item)}
        return copy
    }
    var body:some View {
        GeometryReader { proxy in
            let unit=min((proxy.size.width-42)/s.width,(proxy.size.height-42)/s.depth)
            let origin=CGPoint(x:(proxy.size.width-s.width*unit)/2,y:(proxy.size.height-s.depth*unit)/2)
            let points=search>0 ? s.candidates(span:search):[]
            Canvas { [s=displayed,selection=ghost?.placed?.id ?? selection] ctx,_ in
                func pos(_ p:P)->CGPoint {CGPoint(x:origin.x+unit*p.x,y:origin.y+unit*p.z)}
                let rect=CGRect(origin:origin,size:CGSize(width:s.width*unit,height:s.depth*unit))
                var room=Path()
                for zone in s.zones {
                    room.addLines(zone.points.map(pos));room.closeSubpath()
                }
                ctx.fill(room,with:.color(planFloor))
                ctx.stroke(room,with:.color(studioText.opacity(0.55)),lineWidth:2.5)
                ctx.draw(Text(LengthInput.display(s.width)).font(.caption.monospacedDigit()).foregroundColor(.secondary),at:CGPoint(x:rect.midX,y:rect.minY-12))
                ctx.draw(Text(LengthInput.display(s.depth)).font(.caption.monospacedDigit()).foregroundColor(.secondary),at:CGPoint(x:rect.midX,y:rect.maxY+12))
                var g=ctx
                g.clip(to:room)
                var lines=Path()
                for n in 1...Int(s.width) {
                    lines.move(to:pos(P(Double(n),0)));lines.addLine(to:pos(P(Double(n),s.depth)))
                }
                for n in 1...Int(s.depth) {
                    lines.move(to:pos(P(0,Double(n))));lines.addLine(to:pos(P(s.width,Double(n))))
                }
                g.stroke(lines,with:.color(hairline),lineWidth:0.8)
                if s.customPlan {
                    for zone in s.zones {
                        g.draw(Text(zone.name).font(.headline).foregroundColor(soft.opacity(0.72)),at:pos(zone.center))
                    }
                }
                for original in s.items.filter({!$0.kind.rig && !$0.kind.person}).sorted(by:{s.elevation($0)+$0.h<s.elevation($1)+$1.h}) {
                    if original.kind == .door {
                        var opening=Path()
                        opening.move(to:pos(original.segment.a));opening.addLine(to:pos(original.segment.b))
                        ctx.stroke(opening,with:.color(ink),lineWidth:6)
                    }
                    let o=original.kind == .door ? original.leaf:original
                    o.drawPlan(in:ctx,at:pos(o.p),unit:unit,chosen:selection==o.id,hasChildren:s.items.contains{$0.parent==o.id})
                }
                func beam(_ o:Item,_ angle:Double,_ half:Double,_ color:Color){
                    var p=Path()
                    p.move(to:pos(o.p+P(0,180).rotate(angle-half)))
                    p.addLine(to:pos(o.p));p.addLine(to:pos(o.p+P(0,180).rotate(angle+half)))
                    g.fill(p,with:.color(color.opacity(0.105)))
                    g.stroke(p,with:.color(color.opacity(0.7)),lineWidth:1.2)
                }
                for camera in s.cameras where camera.id != s.cam.id {
                    let heading=s.heading(camera)
                    var line=Path()
                    line.move(to:pos(camera.p))
                    line.addLine(to:pos(camera.p+P(0,1.75).rotate(heading)))
                    g.stroke(line,with:.color(aqua.opacity(0.6)),style:StrokeStyle(lineWidth:2,dash:[4,3]))
                }
                beam(s.cam,s.aim,s.fov/2,aqua)
                if selection==s.cam.id,let plane=s.focusPlane {
                    // Project the center row of the image onto the plan.
                    func section(_ depth:Double)->[CGPoint] {
                        let half=depth*tan(s.fov*0.5)
                        return [-half,half].map{pos(s.cam.p+P($0,depth*cos(s.pitch)).rotate(s.aim))}
                    }
                    var band=Path(),mark=Path()
                    let limit=hypot(s.width,s.depth)/max(0.01,cos(s.pitch))
                    if plane.near<limit {
                        band.addLines(section(plane.near)+section(min(limit,plane.far ?? limit)).reversed())
                        band.closeSubpath()
                        g.fill(band,with:.color(mint.opacity(0.19)))
                        mark.addLines(section(plane.distance))
                        g.stroke(mark,with:.color(mint),style:StrokeStyle(lineWidth:2,dash:[6,3]))
                    }
                }
                let lights=s.keys
                for light in lights where light.fixture.power>0 {
                    beam(light,s.heading(light),0.65,light.fixture.rgb.map{Color(hex:$0.hex)} ?? amber)
                }
                if s.environment.sun.enabled && s.environment.sun.amount>0 {
                    let sun=s.environment.sun.position.toward
                    for o in s.items where o.daylightLevel>0 && s.sunFacing(o) && o.treatment != .sheer {
                        let open=o.treatment == .open ? 1:o.openingPercent/100
                        if open<=0 {continue}
                        let delta=P(-sun.x,-sun.z)*min(80,(s.windowY(o)+o.h/2)/max(0.001,sun.y))
                        let across=P(1,0).rotate(o.yaw*rad)*(o.w*0.47*(o.treatment == .drapes ? open:1))
                        var path=Path()
                        path.move(to:pos(o.p-across))
                        path.addLine(to:pos(o.p+across))
                        path.addLine(to:pos(o.p+across+delta))
                        path.addLine(to:pos(o.p-across+delta))
                        path.closeSubpath()
                        g.fill(path,with:.color(butter.opacity(0.06+0.12*open)))
                        g.stroke(path,with:.color(butter.opacity(0.6)),style:StrokeStyle(lineWidth:1,dash:[5,4]))
                    }
                }
                for id in s.actorIDs {
                    let rig=s.tracking(id)
                    if rig.pose == .standing {continue}
                    let o=rig.subjectFootprint
                    var f=g
                    let c=pos(o.p)
                    f.translateBy(x:c.x,y:c.y);f.rotate(by:.degrees(-o.yaw))
                    let outline=Path(roundedRect:CGRect(x:-o.w*unit/2,y:-o.d*unit/2,width:o.w*unit,height:o.d*unit),cornerRadius:7)
                    f.fill(outline,with:.color(studioText.opacity(0.16)))
                    f.stroke(outline,with:.color(studioText.opacity(0.7)),lineWidth:1)
                    let head=pos(rig.headPoint)
                    g.fill(Path(ellipseIn:CGRect(x:head.x-5,y:head.y-5,width:10,height:10)),with:.color(studioText))
                }
                for p in points {
                    let c=pos(p)
                    g.fill(Path(ellipseIn:CGRect(x:c.x-4,y:c.y-4,width:8,height:8)),with:.color(mint))
                }
                for o in s.items.filter({$0.kind.person})+lights+s.cameras {
                    let c=pos(o.p),color=o.kind == .camera && o.id != s.cam.id ? soft:(o.keyLight?.rgb.map{Color(hex:$0.hex)} ?? o.kind.color)
                    func circle(_ r:Double)->Path {Path(ellipseIn:CGRect(x:c.x-r,y:c.y-r,width:r*2,height:r*2))}
                    if !o.kind.person {
                        ctx.stroke(circle(o.w*unit/2),with:.color(color.opacity(0.77)),style:StrokeStyle(lineWidth:1.1,dash:[4,3]))
                    } else {
                        let rig=s.tracking(o.id)
                        if !rig.pose.horizontal {
                            var facing=ctx
                            facing.translateBy(x:c.x,y:c.y)
                            facing.rotate(by:.radians(-rig.actorAngle))
                            var arrow=Path()
                            arrow.addLines([CGPoint(x:-6,y:11),CGPoint(x:0,y:20),CGPoint(x:6,y:11)])
                            arrow.closeSubpath()
                            facing.fill(arrow,with:.color(color))
                        }
                    }
                    if selection==o.id {ctx.stroke(circle(17),with:.color(color),lineWidth:1.5)}
                    ctx.fill(circle(13),with:.color(color))
                    let symbol=o.keyLight?.rgb == nil ? markerText:Color.black
                    if o.kind == .camera && s.cameras.count>1 {
                        ctx.draw(Text(o.cameraLetter).font(.system(size:12,weight:.bold)).foregroundColor(symbol),at:c)
                    } else if o.kind == .key,lights.count>1,let index=lights.firstIndex(where:{$0.id==o.id}) {
                        ctx.draw(Text("K"+String(index+1)).font(.system(size:10,weight:.bold)).foregroundColor(symbol),at:c)
                    } else {
                        ctx.draw(Text(Image(systemName:o.kind.symbol)).font(.system(size:12)).foregroundColor(symbol),at:c)
                    }
                }
            }
            .overlay {
                if let moves {
                    MoveOverlay(scene:s,transport:moves) { p,_ in
                        CGPoint(x:origin.x+unit*p.x,y:origin.y+unit*p.z)
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance:0).onChanged { event in
                let p=P((event.startLocation.x-origin.x)/unit,(event.startLocation.y-origin.y)/unit)
                if drag==nil {
                    if let best=points.min(by:{($0-p).length<($1-p).length}), (best-p).length*unit<10 {
                        s.items[0].p=best;s.recenterCamera();selection=s.cam.id;search=0
                    }
                    let hit=s.items.filter{$0.kind.rig || $0.kind.person}.min(by:{($0.p-p).length<($1.p-p).length})
                    let body=s.items.first{item in
                        guard item.kind.person else {return false}
                        let rig=s.tracking(item.id)
                        return rig.pose != .standing && rig.subjectFootprint.clearance(p)==0
                    }
                    let prop=s.items.filter{!$0.kind.rig && !$0.kind.person}.filter{item in
                        item.clearance(p)*unit<5 || (item.kind == .door && item.leaf.clearance(p)*unit<5)
                    }.max(by:{a,b in
                        if a.wallMounted != b.wallMounted {return b.wallMounted}
                        return s.elevation(a)+a.h<s.elevation(b)+b.h
                    })
                    guard let o=(hit != nil && (hit!.p-p).length*unit<17 ? hit:(body ?? prop)) else {selection=nil;return}
                    selection=o.id
                    drag=(o.id,o.p)
                }
                guard let (id,start)=drag,
                      hypot(event.translation.width,event.translation.height)>2 else {return}
                let delta=P(event.translation.width/unit,event.translation.height/unit)
                s.move(id,to:start+delta,snap:snap)
            }.onEnded{_ in drag=nil})
            .modifier(StageTools(scene:$s,selection:$selection,pending:$pending,brush:brush,
                                 map:StageMap(size:proxy.size,s:s,view:nil),snap:snap,ghost:$ghost,movingModel:drag != nil))
        }
        .background(canvasBackground)
        .clipShape(RoundedRectangle(cornerRadius:10))
    }
}
// Keep at most one render in flight per monitor. Cancel superseded lens
// passes in native code as soon as the next slider or camera event arrives.
private actor MonitorRenderer {
    func draw(_ scene:Setup,width:Int,samples:Int) async ->SensorFrame? {
        guard !Task.isCancelled else {return nil}
        let stop=StillStop()
        return await withTaskCancellationHandler {
            guard !Task.isCancelled else {return nil}
            let frame=scene.capture(width:width,samples:samples,stop:stop)
            return Task.isCancelled ? nil:frame
        } onCancel:{stop.cancel()}
    }
}

// Developing the retained frame runs independently while a sharper pass
// is in flight. A slider change never restarts the 220 ms refinement timer.
private actor MonitorDeveloper {
    struct Key:Equatable {
        let frame:UUID?
        let gain:SIMD3<Float>
        let cube:ColorCube?
        let histogram:Bool
    }
    func draw(_ frame:SensorFrame,gain:SIMD3<Float>,cube:ColorCube?,histogram:Bool)->(CGImage,CameraHistogram?)? {
        guard !Task.isCancelled else {return nil}
        let image=frame.develop(gain,cube:cube)
        guard !Task.isCancelled else {return nil}
        return (image,histogram ? CameraHistogram(image):nil)
    }
}

struct Preview:View {
    private struct Mark {
        let id=UUID()
        let point:CGPoint
        let message:String
        let valid:Bool
    }
    let setup:Setup
    @ObservedObject var transport:MoveTransport
    let reference:ShotReference?
    @Binding var showReference:Bool
    var enlarged=false
    var onHistogram:((CameraHistogram)->Void)?
    let onFocus:(Double)->Void
    @LocalState private var sensor:SensorFrame?
    @LocalState private var developer=MonitorDeveloper()
    @LocalState private var renderer=MonitorRenderer()
    @LocalState private var mark:Mark?

    @LocalState private var image:CGImage?
    @LocalState private var rendering=false
    private struct RenderKey:Equatable {
        let scene:Setup
        let playing:Bool
    }
    private var still:Setup {transport.playing ? setup:transport.sample(setup)}
    var body: some View {
        GeometryReader { geo in
            let rect=setup.framing.ratio.fit(geo.size)
            ZStack {
                Color.black
                ZStack {
                    if let image { Image(decorative:image,scale:1).resizable() }
                    if showReference,let reference {
                        ReferenceOverlay(reference:reference,ratio:setup.framing.ratio)
                    }
                    CompositionGuides(framing:setup.framing,thirds:setup.grids)
                }.frame(width:rect.width,height:rect.height).clipped()
            }
        }
        .overlay(alignment:.topLeading) {
            if transport.preview {
                let frame=transport.sample(setup)
                Text(String(format:"%@  %.2f s  ·  %.1f mm  ·  %@",transport.playing ? "▶":"Ⅱ",transport.time*setup.cameraMove.seconds,frame.focal,frame.focusLabel))
                    .font(.caption.monospacedDigit()).foregroundStyle(gold).padding(5)
                    .background(.black.opacity(0.65),in:RoundedRectangle(cornerRadius:5)).padding(7)
            }
        }
        .overlay(alignment:.bottomTrailing){
            if rendering || setup.framing.cinematic {
                let cinema=setup.framing.cinematic && !transport.playing
                HStack(spacing:4){
                    if cinema {Image(systemName:"sparkles")}
                    Text(cinema ? (rendering ? "REFINING":"CINEMATIC"):"LIVE")
                }.font(.caption2.monospaced()).foregroundStyle(cinema ? gold:.white)
                    .padding(5).background(.black.opacity(0.6),in:RoundedRectangle(cornerRadius:6))
                    .padding(7).allowsHitTesting(false)
            }
        }
        .overlay {
            GeometryReader { geo in
                Color.clear.contentShape(Rectangle()).onTapGesture { point in
                    guard !transport.playing,let uv=setup.framing.ratio.sensorPoint(point,in:geo.size) else {return}
                    let depth=still.focusDepth(u:uv.x,v:uv.y)
                    if let depth,LensSettings.distances.contains(depth) {
                        onFocus(depth)
                        mark=Mark(point:point,message:"MF  "+feet(depth),valid:true)
                    } else {
                        mark=Mark(point:point,message:depth==nil ? "No surface":"Out of range",valid:false)
                    }
                }
                if let mark {
                    Image(systemName:"viewfinder").font(.system(size:28,weight:.medium))
                        .foregroundStyle(mark.valid ? focusGreen:focusOrange).shadow(color:.black,radius:1)
                        .position(mark.point).allowsHitTesting(false)
                    Text(mark.message).font(.caption.monospacedDigit()).foregroundStyle(.white)
                        .padding(.horizontal,8).padding(.vertical,4).background(.black.opacity(0.8),in:Capsule())
                        .position(x:bound(mark.point.x,55,geo.size.width-55),
                                  y:mark.point.y+(mark.point.y>42 ? -30:30)).allowsHitTesting(false)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius:10))
        .help("Click the subject or any surface to set manual focus.")
        .task(id:mark?.id){
            guard mark != nil else {return}
            do {try await Task.sleep(for:.milliseconds(1000))} catch {return}
            mark=nil
        }
        .overlay(alignment:.topTrailing) {
            if reference != nil {
                Button{showReference.toggle()}label:{
                    Image(systemName:showReference ? "photo.fill":"photo")
                        .foregroundStyle(showReference ? gold:.white)
                        .padding(6).background(.black.opacity(0.7),in:RoundedRectangle(cornerRadius:6))
                }.buttonStyle(.plain).help("Show or hide the reference image").padding(7)
            }
        }
        .task(id:MonitorDeveloper.Key(frame:sensor?.id,gain:setup.cameraGain,cube:setup.framing.cube,histogram:onHistogram != nil)){
            guard let sensor else {return}
            guard let result=await developer.draw(sensor,gain:setup.cameraGain,cube:setup.framing.cube,histogram:onHistogram != nil),
                  !Task.isCancelled else {return}
            image=result.0
            if let levels=result.1 {onHistogram?(levels)}
        }
        .task(id:RenderKey(scene:still.captureScene,playing:transport.playing)){
            if transport.playing {
                rendering=false
                // Sample the current time after every completed frame. A slow
                // scene drops frames instead of building up a playback queue.
                while transport.playing && !Task.isCancelled {
                    let start=ProcessInfo.processInfo.systemUptime
                    let frame=transport.sample(setup)
                    guard let next=await renderer.draw(frame,width:enlarged ? 416:288,samples:1),!Task.isCancelled else{return}
                    sensor=next
                    let wait=1.0/24-(ProcessInfo.processInfo.systemUptime-start)
                    if wait>0 {try? await Task.sleep(for:.seconds(wait))}
                }
                return
            }
            rendering=true
            let snapshot=still.captureScene
            guard let quick=await renderer.draw(snapshot,width:352,samples:1),!Task.isCancelled else{return}
            sensor=quick
            do {try await Task.sleep(for:.milliseconds(220))} catch {return}
            let full=enlarged || snapshot.focusPlane==nil
            guard let fine=await renderer.draw(snapshot,width:full ? 800:560,samples:full ? 12:8),
                  !Task.isCancelled else{return}
            sensor=fine
            rendering=false
        }
    }
}
typealias LocalState<T> = SwiftUI.State<T>
