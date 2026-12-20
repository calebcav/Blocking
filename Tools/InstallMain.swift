import AppKit
import SwiftUI
import UniformTypeIdentifiers

// A drop confirms the same InstallPlan as the button, including for updates.
private struct DragInstall:View {
    let app:URL
    let appIcon:NSImage
    let confirm:()->Void
    private typealias LocalState<T> = SwiftUI.State<T>
    @LocalState private var targeted=false

    private func icon(_ image:NSImage,_ title:String)->some View {
        image.size=NSSize(width:64,height:64)
        return VStack(spacing:4) {
            Image(nsImage:image).resizable().frame(width:64,height:64)
            Text(title).font(.callout)
        }
        .frame(width:100,height:100)
        .contentShape(Rectangle())
    }

    var body:some View {
        HStack(spacing:12) {
            icon(appIcon,"Blocking")
                .draggable(app.absoluteURL)
            Image(systemName:"arrow.right").font(.title2).foregroundStyle(.secondary).padding(.bottom,20)
            icon(NSWorkspace.shared.icon(for:.folder),"Applications")
                .background(Color.accentColor.opacity(targeted ? 0.2:0),in:RoundedRectangle(cornerRadius:12))
                .dropDestination(for:URL.self) {urls,_ in
                    guard urls.count==1,urls[0].isFileURL,urls[0].path==app.path else {return false}
                    confirm()
                    return true
                } isTargeted: {targeted=$0}
        }
    }
}

@main struct InstallBlocking {
    @MainActor static func main() {
        let fm=FileManager.default
        NSApplication.shared.setActivationPolicy(.accessory)
        NSApp.activate(ignoringOtherApps:true)
        do {
            let system=URL(fileURLWithPath:"/Applications",isDirectory:true)
            let personal=fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications",isDirectory:true)
            let folder:URL
            if InstallPlan.exists(system.appendingPathComponent("Blocking.app")) {folder=system}
            else if InstallPlan.exists(personal.appendingPathComponent("Blocking.app")) {folder=personal}
            else {folder=fm.isWritableFile(atPath:system.path) ? system:personal}
            let plan=try InstallPlan(source:URL(fileURLWithPath:"Blocking.app",isDirectory:true),folder:folder)
            let alert=NSAlert()
            let appIcon=NSImage(contentsOf:plan.source.appendingPathComponent("Contents/Resources/Blocking.icns"))
                ?? NSWorkspace.shared.icon(forFile:plan.source.path)
            alert.icon=NSImage(systemSymbolName:"square.and.arrow.down",accessibilityDescription:nil)
            let action=plan.previous.map{$0==plan.version ? "Reinstall":"Update"} ?? "Install"
            alert.messageText="\(action) Blocking \(plan.version)?"
            let current=plan.previous.map{"Version \($0) will move to the Trash. "} ?? ""
            alert.informativeText="Drag Blocking onto Applications or click \(action).\n\(plan.destination.path)\n\n\(current)Your workspace and Blocking Dev will stay in place."
            let button=alert.addButton(withTitle:action)
            alert.addButton(withTitle:"Cancel")
            let drag=NSHostingView(rootView:DragInstall(app:plan.source,appIcon:appIcon) {
                button.performClick(nil)
            })
            drag.setFrameSize(drag.fittingSize)
            alert.accessoryView=drag
            guard alert.runModal() == .alertFirstButtonReturn else {return}
            while !NSRunningApplication.runningApplications(withBundleIdentifier:AppEdition.production.rawValue).isEmpty {
                let quit=NSAlert()
                quit.messageText="Quit Blocking to continue"
                quit.informativeText="Finish any exports and quit the yellow Blocking app. Blocking Dev can stay open."
                quit.addButton(withTitle:"Try Again")
                quit.addButton(withTitle:"Cancel")
                guard quit.runModal() == .alertFirstButtonReturn else {return}
            }
            if let old=try plan.install() {
                do {
                    try InstallPlan.trashBackup(old)
                } catch {
                    print("Your previous app is at \(old.path)")
                    NSWorkspace.shared.activateFileViewerSelecting([old])
                }
            }
            if !NSWorkspace.shared.open(plan.destination) {
                NSWorkspace.shared.activateFileViewerSelecting([plan.destination])
            }
        } catch {
            let failure=NSAlert()
            failure.alertStyle = .warning
            failure.messageText="Couldn’t install Blocking"
            failure.informativeText=error.localizedDescription+" You can also use Finder to copy the built Blocking.app into Applications."
            failure.runModal()
            exit(1)
        }
    }
}
