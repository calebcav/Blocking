import CryptoKit
import Foundation

// Own the temporary build until the user installs or discards it. None of
// the release's files are placed in Downloads or the running app bundle.
final class UpdatePackage:Sendable {
    enum Failure:LocalizedError {
        case checksum,archive,build
        var errorDescription:String? {
            switch self {
            case .checksum:return "The download didn’t match GitHub’s SHA-256 checksum. Check for updates again."
            case .archive:return "The download isn’t the expected Blocking release."
            case .build:return "Blocking couldn’t build the update. Check that Apple’s Command Line Tools are installed and up to date."
            }
        }
    }

    let version:AppVersion
    private let directory:URL
    private var root:URL {directory.appendingPathComponent("Blocking-\(version)-macOS",isDirectory:true)}
    var app:URL {root.appendingPathComponent("Blocking.app",isDirectory:true)}

    init(version:AppVersion)throws {
        self.version=version
        let fm=FileManager.default
        directory=fm.temporaryDirectory.appendingPathComponent("Blocking-\(UUID().uuidString)",isDirectory:true)
        try fm.createDirectory(at:directory,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
    }
    deinit {discard()}
    func discard(){try? FileManager.default.removeItem(at:directory)}

    static func download(version:AppVersion,sha256:String) async throws ->UpdatePackage {
        let session=URLSession(configuration:.ephemeral)
        defer {session.finishTasksAndInvalidate()}
        var request=URLRequest(url:ProductionRelease.download(version),cachePolicy:.reloadIgnoringLocalCacheData)
        request.setValue("Blocking-macOS",forHTTPHeaderField:"User-Agent")
        let (archive,response)=try await session.download(for:request)
        defer {try? FileManager.default.removeItem(at:archive)}
        guard let http=response as? HTTPURLResponse,http.url?.scheme=="https" else {throw Failure.archive}
        guard http.statusCode==200 else {throw ProductionRelease.Failure.http(http.statusCode)}
        let package=try UpdatePackage(version:version)
        try await package.build(archive:archive,sha256:sha256)
        return package
    }

    func build(archive:URL,sha256:String) async throws {
        try Task.checkCancellation()
        let data=try Data(contentsOf:archive,options:.mappedIfSafe)
        let digest=SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()
        guard digest==sha256 else {throw Failure.checksum}

        // macOS bsdtar reads ZIPs and by default rejects parent traversal and
        // writes through symlinks. Only unpack the requested release's tree.
        try await run("/usr/bin/tar",["-xf",archive.path,"--",root.lastPathComponent],in:directory,failure:.archive)
        let fm=FileManager.default
        for path in try fm.subpathsOfDirectory(atPath:directory.path) {
            let attributes=try fm.attributesOfItem(atPath:directory.appendingPathComponent(path).path)
            let type=attributes[.type] as? FileAttributeType
            guard type == .typeDirectory || type == .typeRegular else {throw Failure.archive}
        }
        let plist=try Data(contentsOf:root.appendingPathComponent("Info.plist"))
        guard let info=try PropertyListSerialization.propertyList(from:plist,format:nil) as? [String:Any],
              info["CFBundleIdentifier"] as? String==AppEdition.production.rawValue,
              info["CFBundleShortVersionString"] as? String==version.description,
              !InstallPlan.exists(app) else {throw Failure.archive}
        try await run("/bin/bash",["./build.sh","release"],in:root,failure:.build)
        guard try InstallPlan.inspect(app,replacement:true)==version else {throw Failure.build}
        // Don't retain a compiler cache while the user finishes working.
        try? fm.removeItem(at:root.appendingPathComponent(".build"))
    }

    private func run(_ tool:String,_ arguments:[String],in folder:URL,failure:Failure) async throws {
        let process=Process()
        process.executableURL=URL(fileURLWithPath:tool)
        process.currentDirectoryURL=folder
        process.arguments=arguments
        process.standardInput=FileHandle.nullDevice
        try Task.checkCancellation()
        try await withTaskCancellationHandler {
            let status=try await withCheckedThrowingContinuation { (continuation:CheckedContinuation<Int32,Error>) in
                process.terminationHandler={continuation.resume(returning:$0.terminationStatus)}
                do {
                    try process.run()
                    if Task.isCancelled,process.isRunning {process.terminate()}
                } catch {continuation.resume(throwing:error)}
            }
            try Task.checkCancellation()
            guard status==0 else {throw failure}
        } onCancel: {
            if process.isRunning {process.terminate()}
        }
    }
}
