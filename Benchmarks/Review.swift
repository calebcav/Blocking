import Foundation
import Metal
import IOKit.ps

// Four tiled copies of the supplied apartment. Keep the same geometry, light
// count per room and supports, with a single active camera and primary actor.
private func enlarged(_ base:Setup)throws->Setup {
    var result=base
    result.width=2*base.width
    result.depth=2*base.depth
    for offset in [P(base.width,0),P(0,base.depth),P(base.width,base.depth)] {
        let ids=Dictionary(uniqueKeysWithValues:base.items.map{($0.id,UUID())})
        for zone in base.zones {
            result.rooms?.append(Zone(name:zone.name,points:zone.points.map{$0+offset}))
        }
        for var item in base.items where item.kind != .camera {
            item.id=ids[item.id]!
            item.p=item.p+offset
            if item.kind == .actor {item.kind = .extra;item.individualPose=base.pose}
            if let old=item.parent {item.parent=ids[old]}
            if let old=item.wallID {item.wallID=ids[old]}
            result.items.append(item)
        }
    }
    guard result.valid else {throw GPUError.failed("Stress scene failed validation")}
    return result
}

// Run the app's own selection logic on both scenes. Keep results local and
// never overwrite a hardware report with a later CPU-only run.
@main struct Review {
    static func main()throws {
        guard CommandLine.arguments.count==2 else {
            throw GPUError.failed("Start the benchmark using Review GPU.command.")
        }
        let root=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        let folder=root.appendingPathComponent(".build/gpu-review",isDirectory:true)
        let url=root.appendingPathComponent("Examples/Apartment.json")
        let shader=URL(fileURLWithPath:"Room.metal")
        guard FileManager.default.fileExists(atPath:shader.path) else {throw GPUError.missingShader}
        let installed=root.appendingPathComponent("Blocking.app/Contents/Resources/Room.metal")
        let big=try enlarged(Project.read(Data(contentsOf:url)).live)
        let bigURL=folder.appendingPathComponent("Expanded.json")
        try JSONEncoder().encode(Project(live:big)).write(to:bigURL,options:.atomic)

        let cards=MTLCopyAllDevices()
        let gpu=Result {try MetalRoom(url:shader)}
        var output=[String]()
        func log(_ line:String){print(line);output.append(line)}
        log("Blocking  •  3D room movement     "+ISO8601DateFormatter().string(from:Date()))
        log(ProcessInfo.processInfo.operatingSystemVersionString)
        if let info=IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let type=IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() {log(type as String)}
        log("Metal devices visible    "+String(cards.count))
        for card in cards {log(card.name)}
        switch gpu {
        case .success(let device):log("Metal pipeline ready on "+device.name)
        case .failure where !cards.isEmpty:log("Metal initialization failed. Only CPU results are available. See the error below.")
        default:break
        }
        if !FileManager.default.contentsEqual(atPath:shader.path,andPath:installed.path) {
            log("Testing the project shader. The installed app has a different shader or is absent.")
        }
        log("Each preview uses two warmup frames and 24 angles alternating studio and set lighting.")
        log("The 16.7 ms target covers frame generation before screen presentation.")
        var hardware=false
        for (path,title) in [(url,"Example apartment"),(bigURL,"Expanded apartment")] {
            let r=RenderReport.run(url:path,gpu:gpu)
            hardware = hardware || r.gpuName != nil
            log("")
            if path==bigURL {
                log("Generated set  •  \(big.zones.count) rooms  •  \(big.items.count) items  •  \(big.keys.count) key lights")
            }
            log(r.summary.replacingOccurrences(of:"Example apartment",with:title))
            if let cpu=r.cpu,let metal=r.gpu,r.metalReady {
                log(String(format:"928 px median speed ratio    CPU time / Metal time %.2f×",cpu.median/metal.median))
                log(metal.p95<=16.7 ? "Metal meets the 16.7 ms target.":"Metal misses the 16.7 ms target.")
            } else if r.gpuName != nil {
                log("GPU comparison incomplete. Check the image, picking and error details above.")
            }
        }
        log("")
        log("The camera monitor, exports and sharp view run on the CPU. This test leaves app settings unchanged.")
        let file=folder.appendingPathComponent(cards.isEmpty && !hardware ? "cpu-only.txt":"on-mac.txt")
        try (output.joined(separator:"\n")+"\n").write(to:file,atomically:true,encoding:.utf8)
        print("Saved",file.path)
    }
}
