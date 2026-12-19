import SwiftUI
import UniformTypeIdentifiers

// Keep thumbnail work serial. Scrolling a long board should not start a
// full set of ray-tracing jobs for every card at once.
private actor BoardRenderer {
    static let shared=BoardRenderer()
    func draw(_ setup:Setup,_ edge:Int)->CGImage? {
        guard !Task.isCancelled else {return nil}
        return setup.render(width:edge,samples:3)
    }
}

struct BoardImage:View {
    let setup:Setup
    var reference:ShotReference?
    var edge=464
    @LocalState private var image:CGImage?
    var body:some View {
        ZStack {
            Color.black
            if let image {Image(decorative:image,scale:1).resizable().scaledToFit()}
            if let reference {
                ReferenceOverlay(reference:reference,ratio:setup.framing.ratio)
            }
        }.aspectRatio(16.0/9,contentMode:.fit)
        .task(id:setup) {
            let result=await BoardRenderer.shared.draw(setup,edge)
            if !Task.isCancelled {image=result}
        }
    }
}

struct ReferenceOverlay:View {
    let reference:ShotReference
    let ratio:FrameRatio
    @LocalState private var image:CGImage?
    var body:some View {
        GeometryReader {geo in
            let rect=ratio.fit(geo.size)
            if let image {
                Image(decorative:image,scale:1).resizable().scaledToFit()
                    .frame(width:rect.width,height:rect.height)
                    .position(x:rect.midX,y:rect.midY).opacity(reference.opacity)
            }
        }.allowsHitTesting(false)
        .task(id:reference.jpeg){image=reference.image}
    }
}

struct PlanTile:View {
    let clip:ShotSequence.Clip
    let setup:Setup
    let list:Bool,active:Bool,short:Bool
    private var shot:Shot {clip.shot}
    private var preview:some View {
        BoardImage(setup:setup).clipShape(RoundedRectangle(cornerRadius:9))
            .overlay(alignment:.topLeading) {
                Text(clip.indexLabel).font(.caption.bold().monospacedDigit()).foregroundStyle(.white)
                    .padding(.horizontal,7).padding(.vertical,4)
                    .background(.black.opacity(0.72),in:RoundedRectangle(cornerRadius:6)).padding(7)
            }
            .overlay(alignment:.bottomTrailing) {
                HStack(spacing:4) {
                    if shot.moving {Image(systemName:"play.fill")}
                    Text(String(format:"%.1f s",shot.seconds))
                }.font(.caption2.monospacedDigit()).foregroundStyle(.white)
                    .padding(5).background(.black.opacity(0.7),in:RoundedRectangle(cornerRadius:6)).padding(6)
            }
    }
    private var info:some View {
        VStack(alignment:.leading,spacing:5) {
            HStack(spacing:7) {
                Text(shot.displayTitle).font(.headline).lineLimit(1).foregroundStyle(active ? butter:studioText)
                Spacer(minLength:0)
                if shot.reference != nil {Image(systemName:"photo").foregroundStyle(soft)}
                if short {Image(systemName:"bag.badge.plus").foregroundStyle(amber).help("Equipment needed")}
                if shot.filmed==true {Image(systemName:"checkmark.circle.fill").foregroundStyle(mint)}
            }
            Text(clip.scene).font(.caption.weight(.semibold)).foregroundStyle(aqua).lineLimit(1)
            Text(shot.cameraLine).font(.caption.monospacedDigit()).lineLimit(1).foregroundStyle(soft)
            if list,let notes=shot.notes,!notes.isEmpty {
                Text(notes).font(.callout).lineLimit(2).foregroundStyle(soft)
            }
        }.padding(.horizontal,3).padding(.bottom,list ? 0:4)
    }
    var body:some View {
        Group {
            if list {HStack(spacing:11){preview.frame(width:144);info}}
            else {VStack(spacing:10){preview;info}}
        }.padding(9).background(active ? raised:shelfColor,in:RoundedRectangle(cornerRadius:14))
            .overlay{RoundedRectangle(cornerRadius:14).stroke(active ? butter:hairline,lineWidth:active ? 2:1)}
    }
}

struct ShotDetails:View {
    @Binding var shot:Shot
    let kit:Inventory
    let scenes:[ShootScene]
    let number:String
    let first:Bool,last:Bool
    let shift:(Int)->Void
    let assign:(UUID?)->Void
    let open:()->Void
    @LocalState private var badImage=false
    private func importImage() {
        let panel=NSOpenPanel()
        panel.allowedContentTypes=[.image]
        panel.message="Choose a reference for this shot. A scaled copy will be embedded in the project."
        guard panel.runModal() == .OK,let url=panel.url else {return}
        do {shot.reference=try ShotReference.read(url)}
        catch {badImage=true}
    }
    private var reference:some View {
        VStack(alignment:.leading,spacing:9) {
            LabelCap("Reference overlay")
            if let ref=shot.reference {
                BoardImage(setup:shot.sample(0),reference:ref)
                    .clipShape(RoundedRectangle(cornerRadius:9))
                HStack {
                    Slider(value:Binding(get:{shot.reference?.opacity ?? 0},set:{shot.reference?.opacity=$0}),in:0...1)
                        .accessibilityLabel("Reference opacity")
                    Text("\(Int((ref.opacity*100).rounded()))%").font(.caption.monospacedDigit())
                }
                HStack {
                    Button("Replace…",action:importImage).buttonStyle(StudioButton(bold:true))
                    Button("Remove"){shot.reference=nil}.buttonStyle(StudioButton())
                }
            } else {
                Button(action:importImage){Label("Add image…",systemImage:"photo.badge.plus")}
                    .buttonStyle(StudioButton(bold:true))
            }
            Text("Visible in the camera monitor. Exports stay clean.").font(.caption).foregroundStyle(soft)
        }
    }
    private var fields:some View {
        VStack(alignment:.leading,spacing:13) {
            TextField("Shot name",text:$shot.name).font(.headline)
            Picker("Scene",selection:Binding<UUID?>(get:{shot.sceneID},set:assign)) {
                Text("Unassigned").tag(nil as UUID?)
                ForEach(scenes){scene in Text(scene.name).tag(Optional(scene.id))}
            }
            HStack {
                Text("Duration")
                Spacer()
                Text(String(format:"%.1f s",shot.seconds)).monospacedDigit().foregroundStyle(butter)
                Stepper("Seconds",value:Binding(get:{shot.seconds},set:{shot.duration=$0}),in:0.5...120,step:0.5).labelsHidden()
            }
            if shot.moving {
                Text("\(shot.setup.motionCount) marks  ·  Retimed for playback")
                    .font(.caption).foregroundStyle(soft)
            }
            HStack {
                Toggle("Filmed",isOn:Binding(get:{shot.filmed==true},set:{shot.filmed=$0 ? true:nil}))
                    .toggleStyle(.checkbox)
                if !shot.takes.isEmpty {
                    Spacer()
                    Text(shot.takes.count==1 ? "1 take":"\(shot.takes.count) takes").foregroundStyle(soft)
                    let circled=shot.takes.filter{$0.rating == .circle}.count
                    if circled>0 {Label(String(circled),systemImage:"star.fill").foregroundStyle(butter).help("Circled takes")}
                }
            }
            Divider()
            LabelCap("Shot notes")
            TextField("Action, camera cues, continuity…",text:Binding(get:{shot.notes ?? ""},set:{shot.notes=$0.isEmpty ? nil:$0}),axis:.vertical)
                .lineLimit(3...6)
            Divider()
            reference
            let missing=kit.missing(for:shot)
            if !missing.isEmpty {
                Divider()
                LabelCap("Equipment needed")
                ForEach(missing,id:\.self){value in Text(value).foregroundStyle(amber).font(.callout)}
            }
        }.textFieldStyle(.roundedBorder)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                LabelCap("Shot "+number)
                Spacer()
                ToolIcon(icon:"arrow.left",title:"Earlier in scene"){shift(-1)}.disabled(first)
                ToolIcon(icon:"arrow.right",title:"Later in scene"){shift(1)}.disabled(last)
            }
            ScrollView {fields.padding(.horizontal,3).padding(.vertical,2)}
            Button(action:open){Label("Open in editor",systemImage:"cube").frame(maxWidth:.infinity)}
                .buttonStyle(StudioButton(active:true))
        }.padding(14).frame(width:254)
            .background(shelfColor,in:RoundedRectangle(cornerRadius:16))
            .alert("Couldn’t read this image",isPresented:$badImage){Button("OK"){}}
    }
}

struct GearList:View {
    @Binding var kit:Inventory
    let sequence:ShotSequence
    var body:some View {
        let peak=sequence.peak
        let short=Equipment.allCases.reduce(0){$0+max(0,peak[$1,default:0]-kit[$1])}
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Label("Equipment",systemImage:"bag").font(.headline)
                Spacer()
                Text(short>0 ? "\(short) needed":"Ready").foregroundStyle(short>0 ? butter:mint)
            }
            Text("Set the quantities you have. Required counts use the most gear needed at once in the selected shots.")
                .font(.callout).foregroundStyle(soft)
            HStack {
                LabelCap("Item")
                Spacer()
                LabelCap("Available").frame(width:115)
                LabelCap("Required").frame(width:108)
                LabelCap("Missing").frame(width:80)
            }
            ScrollView {
                VStack(spacing:0) {
                    ForEach(Equipment.allCases,id:\.self){gear in
                        let required=peak[gear,default:0],short=max(0,required-kit[gear])
                        Divider()
                        HStack {
                            Text(gear.rawValue).fontWeight(.medium)
                            Spacer()
                            HStack {
                                Text(String(kit[gear]))
                                Stepper(gear.rawValue,value:Binding(get:{kit[gear]},set:{kit[gear]=$0}),in:0...999).labelsHidden()
                            }.frame(width:115)
                            Text(String(required)).frame(width:108)
                            Text(short>0 ? String(short):"—").frame(width:80).foregroundStyle(short>0 ? butter:soft)
                        }.frame(height:39).monospacedDigit()
                    }
                }
            }
            Text("Each camera uses a lens and tripod. Each fixture uses a stand. Each FS-300B uses a softbox.")
                .font(.caption).foregroundStyle(soft)
        }.padding(18).background(shelfColor,in:RoundedRectangle(cornerRadius:16))
    }
}
