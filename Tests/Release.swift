import Foundation

// Exercise the packaged app without touching the user's Applications folder.
@main struct ReleaseTest {
    static func main() async throws {
        let fm=FileManager.default
        let root=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? fm.removeItem(at:root)}
        let args=CommandLine.arguments
        let archive=URL(fileURLWithPath:args[1])
        let version=AppVersion(args[3])!
        let package=try UpdatePackage(version:version)
        do {
            try await package.build(archive:archive,sha256:String(repeating:"0",count:64))
            fatalError("Accepted an incorrect download digest")
        } catch UpdatePackage.Failure.checksum {}
        try await package.build(archive:archive,sha256:args[2])
        let source=package.app
        let bytes=try Data(contentsOf:source.appendingPathComponent("Contents/Info.plist"))
        let stamp=try PropertyListSerialization.propertyList(from:bytes,format:nil) as! [String:Any]
        precondition(stamp["CFBundleVersion"] as? String==args[4])
        let folder=root.appendingPathComponent("Applications",isDirectory:true)
        let dev=folder.appendingPathComponent("Blocking Dev.app")
        try fm.createDirectory(at:folder,withIntermediateDirectories:true)
        let marker=Data("keep".utf8)
        try marker.write(to:dev)

        let first=try InstallPlan(source:source,folder:folder)
        let previous=try first.install()
        let installed=try InstallPlan.inspect(first.destination,replacement:true)
        precondition(previous==nil && installed==first.version)

        // Simulate the original two-component version in this private copy.
        let plist=first.destination.appendingPathComponent("Contents/Info.plist")
        let data=try Data(contentsOf:plist)
        var info=try PropertyListSerialization.propertyList(from:data,format:nil) as! [String:Any]
        info["CFBundleShortVersionString"]="0.1"
        try PropertyListSerialization.data(fromPropertyList:info,format:.xml,options:0).write(to:plist)
        let upgrade=try InstallPlan(source:source,replacing:first.destination,installed:AppVersion("0.1.0")!,expected:version)
        // A failed launch must restore the old bundle at its original path.
        do {
            _=try await upgrade.installUpdate {
                let candidate=try InstallPlan.inspect(first.destination,replacement:true)
                precondition(candidate==version)
                throw CocoaError(.executableLoad)
            }
            fatalError("Ignored a failed launch")
        } catch InstallPlan.Failure.restart {}
        let restored=try InstallPlan.inspect(first.destination,replacement:false)
        precondition(restored==AppVersion("0.1.0"))

        let backup=try await upgrade.installUpdate {}
        let old=try InstallPlan.inspect(backup,replacement:false)
        let new=try InstallPlan.inspect(upgrade.destination,replacement:true)
        let unchanged=try Data(contentsOf:dev)
        precondition(old==AppVersion("0.1.0") && old<new && new==first.version && unchanged==marker)

        // The old plan cannot apply again or recreate a removed app.
        do {
            _=try upgrade.install()
            fatalError("Reapplied a stale update")
        } catch InstallPlan.Failure.changed {}
        // Keep this exact, verified production bundle for the drag-install DMG.
        try fm.moveItem(at:first.destination,to:URL(fileURLWithPath:args[5],isDirectory:true))
        do {
            _=try upgrade.install()
            fatalError("Recreated an app removed while the update was pending")
        } catch InstallPlan.Failure.changed {}
        package.discard()
        precondition(!fm.fileExists(atPath:source.path))
        print("Verified checksum, fresh install, upgrade from \(old) to \(new), rollback and cleanup")
    }
}
