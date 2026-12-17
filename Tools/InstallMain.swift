import AppKit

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
            let action=plan.previous.map{$0==plan.version ? "Reinstall":"Update"} ?? "Install"
            alert.messageText="\(action) Blocking \(plan.version)?"
            let current=plan.previous.map{"Version \($0) will move to the Trash. "} ?? ""
            alert.informativeText="\(plan.destination.path)\n\n\(current)Your workspace and Blocking Dev will stay in place."
            alert.addButton(withTitle:action)
            alert.addButton(withTitle:"Cancel")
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
                    try fm.trashItem(at:old,resultingItemURL:nil)
                    try? fm.removeItem(at:old.deletingLastPathComponent())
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
