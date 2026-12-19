import SwiftUI
import UniformTypeIdentifiers

struct OnSet:View {
    @Binding var project:Project
    @Binding var group:ShotGroup
    @Binding var selected:UUID?
    let header:WorkspaceHeader
    let back:()->Void
    let open:(Shot)->Void
    @LocalState private var error:String?

    private var scenes:[ShootScene] {project.scenes ?? []}
    private var current:ShotGroup {group.resolved(in:scenes)}
    private func export(_ sequence:ShotSequence) {
        let panel=NSSavePanel()
        panel.allowedContentTypes=[.commaSeparatedText]
        panel.nameFieldStringValue=AppEdition.current.name+" – "+current.title(in:scenes).replacingOccurrences(of:"/",with:"-")+" – Takes.csv"
        guard panel.runModal() == .OK,let url=panel.url else {return}
        do {try sequence.takeCSV().write(to:url,atomically:true,encoding:.utf8)}
        catch {self.error=error.localizedDescription}
    }
    private func queue(_ sequence:ShotSequence,_ active:UUID?)->some View {
        let clips=sequence.clips
        let filmed=clips.filter{$0.shot.filmed==true}.count
        return VStack(alignment:.leading,spacing:12) {
            LabelCap("Shot queue")
            Menu {
                Button("All shots"){group = .all}
                if !scenes.isEmpty {
                    Button("All scenes"){group = .planned}
                    Button("Unassigned"){group = .unassigned}
                    Divider()
                    ForEach(scenes){scene in Button(scene.name){group = .scene(scene.id)}}
                }
            }label:{Text(current.title(in:scenes)).lineLimit(1)}
            .frame(maxWidth:.infinity).disabled(scenes.isEmpty)
            HStack {
                Text("\(filmed) of \(clips.count) filmed").fontWeight(.medium)
                Spacer()
                if filmed==clips.count,filmed>0 {Image(systemName:"checkmark.seal.fill").foregroundStyle(mint)}
            }.foregroundStyle(soft)
            GeometryReader {geo in
                Capsule().fill(raised).overlay(alignment:.leading){
                    Capsule().fill(mint).frame(width:geo.size.width*CGFloat(filmed)/CGFloat(max(1,clips.count)))
                }
            }.frame(height:5)
            ScrollViewReader {scroll in
                ScrollView {
                    LazyVStack(spacing:4) {
                        ForEach(clips){clip in queueRow(clip,active==clip.id).id(clip.id)}
                    }
                }.onChange(of:active,initial:true){_,id in if let id {scroll.scrollTo(id)}}
            }
        }.padding(14).frame(width:211).background(shelfColor,in:RoundedRectangle(cornerRadius:16))
    }
    private func queueRow(_ clip:ShotSequence.Clip,_ active:Bool)->some View {
        let done=clip.shot.filmed==true
        return Button {selected=clip.id}label:{
            HStack(spacing:8) {
                Text(clip.indexLabel).monospacedDigit().fontWeight(.bold).foregroundStyle(active ? butter:soft)
                VStack(alignment:.leading,spacing:4) {
                    Text(clip.shot.displayTitle).fontWeight(.semibold).lineLimit(2)
                    Text(clip.scene).font(.caption).foregroundStyle(soft).lineLimit(1)
                }.frame(maxWidth:.infinity,alignment:.leading)
                if done {Image(systemName:"checkmark.circle.fill").foregroundStyle(mint).accessibilityLabel("Filmed")}
                else if !clip.shot.takes.isEmpty {
                    Text("\(clip.shot.takes.count)").font(.caption.bold()).foregroundStyle(aqua)
                        .help("Takes logged")
                }
            }.padding(10).background(active ? raised:.clear,in:RoundedRectangle(cornerRadius:10))
                .overlay(alignment:.leading){if active {Capsule().fill(butter).frame(width:3,height:24)}}
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected:[])
    }
    private func station(_ clip:ShotSequence.Clip,_ seq:ShotSequence)->some View {
        let previous=clip.number>1 ? seq.clips[clip.number-2]:nil
        let shot=Binding<Shot>(get:{project.shots.first{$0.id==clip.id} ?? clip.shot},set:{value in
            if let i=project.shots.firstIndex(where:{$0.id==clip.id}) {project.shots[i]=value}
        })
        let next=seq.nextUnfilmed(after:clip.id)
        return TakeStation(shot:shot,number:clip.indexLabel,previous:previous,
                           missing:project.kit.missing(for:clip.shot),canAdvance:next != nil,
                           advance:{if let next {selected=next.id}},report:{error=$0})
            .id(clip.id)
    }
    var body:some View {
        let sequence=ShotSequence(project,group:current)
        let active=sequence.clips.first{$0.id==selected} ?? sequence.clips.first{$0.shot.filmed != true} ?? sequence.clips.first
        VStack(spacing:0){
            header.withActions {
                Button {if let active {open(active.shot)}}label:{Label("Open in editor",systemImage:"cube")}
                    .buttonStyle(StudioButton()).disabled(active==nil)
                Button {export(sequence)}label:{Label("Export log",systemImage:"square.and.arrow.up")}
                    .buttonStyle(StudioButton(bold:true)).help("Export takes in this queue as CSV")
                    .disabled(!sequence.clips.contains{!$0.shot.takes.isEmpty})
            }
            HStack(spacing:14) {
                queue(sequence,active?.id)
                if let active {station(active,sequence)}
                else {
                    VStack(spacing:12) {
                        Image(systemName:"movieclapper").font(.largeTitle).foregroundStyle(butter)
                        Text(project.shots.isEmpty ? "Save your first shot":"No shots in this queue").font(.title2.bold())
                        Text("Choose a saved setup to check your marks and log takes.").foregroundStyle(soft)
                        if project.shots.isEmpty {
                            Button("Save current setup"){header.perform(.saveShot)}.buttonStyle(StudioButton(active:true))
                        } else {
                            Button("Show all shots"){group = .all}.buttonStyle(StudioButton(active:true))
                        }
                        Button("Open shoot plan"){header.perform(.shootPlan)}.buttonStyle(StudioButton(bold:true))
                    }.frame(maxWidth:.infinity,maxHeight:.infinity)
                }
            }.padding(.horizontal,15).padding(.bottom,15)
        }.background(ink)
            .onChange(of:active?.id,initial:true){_,id in if let id {selected=id}}
            .onExitCommand(perform:back)
            .alert("Couldn’t complete file operation",isPresented:Binding(get:{error != nil},set:{if !$0 {error=nil}})){
                Button("OK"){error=nil}
            }message:{Text(error ?? "")}
    }
}

private struct TakeStation:View {
    @Binding var shot:Shot
    let number:String
    let previous:ShotSequence.Clip?
    let missing:[String]
    let canAdvance:Bool
    let advance:()->Void
    let report:(String)->Void
    @LocalState private var selectedTake:UUID?
    @LocalState private var changesOnly=false
    @LocalState private var endFrame=false
    @LocalState private var deleting:LoggedTake?

    private var current:LoggedTake? {shot.takes.first{$0.id==selectedTake} ?? shot.takes.last}
    private var filmed:Bool {shot.filmed==true}
    private func takeBinding(_ take:LoggedTake)->Binding<LoggedTake> {
        Binding(get:{shot.takes.first{$0.id==take.id} ?? take},set:{updated in
            if let i=shot.takes.firstIndex(where:{$0.id==take.id}) {shot.takeLog?.entries[i]=updated}
        })
    }
    private var title:some View {
        HStack(spacing:9) {
            Text(number).foregroundStyle(butter).monospacedDigit()
            Text(shot.displayTitle).lineLimit(1).help(shot.displayTitle)
            Spacer()
            if shot.moving {
                Button(endFrame ? "End frame":"Start frame"){endFrame.toggle();changesOnly=false}
                    .buttonStyle(StudioButton(bold:true)).help("Switch between the first and last marks")
            }
        }.font(.system(size:20,weight:.bold,design:.rounded)).frame(height:34)
    }
    private func cueRow(_ name:String,_ value:String,_ old:String?=nil)->some View {
        HStack(alignment:.top,spacing:8){
            Text(name).fontWeight(.semibold).foregroundStyle(aqua).lineLimit(2).frame(width:83,alignment:.leading).help(name)
            VStack(alignment:.leading,spacing:3) {
                if let old {Text("Was  "+old).foregroundStyle(soft)}
                Text(value)
            }.frame(maxWidth:.infinity,alignment:.leading)
        }.font(.system(size:12,design:.rounded)).monospacedDigit().fixedSize(horizontal:false,vertical:true)
    }
    private func setupCard(_ setup:Setup)->some View {
        VStack(alignment:.leading,spacing:10) {
            HStack(spacing:3) {
                Button("Setup"){changesOnly=false}.buttonStyle(StudioButton(active:!changesOnly))
                if let previous {
                    Button("Changes from "+previous.indexLabel){changesOnly=true;endFrame=false}
                        .buttonStyle(StudioButton(active:changesOnly)).help("From the end of "+previous.shot.displayTitle+" to this shot’s start")
                }
                Spacer()
                Image(systemName:"ruler").foregroundStyle(soft)
                    .help("From the plan’s top left, X runs right and Y runs down. H is height above the floor.")
            }
            ScrollView {
                VStack(alignment:.leading,spacing:10) {
                    if let notes=shot.notes,!notes.isEmpty {
                        Text(notes).fontWeight(.medium).fixedSize(horizontal:false,vertical:true)
                    }
                    if !missing.isEmpty {
                        Label("Missing  "+missing.joined(separator:", "),systemImage:"bag").foregroundStyle(butter)
                    }
                    ForEach(Array(setup.issues.enumerated()),id:\.offset){_,issue in
                        Label(issue,systemImage:"exclamationmark.triangle").foregroundStyle(amber)
                    }
                    if changesOnly,let previous {
                        let changes=SetChange.between(previous.shot,shot)
                        if changes.isEmpty {Label("Same setup as the previous shot",systemImage:"checkmark.circle").foregroundStyle(mint)}
                        ForEach(changes){change in
                            cueRow(change.title,change.after.map{(change.before==nil ? "Add  ":"")+$0} ?? "Remove",change.before)
                        }
                    } else {
                        ForEach(setup.setCues){cue in cueRow(cue.title,cue.value)}
                        if shot.moving {
                            LabelCap("Timed marks")
                            ForEach(shot.timedCues){cue in cueRow(cue.title,cue.value)}
                        }
                    }
                }.frame(maxWidth:.infinity,alignment:.leading).padding(.trailing,7)
            }.id(changesOnly)
        }.padding(14).background(shelfColor,in:RoundedRectangle(cornerRadius:16))
    }
    private func monitor(_ setup:Setup)->some View {
        GeometryReader {geo in
            VStack(spacing:12){
                ComparisonFrame(setup:setup,take:current)
                    .frame(maxWidth:.infinity).frame(height:min(geo.size.height*0.55,geo.size.width*9/16+(current?.still==nil ? 0:32)))
                setupCard(setup)
            }
        }
    }
    private var takeList:some View {
        ScrollViewReader {scroll in
            ScrollView {
                LazyVStack(spacing:3) {
                    ForEach(shot.takes.reversed()){take in
                        Button {selectedTake=take.id}label:{
                            HStack(spacing:8) {
                                Image(systemName:take.rating == .circle ? "star.fill":take.rating == .reject ? "xmark.circle":"circle")
                                    .foregroundStyle(take.rating == .circle ? butter:take.rating == .reject ? amber:soft)
                                    .accessibilityLabel(take.rating.rawValue)
                                Text("Take \(take.number)").fontWeight(.semibold).fixedSize()
                                Text(take.clip).foregroundStyle(soft).lineLimit(1)
                                Spacer()
                                if take.still != nil {Image(systemName:"photo").foregroundStyle(aqua)}
                                Text(take.loggedAt,style:.time).font(.caption).foregroundStyle(soft).fixedSize()
                            }.padding(9).background(take.id==current?.id ? raised:.clear,in:RoundedRectangle(cornerRadius:8))
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain).id(take.id)
                    }
                }
            }.onChange(of:current?.id,initial:true){_,id in if let id {scroll.scrollTo(id)}}
        }
    }
    private var completion:some View {
        VStack(spacing:6) {
            if filmed {
                Button {shot.filmed=nil}label:{Label("Filmed",systemImage:"checkmark.circle.fill").foregroundStyle(mint)}
                    .buttonStyle(StudioButton()).help("Mark this shot as unfilmed")
            }
            if !filmed || canAdvance {
                Button {
                    shot.filmed=true
                    advance()
                }label:{
                    Label(filmed ? "Next unfilmed":canAdvance ? "Mark filmed & next":"Mark filmed",
                          systemImage:canAdvance ? "arrow.right":"checkmark").frame(maxWidth:.infinity)
                }.buttonStyle(StudioButton(bold:true))
            }
        }
    }
    private var log:some View {
        VStack(spacing:12) {
            HStack {
                LabelCap("Take log")
                Spacer()
                let circled=shot.takes.filter{$0.rating == .circle}.count
                if circled>0 {Label("\(circled) circled",systemImage:"star.fill").font(.caption).foregroundStyle(butter)}
            }
            Button {selectedTake=shot.logTake()}label:{
                Label("Log take \(shot.takeLog?.nextNumber ?? 1)",systemImage:"plus").frame(maxWidth:.infinity)
            }.buttonStyle(StudioButton(active:true)).help("Add a log entry for this shot")
            if let take=current {
                takeList
                Divider()
                TakeEditor(take:takeBinding(take),remove:{deleting=take},report:report).id(take.id)
            } else {
                Spacer()
                Image(systemName:"film.stack").font(.largeTitle).foregroundStyle(soft)
                Text("Ready for the first take").font(.headline)
                Text("Record on your camera, then log the clip, notes and a continuity still here.")
                    .foregroundStyle(soft).multilineTextAlignment(.center).padding(.horizontal,8)
                Spacer()
            }
            Divider()
            completion
        }.padding(14).frame(width:288).background(shelfColor,in:RoundedRectangle(cornerRadius:16))
            .alert("Delete take \(deleting?.number ?? 0)?",isPresented:Binding(get:{deleting != nil},set:{if !$0 {deleting=nil}}),presenting:deleting){take in
                Button("Cancel",role:.cancel){}
                Button("Delete",role:.destructive){shot.takeLog?.entries.removeAll{$0.id==take.id}}
            }message:{_ in Text("Removes the log entry and its embedded still. Your original files stay on disk.")}
    }
    var body:some View {
        HStack(spacing:14){
            VStack(spacing:10){
                title
                monitor(shot.sample(endFrame ? 1:0))
            }
            log
        }
    }
}

private struct TakeEditor:View {
    @Binding var take:LoggedTake
    let remove:()->Void
    let report:(String)->Void
    @LocalState private var snapshot=false

    private func attach() {
        let panel=NSOpenPanel()
        panel.allowedContentTypes=[.image]
        panel.prompt="Attach still"
        guard panel.runModal() == .OK,let url=panel.url else {return}
        do {take.still=try ShotReference.read(url)}
        catch {report("Choose a readable photo or frame grab. "+error.localizedDescription)}
    }
    var body:some View {
        VStack(alignment:.leading,spacing:10){
            HStack {
                Text("Take \(take.number)").font(.headline)
                Spacer()
                ToolIcon(icon:"info.circle",title:"Setup when logged"){snapshot=true}
                    .popover(isPresented:$snapshot){
                        VStack(alignment:.leading,spacing:10) {
                            Text("Planned start for take \(take.number)").font(.headline)
                            Text(take.loggedAt.formatted()).foregroundStyle(soft)
                            ScrollView {
                                Text(take.plannedSetup.replacingOccurrences(of:" | ",with:"\n\n"))
                                    .textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
                            }
                        }.padding(16).frame(width:370,height:330)
                    }
                ToolIcon(icon:"trash",title:"Delete take",action:remove)
            }
            HStack(spacing:0) {
                ForEach(TakeRating.allCases,id:\.self){rating in
                    Button {take.rating=rating}label:{
                        Text(rating.rawValue).frame(maxWidth:.infinity)
                    }.buttonStyle(StudioButton(active:take.rating==rating))
                        .accessibilityAddTraits(take.rating==rating ? .isSelected:[])
                }
            }.padding(3).background(ink,in:RoundedRectangle(cornerRadius:12))
            TextField("Clip name or file number",text:$take.clip)
            TextField("Performance, lighting, continuity…",text:$take.notes,axis:.vertical).lineLimit(3...4)
            HStack {
                Button(action:attach){
                    Label(take.still==nil ? "Attach still":"Replace still",systemImage:"photo").frame(maxWidth:.infinity)
                }.buttonStyle(StudioButton(bold:true))
                if take.still != nil {ToolIcon(icon:"xmark",title:"Remove still"){take.still=nil}}
            }
        }.textFieldStyle(.roundedBorder)
    }
}

private struct ComparisonFrame:View {
    let setup:Setup
    let take:LoggedTake?
    @LocalState private var split=0.5

    // Keep the still at its native aspect inside the same gate as the plan.
    private func comparison(_ still:ShotReference)->some View {
        var opaque=still
        opaque.opacity=1
        return GeometryReader {geo in
            let width=geo.size.width
            let x=width*split
            ZStack(alignment:.leading) {
                Color.black.overlay {ReferenceOverlay(reference:opaque,ratio:setup.framing.ratio)}
                    .mask(alignment:.trailing){Rectangle().frame(width:max(0,width-x))}
                Rectangle().fill(gold).frame(width:2).offset(x:x-1)
                Image(systemName:"arrow.left.and.right").font(.caption.bold()).foregroundStyle(midnight)
                    .frame(width:27,height:27).background(gold,in:Circle()).offset(x:x-13.5)
            }.contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance:0).onChanged{value in
                    split=bound(value.location.x/max(1,width),0,1)
                })
        }
    }
    var body:some View {
        VStack(spacing:8) {
            BoardImage(setup:setup,edge:768)
                .overlay {if let still=take?.still {comparison(still)}}
                .clipShape(RoundedRectangle(cornerRadius:14))
            if let take,take.still != nil {
                HStack {
                    Button("Plan"){split=1}.help("Show the whole plan")
                    Slider(value:$split,in:0...1).labelsHidden().accessibilityLabel("Planned frame visible")
                        .accessibilityValue("\(Int(split*100)) percent")
                    Button("Take \(take.number)"){split=0}.help("Show the whole still")
                }.font(.caption.bold()).foregroundStyle(butter).buttonStyle(.plain).frame(height:24)
            }
        }.onChange(of:take?.id){_,_ in split=0.5}
    }
}
