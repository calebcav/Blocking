import Foundation
import Darwin

// The release ZIP builds in its own folder first. A failed build or copy
// must leave the currently installed app usable.
struct InstallPlan {
    enum Failure:LocalizedError {
        case wrongApp,older,invalid,changed
        var errorDescription:String? {
            switch self {
            case .wrongApp:return "The destination is not a production copy of Blocking. It was left untouched."
            case .older:return "A newer version of Blocking is already installed."
            case .invalid:return "The replacement app failed verification. Download a fresh release and try again."
            case .changed:return "The installed app changed during setup. Run the installer again."
            }
        }
    }
    let source:URL,destination:URL
    let version:AppVersion,previous:AppVersion?

    static func exists(_ url:URL)->Bool {
        FileManager.default.fileExists(atPath:url.path) || (try? FileManager.default.destinationOfSymbolicLink(atPath:url.path)) != nil
    }

    static func inspect(_ app:URL,replacement:Bool)throws->AppVersion {
        let failure:Failure=replacement ? .invalid:.wrongApp
        let fm=FileManager.default
        guard (try? fm.destinationOfSymbolicLink(atPath:app.path))==nil,
              let data=try? Data(contentsOf:app.appendingPathComponent("Contents/Info.plist")),
              let info=try? PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any],
              info["CFBundleIdentifier"] as? String == AppEdition.production.rawValue,
              info["CFBundleExecutable"] as? String=="Blocking",
              fm.isExecutableFile(atPath:app.appendingPathComponent("Contents/MacOS/Blocking").path),
              let raw=info["CFBundleShortVersionString"] as? String,let version=AppVersion.installed(raw),
              !replacement || info["BlockingLocalBuild"]==nil else {throw failure}
        return version
    }

    init(source:URL,folder:URL)throws {
        self.source=source
        destination=folder.appendingPathComponent("Blocking.app",isDirectory:true)
        guard source.standardizedFileURL.resolvingSymlinksInPath().path != destination.standardizedFileURL.resolvingSymlinksInPath().path else {
            throw Failure.wrongApp
        }
        version=try Self.inspect(source,replacement:true)
        previous=try Self.existingVersion(destination)
        if let previous,previous>version {throw Failure.older}
    }

    private static func existingVersion(_ app:URL)throws->AppVersion? {
        try exists(app) ? inspect(app,replacement:false):nil
    }

    // Copy onto the destination volume before the atomic rename. Verify the
    // actual copy, even if the original came from a different disk.
    func install()throws->URL? {
        let fm=FileManager.default
        let folder=destination.deletingLastPathComponent()
        try fm.createDirectory(at:folder,withIntermediateDirectories:true)
        let stage=folder.appendingPathComponent(".Blocking-\(UUID().uuidString)",isDirectory:true)
        try fm.createDirectory(at:stage,withIntermediateDirectories:false)
        let candidate=stage.appendingPathComponent("Blocking.app")
        var keepPrevious=false
        defer {if !keepPrevious {try? fm.removeItem(at:stage)}}
        try fm.copyItem(at:source,to:candidate)
        let verify=Process()
        verify.executableURL=URL(fileURLWithPath:"/usr/bin/codesign")
        verify.arguments=["--verify","--strict",candidate.path]
        verify.standardError=FileHandle.nullDevice
        try verify.run()
        verify.waitUntilExit()
        guard verify.terminationStatus==0,try Self.inspect(candidate,replacement:true)==version else {throw Failure.invalid}
        guard try Self.existingVersion(destination)==previous else {throw Failure.changed}
        let flags=previous==nil ? RENAME_EXCL:RENAME_SWAP
        guard renamex_np(candidate.path,destination.path,UInt32(flags))==0 else {
            throw POSIXError(POSIXErrorCode(rawValue:errno) ?? .EIO)
        }
        if previous != nil {
            keepPrevious=true
            return candidate
        }
        return nil
    }
}
