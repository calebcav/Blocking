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
    func play(_ move:CameraMove) {
        if playing {pause();return}
        guard move.keys.count>1 else {return}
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
    @ObservedObject var transport:MoveTransport
    private var move:CameraMove {scene.cameraMove}
    private var time:Double {transport.time}
    private var key:Int? {move.index(at:time)}
    private func mark(){
        let first=move.keys.isEmpty
        scene.markCamera(at:time)
        if first && time==0 {transport.scrub(1,preview:false)}
        else {transport.live()}
    }
    private var track:some View {
        GeometryReader { box in
            let w=max(1,box.size.width-20)
            let x=10+w*time
            ZStack(alignment:.topLeading) {
                RoundedRectangle(cornerRadius:8).fill(ink)
                Canvas { c,size in
                    for i in 0...40 {
                        let p=10+w*Double(i)/40
                        let h=i%10==0 ? 10.0:4.0
                        c.fill(Path(CGRect(x:p,y:4,width:1,height:h)),with:.color(soft.opacity(0.46)))
                    }
                    c.fill(Path(CGRect(x:10,y:24,width:w,height:2)),with:.color(raised))
                    c.fill(Path(CGRect(x:10,y:24,width:w*time,height:2)),with:.color(aqua))
                    for k in move.keys {
                        let p=10+k.time*w
                        var d=Path()
                        d.addLines([CGPoint(x:p,y:18),CGPoint(x:p+7,y:25),CGPoint(x:p,y:32),CGPoint(x:p-7,y:25)])
                        d.closeSubpath()
                        c.fill(d,with:.color(abs(k.time-time)<0.0001 ? butter:.white))
                    }
                    c.fill(Path(CGRect(x:x-1,y:0,width:2,height:size.height)),with:.color(butter))
                }
            }.contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance:0).onChanged{v in
                let t=bound((v.location.x-10)/w,0,1)
                let near=move.keys.min{abs($0.time-t)<abs($1.time-t)}
                let snapped=near.map{abs($0.time-t)*w<7 ? $0.time:t} ?? t
                transport.scrub(snapped,preview:move.keys.count>=2)
            })
            .accessibilityElement().accessibilityLabel("Camera playhead")
            .accessibilityValue(String(format:"%.2f seconds",time*move.seconds))
            .accessibilityAdjustableAction { direction in
                transport.scrub(time+(direction == .increment ? 0.01:-0.01),preview:move.keys.count>=2)
            }
        }.frame(height:38)
    }
    var body:some View {
        HStack(spacing:14) {
            VStack(spacing:8){
                HStack(spacing:4){
                    ToolIcon(icon:"backward.end.fill",title:"Go to start"){
                        transport.scrub(0,preview:move.keys.count>1)
                    }
                    Button{transport.play(move)}label:{
                        Image(systemName:transport.playing ? "pause.fill":"play.fill").frame(width:22)
                    }.buttonStyle(StudioButton(active:true)).disabled(move.keys.count<2)
                    .help("Play or pause the camera move")
                    ToolIcon(icon:"forward.end.fill",title:"Go to end"){
                        transport.scrub(1,preview:move.keys.count>1)
                    }
                }
                Text(String(format:"%.2f / %.0f s",time*move.seconds,move.seconds)).monospacedDigit()
            }
            VStack(alignment:.leading,spacing:6) {
                HStack {
                    Text("Cam "+scene.cam.cameraLetter+"   ·   "+String(move.keys.count)+" keys").fontWeight(.semibold)
                    Spacer()
                    Text(transport.preview ? "Preview":"Live tripod").foregroundStyle(transport.preview ? butter:mint)
                }.font(.caption)
                track
            }.frame(minWidth:195)
            VStack(spacing:5) {
                HStack(spacing:6){
                    Button{mark()}label:{Label(key==nil ? "Add keyframe":"Update key",systemImage:"diamond.fill").frame(width:112)}
                        .buttonStyle(StudioButton(active:!transport.preview,bold:true)).disabled(transport.preview)
                        .help("Record the live tripod, aim, zoom and focus at the playhead")
                    ToolIcon(icon:"trash",title:"Remove the key at the playhead"){
                        scene.cameraMove.remove(at:time);transport.live()
                    }.disabled(key==nil || transport.playing)
                }
                HStack(spacing:6){
                    Button("Edit frame"){
                        let frame=transport.sample(scene)
                        transport.live()
                        scene=frame
                    }.buttonStyle(StudioButton(bold:true)).disabled(!transport.preview)
                        .help("Move the tripod to this frame, then adjust it and add or update a key")
                    Button("Live"){transport.live()}.buttonStyle(StudioButton(bold:true))
                        .disabled(!transport.preview).help("Return to your live tripod without moving it")
                }
            }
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
            }.frame(width:214).disabled(transport.playing)
        }.frame(height:86)
    }
}

struct MoveOverlay:View {
    let scene:Setup
    @ObservedObject var transport:MoveTransport
    let project:(P,Double)->CGPoint
    var body:some View {
        Canvas { context,_ in
            let keys=scene.cameraMove.keys
            guard !keys.isEmpty else {return}
            var line=Path()
            line.addLines(keys.map{project($0.p,$0.height)})
            context.stroke(line,with:.color(butter),style:StrokeStyle(lineWidth:2,dash:[5,4]))
            for k in keys {
                if (scene.cam.p-k.p).length<0.01 && abs(scene.cam.h-k.height)<0.01 {continue}
                let p=project(k.p,k.height)
                context.fill(Path(ellipseIn:CGRect(x:p.x-5,y:p.y-5,width:10,height:10)),with:.color(butter))
            }
            if transport.preview {
                let pose=scene.frame(at:transport.time)
                let point=project(pose.cam.p,pose.cam.h)
                var arrow=Path()
                let tip=project(pose.cam.p+P(0,1.1).rotate(pose.aim),pose.cam.h)
                arrow.move(to:point);arrow.addLine(to:tip)
                context.stroke(arrow,with:.color(aqua),style:StrokeStyle(lineWidth:3,lineCap:.round))
                let dot=Path(ellipseIn:CGRect(x:point.x-7,y:point.y-7,width:14,height:14))
                context.fill(dot,with:.color(aqua))
                context.stroke(dot,with:.color(ink),lineWidth:2)
            }
        }.allowsHitTesting(false)
    }
}
