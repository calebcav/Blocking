import Foundation

// Exercise the packaged app without touching the user's Applications folder.
@main struct ReleaseTest {
    static func main()throws {
        let fm=FileManager.default
        let root=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? fm.removeItem(at:root)}
        let source=URL(fileURLWithPath:"Blocking.app",isDirectory:true)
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
        let upgrade=try InstallPlan(source:source,folder:folder)
        guard let backup=try upgrade.install() else {fatalError("Missing previous app")}
        let old=try InstallPlan.inspect(backup,replacement:false)
        let new=try InstallPlan.inspect(upgrade.destination,replacement:true)
        let unchanged=try Data(contentsOf:dev)
        precondition(old==AppVersion("0.1.0") && old<new && new==first.version && unchanged==marker)
        print("Verified fresh install and upgrade from \(old) to \(new)")
    }
}
