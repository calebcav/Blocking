import Foundation
import CoreGraphics

// Exercise the live scheduler without a window server. These measure image
// delivery on the main actor, excluding SwiftUI compositing and presentation.
@main struct Motion {
    @MainActor static func waitFor(_ ready:()->Bool) async throws {
        let deadline=RenderReport.now()+5000
        while !ready() {
            precondition(RenderReport.now()<deadline,"Timed out waiting for a room frame")
            try await Task.sleep(for:.milliseconds(1))
        }
    }
    @MainActor static func main() async throws {
        let scene=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Apartment.json"))).live
        for lit in [false,true] {
            let name=lit ? "Lit":"Studio"
            let motion=RoomMotion()
            func frame(_ i:Int)->RoomFrame {
                let v=RoomView(scene,Orbit(yaw:36+Double(i)*1.1,lit:lit),CGSize(width:960,height:640))
                return RoomFrame(mode:.sharp,adaptive:false,scene:scene,view:v,selection:scene.cam.id)
            }
            var received=[Int](),finished=[Int]()
            var last:CGImage?
            func send(_ i:Int) {
                motion.submit(frame(i),present:{image,sharp in
                    if sharp {finished.append(i)} else {received.append(i)}
                    last=image
                },failed:{fatalError($0)},measured:{_ in})
            }
            send(0)
            try await waitFor{received.last==0}
            received=[]
            let start=RenderReport.now()
            for i in 1...72 {
                send(i)
                let wait=start+Double(i)*1000/120-RenderReport.now()
                if wait>0 {try await Task.sleep(for:.milliseconds(wait))}
            }
            try await waitFor{received.last==72}
            print(name,"120 Hz input ·",received.count,"of 72 previews delivered in",Int(RenderReport.now()-start),"ms")
            precondition(received==received.sorted() && Set(received).count==received.count)
            precondition(finished.isEmpty)
            var times=[Double]()
            for i in 0..<4 {
                send(100+i)
                try await waitFor{received.last==100+i}
                // The editor begins refinement after 145 ms.
                try await Task.sleep(for:.milliseconds(157))
                let t=RenderReport.now()
                send(200+i)
                try await waitFor{received.last==200+i}
                times.append(RenderReport.now()-t)
            }
            print(name,"resuming motion after 157 ms · median / p95",FrameTimes(times).summary)
            motion.stop()
            received=[]
            finished=[]
            for i in 301...350 {send(i)}
            try await waitFor{finished.last==350}
            precondition(received==[350] && finished==[350],"Superseded burst frames reached the display")
            let latest=frame(350)
            let reference=scene.dollhouse(latest.view,selection:scene.cam.id,resolution:1350/960.0,samples:12)
            precondition(last!.dataProvider!.data! as Data == reference.dataProvider!.data! as Data,"Stale or incomplete refinement")
            motion.stop()
            send(400)
            motion.stop()
            try await Task.sleep(for:.milliseconds(200))
            precondition(received==[350] && finished==[350],"Stopped view displayed stale pixels")
            print(name,"latest preview, refinement and cancellation checks passed")
        }
    }
}
