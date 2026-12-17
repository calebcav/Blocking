import AppKit
import SwiftUI

// Checks are explicit. Only the user's browser downloads release files.
struct CheckForUpdates:View {
    @LocalState private var checking=false

    var body:some View {
        Button(checking ? "Checking for Updates…":"Check for Updates…") {
            checking=true
            Task { @MainActor in
                defer {checking=false}
                await check()
            }
        }.disabled(checking)
    }

    @MainActor private func check() async {
        let alert=NSAlert()
        var primaryURL:URL?
        var notesURL:URL?
        do {
            guard let value=Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String,
                  let installed=AppVersion.installed(value) else {throw ProductionRelease.Failure.invalid}
            switch try await ProductionRelease.check(installed:installed) {
            case .current:
                alert.messageText="Blocking is up to date"
                alert.informativeText="You’re using Blocking \(installed)."
            case .unavailable:
                alert.messageText="No stable release available"
                alert.informativeText="You’re using Blocking \(installed). GitHub has no published production update to offer."
                notesURL=ProductionRelease.releases
            case let .newer(version,ready):
                alert.messageText="Blocking \(version) is available"
                if ready {
                    alert.informativeText="You’re using \(installed). Open the downloaded ZIP and run “Install or Update Blocking.command”. It builds the update on your Mac. Quit Blocking when prompted. Your saved workspace stays in place."
                    alert.addButton(withTitle:"Download Update")
                    primaryURL=ProductionRelease.download(version)
                    notesURL=ProductionRelease.page(version)
                } else {
                    alert.informativeText="You’re using \(installed). Open the release on GitHub for installation instructions."
                    alert.addButton(withTitle:"View Release")
                    primaryURL=ProductionRelease.page(version)
                }
            }
        } catch {
            alert.alertStyle = .warning
            alert.messageText="Couldn’t check for updates"
            alert.informativeText=error.localizedDescription
            notesURL=ProductionRelease.releases
        }
        let dismiss=alert.addButton(withTitle:primaryURL==nil ? "OK":"Later")
        dismiss.keyEquivalent="\u{1b}"
        if notesURL != nil {alert.addButton(withTitle:primaryURL==nil ? "GitHub Releases":"Release Notes")}
        let response=alert.runModal()
        if response == .alertFirstButtonReturn,let primaryURL {NSWorkspace.shared.open(primaryURL)}
        else if response == (primaryURL==nil ? .alertSecondButtonReturn:.alertThirdButtonReturn),let notesURL {
            NSWorkspace.shared.open(notesURL)
        }
    }
}
