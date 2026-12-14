import AppKit

// Watch only the local bundle we launched from. Capture its path before the
// build script swaps directories, so the old process never follows a moved URL.
@MainActor
enum LocalUpdate {
    static let appURL=Bundle.main.bundleURL.absoluteURL
    static let current=Bundle.main.object(forInfoDictionaryKey:"BlockingLocalBuild") as? String

    static func installedID(at app:URL)->String? {
        let url=app.appendingPathComponent("Contents/Info.plist")
        guard let data=try? Data(contentsOf:url),
              let info=try? PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any],
              info["CFBundleIdentifier"] as? String == "local.caleb.Blocking",
              let id=info["BlockingLocalBuild"] as? String,
              UUID(uuidString:id) != nil else {return nil}
        return id
    }

    static func relaunch() async throws {
        let config=NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance=true
        config.activates=true
        let replacement=try await NSWorkspace.shared.openApplication(at:appURL,configuration:config)
        guard replacement.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              !replacement.isTerminated else {throw CocoaError(.executableLoad)}
        NSApp.terminate(nil)
    }
}
