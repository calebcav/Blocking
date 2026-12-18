import SwiftUI
import AppKit
import UniformTypeIdentifiers

// A regular resizable panel keeps the editor usable next to the monitor.
// Reuse the same hosting view so exposure edits retain its sensor frame.
struct MonitorHost<Content:View>:NSViewRepresentable {
    @Binding var visible:Bool
    let content:Content
    @MainActor final class Coordinator:NSObject,NSWindowDelegate {
        var panel:NSPanel?
        var host:NSHostingView<Content>?
        var visible:Binding<Bool>
        init(_ visible:Binding<Bool>){self.visible=visible}
        func windowWillClose(_ notification:Notification){
            panel=nil;host=nil
            visible.wrappedValue=false
        }
        func dismiss(){
            panel?.delegate=nil
            panel?.close()
            panel=nil;host=nil
        }
        func show(_ content:Content){
            if let host {host.rootView=content;return}
            let panel=NSPanel(contentRect:NSRect(x:0,y:0,width:864,height:684),
                              styleMask:[.titled,.closable,.resizable,.miniaturizable],backing:.buffered,defer:false)
            panel.title=AppEdition.current.name+"   ·   Camera monitor"
            panel.appearance=NSAppearance(named:.darkAqua)
            panel.backgroundColor=NSColor(ink)
            panel.titlebarAppearsTransparent=true
            panel.titlebarSeparatorStyle = .none
            panel.isReleasedWhenClosed=false
            panel.isFloatingPanel=true
            panel.hidesOnDeactivate=true
            panel.isMovableByWindowBackground=false
            panel.contentMinSize=NSSize(width:344,height:256)
            panel.collectionBehavior=[.fullScreenAuxiliary]
            let host=NSHostingView(rootView:content)
            host.sizingOptions=[]
            panel.contentView=host
            panel.center()
            panel.setFrameAutosaveName("BlockingCameraMonitor")
            panel.delegate=self
            self.host=host;self.panel=panel
            panel.makeKeyAndOrderFront(nil)
        }
    }
    func makeCoordinator()->Coordinator {Coordinator($visible)}
    func makeNSView(context:Context)->NSView {NSView()}
    func updateNSView(_ view:NSView,context:Context){
        let c=context.coordinator
        c.visible=$visible
        if visible {c.show(content)} else {c.dismiss()}
    }
    static func dismantleNSView(_ view:NSView,coordinator:Coordinator){coordinator.dismiss()}
}

struct CameraMenu:View {
    @Binding var s:Setup
    let select:(UUID)->Void
    private func use(_ id:UUID) {
        s.activateCamera(id)
        select(id)
    }
    var body:some View {
        Menu{
            ForEach(s.cameras){cam in
                Button{use(cam.id)}label:{
                    let f=cam.inactive?.focal ?? s.focal
                    let title="Camera "+cam.cameraLetter+"  ·  "+String(Int(f))+" mm"
                    if cam.id==s.cam.id {Label(title,systemImage:"checkmark")}
                    else {Text(title)}
                }
            }
            Divider()
            Button("Add camera"){if let id=s.addCamera(){select(id)}}.disabled(!s.canAddCamera)
            Button("Remove camera "+s.cam.cameraLetter,role:.destructive){
                s.removeCamera(s.cam.id);select(s.cam.id)
            }.disabled(s.cameras.count==1)
        }label:{
            HStack(spacing:4){
                Image(systemName:"video.fill").foregroundStyle(aqua)
                Text("Cam "+s.cam.cameraLetter).fontWeight(.semibold)
            }.fixedSize()
        }.menuStyle(.borderlessButton).fixedSize().help("Switch cameras, add a tripod or remove the active camera")
    }
}

struct RenderButton:View {
    @Binding var s:Setup
    @Binding var cinema:Bool
    let onBattery:Bool
    var compact=false
    @LocalState private var open=false
    var body:some View {
        Button{open.toggle()}label:{
            HStack(spacing:5) {
                Image(systemName:cinema ? "sparkles":onBattery ? "leaf.fill":"photo")
                    .foregroundStyle(open || cinema ? ink:(onBattery ? mint:.white))
                if !compact {
                    Text(cinema ? "Cinematic":"Standard")
                }
                Image(systemName:"chevron.down").font(.system(size:8,weight:.bold))
            }.fixedSize()
        }.buttonStyle(StudioButton(active:open || cinema,bold:true))
            .help(cinema ? "Cinematic uses more power for bounced light and detailed reflections.":"Standard keeps editing responsive and saves battery. Click for render quality and PNG size.")
            .accessibilityLabel("Render settings")
            .accessibilityValue(cinema ? "Cinematic":"Standard")
            .popover(isPresented:$open){
                RenderControls(s:$s,cinema:$cinema,onBattery:onBattery).padding(16).frame(width:328).background(panel)
                    .preferredColorScheme(.dark).tint(butter)
            }
    }
}

struct RenderControls:View {
    @Binding var s:Setup
    @Binding var cinema:Bool
    let onBattery:Bool
    var body:some View {
        let size=s.framing.exportSize
        VStack(alignment:.leading,spacing:13){
            HStack{
                Text("Camera render").font(.system(size:18,weight:.bold,design:.rounded))
                Spacer()
                LabelCap("Cam "+s.cam.cameraLetter)
            }
            HStack(spacing:3){
                ForEach([false,true],id:\.self){mode in
                    Button{cinema=mode}label:{
                        Label(mode ? "Cinematic":"Standard",systemImage:mode ? "sparkles":"photo")
                            .frame(maxWidth:.infinity)
                    }.buttonStyle(StudioButton(active:mode==cinema))
                        .accessibilityAddTraits(mode==cinema ? .isSelected:[])
                }
            }.padding(3).background(raised,in:RoundedRectangle(cornerRadius:11))
            Text(cinema ? "Cinematic adds bounced light, glossy surfaces and reflections between mirrors. Edits use a faster live preview.":"Standard shows live mirror reflections. Choose Cinematic for glossy surfaces and light bouncing between objects.")
                .foregroundStyle(soft).font(.callout).fixedSize(horizontal:false,vertical:true)
            HStack(alignment:.top,spacing:8) {
                Image(systemName:"leaf.fill").foregroundStyle(mint)
                Text(onBattery
                     ? (cinema ? "On battery. Cinematic uses more power. Plugging in restores this camera’s saved mode.":"On battery. Standard saves power and keeps editing responsive. Plugging in restores this camera’s saved mode.")
                     : "Standard is the default for smoother editing and lower power use. Unplugging switches you to Standard.")
                    .font(.caption).fixedSize(horizontal:false,vertical:true)
            }.padding(10).frame(maxWidth:.infinity,alignment:.leading)
                .background(mint.opacity(0.09),in:RoundedRectangle(cornerRadius:10))
            Divider()
            HStack {
                LabelCap("PNG size")
                Spacer()
                Text("\(size.width) × \(size.height)").monospacedDigit().foregroundStyle(butter)
            }
            LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:7) {
                ForEach(OutputSize.allCases,id:\.self){option in
                    let selected=s.framing.output==option
                    Button{s.framing.output=option}label:{
                        HStack(spacing:4){
                            Text(option.label).fontWeight(.semibold)
                            Spacer()
                            Text(String(option.rawValue)+" px").font(.caption.monospacedDigit())
                        }.padding(.horizontal,10).frame(height:34)
                            .foregroundStyle(selected ? ink:soft)
                            .background(selected ? butter:raised,in:RoundedRectangle(cornerRadius:9))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected:[])
                }
            }
            Toggle("Add bars to fit 16:9",isOn:$s.framing.matte).disabled(s.framing.ratio == .video)
            Text("Size sets the long edge. Exports use all lights, with guides hidden.").font(.caption).foregroundStyle(soft)
                .fixedSize(horizontal:false,vertical:true)
        }
    }
}

struct FrameButton:View {
    @Binding var s:Setup
    @LocalState private var open=false
    var body:some View {
        Button{open.toggle()}label:{
            HStack(spacing:4){
                Text(s.framing.ratio.rawValue).font(.caption.monospacedDigit().weight(.semibold))
                Image(systemName:"chevron.down").font(.system(size:8,weight:.bold))
            }.foregroundStyle(butter).padding(.horizontal,7).frame(height:22)
                .background(raised,in:RoundedRectangle(cornerRadius:6))
        }.buttonStyle(.plain).help("Aspect ratio, anamorphic framing, color LUT and guides")
        .popover(isPresented:$open){
            FramingControls(s:$s).padding(16).frame(width:312).background(panel)
                .preferredColorScheme(.dark).tint(butter)
        }
    }
}

struct FramingControls:View {
    @Binding var s:Setup
    var body:some View {
        let size=s.framing.exportSize
        VStack(alignment:.leading,spacing:10){
            HStack{
                LabelCap("Framing")
                Spacer()
                Text("\(size.width) × \(size.height)").font(.caption.monospacedDigit()).foregroundStyle(soft)
            }
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:5),count:4),spacing:5) {
                ForEach(s.framing.ratios,id:\.self){ratio in
                    let active=s.framing.ratio==ratio
                    Button{s.framing.ratio=ratio}label:{
                        let r=ratio.fit(CGSize(width:31,height:18))
                        VStack(spacing:5){
                            RoundedRectangle(cornerRadius:2).stroke(lineWidth:1.3)
                                .frame(width:r.width,height:r.height).frame(height:18)
                            Text(ratio.rawValue).font(.system(size:11,weight:.medium))
                        }.frame(maxWidth:.infinity,minHeight:49)
                            .foregroundStyle(active ? ink:soft).background(active ? butter:raised,in:RoundedRectangle(cornerRadius:7))
                    }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected:[])
                }
            }
            Picker("Anamorphic",selection:Binding(get:{s.framing.squeeze},set:{s.framing.selectSqueeze($0)})) {
                Text("Off").tag(nil as Anamorphic?)
                ForEach(Anamorphic.allCases,id:\.self){lens in
                    Text(lens.label).tag(Optional(lens))
                }
            }
            if let lens=s.framing.squeeze {
                Text(s.framing.ratio==lens.native
                     ? String(format:"Full width  ·  %.1f° horizontal",s.fov/rad)
                     : "Center crop  ·  Choose "+lens.native.rawValue+" for the full desqueezed frame.")
                    .font(.caption).foregroundStyle(soft).fixedSize(horizontal:false,vertical:true)
            }
            Divider()
            ColorControls(s:$s)
            Divider()
            Toggle("Rule of thirds",isOn:$s.grids)
            Toggle("Center mark",isOn:$s.framing.center)
            Toggle("Safe areas  ·  90% and 80%",isOn:$s.framing.safe)
            Divider()
            Toggle("Export with bars in 16:9",isOn:$s.framing.matte).disabled(s.framing.ratio == .video)
            Text(s.framing.matted ? "The PNG includes the black bars. Guides stay off.":"The PNG uses the selected crop without guides.")
                .font(.caption).foregroundStyle(soft).fixedSize(horizontal:false,vertical:true)
        }
    }
}

private struct ColorControls:View {
    @Binding var s:Setup
    @LocalState private var loading=false
    @LocalState private var failed=false
    private func choose() {
        let panel=NSOpenPanel()
        if let cube=UTType(filenameExtension:"cube") {panel.allowedContentTypes=[cube]}
        panel.message="Choose a 3D .cube LUT for the sRGB preview and exports."
        guard panel.runModal() == .OK,let url=panel.url else {return}
        let camera=s.cam.id
        loading=true
        Task {
            defer {loading=false}
            let result=await Task.detached(priority:.userInitiated){try? ColorCube.read(url)}.value
            guard camera==s.cam.id else {return}
            if let result {s.framing.cube=result}
            else {failed=true}
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:7){
            HStack{
                LabelCap("Color LUT")
                Spacer()
                Button(loading ? "Reading…":s.framing.cube==nil ? "Import .cube…":"Replace…",action:choose)
                    .disabled(loading)
                if s.framing.cube != nil {
                    Button("Remove"){s.framing.cube=nil}.disabled(loading)
                }
            }
            if let cube=s.framing.cube {
                Toggle(isOn:Binding(get:{s.framing.cube?.enabled ?? false},set:{s.framing.cube?.enabled=$0})){
                    Text(cube.name).lineLimit(1).truncationMode(.middle).help(cube.name)
                }
                HStack{
                    Slider(value:Binding(get:{s.framing.cube?.amount ?? 0},set:{s.framing.cube?.amount=$0}),in:0...1,step:0.01)
                        .accessibilityLabel("LUT strength")
                    Text("\(Int((cube.amount*100).rounded()))%").monospacedDigit().frame(width:38,alignment:.trailing)
                }.disabled(!cube.enabled)
                Text("Applied to sRGB previews and exports when enabled.").font(.caption).foregroundStyle(soft)
                    .fixedSize(horizontal:false,vertical:true)
            }
        }.alert("Couldn’t read the LUT",isPresented:$failed) {
            Button("OK"){}
        }message:{Text("Choose a UTF-8 3D .cube file up to 16 MB with a grid size from 2 to 65.")}
    }
}

struct CompositionGuides:View {
    let framing:Framing
    let thirds:Bool
    var body:some View {
        Canvas { ctx,size in
            var grid=Path()
            let w=size.width,h=size.height
            if thirds {
                for n in [1.0/3,2.0/3] {
                    grid.move(to:CGPoint(x:n*w,y:0));grid.addLine(to:CGPoint(x:n*w,y:h))
                    grid.move(to:CGPoint(x:0,y:n*h));grid.addLine(to:CGPoint(x:w,y:n*h))
                }
            }
            if framing.center {
                grid.move(to:CGPoint(x:w/2-9,y:h/2));grid.addLine(to:CGPoint(x:w/2+9,y:h/2))
                grid.move(to:CGPoint(x:w/2,y:h/2-9));grid.addLine(to:CGPoint(x:w/2,y:h/2+9))
            }
            ctx.stroke(grid,with:.color(.black.opacity(0.3)),lineWidth:1.8)
            ctx.stroke(grid,with:.color(.white.opacity(0.62)),lineWidth:0.85)
            if framing.safe {
                let area=CGRect(origin:.zero,size:size)
                for t in [0.05,0.10] {
                    let p=Path(area.insetBy(dx:w*t,dy:h*t))
                    ctx.stroke(p,with:.color(.black.opacity(0.4)),lineWidth:1.5)
                    ctx.stroke(p,with:.color(butter.opacity(0.84)),style:StrokeStyle(lineWidth:1,dash:t==0.05 ? []:[4,4]))
                }
            }
        }.allowsHitTesting(false)
    }
}
