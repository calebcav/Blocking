import Foundation
@main struct Compare {
    static func main(){
        let gpu=Result{try MetalRoom(url:URL(fileURLWithPath:".build/Room.metal"))}
        let r=RenderReport.run(url:URL(fileURLWithPath:"Examples/Apartment.json"),gpu:gpu)
        print("Median / p95: CPU 464",r.baseline?.summary ?? "—","CPU 928",r.cpu?.summary ?? "—")
        print("Sharp CPU render (ms)",r.sharpMS ?? 0)
        print("Metal",r.gpuName ?? "—",r.gpuBase?.summary ?? "—",r.gpu?.summary ?? "—")
        if r.compared>0 {print(r.comparison)}
        if let note=r.note {print(note)}
        print("Recommended",r.recommended.rawValue)
        if case .failure(let error)=gpu {
            guard case GPUError.unavailable=error else {exit(1)}
        }
        if r.cpu==nil || (r.gpuName != nil && !r.metalReady) {exit(1)}
    }
}
