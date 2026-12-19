import SwiftUI

// The playhead belongs to the workspace, never to project history. Only
// the monitors, path marker and transport observe playback ticks.
@MainActor final class MoveTransport:ObservableObject {
    @Published private(set) var playing=false
    @Published private(set) var preview=false
    @Published private(set) var time=0.0
    private var timer:Task<Void,Never>?
    func pause(){
        timer?.cancel()
        timer=nil
        playing=false
    }
    func live(reset:Bool=false){
        pause()
        preview=false
        if reset {time=0}
    }
    func scrub(_ value:Double,preview:Bool=true){
        pause()
        time=bound(value,0,1)
        self.preview=preview
    }
    func play(_ scene:Setup) {
        if playing {pause();return}
        guard scene.hasMotion else {return}
        let move=scene.cameraMove
        if time>=0.9999 {time=0}
        let start=ProcessInfo.processInfo.systemUptime-time*move.seconds
        preview=true
        playing=true
        timer=Task { [weak self] in
            while !Task.isCancelled {
                guard let self else {break}
                self.time=min(1,(ProcessInfo.processInfo.systemUptime-start)/move.seconds)
                if self.time>=1 {self.playing=false;break}
                do {try await Task.sleep(for:.milliseconds(16))} catch {break}
            }
        }
    }
    func sample(_ scene:Setup)->Setup {preview ? scene.frame(at:time):scene}
}

struct MoveTimeline:View {
    @Binding var scene:Setup
    @Binding var selection:UUID?
    @ObservedObject var transport:MoveTransport
    private enum Lane:Int,CaseIterable {
        case camera,focus,actor
        var color:Color {switch self {case .camera:return butter;case .focus:return aqua;case .actor:return mint}}
    }
    @LocalState private var lane=Lane.camera
    @LocalState private var castID:UUID?
    @LocalState private var showCast=false
    @LocalState private var editingTime=false
    @LocalState private var seconds=""
    private var move:CameraMove {scene.cameraMove}
    private var time:Double {transport.time}
    private var person:Item {scene.items.first{$0.id==castID && $0.kind.person} ?? scene.actor}
    private var key:Int? {
        switch lane {
        case .camera:return move.index(at:time)
        case .focus:return move.focusMarks.markIndex(at:time)
        case .actor:return person.marks.markIndex(at:time)
        }
    }
    private func times(_ row:Lane)->[Double] {
        switch row {
        case .camera:return move.keys.map(\.time)
        case .focus:return move.focusMarks.map(\.time)
        case .actor:return person.marks.map(\.time)
        }
    }
    private func choose(_ row:Lane) {
        lane=row
        selection=row == .actor ? person.id:scene.cam.id
    }
    private var addLabel:String {
        switch lane {
        case .camera:return key==nil ? "Add keyframe":"Update key"
        case .focus:return key==nil ? "Add focus":"Update focus"
        case .actor:return key==nil ? "Add mark":"Update mark"
        }
    }
    private var hint:String {
        switch lane {
        case .camera:return "Record the live tripod, aim, zoom and focus"
        case .focus:return "Record manual distance or subject tracking. Two marks override focus in camera keys."
        case .actor:return "Record "+person.title+"’s position and facing"
        }
    }
    private func mark(){
        let first=times(lane).isEmpty
        switch lane {
        case .camera:scene.markCamera(at:time)
        case .focus:scene.markFocus(at:time)
        case .actor:scene.markActor(person.id,at:time)
        }
        if first && time==0 {transport.scrub(1,preview:false)}
        else {transport.live()}
    }
    private func remove(){
        guard let key else {return}
        switch lane {
        case .camera:scene.cameraMove.remove(at:time)
        case .focus:scene.cameraMove.focusMarks.remove(at:key)
        case .actor:
            if let i=scene.items.firstIndex(where:{$0.id==person.id}) {scene.items[i].marks.remove(at:key)}
        }
        transport.live()
    }
    private func seek(_ t:Double) {transport.scrub(t,preview:scene.hasMotion)}
    private func label(_ row:Lane,_ title:String,_ icon:String)->some View {
        HStack(spacing:5){
            Image(systemName:icon).frame(width:15)
            Text(title).lineLimit(1)
            if row == .actor && scene.actorIDs.count>1 {Image(systemName:"chevron.down").font(.system(size:8))}
            Spacer(minLength:0)
            Text(String(times(row).count)).monospacedDigit()
        }.font(.caption.weight(.semibold)).padding(.horizontal,6).frame(height:24)
            .foregroundStyle(lane==row ? ink:row.color)
            .background(lane==row ? row.color:ink,in:RoundedRectangle(cornerRadius:6))
            .contentShape(Rectangle())
    }
    private var labels:some View {
        VStack(spacing:3) {
            Button{choose(.camera)}label:{label(.camera,"Cam "+scene.cam.cameraLetter,"video.fill")}
            Button{choose(.focus)}label:{label(.focus,"Focus","scope")}
                .help("Set two focus marks to pull focus independently of the camera")
            Button{
                if scene.actorIDs.count>1 {showCast=true} else {choose(.actor)}
            }label:{label(.actor,person.title,"person.fill")}
                .help("Choose the person whose marks you want to edit")
                .popover(isPresented:$showCast,arrowEdge:.top){
                    ScrollView {
                        VStack(spacing:3){
                            ForEach(scene.items.filter{$0.kind.person}){item in
                                Button{
                                    castID=item.id;lane = .actor;selection=item.id;showCast=false
                                }label:{
                                    HStack {
                                        Text(item.title).lineLimit(1)
                                        Spacer()
                                        Text(feet(item.p.x)+", "+feet(item.p.z)).monospacedDigit()
                                    }
                                }.buttonStyle(StudioButton(active:item.id==person.id))
                            }
                        }
                    }.frame(width:245,height:min(245,Double(scene.actorIDs.count)*35)).padding(8)
                }
        }.buttonStyle(.plain).frame(width:118)
    }
    private var track:some View {
        GeometryReader { box in
            let w=max(1,box.size.width-20)
            let x=10+w*time
            let tracks=Lane.allCases.map{times($0)}
            Canvas { c,size in
                for row in Lane.allCases {
                    let y=12+Double(row.rawValue)*27
                    let rect=CGRect(x:0,y:y-12,width:size.width,height:24)
                    c.fill(Path(roundedRect:rect,cornerRadius:6),with:.color(ink))
                    if lane==row {
                        c.fill(Path(roundedRect:rect,cornerRadius:6),with:.color(row.color.opacity(0.09)))
                    }
                    c.fill(Path(CGRect(x:10,y:y,width:w,height:1)),with:.color(soft.opacity(0.3)))
                    for i in 0...20 {
                        let h=i%5==0 ? 10.0:4.0
                        c.fill(Path(CGRect(x:10+w*Double(i)/20,y:y-h/2,width:1,height:h)),with:.color(soft.opacity(0.4)))
                    }
                    for t in tracks[row.rawValue] {
                        let p=10+t*w
                        var d=Path()
                        d.addLines([CGPoint(x:p,y:y-6),CGPoint(x:p+6,y:y),CGPoint(x:p,y:y+6),CGPoint(x:p-6,y:y)])
                        d.closeSubpath()
                        c.fill(d,with:.color(row.color))
                        if abs(t-time)<0.0001 && lane==row {c.stroke(d,with:.color(studioText),lineWidth:1.5)}
                    }
                }
                c.fill(Path(CGRect(x:x-0.75,y:0,width:1.5,height:size.height)),with:.color(studioText))
            }.contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance:0).onChanged{v in
                let row=Lane(rawValue:Int(bound(v.startLocation.y/27,0,2))) ?? .camera
                if lane != row {choose(row)}
                let t=bound((v.location.x-10)/w,0,1)
                let near=tracks[row.rawValue].min{abs($0-t)<abs($1-t)}
                seek(near.map{abs($0-t)*w<7 ? $0:t} ?? t)
            })
            .accessibilityElement().accessibilityLabel("Move playhead")
            .accessibilityValue(String(format:"%.2f seconds",time*move.seconds))
            .accessibilityAdjustableAction {direction in seek(time+(direction == .increment ? 0.01:-0.01))}
        }.frame(minWidth:160).frame(height:78)
    }
    private var playback:some View {
        VStack(spacing:5){
            HStack(spacing:4){
                ToolIcon(icon:"backward.end.fill",title:"Go to start"){seek(0)}
                Button{transport.play(scene)}label:{
                    Image(systemName:transport.playing ? "pause.fill":"play.fill").frame(width:22)
                }.buttonStyle(StudioButton(active:true)).disabled(!scene.hasMotion)
                    .help("Play or pause all tracks").accessibilityLabel(transport.playing ? "Pause":"Play")
                ToolIcon(icon:"forward.end.fill",title:"Go to end"){seek(1)}
            }
            Button(String(format:"%.2f / %.0f s",time*move.seconds,move.seconds)){
                transport.pause();seconds=String(format:"%.2f",time*move.seconds);editingTime=true
            }.buttonStyle(.plain).monospacedDigit().help("Go to an exact time")
                .popover(isPresented:$editingTime) {
                    let value=Double(seconds.replacingOccurrences(of:",",with:"."))
                    HStack{
                        TextField("Seconds",text:$seconds).frame(width:68)
                        Text("s")
                        Button("Go"){
                            if let value {seek(value/move.seconds);editingTime=false}
                        }.keyboardShortcut(.defaultAction).disabled(value.map{!(0...move.seconds).contains($0)} ?? true)
                    }.padding(12)
                }
            Text(transport.preview ? "Preview":"Live").font(.caption).foregroundStyle(transport.preview ? butter:mint)
        }
    }
    private var editing:some View {
        VStack(spacing:6) {
            HStack(spacing:6){
                Button{mark()}label:{Label(addLabel,systemImage:"diamond.fill").frame(width:112)}
                    .buttonStyle(StudioButton(active:!transport.preview,bold:true))
                    .disabled(transport.preview || (lane == .focus && scene.optics.mode == .sharp))
                    .help(hint)
                ToolIcon(icon:"trash",title:"Remove the selected mark"){
                    remove()
                }.disabled(key==nil || transport.playing)
            }
            HStack(spacing:6){
                Button("Edit frame"){
                    let frame=transport.sample(scene)
                    transport.live()
                    scene=frame
                }.buttonStyle(StudioButton(bold:true)).disabled(!transport.preview)
                    .help("Apply this camera, focus and cast to the editor, then record the selected track")
                Button("Live"){transport.live()}.buttonStyle(StudioButton(bold:true))
                    .disabled(!transport.preview).help("Return to the live set without changing it")
            }
        }
    }
    var body:some View {
        HStack(spacing:12) {
            playback
            HStack(spacing:6){labels;track}
            editing
            Divider().frame(height:66)
            VStack(spacing:8){
                HStack(spacing:3){
                    ForEach(MoveStyle.allCases,id:\.self){style in
                        Button(style.rawValue){scene.cameraMove.style=style}
                            .buttonStyle(StudioButton(active:move.style==style))
                    }
                }
                HStack{
                    Text("Duration").font(.caption).foregroundStyle(soft)
                    Slider(value:$scene.cameraMove.seconds,in:1...30,step:1)
                        .accessibilityLabel("Duration in seconds")
                    Text(String(Int(move.seconds))+"s").monospacedDigit().frame(width:27)
                }
            }.frame(width:200).disabled(transport.playing)
        }.frame(height:86)
        .onChange(of:selection,initial:true){
            if let item=scene.items.first(where:{$0.id==selection && $0.kind.person}) {
                castID=item.id;lane = .actor
            } else if selection==scene.cam.id && lane == .actor {lane = .camera}
        }
    }
}

struct MovePresets:View {
    @Binding var scene:Setup
    let shots:[Shot]
    @ObservedObject var transport:MoveTransport
    @LocalState private var replacement:CameraMove?
    @LocalState private var blocked=false
    private func apply(_ move:CameraMove) {
        scene.cameraMove=move
        transport.scrub(0)
    }
    private func offer(_ move:CameraMove?) {
        guard let move else {blocked=true;return}
        if !scene.cameraMove.keys.isEmpty || !scene.cameraMove.focusMarks.isEmpty {replacement=move}
        else {apply(move)}
    }
    var body:some View {
        Menu {
            ForEach(MovePreset.allCases,id:\.self){preset in
                Button(preset.rawValue){offer(scene.preset(preset))}
            }
            let saved=shots.filter{$0.setup.cameraMove.keys.count>1}
            if !saved.isEmpty {
                Divider()
                Menu("From saved shot") {
                    ForEach(saved){shot in
                        Button(shot.displayTitle){offer(scene.anchoredMove(shot.setup.cameraMove))}
                    }
                }
            }
        }label:{Label("Presets",systemImage:"wand.and.stars")}
            .menuStyle(.borderlessButton).fixedSize().disabled(transport.playing)
            .help("Start at the live tripod. Save a shot with camera keys to reuse its move here.")
            .confirmationDialog("Replace this camera’s move?",isPresented:Binding(get:{replacement != nil},set:{if !$0 {replacement=nil}}),titleVisibility:.visible,presenting:replacement){next in
                Button("Replace move"){apply(next)}
                Button("Cancel",role:.cancel){}
            }message:{_ in Text("Built-in moves keep independent focus marks. A saved move brings its own focus and timing. Cast paths stay in place.")}
            .alert("This move won’t fit",isPresented:$blocked){
                Button("OK"){}
            }message:{Text("Try a different tripod position, height or lens. The live move is unchanged.")}
    }
}

struct MoveOverlay:View {
    let scene:Setup
    @ObservedObject var transport:MoveTransport
    let project:(P,Double)->CGPoint
    var body:some View {
        Canvas { context,_ in
            func route(_ points:[CGPoint],_ color:Color) {
                var line=Path()
                line.addLines(points)
                context.stroke(line,with:.color(color),style:StrokeStyle(lineWidth:2,dash:[5,4]))
                for p in points {
                    let circle=Path(ellipseIn:CGRect(x:p.x-4,y:p.y-4,width:8,height:8))
                    context.fill(circle,with:.color(color))
                    context.stroke(circle,with:.color(ink),lineWidth:1)
                }
            }
            func marker(_ p:P,_ height:Double,_ angle:Double,_ color:Color) {
                let point=project(p,height),tip=project(p+P(0,1.1).rotate(angle),height)
                var arrow=Path()
                arrow.move(to:point);arrow.addLine(to:tip)
                context.stroke(arrow,with:.color(color),style:StrokeStyle(lineWidth:3,lineCap:.round))
                let dot=Path(ellipseIn:CGRect(x:point.x-7,y:point.y-7,width:14,height:14))
                context.fill(dot,with:.color(color))
                context.stroke(dot,with:.color(ink),lineWidth:2)
            }
            if !scene.cameraMove.keys.isEmpty {
                route(scene.cameraMove.keys.map{project($0.p,$0.height)},butter)
            }
            for item in scene.items where !item.marks.isEmpty {
                route(item.marks.map{project($0.p,0)},mint)
            }
            if transport.preview {
                let pose=transport.sample(scene)
                marker(pose.cam.p,pose.cam.h,pose.aim,aqua)
                for item in pose.items where item.marks.count>1 {
                    marker(item.p,0,pose.tracking(item.id).actorAngle,mint)
                }
            }
        }.allowsHitTesting(false)
    }
}
