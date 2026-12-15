import SwiftUI
import UniformTypeIdentifiers

struct ShootPlanner:View {
    @Binding var project:Project
    @Binding var group:ShotGroup
    @Binding var selected:UUID?
    @Binding var exporting:Bool
    let policy:RenderPolicy
    let history:History
    let undo:(Bool)->Void
    let back:()->Void
    let open:(Shot)->Void

    private enum Tab:String,CaseIterable {
        case board="Storyboard",list="Shot list",kit="Equipment"
        var icon:String {
            switch self {case .board:return "rectangle.grid.2x2";case .list:return "list.bullet";case .kit:return "bag"}
        }
    }
    @LocalState private var tab=Tab.board
    @LocalState private var showPlayer=false
    @LocalState private var naming=false
    @LocalState private var renameID:UUID?
    @LocalState private var title=""
    @LocalState private var error:String?
    @LocalState private var task:Task<Void,Never>?
    @LocalState private var progress=0.0
    @LocalState private var output=PlanOutput.boards
    @LocalState private var target:UUID?
    @LocalState private var folderTarget:ShotGroup?

    private var scenes:[ShootScene] {project.scenes ?? []}
    private var current:ShotGroup {
        if group == .planned,scenes.isEmpty {return .all}
        if let id=group.id,!scenes.contains(where:{$0.id==id}) {return .all}
        return group
    }
    private var scope:String {
        switch current {
        case .all:return "All shots"
        case .planned:return "All scenes"
        case .unassigned:return "Unassigned"
        case .scene(let id):return scenes.first{$0.id==id}?.name ?? "Scene"
        }
    }
    private func choose(_ next:ShotGroup) {
        group=next
        let sequence=ShotSequence(project,group:next)
        if !sequence.clips.contains(where:{$0.id==selected}) {selected=sequence.clips.first?.id}
    }
    private func assign(_ id:UUID,_ scene:UUID?) {
        project.assign(id,to:scene)
        selected=id
        if current != .all {group=scene.map(ShotGroup.scene) ?? .unassigned}
    }
    private func sceneEditor(_ scene:ShootScene?=nil) {
        renameID=scene?.id
        title=scene?.name ?? ""
        naming=true
    }
    private func commitScene() {
        let trimmed=title.trimmingCharacters(in:.whitespacesAndNewlines)
        if let renameID,let i=scenes.firstIndex(where:{$0.id==renameID}) {
            if !trimmed.isEmpty {project.scenes?[i].name=trimmed}
        } else {
            let id=project.addScene(trimmed)
            choose(.scene(id))
        }
    }
    private func drop(_ values:[String],into destination:ShotGroup)->Bool {
        guard let str=values.first,let id=UUID(uuidString:str),project.shots.contains(where:{$0.id==id}) else {return false}
        assign(id,destination.id)
        return true
    }
    private func addShot() {
        if current == .planned {sceneEditor();return}
        let shot=Shot(name:"Shot \(project.shots.count+1)",setup:project.live,sceneID:current.id)
        project.shots.append(shot)
        selected=shot.id
        if tab == .kit {tab = .board}
    }

    private func export(_ kind:PlanOutput,_ sequence:ShotSequence) {
        guard !exporting,!sequence.clips.isEmpty else {return}
        let save=NSSavePanel()
        save.allowedContentTypes=kind == .movie ? [.quickTimeMovie]:[.pdf]
        save.nameFieldStringValue=kind.filename
        guard save.runModal() == .OK,let url=save.url else {return}
        let kit=project.kit
        output=kind;progress=0;exporting=true
        task=Task {
            defer {task=nil;exporting=false}
            do {
                let worker=Task.detached(priority:.utility) {
                    try await kind.write(sequence,kit:kit,to:url){fraction in
                        Task { @MainActor in progress=fraction }
                    }
                }
                try await withTaskCancellationHandler {
                    try await worker.value
                } onCancel:{worker.cancel()}
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } catch is CancellationError {
                return
            } catch {self.error=error.localizedDescription}
        }
    }
    private func toolbar(_ seq:ShotSequence)->some View {
        HStack(spacing:7) {
            Button(action:back){Label("Editor",systemImage:"chevron.left")}.buttonStyle(StudioButton(bold:true))
            Text("Shoot plan").font(.system(size:19,weight:.bold,design:.rounded)).padding(.leading,6)
            ToolIcon(icon:"arrow.uturn.backward",title:"Undo"){undo(false)}
                .disabled(history.past.isEmpty).keyboardShortcut("z")
            ToolIcon(icon:"arrow.uturn.forward",title:"Redo"){undo(true)}
                .disabled(history.future.isEmpty).keyboardShortcut("z",modifiers:[.command,.shift])
            Spacer()
            HStack(spacing:3){
                ForEach(Tab.allCases,id:\.self){type in
                    Button{tab=type}label:{Label(type.rawValue,systemImage:type.icon)}
                        .buttonStyle(StudioButton(active:type==tab))
                }
            }.padding(4).background(shelfColor,in:RoundedRectangle(cornerRadius:13))
            Spacer()
            Button{showPlayer=true}label:{Label("Play",systemImage:"play.fill")}
                .buttonStyle(StudioButton(bold:true)).disabled(seq.clips.isEmpty)
            Menu {
                ForEach(PlanOutput.allCases,id:\.self) {kind in
                    Button(kind.rawValue+"…"){export(kind,seq)}
                }
            }label:{Label("Export",systemImage:"square.and.arrow.up")}
                .menuStyle(.borderlessButton).fixedSize().padding(.horizontal,12).frame(height:32)
                .background(raised,in:RoundedRectangle(cornerRadius:10)).disabled(seq.clips.isEmpty)
                .help("Export the selected scene or all shots")
        }.padding(.horizontal,18).frame(height:65)
    }
    private func folder(_ choice:ShotGroup,_ title:String,_ symbol:String,_ count:Int)->some View {
        let active=choice==current
        return Button{choose(choice)}label:{
            HStack(spacing:8){
                Image(systemName:symbol).frame(width:14)
                Text(title).lineLimit(1)
                Spacer()
                Text(String(count)).monospacedDigit().opacity(0.78)
            }.frame(maxWidth:.infinity)
        }.buttonStyle(StudioButton(active:active)).help(title)
            .overlay {if folderTarget==choice {RoundedRectangle(cornerRadius:10).stroke(butter,lineWidth:2)}}
    }
    private func sceneRow(_ scene:ShootScene,_ i:Int,_ count:Int)->some View {
        folder(.scene(scene.id),scene.name,"film",count)
            .dropDestination(for:String.self){values,_ in drop(values,into:.scene(scene.id))}
                isTargeted:{over in folderTarget=over ? .scene(scene.id):nil}
            .contextMenu {
                Button("Rename Scene…"){sceneEditor(scene)}
                Button("Move Scene Up"){project.scenes?.swapAt(i,i-1)}.disabled(i==0)
                Button("Move Scene Down"){project.scenes?.swapAt(i,i+1)}.disabled(i+1==scenes.count)
                Divider()
                Button("Remove Scene and Keep Shots",role:.destructive){
                    project.removeScene(scene.id)
                    if group.id==scene.id {choose(.unassigned)}
                }
            }
    }
    private var sidebar:some View {
        let counts=Dictionary(grouping:project.shots,by:\.sceneID).mapValues(\.count)
        return VStack(alignment:.leading,spacing:10) {
            LabelCap("Shoot plan").padding(.leading,9)
            folder(.all,"All shots","square.stack",project.shots.count)
            if !scenes.isEmpty {
                folder(.planned,"All scenes","film.stack",project.shots.count-(counts[nil] ?? 0))
            }
            folder(.unassigned,"Unassigned","tray",counts[nil] ?? 0)
                .dropDestination(for:String.self){values,_ in drop(values,into:.unassigned)}
                    isTargeted:{over in folderTarget=over ? .unassigned:nil}
            Divider()
            HStack {
                LabelCap("Scenes").padding(.leading,9)
                Spacer()
                ToolIcon(icon:"plus",title:"New scene"){sceneEditor()}
            }
            ScrollView {
                VStack(spacing:4) {
                    ForEach(Array(scenes.enumerated()),id:\.element.id) {i,scene in
                        sceneRow(scene,i,counts[scene.id] ?? 0)
                    }
                    Button{sceneEditor()}label:{Label("New scene",systemImage:"plus")}
                        .buttonStyle(StudioButton(bold:true)).padding(.top,6)
                }
            }
            Text("Drag shots onto a scene. Right-click a scene to rename or reorder it.")
                .font(.caption).foregroundStyle(soft).padding(7)
        }.padding(.vertical,17).padding(.horizontal,10).frame(width:188)
            .background(shelfColor,in:RoundedRectangle(cornerRadius:16))
    }
    private func heading(_ sequence:ShotSequence)->some View {
        let filmed=sequence.clips.filter{$0.shot.filmed==true}.count
        return HStack {
            VStack(alignment:.leading,spacing:5){
                Text(scope).font(.system(size:19,weight:.bold,design:.rounded)).lineLimit(1)
                Text(String(format:"%d of %d filmed   ·   %.1f s",filmed,sequence.clips.count,sequence.duration))
                    .font(.callout).foregroundStyle(soft).monospacedDigit()
            }
            Spacer()
            Button(action:addShot){Label(current == .planned ? "New scene":"Capture setup",systemImage:"plus")}.buttonStyle(StudioButton(bold:true))
                .help(current == .planned ? "Create a scene":"Save the current editor setup in this scene")
        }.padding(.horizontal,3).padding(.top,7)
    }
    private func tile(_ clip:ShotSequence.Clip,active:Bool)->some View {
        let shot=clip.shot
        return PlanTile(clip:clip,setup:policy.frame(shot.sample(0),thumbnail:true),list:tab == .list,active:active,
                        short:!project.kit.missing(for:shot).isEmpty)
            .contentShape(Rectangle())
            .onTapGesture(count:2){open(shot)}
            .onTapGesture{selected=clip.id}
            .accessibilityAddTraits(.isButton)
            .accessibilityAction{selected=clip.id}
            .contextMenu {
                Button("Open in Editor"){open(shot)}
                Menu("Move to Scene"){
                    Button("Unassigned"){assign(shot.id,nil)}
                    ForEach(scenes){scene in Button(scene.name){assign(shot.id,scene.id)}}
                }
                Button("Duplicate Shot"){
                    var copy=shot;copy.id=UUID();copy.name+=" copy";copy.filmed=nil
                    project.shots.append(copy);selected=copy.id
                }
                Button("Remove Shot",role:.destructive){project.shots.removeAll{$0.id==shot.id}}
            }
            .draggable(shot.id.uuidString) {
                Label(shot.displayTitle,systemImage:"film").lineLimit(1).frame(maxWidth:230)
                    .padding(10).foregroundStyle(ink).background(butter,in:RoundedRectangle(cornerRadius:10))
            }
            .overlay(alignment:.leading){if target==clip.id {Capsule().fill(butter).frame(width:4)}}
            .dropDestination(for:String.self){values,_ in
                guard let str=values.first,let id=UUID(uuidString:str),project.shots.contains(where:{$0.id==id}) else {return false}
                project.move(id,before:clip.id)
                selected=id
                return true
            }isTargeted:{over in target=over ? clip.id:nil}
    }
    private func browser(_ sequence:ShotSequence,_ active:ShotSequence.Clip?)->some View {
        VStack(spacing:14) {
            heading(sequence)
            if tab == .kit {
                GearList(kit:$project.kit,sequence:sequence)
            } else if sequence.clips.isEmpty {
                VStack(spacing:12) {
                    Image(systemName:"rectangle.stack.badge.plus").font(.system(size:32)).foregroundStyle(butter)
                    Text("Plan your first shot").font(.title3.weight(.semibold))
                    Text("Capture the editor setup here, or move saved shots from All shots into this scene.")
                        .foregroundStyle(soft).multilineTextAlignment(.center).frame(maxWidth:320)
                    Button(current == .planned ? "New scene":"Capture setup",action:addShot).buttonStyle(StudioButton(active:true))
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            } else {
                ScrollViewReader {scroll in
                    ScrollView {
                        LazyVGrid(columns:tab == .list ? [GridItem(.flexible())]:[GridItem(.adaptive(minimum:230),spacing:13)],spacing:12) {
                            ForEach(sequence.clips) {clip in tile(clip,active:clip.id==active?.id).id(clip.id)}
                        }.padding(3)
                    }.onChange(of:selected) {_,id in if let id {scroll.scrollTo(id)}}
                }
                Text("Drag a shot before another to reorder   ·   Double-click to open")
                    .font(.caption).foregroundStyle(soft)
            }
        }
    }
    private func detail(_ clip:ShotSequence.Clip)->some View {
        let id=clip.id
        let siblings=project.shots.filter{$0.sceneID==clip.shot.sceneID}
        let shot=Binding<Shot>(get:{project.shots.first{$0.id==id} ?? clip.shot},set:{value in
            if let i=project.shots.firstIndex(where:{$0.id==id}) {project.shots[i]=value}
        })
        return ShotDetails(shot:shot,kit:project.kit,scenes:scenes,number:clip.indexLabel,
                           first:siblings.first?.id==id,last:siblings.last?.id==id,
                           shift:{project.shift(id,by:$0)},assign:{assign(id,$0)},open:{open(shot.wrappedValue)})
            .id(id)
    }
    var body:some View {
        let seq=ShotSequence(project,group:current)
        let active=seq.clips.first{$0.id==selected} ?? seq.clips.first
        ZStack {
            VStack(spacing:0){
                toolbar(seq)
                HStack(spacing:16){
                    sidebar
                    browser(seq,active)
                    if tab != .kit,let active {detail(active)}
                }.padding(.horizontal,15).padding(.bottom,15)
            }.disabled(exporting || showPlayer)
            if showPlayer {
                SequencePlayer(sequence:seq){showPlayer=false}
            }
            if exporting {
                Color.black.opacity(0.55)
                VStack(spacing:15){
                    Text("Exporting "+output.rawValue).font(.headline)
                    ProgressView(value:progress).progressViewStyle(.linear)
                    Button("Cancel"){task?.cancel()}.buttonStyle(StudioButton(bold:true))
                }.padding(24).frame(width:330).background(shelfColor,in:RoundedRectangle(cornerRadius:16))
            }
        }.background(ink)
        .onExitCommand {
            if showPlayer {showPlayer=false}
            else if !exporting {back()}
        }
        .alert(renameID==nil ? "New scene":"Rename scene",isPresented:$naming) {
            TextField("Scene name",text:$title)
            Button("Cancel",role:.cancel){}
            Button(renameID==nil ? "Create":"Rename",action:commitScene)
        }
        .alert("Export failed",isPresented:Binding(get:{error != nil},set:{if !$0 {error=nil}})) {
            Button("OK"){error=nil}
        }message:{Text(error ?? "")}
    }
}
