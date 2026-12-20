import SwiftUI

struct SavedRooms:View {
    @Binding var project:Project
    let open:(Setup)->Void
    @Environment(\.dismiss) private var dismiss
    @LocalState private var name=""
    @FocusState private var focused:Bool

    private var rooms:[SavedRoom] {project.savedRooms ?? []}

    var body:some View {
        let valid=project.live.valid
        let available=project.roomNameAvailable(name)
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Label("Saved rooms",systemImage:"bookmark.fill")
                    .font(.system(size:20,weight:.bold,design:.rounded))
                Spacer()
                Button("Done"){dismiss()}.buttonStyle(StudioButton(bold:true)).keyboardShortcut(.cancelAction)
            }
            Text("Save the current layout, furniture, cast, cameras and lights together in this project.")
                .foregroundStyle(soft)
            HStack(spacing:10) {
                TextField("Room name",text:$name).textFieldStyle(.roundedBorder).controlSize(.large)
                    .focused($focused).onSubmit(save)
                Button("Save room",action:save).buttonStyle(StudioButton(active:true))
                    .disabled(!available || !valid)
            }
            if !valid {
                Text("Check the room dimensions and object positions before saving.").foregroundStyle(amber)
            } else if !name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && !available {
                Text("That name is taken. Choose another or update the saved room.").foregroundStyle(amber)
            }
            Divider()
            if rooms.isEmpty {
                ContentUnavailableView("No saved rooms",systemImage:"house",
                    description:Text("Name your first room above to reuse it without adding a shot."))
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            } else {
                ScrollViewReader {scroll in
                    ScrollView {
                        LazyVStack(spacing:8) {
                            ForEach(rooms) {room in
                                SavedRoomRow(room:room,project:$project,canUpdate:valid) {
                                    open(room.setup)
                                    dismiss()
                                }
                            }
                        }
                    }.onChange(of:rooms.first?.id){_,id in
                        if let id {scroll.scrollTo(id,anchor:.top)}
                    }
                }
            }
        }.padding(20).frame(width:560,height:458).background(ink)
            .onAppear{focused=true}
    }

    private func save() {
        if project.saveRoom(name) != nil {name=""}
    }
}

private struct SavedRoomRow:View {
    let room:SavedRoom
    @Binding var project:Project
    let canUpdate:Bool
    let open:()->Void
    @LocalState private var renaming=false
    @LocalState private var name=""
    @FocusState private var focused:Bool
    private enum Action:String {case open="Open",update="Update",delete="Delete"}
    @LocalState private var confirmation:Action?

    private var current:Bool {room.setup==project.live}
    private var dimensions:String {
        let s=room.setup
        let size=LengthInput.display(s.width)+" × "+LengthInput.display(s.depth)
        let count=s.rooms?.count ?? 0
        return count>1 ? size+"  ·  \(count) rooms":size
    }
    private func rename() {
        guard project.roomNameAvailable(name,except:room.id) else {return}
        project.renameRoom(room.id,to:name)
        renaming=false
    }
    var body:some View {
        HStack(spacing:12) {
            RoomThumbnail(setup:room.setup)
            if renaming {
                VStack(alignment:.leading) {
                    TextField("Room name",text:$name).focused($focused).onSubmit(rename)
                        .onAppear{focused=true}.onExitCommand{renaming=false}
                    if !project.roomNameAvailable(name,except:room.id) {
                        Text("Enter a unique name.").font(.caption).foregroundStyle(amber)
                    }
                }
                Button("Cancel"){renaming=false}.buttonStyle(StudioButton(bold:true))
                Button("Rename",action:rename).buttonStyle(StudioButton(active:true))
                    .disabled(!project.roomNameAvailable(name,except:room.id))
            } else {
                VStack(alignment:.leading,spacing:5) {
                    Text(room.name).font(.headline).lineLimit(1).help(room.name)
                    Text(dimensions).font(.caption.monospacedDigit()).foregroundStyle(soft)
                }.layoutPriority(-1)
                Spacer(minLength:0)
                if current {
                    Label("Current",systemImage:"checkmark").font(.callout.bold()).foregroundStyle(mint)
                } else {
                    Button("Open") {
                        if project.liveIsSaved {open()} else {confirmation = .open}
                    }.buttonStyle(StudioButton(bold:true)).accessibilityLabel("Open "+room.name)
                }
                Menu {
                    Button("Update from current room…"){confirmation = .update}
                        .disabled(current || !canUpdate)
                    Button("Rename…"){name=room.name;renaming=true}
                    Divider()
                    Button("Delete…",role:.destructive){confirmation = .delete}
                } label:{
                    Image(systemName:"ellipsis.circle").font(.title3)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel("Options for "+room.name)
            }
        }.padding(10).background(panel,in:RoundedRectangle(cornerRadius:13))
        .alert("\(confirmation?.rawValue ?? "") “\(room.name)”?",
               isPresented:Binding(get:{confirmation != nil},set:{if !$0 {confirmation=nil}}),
               presenting:confirmation) {action in
            Button("Cancel",role:.cancel){}
            Button(action.rawValue,role:action == .delete ? .destructive:nil) {
                switch action {
                case .open:open()
                case .update:project.updateRoom(room.id)
                case .delete:project.removeRoom(room.id)
                }
            }
        } message:{action in
            switch action {
            case .open:Text("Your current setup has unsaved changes. Save it first to keep a copy, or open this room and use Undo to go back.")
            case .update:Text("This replaces the saved room with your current setup. Saved shots stay unchanged.")
            case .delete:Text("This removes the saved copy. Your current setup and shots stay unchanged.")
            }
        }
    }
}

private struct RoomThumbnail:View {
    // Serialize previews so rapidly scrolling past large sets doesn't render them all at once.
    private actor Renderer {
        func draw(_ setup:Setup,size:CGSize)->CGImage? {
            guard !Task.isCancelled else {return nil}
            let view=RoomView(setup,Orbit(yaw:25,elevation:38),size)
            return setup.dollhouse(view,selection:nil,resolution:2,samples:2)
        }
    }
    private static let renderer=Renderer()
    let setup:Setup
    @LocalState private var image:CGImage?
    private let size=CGSize(width:96,height:66)
    var body:some View {
        ZStack {
            raised
            if let image {Image(decorative:image,scale:2).resizable()}
        }.frame(width:size.width,height:size.height).clipShape(RoundedRectangle(cornerRadius:9))
        .task(id:setup,priority:.utility) {
            let result=await Self.renderer.draw(setup,size:size)
            if !Task.isCancelled {image=result}
        }
    }
}
