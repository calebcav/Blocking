import SwiftUI

enum WorkspaceAction:Equatable {
    case newRoom, savedRooms, livingRoom, example(String), open, importModel, save, export
    case duplicate, rotate, roomSettings, editRooms, addCamera, addKey, saveShot
    case shootPlan, onSet, floorPlan, room3D, resetView, zoomIn, zoomOut, monitor, cinematic
}

// Only the focused workspace supplies editing commands. Settings and the
// layout editor should never apply a shortcut to the scene behind them.
struct WorkspaceMenu:FocusedValueKey {
    typealias Value=WorkspaceMenu
    let canSave:Bool,canDuplicate:Bool,canRotate:Bool,canAddCamera:Bool,canAddKey:Bool
    let active:WorkspaceAction
    let monitor:Bool,cinematic:Bool
    var planning:Bool {active == .shootPlan || active == .onSet}
    var is3D:Bool {active == .room3D}
    let perform:(WorkspaceAction)->Void
}

extension FocusedValues {
    var workspaceMenu:WorkspaceMenu? {
        get {self[WorkspaceMenu.self]}
        set {self[WorkspaceMenu.self]=newValue}
    }
}

struct BlockingCommands:Commands {
    @Binding var appearance:StudioAppearance
    @ObservedObject var updater:ProductionUpdater
    @FocusedValue(\.workspaceMenu) private var workspace

    private func item(_ title:String,_ action:WorkspaceAction,enabled:Bool=true)->some View {
        let available=workspace?.planning==false || action == .save
        return Button(title){workspace?.perform(action)}.disabled(workspace==nil || !enabled || !available)
    }
    private func toggle(_ title:String,_ action:WorkspaceAction,checked:Bool)->some View {
        let navigation=action == .floorPlan || action == .room3D || action == .shootPlan || action == .onSet
        return Toggle(title,isOn:Binding(get:{checked},set:{_ in workspace?.perform(action)}))
            .disabled(workspace==nil || (workspace?.planning==true && !navigation))
    }

    var body:some Commands {
        CommandGroup(after:.appInfo) {
            if AppEdition.current == .production {
                Button("Check for Updates…"){updater.check()}.disabled(!updater.idle)
            }
        }
        CommandGroup(replacing:.newItem) {
            item("New Empty Room",.newRoom).keyboardShortcut("n")
            item("Saved Rooms…",.savedRooms).keyboardShortcut("s",modifiers:[.command,.shift])
            Menu("Open Example") {
                item("Living Room",.livingRoom)
                item("Studio Loft",.example("Studio-loft"))
                item("Apartment",.example("Apartment"))
                item("TV and Lamp",.example("Practical-lights"))
                item("Focus Study",.example("Focus"))
                item("Exposure Study",.example("Exposure"))
                item("Camera Moves",.example("Camera-moves"))
                item("Cinematography",.example("Cinematography"))
                item("Light Lab",.example("Lighting-lab"))
                item("Cinematic Rendering",.example("Cinematic"))
                item("Shoot Plan",.example("Shoot-plan"))
            }.disabled(workspace?.planning != false)
            Divider()
            item("Import Scan or Project…",.open).keyboardShortcut("o")
            item("Import 3D Model…",.importModel).keyboardShortcut("i")
        }
        CommandGroup(replacing:.saveItem) {
            item("Save Project As…",.save,enabled:workspace?.canSave==true).keyboardShortcut("s")
            item("Export Frame…",.export,enabled:workspace?.canSave==true).keyboardShortcut("e",modifiers:[.command,.shift])
        }
        CommandGroup(after:.pasteboard) {
            Divider()
            item("Duplicate Selection",.duplicate,enabled:workspace?.canDuplicate==true).keyboardShortcut("d",modifiers:[.command,.shift])
            item("Rotate 90°",.rotate,enabled:workspace?.canRotate==true).keyboardShortcut("r")
        }
        CommandMenu("Scene") {
            item("Room Settings",.roomSettings)
            item("Edit Room Shape…",.editRooms).keyboardShortcut("l")
            Divider()
            item("Add Camera",.addCamera,enabled:workspace?.canAddCamera==true)
            item("Add Key Light",.addKey,enabled:workspace?.canAddKey==true)
            Divider()
            item("Save Shot",.saveShot).keyboardShortcut("d")
            toggle("Cinematic Rendering",.cinematic,checked:workspace?.cinematic==true)
                .keyboardShortcut("r",modifiers:[.command,.shift])
        }
        CommandGroup(before:.toolbar) {
            Menu("Appearance") {
                AppearancePicker(appearance:$appearance).labelsHidden().pickerStyle(.inline)
            }
            Divider()
            toggle("Floor Plan",.floorPlan,checked:workspace?.active == .floorPlan).keyboardShortcut("1")
            toggle("3D Room",.room3D,checked:workspace?.active == .room3D).keyboardShortcut("2")
            toggle("Shoot Plan",.shootPlan,checked:workspace?.active == .shootPlan).keyboardShortcut("3")
            toggle("On Set",.onSet,checked:workspace?.active == .onSet).keyboardShortcut("4")
            Divider()
            item("Zoom In",.zoomIn,enabled:workspace?.is3D==true).keyboardShortcut("=")
            item("Zoom Out",.zoomOut,enabled:workspace?.is3D==true).keyboardShortcut("-")
            item("Reset 3D View",.resetView,enabled:workspace?.is3D==true).keyboardShortcut("0")
            Divider()
            toggle("Camera Monitor",.monitor,checked:workspace?.monitor==true).keyboardShortcut("m",modifiers:[.command,.shift])
            Divider()
        }
    }
}
