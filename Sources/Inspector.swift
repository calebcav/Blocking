import SwiftUI

// Keep partial edits out of the scene. In particular, typing the first digit of a
// room width must not move everything against a temporarily shrunken wall.
struct LengthField:View {
    let label:String
    @Binding var value:Double
    let limits:ClosedRange<Double>
    var previewValid:Binding<Bool>?
    var onEndEditing:(()->Void)?
    @LocalState private var draft:String?
    @LocalState private var original:Double?
    @FocusState private var focused:Bool

    private func measurement(_ text:String)->Double? {
        guard let length=LengthInput.parse(text),limits.contains(length) else {return nil}
        return length
    }
    private func edit(_ text:String) {
        if original==nil {original=value}
        draft=text
        // The Room shape sheet previews distances locally until Apply layout.
        if let previewValid {
            let length=measurement(text)
            previewValid.wrappedValue=length != nil
            if let length {value=length}
        }
    }
    private func finish(_ cancel:Bool=false) {
        guard let draft else {return}
        if !cancel,let length=measurement(draft) {
            if value != length {value=length}
        } else if previewValid != nil,let original {
            value=original
        }
        previewValid?.wrappedValue=true
        self.draft=nil
        original=nil
    }
    var body:some View {
        let valid=draft.map{measurement($0) != nil} ?? true
        let help=valid ? "Enter 12 6 for 12′ 6″, or 18″ for inches." :
            "Use "+LengthInput.display(limits.lowerBound)+" to "+LengthInput.display(limits.upperBound)+"."
        TextField(label,text:Binding(get:{draft ?? LengthInput.display(value)},set:edit))
            .textFieldStyle(.plain)
            .font(.system(size:13,design:.rounded).monospacedDigit())
            .multilineTextAlignment(.trailing)
            .focused($focused)
            .onSubmit {
                if valid {finish();focused=false} else {NSSound.beep()}
            }
            .onChange(of:focused){if !focused {finish();onEndEditing?()}}
            .onChange(of:value) {
                // A stepper, slider or undo can supersede a pending edit.
                // Lengths measured from diagonal endpoints can differ by a
                // rounding error from the number currently being typed.
                if let draft,measurement(draft).map({abs($0-value)>1e-8}) ?? true {
                    self.draft=nil
                    original=nil
                    previewValid?.wrappedValue=true
                }
            }
            .onExitCommand {finish(true);focused=false}
            .padding(.horizontal,8).frame(width:105,height:25)
            .background(raised,in:RoundedRectangle(cornerRadius:7))
            .overlay(RoundedRectangle(cornerRadius:7).stroke(valid ? (focused ? butter:hairline):amber,lineWidth:1))
            .help(help)
            .accessibilityLabel(label+" in feet and inches")
            .accessibilityHint(help)
    }
}

struct Inspector:View {
    @Binding var s:Setup
    @Binding var selection:UUID?
    @Binding var cinema:Bool
    var editShape:(()->Void)?
    @LocalState private var sectionType=Kind.section
    var index:Int? {s.items.firstIndex{$0.id==selection}}
    func slider(_ title:String,_ v:Binding<Double>,_ range:ClosedRange<Double>,_ step:Double=1.0/12,_ unit:String="ft")->some View {
        VStack(spacing:3){
            HStack{
                Text(title).foregroundStyle(.secondary)
                Spacer()
                if unit=="ft" {
                    LengthField(label:title,value:v,limits:range)
                } else {
                    Text(String(format:"%.0f",v.wrappedValue)+unit).monospacedDigit()
                }
            }
            Slider(value:v,in:range,step:step).controlSize(.small)
        }
    }
    func field(_ label:String,_ b:Binding<Double>,_ range:ClosedRange<Double>)->some View{
        HStack{
            Text(label).foregroundStyle(.secondary)
            Spacer()
            LengthField(label:label,value:b,limits:range)
        }
    }
    func angleControl(_ label:String,_ value:Binding<Double>,limit:Double)->some View {
        HStack(spacing:8){
            Text(label).frame(width:30,alignment:.leading).foregroundStyle(soft)
            Slider(value:value,in:(-limit)...limit,step:1).controlSize(.small)
                .accessibilityLabel(label)
            Text("\(Int(value.wrappedValue.rounded()))°").monospacedDigit()
                .frame(width:44,alignment:.trailing)
        }
    }
    func aimControls(_ gear:Item)->some View {
        let follows=gear.manualTilt==nil
        let current=binding(for:gear)
        let pan=Binding<Double>(get:{s.rotationDegrees(current.wrappedValue)},set:{angle in
            if let i=s.items.firstIndex(where:{$0.id==gear.id}) {s.rotate(i,angle,snap:false)}
        })
        let tilt=Binding<Double>(get:{bound(s.tiltAngle(current.wrappedValue)/rad,-90,90)},set:{angle in
            if let i=s.items.firstIndex(where:{$0.id==gear.id}) {s.aimVertically(i,degrees:angle)}
        })
        return VStack(spacing:8) {
            HStack(spacing:4) {
                Button("Follow subject"){
                    if let i=s.items.firstIndex(where:{$0.id==gear.id}) {s.setFollowing(i,true)}
                }.buttonStyle(StudioButton(active:follows,bold:true)).help("Keep aiming at the tracked person")
                Button("Manual"){
                    if let i=s.items.firstIndex(where:{$0.id==gear.id}) {s.setFollowing(i,false)}
                }.buttonStyle(StudioButton(active:!follows,bold:true)).help("Hold the current direction when moving")
                Spacer(minLength:0)
                Button{
                    if let i=s.items.firstIndex(where:{$0.id==gear.id}) {s.quarterTurn(i)}
                }label:{Label("90°",systemImage:"rotate.left")}
                    .buttonStyle(StudioButton(bold:true)).help("Rotate 90° (⌘R)")
            }.lineLimit(1)
            angleControl("Pan",pan,limit:180)
            angleControl("Tilt",tilt,limit:90)
        }
    }
    func lighting(_ key:Item)->some View {
        VStack(alignment:.leading,spacing:7){
            Text("Place key").font(.headline)
            Grid(alignment:.leading,horizontalSpacing:8,verticalSpacing:6){
                ForEach([45,90,110],id: \.self){ angle in
                    GridRow{
                        Text(angle==45 ? "Front":angle==90 ? "Side":"Rim").foregroundStyle(.secondary)
                        ForEach([-1,1],id: \.self){ side in
                            let point=s.keyPlacement(key,degrees:Double(angle*side))
                            Button(side<0 ? "Left":"Right"){
                                if let point,let i=s.items.firstIndex(where:{$0.id==key.id}) {s.items[i].p=point}
                            }.disabled(point==nil).help(point==nil ? "No clear spot at this angle":"Move the key to "+String(angle)+"°")
                        }
                    }
                }
            }
            Text("Unavailable angles need more room or a smaller modifier.").font(.caption).foregroundStyle(.secondary)
        }
    }
    var room:some View {
        VStack(alignment:.leading,spacing:12){
            HStack {
                Label("Room",systemImage:"square.3.layers.3d").font(.system(size:18,weight:.bold,design:.rounded))
                Spacer()
                if let editShape {
                    Button(action:editShape){Label("Edit shape",systemImage:"pentagon")}.buttonStyle(StudioButton(bold:true))
                }
            }
            LabelCap("Room looks")
            HStack(spacing:6) {
                ForEach(RoomLook.allCases,id:\.self){look in
                    Button{s.apply(look)}label:{
                        VStack(spacing:5) {
                            HStack(spacing:0){
                                Color(hex:look.wall.rgb)
                                Color(hex:look.floor.rgb)
                            }.frame(height:19).clipShape(RoundedRectangle(cornerRadius:5))
                            Text(look.rawValue).font(.caption.weight(.medium))
                        }.padding(6).background(raised,in:RoundedRectangle(cornerRadius:8))
                    }.buttonStyle(.plain).help("Apply wall and floor colors and textures")
                }
            }
            Palette(title:"Floor",finish:$s.flooring)
            material($s.flooringTexture)
            surfaceResponse($s.floorResponse)
            Palette(title:"Walls",finish:$s.paint)
            material($s.wallTexture)
            surfaceResponse($s.wallResponse)
            Divider()
            LabelCap("Dimensions")
            if s.customPlan {
                Text("\(s.zones.count) rooms  ·  "+LengthInput.display(s.width)+" × "+LengthInput.display(s.depth)).foregroundStyle(soft)
                Text("Use Edit shape to move corners or add rooms.").font(.caption)
            } else {
                field("Width",$s.width,3...80)
                field("Depth",$s.depth,3...80)
            }
            field("Ceiling",$s.ceiling,3...25)
            slider("Ambient fill",$s.ambient,0...100,1,"%")
            Divider()
            HStack {
                Text("Objects").font(.headline)
                Spacer()
                addLight
            }
            ForEach(s.items){ o in
                Button {selection=o.id} label:{
                    HStack{
                        Image(systemName:o.kind.symbol).foregroundStyle(o.kind.color).frame(width:18)
                        Text(s.name(o)).lineLimit(1)
                        Spacer()
                        Image(systemName:"chevron.right").foregroundStyle(.tertiary)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            Text("Snap keeps artwork and windows against a wall. Doors always follow the nearest wall.").font(.caption).foregroundStyle(.secondary)
        }
        .onChange(of:s.width){s.fit()}.onChange(of:s.depth){s.fit()}
    }
    @ViewBuilder func mountControls(_ panel:Item) -> some View {
        let onWall=panel.wallMounted
        let next=s.panelPlacement(panel,onWall:!onWall)
        HStack(spacing:4) {
            ForEach([false,true],id:\.self){ wall in
                Button{
                    if wall != onWall,let next,let i=s.items.firstIndex(where:{$0.id==panel.id}) {s.items[i]=next}
                }label:{
                    Label(wall ? "Wall":"Stand",systemImage:wall ? "rectangle.inset.filled":panel.kind.symbol)
                        .frame(maxWidth:.infinity)
                }.buttonStyle(StudioButton(active:wall==onWall,bold:true))
                .disabled(wall != onWall && next==nil)
            }
        }
        if onWall {
            mountingHeight(panel)
        } else if next==nil {
            Text("Choose a larger wall or reduce the size.").font(.caption).foregroundStyle(amber)
        }
    }
    @ViewBuilder private func mountingHeight(_ panel:Item)->some View {
        let limit=max(0,(s.panelFace(for:panel)?.height ?? s.ceiling)-panel.h)
        if limit>0 {
            slider("Bottom from floor",Binding(get:{s.elevation(panel)},set:{height in
                if let i=s.items.firstIndex(where:{$0.id==panel.id}) {s.items[i].sill=height}
            }),0...limit)
        }
        Text("Drag along a wall or up and down in 3D.").font(.caption).foregroundStyle(soft)
    }
    @ViewBuilder func practicalControls(_ o:Item)->some View {
        let light=Binding<PracticalLight>(get:{
            if let p=s.items.first(where:{$0.id==o.id})?.practical {return p}
            var legacy=o.kind.defaultLight;legacy.on=false;return legacy
        },set:{value in
            if let i=s.items.firstIndex(where:{$0.id==o.id}) {s.items[i].practical=value}
        })
        Toggle(o.kind.isLamp ? "Lamp light":"TV light",isOn:light.on).toggleStyle(.switch).controlSize(.small)
        if light.wrappedValue.on {
            slider("Brightness",light.dimmer,0...100,1,"%")
            HStack(spacing:9) {
                ForEach(LightTone.allCases,id:\.self){tone in
                    Button {light.tone.wrappedValue=tone} label:{
                        Circle().fill(Color(hex:tone.rgb)).frame(width:22,height:22)
                            .padding(3).overlay(Circle().stroke(light.wrappedValue.tone==tone ? butter:Color.clear,lineWidth:2))
                    }.buttonStyle(.plain).help(tone.rawValue).accessibilityLabel(tone.rawValue)
                }
            }
            Text("Check the monitor or turn on Set lighting in 3D.").font(.caption).foregroundStyle(soft)
        } else if o.practical==nil {
            Text("This saved prop has a decorative glow. Switch it on to light the set.").font(.caption).foregroundStyle(soft)
        }
    }
    var addLight:some View {
        Button{if let id=s.addKey(){selection=id}}label:{Label("Add key",systemImage:"plus")}
            .buttonStyle(StudioButton(bold:true)).disabled(s.items.count>=180)
            .help("Add a key light at a clear angle")
    }
    // A text field can commit while a light is being removed or a shot
    // restored. Resolve by identity so a late edit cannot affect its neighbor.
    func binding(for item:Item)->Binding<Item> {
        Binding(get:{s.items.first(where:{$0.id==item.id}) ?? item},set:{value in
            guard let index=s.items.firstIndex(where:{$0.id==item.id}) else {return}
            s.items[index]=value
        })
    }
    @ViewBuilder func itemControls(_ i:Int)->some View {
        let o=s.items[i]
        let b=binding(for:o)
        HStack {
            Image(systemName:o.kind.symbol).foregroundStyle(o.kind.color)
            if o.kind == .key {
                Menu {
                    ForEach(s.keys) {light in
                        Button(s.name(light)+"  ·  "+String(Int(light.fixture.power))+"%"){selection=light.id}
                    }
                    Divider()
                    Button("Duplicate key"){if let id=s.duplicate(o){selection=id}}.disabled(!s.canDuplicate(o))
                }label:{Text(s.name(o)).font(.headline)}.menuStyle(.borderlessButton).fixedSize()
                Spacer()
                addLight
                Button(role:.destructive){
                    s.items.removeAll{$0.id==o.id}
                    selection=s.keys.first?.id
                }label:{Image(systemName:"trash").frame(width:18,height:26)}
                    .buttonStyle(.plain).help("Remove "+s.name(o)+" (Delete)").accessibilityLabel("Remove "+s.name(o))
            } else {
                Text(o.title).lineLimit(1).font(.system(size:18,weight:.bold,design:.rounded))
            }
        }
        if o.kind.module {moduleControls(o)}
        if o.kind == .wallCabinet {
            mountingHeight(o)
            LabelCap("Extend row")
            extendButtons(o)
            if !s.cabinetFits(o) {
                Text("Check the cabinet size and clearance.").font(.caption).foregroundStyle(amber)
            }
        }
        if o.kind == .sink,let aligned=s.alignedWorktop(o,manual:true) {
            Button {b.wrappedValue=aligned}label:{
                Label("Align to counter",systemImage:"align.vertical.top")
            }.buttonStyle(StudioButton(bold:true)).disabled(aligned==o)
            .help("Match the nearest counter’s depth, worktop height and direction")
        }
        if o.kind.seat || o.kind == .bed {
            Button {
                var next=s
                next.pose = .sitting
                next.positionSubject(on:o)
                s=next
            }label:{Label("Seat "+s.actor.title,systemImage:"person.fill").lineLimit(1)}
            .buttonStyle(StudioButton(bold:true)).help("Sit the tracked person here")
        }
        if o.kind == .monitor || o.kind == .wallTV || o.kind == .mirror {mountControls(o)}
        if o.kind == .mirror {
            Label("Watch the camera monitor as you turn the mirror.",systemImage:"video")
                .foregroundStyle(soft).font(.caption)
        }
        if o.kind.luminous {practicalControls(o)}
        if !o.kind.rig && !o.kind.person && o.kind != .flag {
            Palette(title:(o.hangs && o.kind != .wallCabinet) || o.kind == .mirror ? "Frame":o.kind == .plant ? "Pot":"Finish",finish:b.finish)
            material(b.texture)
            if o.kind.module && s.sectionRun(o).count>1 {
                Button("Match fabric across sofa"){s.matchFabric(o)}.buttonStyle(StudioButton(bold:true))
                    .help("Copy the selected finish, texture and reflection to adjoining sections")
            }
            if !o.kind.lightControl && o.kind != .mirror {surfaceResponse(b.response)}
            if o.kind.small {supportMenu(o)}
        }
        switch o.kind {
        case .camera:
            CameraMenu(s:$s){selection=$0}
            slider("Tripod height",b.h,Kind.camera.heightRange!)
            aimControls(o)
            Picker("Sensor width",selection:$s.sensor){
                Text("4K · 94%").tag(94.0)
                Text("Full · 100%").tag(100.0)
                Text("Crop · 62.5%").tag(62.5)
            }
            LabelCap("24–105 mm zoom")
            if !Setup.zoomRange.contains(s.focal) {
                Text("Saved lens outside zoom range").font(.caption).foregroundStyle(amber)
                slider("Focal length",$s.focal,10...300,1," mm")
            } else {
                slider("Focal length",$s.focal,Setup.zoomRange,1," mm")
            }
            LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:3),spacing:5) { ForEach([24,35,50,70,85,105],id:\.self){ mm in
                Button{s.focal=Double(mm)} label:{Text("\(mm)").frame(maxWidth:.infinity)}.buttonStyle(.bordered).controlSize(.small).tint(s.focal==Double(mm) ? aqua:.gray)
            } }
            HStack{Text("To subject").foregroundStyle(soft);Spacer();Text(feet(s.distance))}
            ExposureControls(s:$s)
            LensControls(s:$s,includeIris:false)
            if o.manualTilt==nil {
                LabelCap("Subject tracking")
                slider("Pan offset",$s.pan,-60...60,1,"°")
                slider("Tilt offset",$s.tilt,-45...45,1,"°")
            }
            Button("Recenter on subject"){s.recenterCamera()}
            slider("Tripod spread",b.w,1...5)
            FramingControls(s:$s)
        case .key:
            let settings=b.fixture
            aimControls(o)
            slider("Dimmer",settings.power,0...100,1,"%")
            FixturePanel(fixture:settings)
            slider("Center height",b.h,Kind.key.heightRange!)
            HStack{Text("From subject").foregroundStyle(soft);Spacer();Text(feet(s.lightDistance(o))+" · "+String(Int(s.keyAngle(o).rounded()))+"°")}
            lighting(o)
            slider("Softbox · \(Int(o.fixture.diameter.rounded()))″",Binding(get:{settings.wrappedValue.diameter/12},set:{settings.wrappedValue.diameter=$0*12}),1...6)
            slider("Stand spread",b.w,1...5)
            slider("Room ambient fill",$s.ambient,0...100,1,"%")
            Text("Open Light Lab → Meter to compare direct levels.").foregroundStyle(soft).font(.caption)
        case .actor,.extra:
            if o.kind == .extra {
                Button("Track this subject"){s.focus(o.id)}.buttonStyle(StudioButton(active:true))
            } else {
                Label("Tracked subject",systemImage:"scope").foregroundStyle(butter).font(.callout)
            }
            TextField("Name",text:Binding(get:{b.wrappedValue.label ?? ""},set:{b.wrappedValue.label=String($0.prefix(48))}))
            person(o)
        default:
            if o.kind == .door {
                Picker("Door style",selection:Binding(get:{o.doorStyle ?? .panels},set:{b.wrappedValue.doorStyle=$0})){
                    ForEach(DoorStyle.allCases,id:\.self){Text($0.rawValue).tag($0)}
                }
            }
            if o.kind == .door && o.doorStyle != .passage {
                slider("Door swing",Binding(get:{o.swing ?? 0},set:{b.wrappedValue.swing=$0}),-110...110,5,"°")
                HStack {
                    Button("Inward"){b.wrappedValue.swing=90}
                    Button("Closed"){b.wrappedValue.swing=0}
                    Button("Outward"){b.wrappedValue.swing = -90}
                }
            }
            if o.kind == .window {
                let sun=s.environment.sun
                Picker("Frame",selection:Binding(get:{o.panes ?? .classic},set:{b.wrappedValue.panes=$0})){
                    ForEach(WindowPanes.allCases,id:\.self){Text($0.rawValue).tag($0)}
                }
                field("Sill height",Binding(get:{max(0,s.windowY(o)-o.h/2)},set:{b.wrappedValue.sill=$0}),0...max(0,s.ceiling-o.h))
                slider(sun.enabled ? "Daylight limit":"Daylight",Binding(get:{o.daylightLevel},set:{b.wrappedValue.daylight=$0}),0...100,1,"%")
                Picker("Covering",selection:b.treatment){
                    ForEach(WindowTreatment.allCases,id:\.self){Text($0.rawValue).tag($0)}
                }
                if o.treatment != .open {
                    slider(o.treatment == .sheer ? "Transmission":"Open",b.openingPercent,0...100,1,"%")
                }
                let state=sun.activePosition.map { position in
                    position.altitude<=0 ? "Night · 0%":(s.sunFacing(o) ? "Faces sun":"No direct sun")
                } ?? "Manual daylight"
                Text("Faces \(Int(s.windowAzimuth(o).rounded()))°   ·   "+state+"   ·   Light Lab → Sun").font(.caption).foregroundStyle(soft)
            }
            if o.kind.lightControl {
                let label=o.kind == .flag ? "Negative fill":o.kind == .diffusion ? "Transmission":"Reflectance"
                slider(label,b.modifierAmount,0...100,1,"%")
                Text(o.kind == .flag ? "Blocks direct light. Negative fill also reduces nearby ambient and bounced light.":o.kind == .diffusion ? "Place between a light and the subject to spread light through the fabric.":"Place opposite the key and turn the board toward the subject. Finish tints the reflected light.")
                    .font(.caption).foregroundStyle(soft)
            }
            let face=o.wallMounted ? s.panelFace(for:o):nil
            field("Width",b.w,0.02...max(0.02,min(100,face?.edge.length ?? 100)))
            let stand=o.kind == .mirror && !o.wallMounted
            let maxDepth=stand ? 2/Item.mirrorThickness:(o.wallMounted ? 2.0:100.0)
            field(stand ? "Stand depth":"Depth",b.d,(stand ? 0.125:0.02)...maxDepth)
            if o.kind == .sink {
                field("Worktop height",b.worktopHeight,0.02...25*o.kind.worktopFraction)
            } else {
                field("Height",b.h,0.02...max(0.02,face?.height ?? (o.hangs ? s.ceiling:25)))
            }
            if o.rotatable {
                slider("Rotation",b.yaw,-180...180,1,"°")
                Button("Rotate 90°"){s.quarterTurn(i)}
            }
        }
        if !o.kind.rig {
            Divider()
            HStack {
                Button("Duplicate"){if let id=s.duplicate(o){selection=id}}.disabled(!s.canDuplicate(o))
                Button("Remove",role:.destructive){selection=nil;s.items.remove(at:i)}
            }
        }
    }
    @ViewBuilder private func moduleControls(_ base:Item)->some View {
        if base.kind == .corner {
            let binding=binding(for:base)
            Picker("Arm",selection:Binding(get:{base.rightArm==true},set:{binding.wrappedValue.rightArm=$0})){
                Text("Left").tag(false)
                Text("Right").tag(true)
            }.pickerStyle(.segmented)
        }
        LabelCap("Extend sofa")
        HStack(spacing:4) {
            ForEach([Kind.section,.corner,.chaise],id:\.self){kind in
                Button {sectionType=kind}label:{
                    VStack(spacing:1){
                        Image(decorative:Library.image(kind),scale:2).resizable().scaledToFit().frame(height:35)
                        Text(kind == .section ? "Seat":kind.rawValue).font(.caption.bold())
                    }.frame(maxWidth:.infinity).padding(.vertical,6)
                        .foregroundStyle(sectionType==kind ? midnight:soft)
                        .background(sectionType==kind ? gold:raised,in:RoundedRectangle(cornerRadius:9))
                }.buttonStyle(.plain)
            }
        }
        extendButtons(base)
    }
    private func extendButtons(_ base:Item)->some View {
        HStack {
            ForEach([-1.0,1.0],id:\.self){side in
                let next=base.kind == .wallCabinet ? s.adjacentCabinet(base,side:side):s.extensionPiece(for:base,kind:sectionType,side:side)
                Button {
                    if let next {s.items.append(next);selection=next.id}
                }label:{
                    Label(side<0 ? "Add left":"Add right",systemImage:side<0 ? "arrow.left":"arrow.right")
                        .frame(maxWidth:.infinity)
                }.buttonStyle(StudioButton(bold:true)).disabled(next==nil)
                .help(next==nil ? "No room for this piece":base.kind == .wallCabinet ? "Add a matching cabinet":"Join a matching section")
            }
        }
    }
    func surfaceResponse(_ value:Binding<SurfaceResponse?>)->some View {
        VStack(alignment:.leading,spacing:6){
            Picker("Reflection",selection:value){
                Text("Automatic").tag(SurfaceResponse?.none)
                ForEach(SurfaceResponse.allCases,id:\.self){response in
                    Text(response.rawValue).tag(Optional(response))
                }
            }.help("Mirrors work in both modes. Cinematic also renders glossy and metallic reflections.")
            if !cinema && value.wrappedValue != nil && value.wrappedValue != .mirror {
                Button{cinema=true}label:{
                    Label("Preview in Cinematic",systemImage:"sparkles")
                }.buttonStyle(.plain).foregroundStyle(butter).font(.caption)
            }
        }
    }
    func material(_ texture:Binding<Surface?>)->some View {
        Picker("Texture",selection:Binding(get:{texture.wrappedValue ?? .natural},set:{texture.wrappedValue=$0})){
            ForEach(Surface.allCases,id:\.self){t in Text(t.rawValue).tag(t)}
        }
    }
    func supportMenu(_ o:Item)->some View {
        let current=s.items.first(where:{$0.id==o.parent})
        return Menu {
            Button("Floor"){
                if let i=index {s.items[i].parent=nil}
            }
            ForEach(s.items.filter{s.canCarry($0,o)}){base in
                Button(base.title+" · "+feet(base.p.x)+" from left"){
                    if let i=index {
                        var updated=o
                        updated.parent=base.id;updated.p=base.p
                        s.items[i]=updated
                    }
                }
            }
        } label:{Text("On "+(current?.title ?? "floor")+"  ·  "+feet(s.elevation(o)))}
    }
    func person(_ o:Item)->some View {
        let id=o.id
        let rig=Binding<Setup>(get:{s.tracking(id)},set:{value in
            var restored=value
            restored.focus(s.actor.id)
            s=restored
        })
        return Inspector(s:rig,selection:$selection,cinema:$cinema).personControls()
    }
    @ViewBuilder func personControls()->some View {
        let b=binding(for:s.actor)
        let look=Binding<Look>(get:{s.actor.look ?? Look()},set:{s.items[s.actorIndex].look=$0})
        slider("Rotation",Binding(get:{s.actorAngle/rad},set:{s.rotate(s.actorIndex,$0,snap:false)}),-180...180,1,"°")
        HStack {
            Toggle(s.pose.horizontal ? "Turn head toward camera":"Face camera",
                   isOn:Binding(get:{s.faceCamera},set:{s.setFaceCamera($0)}))
            Spacer(minLength:4)
            Button{s.quarterTurn(s.actorIndex)}label:{Label("90°",systemImage:"rotate.left")}
                .help("Rotate subject 90° (⌘R)")
        }
        slider("Standing height",b.h,4...7.5,1.0/12)
        LabelCap("Pose")
        LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:6) {
            ForEach(Pose.allCases,id:\.self){pose in
                Button{s.pose=pose}label:{Text(pose.rawValue).frame(maxWidth:.infinity)}
                    .buttonStyle(StudioButton(active:s.pose==pose,bold:true))
            }
        }
        if !s.pose.horizontal {
            Picker("Gesture",selection:Binding(get:{s.actor.look?.gesture ?? .rest},set:{look.wrappedValue.gesture=$0})){
                ForEach(ArmPose.allCases,id:\.self){Text($0.rawValue).tag($0)}
            }
        }
        if s.pose != .standing {
            HStack {
                Text("Surface").foregroundStyle(soft)
                Spacer()
                Text(s.support?.kind.rawValue ?? "Floor")
            }
            if !s.supports.isEmpty {
                Menu("Place subject on…"){
                    ForEach(s.supports){prop in
                        Button(prop.kind.rawValue+" · "+feet(prop.p.x)+" from left"){s.positionSubject(on:prop)}
                    }
                }
            }
            Text("Drag the subject onto the floor to leave the furniture.").font(.caption).foregroundStyle(soft)
        }
        Divider()
        LabelCap("Appearance")
        Picker("Skin",selection:look.skin){
            ForEach(Tone.allCases,id:\.self){t in Text(t.rawValue.capitalized).tag(t)}
        }
        Picker("Hair",selection:look.hair){
            ForEach(Hair.allCases,id:\.self){h in Text(h.rawValue).tag(h)}
        }
        if look.wrappedValue.hair != .none {Palette(title:"Hair color",finish:look.hairColor)}
        Toggle("Glasses",isOn:Binding(get:{s.actor.look?.glasses==true},set:{look.wrappedValue.glasses=$0}))
        Picker("Outfit",selection:look.outfit){
            ForEach(Outfit.allCases,id:\.self){outfit in Text(outfit.rawValue).tag(outfit)}
        }
        Palette(title:"Top",finish:look.top)
        Palette(title:"Trousers",finish:look.bottom)
    }
    @ViewBuilder func coordinates(_ i:Int)->some View {
        Divider()
        LabelCap("Position")
        let point=binding(for:s.items[i]).p
        field("From left",point.x,0...s.width)
        field("From top",point.z,0...s.depth)
    }
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:13){
                if let i=index {itemControls(i);coordinates(i)} else {room}
            }.padding(.horizontal,16).padding(.vertical,9)
        }.id(selection).frame(maxWidth:.infinity,maxHeight:.infinity).background(panel)
    }
}
