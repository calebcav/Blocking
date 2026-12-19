import AppKit
import SwiftUI

@MainActor final class ProductionUpdater:ObservableObject {
    enum Phase {
        case idle,checking,preparing(AppVersion),ready(UpdatePackage,InstallPlan),installing
    }
    @Published private(set) var phase=Phase.idle
    private var task:Task<Void,Never>?
    var installing:Bool {if case .installing=phase {return true};return false}
    var idle:Bool {if case .idle=phase {return true};return false}

    func check() {
        guard idle,AppEdition.current == .production else {return}
        phase = .checking
        task=Task {
            defer {task=nil}
            do {
                guard let raw=Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String,
                      let installed=AppVersion.installed(raw) else {throw ProductionRelease.Failure.invalid}
                let app=LocalUpdate.appURL
                let result=try await ProductionRelease.check(installed:installed)
                try Task.checkCancellation()
                switch result {
                case .current:
                    message("Blocking is up to date","You’re using Blocking \(installed).")
                case .unavailable:
                    message("No stable release available","You’re using Blocking \(installed). GitHub has no published production update to offer.",page:ProductionRelease.releases)
                case let .newer(version,sha256):
                    let page=ProductionRelease.page(version)
                    guard let sha256 else {
                        message("Blocking \(version) is available","The release has no verifiable update package. Open GitHub for manual installation instructions.",page:page)
                        break
                    }
                    let alert=NSAlert()
                    alert.messageText="Blocking \(version) is available"
                    alert.informativeText="You’re using \(installed). Blocking will download and build the update from GitHub on this Mac. You can keep working and choose when to restart."
                    alert.addButton(withTitle:"Prepare Update")
                    alert.addButton(withTitle:"Later").keyEquivalent="\u{1b}"
                    alert.addButton(withTitle:"Release Notes")
                    let response=alert.runModal()
                    if response == .alertThirdButtonReturn {NSWorkspace.shared.open(page)}
                    guard response == .alertFirstButtonReturn else {break}
                    phase = .preparing(version)
                    let package=try await UpdatePackage.download(version:version,sha256:sha256)
                    try Task.checkCancellation()
                    let plan=try InstallPlan(source:package.app,replacing:app,installed:installed,expected:version)
                    phase = .ready(package,plan)
                    return
                }
            } catch {
                if !Task.isCancelled {
                    let title=if case .checking=phase {"Couldn’t check for updates"} else {"Couldn’t prepare the update"}
                    message(title,error.localizedDescription,page:ProductionRelease.releases,warning:true)
                }
            }
            phase = .idle
        }
    }

    func cancel() {
        if case .ready=phase {phase = .idle}
        else {task?.cancel()}
    }

    func install(save:()throws->Void) {
        guard case let .ready(package,plan)=phase else {return}
        do {try save()} catch {
            message("Couldn’t save the workspace",error.localizedDescription,warning:true)
            return
        }
        phase = .installing
        Task {
            do {
                let backup=try await plan.installUpdate(open:LocalUpdate.openReplacement)
                package.discard()
                do {try InstallPlan.trashBackup(backup)}
                catch {NSWorkspace.shared.activateFileViewerSelecting([backup])}
                NSApp.terminate(nil)
            } catch {
                if case InstallPlan.Failure.restore(let backup)=error {NSWorkspace.shared.activateFileViewerSelecting([backup])}
                phase = .idle
                message("Couldn’t install the update",error.localizedDescription,page:ProductionRelease.releases,warning:true)
            }
        }
    }

    private func message(_ title:String,_ detail:String,page:URL?=nil,warning:Bool=false) {
        let alert=NSAlert()
        if warning {alert.alertStyle = .warning}
        alert.messageText=title
        alert.informativeText=detail
        alert.addButton(withTitle:"OK")
        if let page {alert.addButton(withTitle:page==ProductionRelease.releases ? "GitHub Releases":"View Release")}
        if alert.runModal() == .alertSecondButtonReturn,let page {NSWorkspace.shared.open(page)}
    }
}

struct UpdateStatus:View {
    @ObservedObject var updater:ProductionUpdater
    let canRestart:Bool
    let save:()throws->Void

    var body:some View {
        HStack(spacing:10) {
            switch updater.phase {
            case .idle:EmptyView()
            case let .ready(package,_):
                Image(systemName:"checkmark.circle.fill").foregroundStyle(butter)
                Text("Blocking \(package.version.description) is ready.")
                if !canRestart {Text("Finish editing, playback and exports to restart.").foregroundStyle(.secondary)}
                Spacer()
                Button("Discard"){updater.cancel()}
                Button("Install and Restart"){updater.install(save:save)}
                    .buttonStyle(.borderedProminent).disabled(!canRestart)
            case .installing:
                ProgressView().controlSize(.small)
                Text("Restarting Blocking…")
                Spacer()
            case .checking,.preparing:
                ProgressView().controlSize(.small)
                if case let .preparing(version)=updater.phase {
                    Text("Preparing Blocking \(version.description)… You can keep working.")
                } else {Text("Checking for updates…")}
                Spacer()
                Button("Cancel"){updater.cancel()}
            }
        }.padding(.horizontal,16).padding(.vertical,8).background(.bar)
    }
}
