import SwiftUI
import AppKit

// Updating a bitmap should not rebuild the stage controls or recalculate
// camera positions. Keep that state in the image view alone.
private struct LiveRoom:View {
    let frame:RoomFrame
    let failed:(String)->Void
    let measured:(RoomTiming)->Void
    @LocalState private var motion=RoomMotion()
    @LocalState private var image:CGImage?
    @LocalState private var sharp=false
    var body:some View {
        ZStack {
            if let image {
                Image(decorative:image,scale:1).resizable()
                    .shadow(color:.black.opacity(sharp ? 0.35:0),radius:sharp ? 19:0,y:15)
            } else {ProgressView().controlSize(.small)}
        }
        .onChange(of:frame,initial:true){_,frame in
            motion.submit(frame,present:{next,fine in image=next;sharp=fine},failed:failed,measured:measured)
        }
        .onDisappear{motion.stop()}
    }
}

private struct RoomBackdrop:View {
    private static let center=Color(light:0xF9FAFD,dark:Color(hex:0x51566A))
    private static let edge=Color(light:0xD9DFEC,dark:Color(hex:0x2B2E3D))
    var body:some View {
        Canvas {ctx,size in
            var dots=Path()
            for y in stride(from:12.0,to:size.height,by:22) {
                for x in stride(from:12.0,to:size.width,by:22) {
                    dots.addEllipse(in:CGRect(x:x,y:y,width:1.6,height:1.6))
                }
            }
            ctx.fill(dots,with:.color(studioText.opacity(0.13)))
        }
        .background(RadialGradient(colors:[Self.center,Self.edge],center:.center,startRadius:8,endRadius:480))
    }
}

struct Dollhouse:View {
    let mode:MotionMode
    let adaptive:Bool
    let failed:(String)->Void
    let measured:(RoomTiming)->Void
    @Binding var scene:Setup
    @Binding var selection:UUID?
    @Binding var orbit:Orbit
    @Binding var search:Double
    @Binding var pending:Kind?
    let brush:BuildBrush
    let snap:Bool
    let moves:MoveTransport?

    private enum Drag {
        case orbit(Orbit)
        case pan(CGSize)
        case move(Item,Double,RoomView)
        case candidate
    }
    @LocalState private var ghost:PlacementPreview?
    @LocalState private var drag:Drag?
    private var movingModel:Bool {
        if case .move=drag {return true}
        return false
    }
    private var roomScene:Setup {
        var copy=scene
        copy.lens=nil
        copy.exposure=nil
        for i in copy.items.indices {
            copy.items[i].actorPath=nil
            guard copy.items[i].kind == .camera else {continue}
            copy.items[i].motion=nil;copy.items[i].framing=nil
        }
        return copy
    }
    private var displayed:Setup {
        var copy=roomScene
        if let item=ghost?.placed {copy.items.append(item)}
        return copy
    }
    @LocalState private var yawStart:Double?
    @LocalState private var zoomStart:Double?
    private struct AngleSearch:Equatable {
        let scene:Setup
        let span:Double
    }
    @LocalState private var positions=[P]()

    private func dragGesture(_ view:RoomView,_ points:[P])->some Gesture {
        DragGesture(minimumDistance:0).onChanged {event in
            let start=event.startLocation
            let delta=event.translation
            if drag==nil {
                let flags=NSEvent.modifierFlags
                if flags.contains(.shift) {drag = .pan(orbit.pan)}
                else if flags.contains(.option) {drag = .orbit(orbit)}
                else if let p=nearest(start,view,points) {
                    scene.items[0].p=p;scene.recenterCamera()
                    selection=scene.cam.id;search=0;drag = .candidate
                } else if let id=scene.pick(start,in:view),let obj=scene.items.first(where:{$0.id==id}){
                    selection=id;drag = .move(obj,scene.elevation(obj),view)
                } else {drag = .orbit(orbit)}
            }
            guard hypot(delta.width,delta.height)>2 else {return}
            switch drag {
            case let .move(obj,height,initial):
                guard let i=scene.items.firstIndex(where:{$0.id==obj.id}) else {return}
                let target=obj.p+initial.floorDelta(delta)
                if obj.wallMounted {
                    let map=StageMap(size:initial.size,s:scene,view:initial)
                    let center=initial.project(obj.p,height+obj.h/2)
                    let point=CGPoint(x:center.x+delta.width,y:center.y+delta.height)
                    if let placed=map.wallPanel(obj,at:point,snap:snap) {scene.items[i]=placed}
                } else if obj.hangs && (snap || obj.kind == .door) {
                    let map=StageMap(size:initial.size,s:scene,view:initial)
                    if let placed=map.placed(obj.kind,event.location,snap){
                        var adjusted=obj
                        adjusted.p=placed.p
                        scene.items[i]=scene.mounted(adjusted)
                    }
                } else if obj.kind.small {
                    let ground=target-initial.orbit.direction*(height*initial.orbit.cosine/initial.orbit.sine)
                    let point=scene.dragPoint(obj,ground:ground,in:initial)
                    scene.move(obj.id,to:point,snap:snap)
                } else {
                    scene.move(obj.id,to:target,snap:snap)
                }
            case let .orbit(initial):
                var moved=initial
                moved.yaw=initial.yaw-delta.width*0.45
                moved.elevation=bound(initial.elevation+delta.height*0.32,12,84)
                orbit=moved
            case let .pan(initial):
                orbit.pan=CGSize(width:initial.width+delta.width,height:initial.height+delta.height)
            default:break
            }
        }.onEnded {event in
            if case .orbit=drag,hypot(event.translation.width,event.translation.height)<2 {selection=nil}
            drag=nil
        }
    }

    private func nearest(_ location:CGPoint,_ view:RoomView,_ points:[P])->P? {
        func d(_ p:P)->Double {
            let c=view.project(p)
            return hypot(location.x-c.x,location.y-c.y)
        }
        guard let p=points.min(by:{d($0)<d($1)}),d(p)<9 else {return nil}
        return p
    }

    private var controls:some View {
        HStack(spacing:12){
            Button{orbit.walls.toggle()}label:{Image(systemName:orbit.walls ? "square.3.layers.3d":"square.3.layers.3d.slash")}
                .help(orbit.walls ? "Hide perimeter walls":"Show perimeter walls")
            Divider().frame(height:14)
            Button{orbit.yaw-=45}label:{Image(systemName:"rotate.left")}.help("Orbit left")
            Button{orbit.yaw+=45}label:{Image(systemName:"rotate.right")}.help("Orbit right")
            Divider().frame(height:14)
            Button{orbit.zoom=max(0.5,orbit.zoom/1.2)}label:{Image(systemName:"minus.magnifyingglass")}.help("Zoom out")
            Button{orbit.zoom=min(4,orbit.zoom*1.2)}label:{Image(systemName:"plus.magnifyingglass")}.help("Zoom in")
            Button{orbit=Orbit(lit:orbit.lit)}label:{Image(systemName:"viewfinder")}.help("Reset 3D view")
        }.buttonStyle(.plain).foregroundStyle(studioText.opacity(0.9))
            .padding(.horizontal,12).padding(.vertical,8)
            .background(ink.opacity(0.83),in:Capsule())
    }

    var body:some View {
        GeometryReader { proxy in
            let size=CGSize(width:proxy.size.width,height:max(1,proxy.size.height-42))
            let view=RoomView(scene,orbit,size)
            let frame=RoomFrame(mode:mode,adaptive:adaptive,scene:displayed,view:view,selection:ghost?.placed?.id ?? (pending==nil ? selection:nil))
            let points=search>0 ? positions:[]
            ZStack {
                LiveRoom(frame:frame,failed:failed,measured:measured)
                if let moves {MoveOverlay(scene:scene,transport:moves){p,h in view.project(p,h)}}
                if scene.cameras.count>1 {
                    Canvas { ctx,_ in
                        for camera in scene.cameras {
                            let pos=view.project(camera.p,camera.h)
                            let point=CGPoint(x:pos.x,y:pos.y-24)
                            ctx.fill(Path(ellipseIn:CGRect(x:point.x-10,y:point.y-10,width:20,height:20)),with:.color(scene.cam.id==camera.id ? aqua:soft))
                            ctx.draw(Text(camera.cameraLetter).font(.caption.bold()).foregroundColor(ink),at:point)
                        }
                    }.allowsHitTesting(false)
                }
                Canvas{ctx,_ in
                    for p in points {
                        let c=view.project(p)
                        let circle=Path(ellipseIn:CGRect(x:c.x-4,y:c.y-4,width:8,height:8))
                        ctx.fill(circle,with:.color(mint))
                        ctx.stroke(circle,with:.color(.black.opacity(0.58)),lineWidth:1)
                    }
                }
            }
            .frame(width:size.width,height:size.height)
            .contentShape(Rectangle())
            .gesture(dragGesture(view,points))
            .simultaneousGesture(RotateGesture().onChanged {v in
                if yawStart==nil {yawStart=orbit.yaw}
                orbit.yaw=(yawStart ?? 0)-v.rotation.degrees
            }.onEnded{_ in yawStart=nil})
            .simultaneousGesture(MagnifyGesture().onChanged {v in
                if zoomStart==nil {zoomStart=orbit.zoom}
                orbit.zoom=bound((zoomStart ?? 1)*v.magnification,0.5,4)
            }.onEnded{_ in zoomStart=nil})
            .modifier(StageTools(scene:$scene,selection:$selection,pending:$pending,brush:brush,
                                 map:StageMap(size:size,s:scene,view:view),snap:snap,ghost:$ghost,movingModel:movingModel))
        }
        // Orbiting only reprojects the dots. A placement search is needed
        // when the filming setup or the requested frame width changes.
        .onChange(of:search>0 ? AngleSearch(scene:roomScene,span:search):nil,initial:true){_,query in
            positions=query.map{$0.scene.candidates(span:$0.span)} ?? []
        }
        .background {RoomBackdrop()}
        .overlay(alignment:.bottom){if pending==nil {controls.padding(.bottom,7)}}
        .clipShape(RoundedRectangle(cornerRadius:18))
    }
}

// Watch only this stage's window. Leave text editing, sheets and sidebar scrolling to AppKit.
struct StageInput:NSViewRepresentable {
    var onEvent:(NSEvent)->Bool
    class MonitorView:NSView {
        var callback:((NSEvent)->Bool)?
        var token:Any?
        override func hitTest(_ point:NSPoint)->NSView? {nil}
        override func viewDidMoveToWindow(){
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else {return}
            token=NSEvent.addLocalMonitorForEvents(matching:[.scrollWheel,.keyDown]){[weak self] event in
                guard let self,let window=self.window,window.isKeyWindow,event.window===window,
                      window.attachedSheet==nil,NSApp.modalWindow==nil else {return event}
                if event.type == .scrollWheel {
                    guard self.bounds.contains(self.convert(event.locationInWindow,from:nil)) else {return event}
                } else if window.firstResponder is NSTextView {return event}
                return self.callback?(event)==true ? nil:event
            }
        }
        func stop(){
            if let token {NSEvent.removeMonitor(token)}
            token=nil
        }
    }
    func makeNSView(context:Context)->MonitorView {MonitorView()}
    func updateNSView(_ view:MonitorView,context:Context){view.callback=onEvent}
    static func dismantleNSView(_ view:MonitorView,coordinator:()){view.stop()}
}
