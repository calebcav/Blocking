import AppKit

// macOS scopes standard defaults, including workspace recovery and AppStorage,
// to the bundle identifier. Keep the original domain for installed copies.
enum AppEdition:String {
    case production="local.caleb.Blocking"
    case dev="local.caleb.Blocking.dev"

    static let current=AppEdition(rawValue:Bundle.main.bundleIdentifier ?? "") ?? .production
    var name:String {self == .dev ? "Blocking Dev":"Blocking"}

    func rebuildID(_ info:[String:Any]?)->String? {
        guard self == .dev,info?["CFBundleIdentifier"] as? String == rawValue,
              let id=info?["BlockingLocalBuild"] as? String,UUID(uuidString:id) != nil else {return nil}
        return id
    }
}

// Watch only the local bundle we launched from. Capture its path before the
// build script swaps directories, so the old process never follows a moved URL.
@MainActor
enum LocalUpdate {
    static let appURL=Bundle.main.bundleURL.absoluteURL
    static let current=AppEdition.current.rebuildID(Bundle.main.infoDictionary)

    static func installedID(at app:URL)->String? {
        let url=app.appendingPathComponent("Contents/Info.plist")
        guard let data=try? Data(contentsOf:url),
              let info=try? PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any] else {return nil}
        return AppEdition.current.rebuildID(info)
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
