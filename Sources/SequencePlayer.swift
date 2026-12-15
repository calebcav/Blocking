import SwiftUI

// Read the clock after each render so a heavy scene drops previews instead
// of extending the cut. Reuse still frames throughout each hold.
private actor SequenceRenderer {
    func draw(_ scene:Setup,playing:Bool)->CGImage? {
        guard !Task.isCancelled else {return nil}
        return scene.render(width:playing ? 512:800,samples:playing ? 1:3)
    }
}

struct SequencePlayer:View {
    let sequence:ShotSequence
    let close:()->Void
    @LocalState private var renderer=SequenceRenderer()
    @LocalState private var image:CGImage?
    @LocalState private var clock=0.0
    @LocalState private var playing=true
    @LocalState private var reference=false
    private var clip:ShotSequence.Clip? {sequence.at(clock)}
    private func seek(_ time:Double) {
        playing=false;clock=bound(time,0,sequence.duration)
    }
    private func play() {
        if clock>=sequence.duration {clock=0}
        playing.toggle()
    }
    private func playback() async {
        let start=ProcessInfo.processInfo.systemUptime-clock
        var previous:UUID?
        while !Task.isCancelled,playing {
            let now=ProcessInfo.processInfo.systemUptime
            let time=now-start
            if time>=sequence.duration {seek(sequence.duration);return}
            guard let current=sequence.at(time) else {return}
            if current.id != previous || current.shot.moving {
                guard let next=await renderer.draw(current.sample(at:time),playing:true),!Task.isCancelled else {return}
                image=next;previous=current.id
            }
            clock=time
            let wait=1.0/24-(ProcessInfo.processInfo.systemUptime-now)
            if wait>0 {try? await Task.sleep(for:.seconds(wait))}
        }
    }
    var body:some View {
        VStack(spacing:15) {
            HStack {
                Button(action:close){Label("Shoot plan",systemImage:"chevron.left")}.buttonStyle(StudioButton(bold:true))
                if let clip {
                    Text(clip.scene).foregroundStyle(soft)
                    Text(clip.indexLabel+"   "+clip.shot.displayTitle).font(.headline).lineLimit(1)
                }
                Spacer()
                Button{reference.toggle()}label:{Label("Reference",systemImage:"photo.on.rectangle")}
                    .buttonStyle(StudioButton(active:reference,bold:true))
                    .disabled(!sequence.clips.contains{$0.shot.reference != nil})
            }
            ZStack {
                Color.black
                if let image {Image(decorative:image,scale:1).resizable().scaledToFit()}
                if reference,let shot=clip?.shot,let ref=shot.reference {
                    ReferenceOverlay(reference:ref,ratio:shot.setup.framing.ratio)
                }
            }.aspectRatio(16.0/9,contentMode:.fit).frame(maxWidth:.infinity,maxHeight:.infinity)
            Slider(value:Binding(get:{clock},set:seek),in:0...max(0.5,sequence.duration))
                .accessibilityLabel("Shot sequence")
            HStack(spacing:10) {
                Text(String(format:"%.2f / %.1f s",clock,sequence.duration)).monospacedDigit().frame(width:150,alignment:.leading)
                Spacer()
                ToolIcon(icon:"backward.end.fill",title:"Previous shot"){
                    seek(sequence.clips.last{$0.start < (clip?.start ?? 0)}?.start ?? 0)
                }
                Button(action:play){Image(systemName:playing ? "pause.fill":"play.fill").frame(width:35)}
                    .buttonStyle(StudioButton(active:true)).keyboardShortcut(.space,modifiers:[])
                    .accessibilityLabel(playing ? "Pause":"Play")
                ToolIcon(icon:"forward.end.fill",title:"Next shot"){seek(clip?.end ?? 0)}
                Spacer()
                Text("\(clip?.number ?? 0) of \(sequence.clips.count)").frame(width:150,alignment:.trailing).foregroundStyle(soft)
            }
        }.padding(22).frame(maxWidth:.infinity,maxHeight:.infinity).background(ink)
            .task(id:playing ? -1.0:clock) {
                if playing {await playback()}
                else if let clip,let still=await renderer.draw(clip.sample(at:clock),playing:false),!Task.isCancelled {image=still}
            }
    }
}
