import SwiftUI
import AppKit
import UniformTypeIdentifiers

@main struct BlockingApp: App {
    private let renderer=RendererSettings()
    @StateObject private var updater=ProductionUpdater()
    @AppStorage("blocking.motionMode") private var motionMode=MotionMode.automatic
    @AppStorage("blocking.appearance") private var appearance=StudioAppearance.dark

    init(){appearance.apply()}

    var body:some Scene {
        Window(AppEdition.current.name,id:"workspace"){
            Workspace(renderer:renderer,motionMode:motionMode,updater:updater)
                .frame(minWidth:1050,minHeight:700)
                .studioWindow()
        }.defaultSize(width:1380,height:860)
        .commands {BlockingCommands(appearance:$appearance,updater:updater)}

        Settings {
            RendererPanel(appearance:$appearance,mode:$motionMode,renderer:renderer)
                .studioWindow()
                .onAppear {renderer.compare()}
        }.windowResizability(.contentSize)
    }
}

private extension View {
    func studioWindow()->some View {
        tint(butter)
            .containerBackground(ink,for:.window)
            .toolbarBackgroundVisibility(.hidden,for:.windowToolbar)
    }
}

struct Workspace:View {
    static let key="blocking.project.v1"
    @LocalState private var project:Project
    @StateObject private var power=MacPowerMonitor()
    @LocalState private var powerNote=false
    @LocalState private var selected:UUID?
    @LocalState private var is3D=true
    @ObservedObject var renderer:RendererSettings
    let motionMode:MotionMode
    @ObservedObject var updater:ProductionUpdater
    @LocalState private var editingLayout=false
    @LocalState private var showingRooms=false
    @LocalState private var category=Library.Group.furniture
    @LocalState private var pending:Kind?
    @LocalState private var shelfDrag=ShelfDrag()
    @LocalState private var brush=BuildBrush()
    @LocalState private var catalogQuery=""
    @AppStorage("blocking.buildFavorites") private var starred=""
    private var favorites:Set<Kind> {
        Set(starred.split(separator:"|").compactMap{Kind(rawValue:String($0))})
    }
    private func toggleFavorite(_ kind:Kind) {
        var next=favorites
        if !next.insert(kind).inserted {next.remove(kind)}
        starred=next.map(\.rawValue).sorted().joined(separator:"|")
    }
    private var catalogItems:[Kind] {
        let text=catalogQuery.trimmingCharacters(in:.whitespacesAndNewlines)
        if !text.isEmpty {return Library.matches(text)}
        return category == .favorites ? Library.props.filter(favorites.contains):category.props
    }
    private func chooseProp(_ kind:Kind) {
        let previous=pending
        pending=previous==kind ? nil:kind
        if previous?.module != true || !kind.module {brush=BuildBrush()}
        search=0
        if kind.requiresWallMount || [.window,.art,.door].contains(kind) {orbit.walls=true}
    }
    @LocalState private var history=History()
    private enum Page {case editor,shootPlan,onSet}
    @LocalState private var page=Page.editor
    private var active:WorkspaceAction {
        switch page {
        case .editor:return is3D ? .room3D:.floorPlan
        case .shootPlan:return .shootPlan
        case .onSet:return .onSet
        }
    }
    @LocalState private var planTab=ShootPlanner.Tab.board
    @LocalState private var planExporting=false
    @LocalState private var planGroup=ShotGroup.all
    @LocalState private var planSelection:UUID?
    @LocalState private var workingShot:UUID?
    @LocalState private var showReference=true
    @LocalState private var showShots=false
    @LocalState private var showMoves=false
    @LocalState private var transport=MoveTransport()
    @LocalState private var largeMonitor=false
    @LocalState private var showTools=true
    @LocalState private var showLens=false
    @LocalState private var showExposure=false
    @LocalState private var showLightLab=false
    @LocalState private var histogram:CameraHistogram?
    @LocalState private var mix=MonitorMix.all
    @LocalState private var mutePracticals=false
    @LocalState private var showAngles=false
    @LocalState private var showIssues=false
    @LocalState private var expanded=false
    @LocalState private var orbit=Orbit()
    @LocalState private var snap=true
    @LocalState private var search=0.0
    @LocalState private var name=""
    @LocalState private var error:String?
    @LocalState private var exporting=false
    @LocalState private var exportStop:StillStop?
    @LocalState private var progress=0.0
    @LocalState private var recovery=false
    init(renderer:RendererSettings,motionMode:MotionMode,updater:ProductionUpdater){
        self.renderer=renderer
        self.motionMode=motionMode
        self.updater=updater
        let previous=UserDefaults.standard.data(forKey:Self.key)
        let decoded=previous.flatMap{try? Project.read($0)}
        let initial=decoded ?? Project()
        _project=LocalState(initialValue:initial)
        _selected=LocalState(initialValue:initial.live.cam.id)
        _recovery=LocalState(initialValue:previous != nil && decoded==nil)
    }
    var s:Setup {project.live}
    var cameraMode:Binding<Bool> {
        Binding(get:{power.policy.cinematic(s)},set:{choice in
            var scene=s
            power.policy.select(choice,for:&scene)
            if scene != s {stage.wrappedValue=scene}
            powerNote=false
        })
    }
    var monitorScene:Setup {power.policy.frame(s.monitor(mix,mutePracticals:mutePracticals))}
    var selection:Binding<UUID?> {
        Binding(get:{selected},set:{id in
            if let id,s.items.contains(where:{$0.id==id && $0.kind == .camera}),id != s.cam.id {
                stage.wrappedValue.activateCamera(id)
            }
            selected=id
        })
    }
    func selectCamera(_ id:UUID){
        selected=id;pending=nil;expanded=false;search=0
    }
    func focusMonitor(_ depth:Double){
        var next=transport.sample(s)
        transport.live()
        next.setFocusDistance(depth)
        stage.wrappedValue=next
    }
    var stage:Binding<Setup>{
        Binding(get:{project.live},set:{value in
            var next=value
            if next.cam.id != project.live.cam.id {transport.live(reset:true)}
            else if transport.preview {
                // Audition a crop or LUT against the same paused frame.
                var reframed=project.live
                reframed.framing=next.framing
                if next != reframed {transport.live()}
            }
            next.settle(from:project.live)
            project.live=next
        })
    }
    func importObject() {
        let panel=NSOpenPanel()
        if let type=UTType(filenameExtension:"obj"){panel.allowedContentTypes=[type]}
        panel.message="Choose a Y-up Wavefront OBJ. Geometry will be saved with your shot."
        guard panel.runModal() == .OK,let url=panel.url else {return}
        do {
            let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
            guard size<=10_000_000 else {error="Choose an OBJ under 10 MB.";return}
            let source=try String(contentsOf:url,encoding:.utf8)
            let o=try Mesh.read(source,name:url.deletingPathExtension().lastPathComponent,at:s.zones[0].center)
            var copy=s
            copy.items.append(copy.resting(o))
            guard copy.valid else {error="This setup is full. Use up to 180 objects and 60,000 imported triangles.";return}
            stage.wrappedValue=copy;selected=o.id;pending=nil;search=0;expanded=false
        }catch {self.error="Choose a Wavefront OBJ with vertices and faces, up to 20,000 triangles."}
    }
    func handle(_ event:NSEvent)->Bool {
        if event.type == .scrollWheel {
            guard is3D else {return false}
            let dx=event.scrollingDeltaX,dy=event.scrollingDeltaY
            if !event.hasPreciseScrollingDeltas || event.modifierFlags.contains(.option) {
                orbit.zoom=bound(orbit.zoom*exp(dy*(event.hasPreciseScrollingDeltas ? 0.006:0.068)),0.5,4)
            } else {
                orbit.pan=CGSize(width:orbit.pan.width+dx,height:orbit.pan.height+dy)
            }
            return true
        }
        guard event.modifierFlags.intersection([.control,.command]).isEmpty,
              pending==nil,let i=s.items.firstIndex(where:{$0.id==selected}) else {return false}
        var next=s
        let o=s.items[i]
        if event.modifierFlags.contains(.option) {
            guard o.kind.heightRange != nil,event.keyCode==125 || event.keyCode==126 else {return false}
            let inches=event.modifierFlags.contains(.shift) ? 12.0:1.0
            next.adjustHeight(o.id,inches:event.keyCode==126 ? inches : -inches)
            stage.wrappedValue=next
            return true
        }
        let step=event.modifierFlags.contains(.shift) ? 1.0:(snap ? 0.25:1.0/12)
        switch event.keyCode {
        case 51,117:
            if o.kind == .camera {
                guard next.cameras.count>1 else {return false}
                next.removeCamera(o.id)
                selected=next.cam.id
            } else {
                guard !o.kind.fixed else {return false}
                next.items.remove(at:i)
                selected=o.kind == .key ? next.keys.first?.id:nil
            }
        case 123:next.move(o.id,to:o.p+P(-step,0),snap:false)
        case 124:next.move(o.id,to:o.p+P(step,0),snap:false)
        case 125:next.move(o.id,to:o.p+P(0,step),snap:false)
        case 126:next.move(o.id,to:o.p+P(0,-step),snap:false)
        default:return false
        }
        if snap,o.hangs,let idx=next.items.firstIndex(where:{$0.id==o.id}) {
            let placed=next.mounted(next.items[idx])
            next.items[idx]=placed
        }
        stage.wrappedValue=next;return true
    }
    var issues:[String] {s.issues}
    private var working:Shot? {
        guard let workingShot else {return nil}
        return project.shots.first{$0.id==workingShot}
    }
    private func navigate(_ destination:Page) {
        guard !planExporting else {return}
        if destination != .editor {
            transport.pause();pending=nil;largeMonitor=false
        }
        page=destination
    }
    func remember(_ title:String,preview:Bool=false) {
        let source=working
        let trimmed=title.trimmingCharacters(in:.whitespacesAndNewlines)
        let shot=Shot(name:trimmed.isEmpty ? "Shot \(project.shots.count+1)":trimmed,
                      setup:preview ? transport.sample(s):s,sceneID:source?.sceneID,reference:source?.reference)
        project.shots.append(shot)
        workingShot=shot.id;planSelection=shot.id
        if planGroup != .all {planGroup=shot.sceneID.map(ShotGroup.scene) ?? .unassigned}
    }
    private func recall(_ shot:Shot) {
        let previous=orbit
        let samePlan=s.width==shot.setup.width && s.depth==shot.setup.depth && s.rooms==shot.setup.rooms
        use(shot.setup)
        if samePlan {orbit=previous} else {orbit.lit=previous.lit}
        workingShot=shot.id;planSelection=shot.id;showReference=true
        if planGroup != .all && !(planGroup == .planned && shot.sceneID != nil) {
            planGroup=shot.sceneID.map(ShotGroup.scene) ?? .unassigned
        }
        navigate(.editor);showShots=true;expanded=false
    }
    func use(_ scene:Setup,backup:Bool=true){
        transport.live(reset:true);showMoves=false
        project.use(scene,backup:backup)
        workingShot=nil;mix = .all;mutePracticals=false;selected=scene.cam.id;search=0;pending=nil;orbit=Orbit()
    }
    func save(_ png:Bool) {
        guard !exporting else {return}
        if png {transport.pause()}
        let panel=NSSavePanel()
        panel.allowedContentTypes=png ? [.png]:[.json]
        panel.nameFieldStringValue=AppEdition.current.name+(png ? " frame.png":" project.json")
        guard panel.runModal() == .OK,let url=panel.url else{return}
        let current=project
        let frame=power.policy.frame(transport.sample(current.live))
        let stop=StillStop()
        exporting=true
        progress=0
        exportStop=png ? stop:nil
        Task {
            let updates=Task {
                while !Task.isCancelled {
                    progress=stop.progress
                    try await Task.sleep(for:.milliseconds(100))
                }
            }
            defer {updates.cancel();exportStop=nil;exporting=false}
            do {
                if png {
                    let data=try await Task.detached(priority:.utility){try frame.png(stop:stop)}.value
                    guard !stop.cancelled else {return}
                    exportStop=nil
                    try await Task.detached(priority:.utility){try data.write(to:url,options:.atomic)}.value
                } else {
                    try JSONEncoder().encode(current).write(to:url,options:.atomic)
                }
            } catch is CancellationError {
                return
            } catch {self.error=error.localizedDescription}
        }
    }
    func load(){
        let panel=NSOpenPanel();panel.allowedContentTypes=[.json]
        guard panel.runModal() == .OK,let url=panel.url else{return}
        do {
            let data=try Data(contentsOf:url)
            if let saved=try? Project.read(data){
                merge(saved)
            } else {use(try JSONDecoder().decode(Scan.self,from:data).makeSetup())}
        } catch {self.error="Choose a Blocking project or a Blocking Scan JSON file. Check that the scan has at least two walls and fits within 80 × 80 ft."}
    }

    func merge(_ saved:Project) {
        use(saved.live)
        project.mergeRooms(saved.savedRooms ?? [])
        planSelection=project.mergePlan(saved)
        planGroup = .all
        workingShot=planSelection;showReference=true
    }
    func example(_ file:String){
        guard let url=Bundle.main.url(forResource:file,withExtension:"json"),
              let saved=try? Project.read(Data(contentsOf:url)) else {error="Could not load this example.";return}
        merge(saved);showShots=true
        if file=="Studio-loft" {
            showShots=false;is3D=true;orbit=Orbit(yaw:25)
            category = .furniture;catalogQuery=""
            selected=nil;expanded=false
        }
        if file=="Shoot-plan" {
            planGroup = .planned;planTab = .board
            navigate(.shootPlan)
        }
        if file=="Camera-moves" || file=="Cinematography" {
            showMoves=true;showShots=false;expanded=false
            orbit=Orbit(yaw:24,elevation:38,zoom:1.03)
        }
        if file=="Cinematic" {
            orbit=Orbit(yaw:18,elevation:41,zoom:1.07,lit:true)
            selected=s.items.first(where:{$0.response == .mirror})?.id
            expanded=false
        }
        if file=="Lighting-lab" {
            orbit=Orbit(yaw:18,elevation:41,zoom:1.07,lit:true)
            selected=s.items.first(where:{$0.kind == .window})?.id
            expanded=false
        }
        if file=="Practical-lights" {
            orbit=Orbit(yaw:18,elevation:41,zoom:1.07,lit:true)
            selected=s.items.first(where:{$0.kind == .wallTV})?.id
        }
    }
    func restore(_ redo:Bool){
        transport.live(reset:true)
        project=history.restore(project,redo:redo)
        if s.items.contains(where:{$0.id==selected && $0.kind == .camera}) {selected=s.cam.id}
        pending=nil
        if !s.items.contains(where:{$0.id==selected}) {selected=nil}
    }
    private var workspaceMenu:WorkspaceMenu? {
        guard !editingLayout,!showingRooms,!planExporting,!updater.installing,error==nil else {return nil}
        let item=s.items.first{$0.id==selected}
        return WorkspaceMenu(canSave:!exporting,canDuplicate:item.map(s.canDuplicate) ?? false,
                             canRotate:pending?.canTurnBeforePlacement ?? (item?.rotatable==true),canAddCamera:s.canAddCamera,canAddKey:s.items.count<180,
                             active:active,monitor:largeMonitor,cinematic:cameraMode.wrappedValue,perform:perform)
    }
    private func perform(_ action:WorkspaceAction) {
        switch action {
        case .newRoom:
            var clean=s
            clean.rooms=nil
            clean.items=s.items.filter{$0.kind.rig}
            use(clean)
            selected=nil
        case .savedRooms:
            transport.pause();pending=nil;showingRooms=true
        case .livingRoom:use(Setup())
        case .example(let file):example(file)
        case .open:load()
        case .importModel:importObject()
        case .save:save(false)
        case .export:save(true)
        case .duplicate:
            if let o=s.items.first(where:{$0.id==selected}),let id=stage.wrappedValue.duplicate(o){selected=id}
        case .rotate:
            if let pending {if pending.canTurnBeforePlacement {brush.rotate()};return}
            if let i=s.items.firstIndex(where:{$0.id==selected && $0.rotatable}){stage.wrappedValue.quarterTurn(i)}
        case .roomSettings:pending=nil;selected=nil;expanded=false
        case .editRooms:pending=nil;editingLayout=true
        case .addCamera:
            if let id=stage.wrappedValue.addCamera(){selectCamera(id)}
        case .addKey:addKey()
        case .saveShot:remember(name,preview:true);name="";transport.live();showMoves=false;showShots=true
        case .shootPlan:navigate(page == .shootPlan ? .editor:.shootPlan)
        case .onSet:navigate(page == .onSet ? .editor:.onSet)
        case .floorPlan,.room3D:
            guard !planExporting else {return}
            is3D=action == .room3D
            navigate(.editor)
        case .resetView:orbit=Orbit(lit:orbit.lit)
        case .zoomIn:orbit.zoom=min(4,orbit.zoom*1.2)
        case .zoomOut:orbit.zoom=max(0.5,orbit.zoom/1.2)
        case .monitor:largeMonitor.toggle()
        case .cinematic:cameraMode.wrappedValue.toggle()
        }
    }
    private var header:WorkspaceHeader {
        WorkspaceHeader(active:active,
                        canUndo:!history.past.isEmpty,canRedo:!history.future.isEmpty,
                        undo:restore,perform:perform)
    }
    var top:some View {
        header.withActions {
            Button{perform(.saveShot)}label:{Label("Save shot",systemImage:"camera.fill")}
                .buttonStyle(StudioButton(active:true)).help("Save shot (⌘D)")
            if let stop=exportStop {
                HStack(spacing:8){
                    ProgressView(value:progress).progressViewStyle(.linear).frame(width:79)
                    Text(progress>=1 ? "PNG…" : "\(Int(progress*100))%").font(.caption.monospacedDigit())
                    ToolIcon(icon:"xmark.circle.fill",title:"Cancel export"){stop.cancel()}
                }.padding(.leading,10).background(shelfColor,in:RoundedRectangle(cornerRadius:11))
            } else {
                RenderButton(s:stage,cinema:cameraMode,onBattery:power.policy.onBattery)
                Button{perform(.export)}label:{Label(exporting ? "Saving…":"Export",systemImage:"square.and.arrow.up")}
                    .buttonStyle(StudioButton(bold:true)).disabled(exporting)
                    .help("Save the current camera frame as a PNG with all lights (⇧⌘E)")
            }
        }
    }
    var angles:some View {
        VStack(alignment:.leading,spacing:12){
            Text("Find a camera angle").font(.headline)
            Text("Choose the frame width at the subject.").foregroundStyle(soft)
            ForEach([3,5,10,0],id:\.self){ n in
                Button{
                    search=Double(n);pending=nil;showAngles=false
                }label:{
                    HStack{
                        Text(n==0 ? "Clear positions":n==3 ? "Close · 3′ 0″":n==5 ? "Medium · 5′ 0″":"Wide · 10′ 0″")
                        Spacer()
                        if n != 0 {Text("\(s.candidates(span:Double(n)).count) spots").monospacedDigit()}
                    }
                }.buttonStyle(StudioButton(active:search==Double(n),bold:true))
            }
        }.padding(17).frame(width:268)
    }
    var plan:some View {
        VStack(spacing:0){
            ZStack{
                if is3D {
                    Dollhouse(mode:renderer.report?.resolve(motionMode) ?? .cpu,adaptive:motionMode == .automatic,failed:{message in renderer.report?.note=message},
                              measured:{renderer.latest=$0},scene:stage,selection:selection,orbit:$orbit,search:$search,pending:$pending,brush:brush,snap:snap,moves:showMoves ? transport:nil)
                } else {
                    Plan(s:stage,selection:selection,search:$search,pending:$pending,brush:brush,snap:snap,moves:showMoves ? transport:nil)
                }
            }
            .background(StageInput(onEvent:handle).opacity(0.001))
            .overlay(alignment:.top){stageTools}
            .overlay(alignment:.top) {
                if powerNote && power.policy.onBattery && !cameraMode.wrappedValue {
                    Label("On battery · Standard keeps editing smooth and saves power.",systemImage:"leaf.fill")
                        .font(.callout.weight(.medium)).foregroundStyle(mint)
                        .padding(.horizontal,14).padding(.vertical,9)
                        .background(ink.opacity(0.94),in:Capsule()).padding(.top,66)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment:.bottom) {
                if let kind=pending {
                    BuildControls(kind:kind,brush:$brush,cancel:{pending=nil})
                        .padding(.bottom,7).transition(.move(edge:.bottom).combined(with:.opacity))
                }
            }
            .overlay(alignment:.bottomLeading) {
                if pending==nil && !issues.isEmpty {
                    Button{showIssues.toggle()}label:{Label("\(issues.count) to check",systemImage:"exclamationmark.triangle.fill")}
                        .buttonStyle(StudioButton(active:true)).padding(12)
                        .popover(isPresented:$showIssues){
                            VStack(alignment:.leading,spacing:9){
                                ForEach(issues,id:\.self){i in Label(i,systemImage:"exclamationmark.triangle").foregroundStyle(amber)}
                            }.padding()
                        }
                }
            }
        }
    }
    private var stageTools:some View {
        HStack(spacing:0) {
            HStack(spacing:4){
                Button{perform(.editRooms)}label:{Label("Room shape",systemImage:"pentagon")}
                    .buttonStyle(StudioButton(bold:true)).help("Draw a custom set or choose a room shape (⌘L)")
                Button{perform(.savedRooms)}label:{
                    ViewThatFits(in:.horizontal) {
                        Label("Saved rooms",systemImage:"bookmark").fixedSize()
                        Image(systemName:"bookmark")
                    }
                }.buttonStyle(StudioButton(bold:true)).accessibilityLabel("Saved rooms")
                    .help("Save or open a room (⇧⌘S)").layoutPriority(-1)
                Button{snap.toggle()}label:{Label(snap ? "Snap 3″":"Free",systemImage:snap ? "grid":"move.3d")}
                    .buttonStyle(StudioButton(bold:snap)).help("Toggle grid snapping")
                Button{showAngles.toggle()}label:{Label("Find angles",systemImage:"scope")}
                    .buttonStyle(StudioButton(active:search>0)).popover(isPresented:$showAngles){angles}
            }.padding(4).background(ink.opacity(0.9),in:RoundedRectangle(cornerRadius:14))
            Spacer(minLength:8)
            HStack(spacing:6){
                Button{showLightLab.toggle()}label:{Label("Light Lab",systemImage:"sun.max")}
                    .buttonStyle(StudioButton(active:showLightLab,bold:true))
                    .popover(isPresented:$showLightLab,arrowEdge:.bottom){
                        LightLab(s:stage,lit:$orbit.lit){id in
                            selected=id;pending=nil;expanded=false;search=0;showLightLab=false
                        }
                    }
                if is3D {
                    SetLightingToggle(lit:$orbit.lit)
                }
                ToolIcon(icon:expanded ? "arrow.down.right.and.arrow.up.left":"arrow.up.left.and.arrow.down.right",title:expanded ? "Show monitor and controls":"Expand editor"){expanded.toggle()}
            }.fixedSize().padding(4).background(ink.opacity(0.9),in:RoundedRectangle(cornerRadius:14))
        }.padding(12)
    }
    @ViewBuilder var practicalPreview:some View {
        if s.items.contains(where:{($0.practical?.level ?? 0)>0}) {
            Button{mutePracticals.toggle()}label:{
                Image(systemName:mutePracticals || mix == .windows ? "lightbulb.slash":"lightbulb.fill")
                    .foregroundStyle(mutePracticals || mix == .windows ? soft:butter).frame(width:21,height:21)
            }.buttonStyle(.plain).disabled(mix == .windows)
            .help(mutePracticals ? "Restore lamp and TV light in the monitor":"Mute lamp and TV light in the monitor only")
        }
    }
    @ViewBuilder var mixControls:some View {
        if s.items.contains(where:{$0.kind == .window}) {
            HStack(spacing:2) {
                ForEach(MonitorMix.allCases,id:\.self){ mode in
                    Button{mix=mode} label:{
                        Text(mode.rawValue).lineLimit(1).font(.system(size:11,weight:.semibold,design:.rounded))
                            .foregroundStyle(mix==mode ? midnight:soft)
                            .frame(maxWidth:.infinity,minHeight:24)
                            .background(mix==mode ? gold:Color.clear,in:RoundedRectangle(cornerRadius:6))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(mix==mode ? .isSelected:[])
                }
            }.padding(3).background(ink,in:RoundedRectangle(cornerRadius:9))
            .frame(maxWidth:350)
            .help("Monitor comparison only. Saving and exporting use all lights.")
        }
    }
    func addKey(){
        if let id=stage.wrappedValue.addKey() {
            selected=id;pending=nil;expanded=false;search=0
        }
    }
    func shortcut(_ item:Item)->some View {
        Button{selected=item.id;pending=nil}label:{
            HStack(spacing:5){
                Image(systemName:item.kind.symbol)
                if item.kind == .key && s.keys.count>1 {Text(String(s.keys.count))}
            }.frame(maxWidth:.infinity)
        }.buttonStyle(StudioButton(active:selected==item.id)).help(s.name(item))
    }
    var largePreview:some View {
        GeometryReader { geometry in
            let full=geometry.size.width>=810 && geometry.size.height>=490
            VStack(spacing:9){
                HStack(spacing:10){
                    CameraMenu(s:stage,select:selectCamera)
                    FrameButton(s:stage)
                    if full {RenderButton(s:stage,cinema:cameraMode,onBattery:power.policy.onBattery,compact:true)}
                    if full && Setup.zoomRange.contains(s.focal) {
                        Slider(value:stage.focal,in:Setup.zoomRange,step:1).frame(width:100)
                            .accessibilityLabel("Focal length in millimeters")
                    }
                    Text("\(Int(s.focal)) mm").font(.callout.monospacedDigit())
                    Spacer()
                    if full {
                        mixControls
                        practicalPreview
                        ToolIcon(icon:"slider.horizontal.3",title:"Show or hide controls",active:showTools){showTools.toggle()}
                    }
                    ToolIcon(icon:"xmark",title:"Close monitor"){largeMonitor=false}
                }
                Preview(setup:monitorScene,transport:transport,reference:working?.reference,showReference:$showReference,enlarged:true,
                        onHistogram:full && showTools ? {histogram=$0}:nil,onFocus:focusMonitor)
                if full && showTools {
                    HStack(alignment:.top,spacing:15){
                        LensControls(s:stage,wide:true,includeIris:false).frame(width:244)
                        Divider()
                        ExposureControls(s:stage,wide:true).frame(width:262)
                        Divider()
                        VStack(spacing:10){
                            WhiteBalanceControl(s:stage,wide:true)
                            HistogramView(levels:histogram)
                        }
                    }.fixedSize(horizontal:false,vertical:true).font(.system(size:12)).frame(maxWidth:1050)
                    Divider()
                    HStack{
                        Label("Click to focus",systemImage:"viewfinder")
                        Spacer()
                        Text("Tripod  "+feet(s.distance));Spacer()
                        Text("Frame  "+feet(s.span));Spacer()
                        if let light=s.keys.first(where:{$0.id==selected}) ?? s.keys.first {
                            Text(s.name(light)+"  "+feet(s.lightDistance(light))+"   ·   \(Int(s.keyAngle(light).rounded()))°")
                        } else {Text("No key lights")}
                    }.monospacedDigit().font(.caption).foregroundStyle(soft)
                }
            }.padding(.horizontal,full ? 18:9).padding(.vertical,10)
        }.background(ink).tint(butter)
        .focusedSceneValue(\.workspaceMenu,workspaceMenu)
    }
    var side:some View {
        VStack(spacing:10){
            VStack(spacing:8){
                HStack(spacing:5){
                    CameraMenu(s:stage,select:selectCamera)
                    FrameButton(s:stage)
                    practicalPreview
                    Spacer()
                    ViewThatFits(in:.horizontal) {
                        Text(feet(s.span)+"  ·  \(Int(s.focal)) mm").fixedSize()
                        Text("\(Int(s.focal)) mm")
                    }.help("Frame ≈ "+feet(s.span))
                        .font(.caption.monospacedDigit()).foregroundStyle(soft).lineLimit(1)
                    ToolIcon(icon:"arrow.up.left.and.arrow.down.right",title:"Enlarge camera preview"){histogram=nil;largeMonitor=true}
                }.frame(height:22)
                Preview(setup:monitorScene,transport:transport,reference:working?.reference,showReference:$showReference,onFocus:focusMonitor)
                    .aspectRatio(16.0/9,contentMode:.fit)
                mixControls
                HStack{
                    Button{showLens.toggle()} label:{
                        HStack(spacing:5){
                            Image(systemName:"camera.aperture")
                            if s.optics.mode == .sharp {Text("All sharp")}
                            else {
                                Text(LensSettings.label(s.optics.aperture))
                                Text(s.optics.mode == .subject ? "AF":"MF")
                                Text(s.focusPlane.map{feet($0.distance)} ?? "—")
                            }
                            Image(systemName:"chevron.down").font(.caption2)
                        }.monospacedDigit().fontWeight(.semibold).foregroundStyle(butter).contentShape(Rectangle())
                    }.buttonStyle(.plain).help("Aperture and focus · Click the monitor to focus")
                    .popover(isPresented:$showLens,arrowEdge:.leading) {
                        LensControls(s:stage).lineLimit(nil).padding(16).frame(width:308).background(panel)
                    }
                    Spacer()
                    Button{showExposure.toggle()} label:{
                        HStack(spacing:4) {
                            Image(systemName:"plusminus.circle")
                            Text(s.exposureLabel)
                            Text(String(s.cameraSettings.kelvin)+"K").foregroundStyle(soft)
                            Image(systemName:"chevron.down").font(.caption2)
                        }.monospacedDigit().fontWeight(.semibold).foregroundStyle(butter).contentShape(Rectangle())
                    }.buttonStyle(.plain).help("Exposure and white balance")
                        .accessibilityLabel("Exposure and white balance")
                        .popover(isPresented:$showExposure,arrowEdge:.leading) {
                            ExposureControls(s:stage).lineLimit(nil).padding(16).frame(width:308).background(panel)
                        }
                }.font(.caption).lineLimit(1).minimumScaleFactor(0.82)
            }.padding(12).background(panel,in:RoundedRectangle(cornerRadius:17))
            VStack(spacing:0){
                HStack(spacing:2){
                    Button{selected=nil;pending=nil}label:{Image(systemName:"house.fill").frame(maxWidth:.infinity)}
                        .buttonStyle(StudioButton(active:selected==nil)).help("Room and objects")
                    shortcut(s.cam)
                    if let key=s.keys.first(where:{$0.id==selected}) ?? s.keys.first {
                        shortcut(key)
                    } else {
                        Button{addKey()}label:{Text("+ Key").frame(maxWidth:.infinity)}
                            .buttonStyle(StudioButton(bold:true)).disabled(s.items.count>=180).help("Add a key light")
                    }
                    shortcut(s.actor)
                }.padding(5).background(ink,in:RoundedRectangle(cornerRadius:13)).padding(10)
                Inspector(s:stage,selection:selection,cinema:cameraMode,editShape:{perform(.editRooms)})
            }.background(panel,in:RoundedRectangle(cornerRadius:17)).clipShape(RoundedRectangle(cornerRadius:17))
        }.frame(width:308)
    }
    var hint:String {
        if pending?.requiresWallMount==true {return "Choose a wall  ·  Drag up or down in 3D to set height"}
        if let pending {return "Place "+pending.rawValue+"  ·  Click to set down  ·  Esc to cancel"}
        if search>0 {
            let count=s.candidates(span:search).count
            return count==0 ? "No clear spots. Try a wider lens.":"\(count) angles  ·  Choose a green dot to move the R6"
        }
        if let o=s.items.first(where:{$0.id==selected}),o.kind.heightRange != nil {
            return "Drag gold to turn  ·  ⌘R for 90°  ·  ⌥↑ ↓ for height"
        }
        if let o=s.items.first(where:{$0.id==selected}),o.kind.person || !o.kind.fixed {
            if o.kind.person {return "Drag the gold handle to turn  ·  Click or press ⌘R for 90°"}
            if o.kind == .door {return "Adjust door swing in the inspector"}
            if o.wallMounted {return "Drag along a wall  ·  Adjust height in the inspector"}
            if o.kind == .monitor {return "Choose Wall in the inspector to mount this TV"}
            return "Arrows to nudge  ·  ⌘R to rotate  ·  ⇧⌘D to duplicate"
        }
        return is3D ? "Drag to move  ·  Twist to orbit  ·  Scroll to pan  ·  Pinch to zoom":"One-foot grid  ·  Drag objects to move"
    }
    var moveHint:String {
        if s.optics.mode == .sharp {return "Choose Subject or Manual in the monitor to record focus marks."}
        if !s.hasMotion {return "Choose a track and record two marks, or start with a preset."}
        return "Drag to preview   ·   Edit frame to adjust a mark   ·   Live to return"
    }
    private var catalogBar:some View {
        HStack(spacing:5){
            ForEach(Library.Group.allCases,id:\.self){group in
                let active=category==group && catalogQuery.isEmpty
                Button {
                    category=group;catalogQuery="";pending=nil
                }label:{
                    if group == .favorites {
                        Image(systemName:group.icon).foregroundStyle(active ? midnight:coral)
                    } else {
                        Text(group.rawValue).fixedSize()
                    }
                }.buttonStyle(StudioButton(active:active)).accessibilityLabel(group.rawValue)
                    .accessibilityAddTraits(active ? .isSelected:[]).help(group.rawValue)
            }
            Spacer(minLength:0)
            HStack(spacing:5) {
                Image(systemName:"magnifyingglass").foregroundStyle(soft)
                TextField("Find a prop",text:$catalogQuery).textFieldStyle(.plain)
                    .onChange(of:catalogQuery){pending=nil}
                    .onExitCommand{catalogQuery="";pending=nil}
                if !catalogQuery.isEmpty {
                    Button{catalogQuery=""}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain)
                }
            }.padding(.horizontal,9).frame(minWidth:106,idealWidth:158,maxWidth:192).frame(height:30)
                .background(ink,in:RoundedRectangle(cornerRadius:10))
            Button{importObject()}label:{Label("OBJ",systemImage:"square.and.arrow.down")}
                .buttonStyle(StudioButton(bold:true)).help("Import a 3D model")
        }
    }
    var dock:some View {
        VStack(spacing:9) {
            HStack(spacing:5){
                Button{showShots=false;showMoves=false;transport.live()}label:{Label("Build",systemImage:"sofa.fill")}.buttonStyle(StudioButton(active:!showShots && !showMoves))
                Button{showShots=true;showMoves=false;transport.live();pending=nil}label:{Label("Shots  \(project.shots.count)",systemImage:"film")}.buttonStyle(StudioButton(active:showShots))
                Button{showMoves=true;showShots=false;pending=nil;expanded=false;search=0
                    if !s.actorIDs.contains(where:{$0==selected}) {selected=s.cam.id}
                }label:{
                    Label("Moves",systemImage:"point.topleft.down.to.point.bottomright.curvepath")
                }.buttonStyle(StudioButton(active:showMoves))
                if showMoves {
                    Divider().frame(height:17).padding(.horizontal,6)
                    MovePresets(scene:stage,shots:project.shots,transport:transport)
                }
                if showShots,let shot=working,shot.setup != s {
                    Button("Update shot"){
                        if let i=project.shots.firstIndex(where:{$0.id==shot.id}) {project.shots[i].setup=s}
                    }.buttonStyle(StudioButton(bold:true)).help("Replace the setup for "+shot.displayTitle)
                }
                if !showShots && !showMoves {
                    Divider().frame(height:17).padding(.horizontal,6)
                    catalogBar
                } else {
                    Spacer()
                    Text(showMoves ? moveHint:hint).lineLimit(1).truncationMode(.tail).layoutPriority(-1).foregroundStyle(soft).font(.caption)
                }
            }
            if showMoves {MoveTimeline(scene:stage,selection:selection,transport:transport)}
            else if showShots {shots.frame(height:86)}
            else {
                BuildCatalog(kinds:catalogItems,pending:pending,favorites:favorites,star:toggleFavorite,choose:chooseProp,
                             empty:catalogQuery.isEmpty ? "Hover over a piece and click its heart to save it here.":"No matches. Try sofa, plant or lamp.")
                    .disabled(s.items.count>=180)
                    .help(s.items.count>=180 ? "This setup has reached 180 objects":hint)
            }
        }.padding(12).background(shelfColor,in:RoundedRectangle(cornerRadius:17))
    }
    var shots:some View {
        HStack(spacing:15){
            VStack {
                TextField("Name your shot",text:$name).frame(width:145).onSubmit{remember(name);name=""}
                Button("Capture setup"){remember(name);name=""}.buttonStyle(StudioButton(bold:true))
            }
            Divider().frame(height:62)
            if project.shots.isEmpty {Text("Save your first shot to compare camera and lighting setups.").foregroundStyle(soft)}
            ScrollView(.horizontal,showsIndicators:false){
                LazyHStack(spacing:10){
                    ForEach(project.shots){shot in
                        Button{recall(shot)}label:{
                            ShotTile(name:shot.displayTitle,active:shot.setup==s && (working==nil || workingShot==shot.id),
                                     setup:power.policy.frame(shot.setup,thumbnail:true))
                        }
                            .buttonStyle(.plain).contextMenu{
                                Button("Show in Shoot Plan"){
                                    navigate(.shootPlan);planGroup = .all;planSelection=shot.id
                                    if planTab == .kit {planTab = .board}
                                }
                                Button("Remove saved shot",role:.destructive){project.shots.removeAll{$0.id==shot.id}}
                            }
                    }
                }
            }
        }
    }
    private var editor:some View {
        VStack(spacing:0){
            top
            HStack(spacing:12){
                plan
                if !expanded {side}
            }.padding(.horizontal,15)
            dock.padding(15)
        }.background(ink)
        .overlayPreferenceValue(BlockedDrop.self){blocked in
            if let blocked {BlockedDropView(drop:blocked).allowsHitTesting(false)}
        }
        .environmentObject(shelfDrag)
        .onReceive(shelfDrag.$sample.map { $0?.kind }.removeDuplicates()) { kind in
            if kind?.requiresWallMount==true {orbit.walls=true}
        }
        .onExitCommand{shelfDrag.cancel(untilRelease:true);pending=nil;search=0}
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didResignActiveNotification)){_ in shelfDrag.cancel()}
    }
    private var canRestart:Bool {
        !editingLayout && !showingRooms && !exporting && !planExporting && !transport.playing && error==nil && project.live.valid
    }
    private func saveForRestart()throws {
        if let window=NSApp.keyWindow,window.firstResponder is NSTextView,!window.makeFirstResponder(nil) {
            throw CocoaError(.userCancelled)
        }
        guard canRestart else {throw CocoaError(.userCancelled)}
        UserDefaults.standard.set(try JSONEncoder().encode(project),forKey:Self.key)
    }
    var body:some View {
        Group {
            if page == .onSet {
                OnSet(project:$project,group:$planGroup,selected:$planSelection,header:header,
                      back:{navigate(.editor)},open:recall)
            } else if page == .shootPlan {
                ShootPlanner(project:$project,group:$planGroup,selected:$planSelection,exporting:$planExporting,
                             policy:power.policy,header:header,tab:$planTab,back:{navigate(.editor)},open:recall)
            } else {editor}
        }.focusedSceneValue(\.workspaceMenu,workspaceMenu)
        .safeAreaInset(edge:.top,spacing:0) {
            if !updater.idle {UpdateStatus(updater:updater,canRestart:canRestart,save:saveForRestart)}
        }
        .disabled(updater.installing)
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in power.refresh()}
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.didWakeNotification)){_ in power.refresh()}
        .task(id:power.policy.onBattery) {
            powerNote=power.policy.onBattery
            guard powerNote else {return}
            do {try await Task.sleep(for:.seconds(6))} catch {return}
            withAnimation(.easeOut(duration:0.25)){powerNote=false}
        }
        .sheet(isPresented:$editingLayout){
            LayoutEditor(s){next in
                stage.wrappedValue=next;orbit=Orbit(lit:orbit.lit);selected=nil;search=0
            }
        }
        .sheet(isPresented:$showingRooms) {
            SavedRooms(project:$project){scene in
                use(scene,backup:false)
                showShots=false
            }
        }
        .background {MonitorHost(visible:$largeMonitor,content:largePreview).frame(width:0,height:0)}
        .onDisappear {transport.live()}
        .onChange(of:project){old,new in
            if !new.live.items.contains(where:{$0.kind == .window}) {mix = .all}
            if !new.live.items.contains(where:{($0.practical?.level ?? 0)>0}) {mutePracticals=false}
            if is3D,let panel=new.live.items.first(where:{$0.id==selected && $0.wallMounted}),
               old.live.items.contains(where:{$0.id==panel.id && !$0.wallMounted}) {
                orbit.walls=true
                if orbit.hides(panel,in:new.live) || P(0,1).rotate(panel.yaw*rad).dot(orbit.direction)<0.1 {
                    orbit.yaw=panel.yaw+25
                }
            }
            history.record(old,new,now:ProcessInfo.processInfo.systemUptime,gesture:NSEvent.pressedMouseButtons != 0)
            if let data=try? JSONEncoder().encode(project),project.live.valid {
                UserDefaults.standard.set(data,forKey:Self.key)
            }
        }
        .task {
            guard let current=LocalUpdate.current else {return}
            let app=LocalUpdate.appURL
            var lastAttempt=current
            while !Task.isCancelled {
                do {try await Task.sleep(for:.seconds(2))} catch {return}
                guard let installed=LocalUpdate.installedID(at:app),installed != lastAttempt,
                      canRestart,NSApp.modalWindow==nil,NSEvent.pressedMouseButtons==0 else {continue}
                if let window=NSApp.keyWindow,window.firstResponder is NSTextView {
                    _=window.makeFirstResponder(nil)
                    continue
                }
                lastAttempt=installed
                do {
                    try saveForRestart()
                    try await LocalUpdate.openReplacement()
                    NSApp.terminate(nil)
                } catch { self.error="Could not reopen Blocking Dev. Your current window is still open. "+error.localizedDescription }
            }
        }
        .onAppear{
            renderer.compare()
            if recovery {
                UserDefaults.standard.set(UserDefaults.standard.data(forKey:Self.key),forKey:"blocking.recovery.\(Date().timeIntervalSince1970)")
                error="The last workspace could not be read. A recovery copy was kept in preferences."
            }
        }
        .alert(AppEdition.current.name,isPresented:Binding(get:{error != nil},set:{if !$0 {error=nil}})){
            Button("OK"){error=nil}
        }message:{Text(error ?? "")}
    }
}

// Equal space on each side keeps the tabs in the same place when the
// editor's camera controls change to the planner's playback controls.
@MainActor struct WorkspaceHeader {
    let active:WorkspaceAction
    let canUndo:Bool,canRedo:Bool
    let undo:(Bool)->Void
    let perform:(WorkspaceAction)->Void

    func withActions<Actions:View>(@ViewBuilder _ actions:()->Actions)->some View {
        HStack(spacing:10) {
            HStack(spacing:9) {
                Group {
                    if AppEdition.current == .dev {
                        Text("DEV").font(.system(size:12,weight:.heavy,design:.rounded))
                    } else {
                        Image(systemName:"cube.fill").font(.system(size:19,weight:.bold))
                    }
                }.foregroundStyle(midnight).frame(width:35,height:35)
                    .background(AppEdition.current == .dev ? devAqua:gold,in:RoundedRectangle(cornerRadius:11))
                    .accessibilityHidden(true)
                Text("Blocking").font(.system(size:19,weight:.bold,design:.rounded))
                    .accessibilityLabel(AppEdition.current.name)
                Divider().frame(height:20).padding(.horizontal,4)
                ToolIcon(icon:"arrow.uturn.backward",title:"Undo"){undo(false)}
                    .disabled(!canUndo).keyboardShortcut("z")
                ToolIcon(icon:"arrow.uturn.forward",title:"Redo"){undo(true)}
                    .disabled(!canRedo).keyboardShortcut("z",modifiers:[.command,.shift])
            }.frame(maxWidth:.infinity,alignment:.leading)
            HStack(spacing:3) {
                tab(.floorPlan,"Floor plan","square.grid.2x2","⌘1")
                tab(.room3D,"3D room","cube","⌘2")
                tab(.shootPlan,"Shoot plan","movieclapper","⌘3")
                tab(.onSet,"On set","checklist","⌘4")
            }.padding(4).background(shelfColor,in:RoundedRectangle(cornerRadius:13))
                .accessibilityElement(children:.contain).accessibilityLabel("Workspaces")
            HStack(spacing:8){actions()}.fixedSize(horizontal:true,vertical:false)
                .frame(maxWidth:.infinity,alignment:.trailing)
        }.padding(.horizontal,18).frame(height:64)
    }

    private func tab(_ action:WorkspaceAction,_ label:String,_ icon:String,_ shortcut:String)->some View {
        Button {
            // Clicking the current tab stays put. The keyboard shortcut for
            // either shoot workspace can still toggle back to the previous editor view.
            if active != action {perform(action)}
        } label:{
            HStack(spacing:6) {
                Image(systemName:icon)
                Text(label)
            }.fixedSize().frame(minWidth:68)
        }.buttonStyle(StudioButton(active:active==action))
            .accessibilityAddTraits(active==action ? .isSelected:[])
            .help(label+" ("+shortcut+")")
    }
}

// Read the view binding here so rotating the set does not invalidate
// the inspector, project warnings and shot shelf on every mouse event.
private struct SetLightingToggle:View {
    @Binding var lit:Bool
    var body:some View {
        Button{lit.toggle()}label:{Label("Set lighting",systemImage:lit ? "lightbulb.fill":"lightbulb")}
            .buttonStyle(StudioButton(active:lit,bold:true))
            .help("Switch between the room's lights and even lighting for editing")
    }
}
