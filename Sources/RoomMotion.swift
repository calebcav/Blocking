import Foundation
import CoreGraphics

struct RoomFrame:Equatable,Sendable {
    let mode:MotionMode
    let adaptive:Bool
    let scene:Setup
    let view:RoomView
    let selection:UUID?
}

struct RoomTiming {
    let mode:MotionMode
    let edge:Int
    let quickMS:Double,settledMS:Double
}

// Only the atomic stop flag crosses threads. The renderer keeps the owner
// alive until all parallel rows have returned.
final class StillStop:@unchecked Sendable {
    let handle=blockingCreateStop()!
    func cancel(){blockingCancel(handle)}
    var progress:Double {Double(blockingProgress(handle))}
    var cancelled:Bool {blockingCancelled(handle) != 0}
    deinit {blockingReleaseStop(handle)}
}

// Moving a view changes the rays. Reuse the model data while the same wall
// faces and attachments are visible. Even one flipped wall invalidates it.
struct RoomGeometry {
    private var previous:Setup?
    private var cuts=[Bool]()
    private var rows=[Float]()
    mutating func prepare(_ scene:Setup,_ orbit:Orbit)->[Float] {
        let direction=orbit.direction
        var visible=[orbit.walls]
        if orbit.walls {
            if scene.customPlan {
                for zone in scene.zones {
                    for edge in zone.edges {visible.append(edge.normal.dot(direction)>=0)}
                }
            } else {
                visible.append(direction.x>=0)
                visible.append(direction.z>=0)
            }
        }
        for item in scene.items where item.hangs || item.kind == .wall {
            visible.append(!orbit.hides(item,in:scene))
        }
        if scene != previous || visible != cuts {
            rows=scene.geometry(orbit)
            previous=scene
            cuts=visible
        }
        return rows
    }
}

// Automatic can back off in a busy room even when the example apartment is
// fast. Manual modes keep the resolution the user chose.
struct PreviewBudget {
    private(set) var edge=928.0
    private var slow=0,fast=0
    mutating func sample(milliseconds:Double){
        slow=milliseconds>13 ? slow+1:0
        fast=milliseconds<6 ? fast+1:0
        if slow>=2 {
            edge=max(464,edge-116)
            slow=0
        } else if fast>=8 {
            edge=min(928,edge+116)
            fast=0
        }
    }
}

private actor RoomRenderer {
    private var geometry=RoomGeometry()
    private var budget=PreviewBudget()
    func moving(_ frame:RoomFrame)throws->CGImage {
        let start=RenderReport.now()
        let size=frame.view.size
        let adaptive=frame.adaptive && frame.mode != .cpu
        let edge=adaptive ? budget.edge:frame.mode.edge
        let scale=min(1,edge/max(size.width,size.height))
        let rows=geometry.prepare(frame.scene,frame.view.orbit)
        let input=frame.scene.roomInput(frame.view,selection:frame.selection,resolution:scale,rows:rows)
        let pixels=frame.mode == .metal ? try MetalRoom.shared.get().draw(input).rgba:input.cpu(1)
        let image=frame.scene.makeImage(pixels,input.width,input.height)
        if adaptive {budget.sample(milliseconds:RenderReport.now()-start)}
        return image
    }

    func still(_ frame:RoomFrame) async ->CGImage? {
        guard !Task.isCancelled else {return nil}
        let size=frame.view.size
        let scale=min(2,1350/max(size.width,size.height))
        let rows=geometry.prepare(frame.scene,frame.view.orbit)
        let input=frame.scene.roomInput(frame.view,selection:frame.selection,resolution:scale,rows:rows)
        let stop=StillStop()
        return await withTaskCancellationHandler {
            guard !Task.isCancelled else {return nil}
            var bytes=[UInt8](repeating:0,count:input.width*input.height*4)
            blockingRoomStill(input.args,input.rows,input.count,Int32(input.width),Int32(input.height),12,&bytes,stop.handle)
            guard !Task.isCancelled else {return nil}
            return frame.scene.makeImage(bytes,input.width,input.height)
        } onCancel:{stop.cancel()}
    }
}

// A stream of gestures can arrive faster than the screen can be drawn.
// Finish one moving image, then jump directly to the newest input. Only the
// last request can refine, and new input interrupts that work immediately.
@MainActor final class RoomMotion {
    private struct Request {
        let frame:RoomFrame,start:Double
        let present:(CGImage,Bool)->Void
        let failed:(String)->Void
        let measured:(RoomTiming)->Void
    }
    private let renderer=RoomRenderer()
    private var next:Request?
    private var drawing=false
    private var session=0
    private var refinement:Task<Void,Never>?

    func submit(_ frame:RoomFrame,present:@escaping (CGImage,Bool)->Void,
                failed:@escaping (String)->Void,measured:@escaping (RoomTiming)->Void){
        refinement?.cancel()
        refinement=nil
        guard min(frame.view.size.width,frame.view.size.height)>0 else {stop();return}
        next=Request(frame:frame,start:RenderReport.now(),present:present,failed:failed,measured:measured)
        guard !drawing else {return}
        drawing=true
        Task {await drain()}
    }
    func stop(){
        session+=1
        next=nil
        refinement?.cancel()
        refinement=nil
    }
    private func drain() async {
        defer {drawing=false}
        while let job=next {
            next=nil
            let generation=session
            do {
                let image=try await renderer.moving(job.frame)
                guard session==generation else {continue}
                if let waiting=next,waiting.frame.scene.cam.id != job.frame.scene.cam.id {continue}
                let quickMS=RenderReport.now()-job.start
                job.present(image,false)
                guard next==nil,session==generation else {continue}
                let edge=max(image.width,image.height)
                refinement=Task(priority:.utility){ [renderer] in
                    do {try await Task.sleep(for:.milliseconds(145))} catch {return}
                    guard let sharp=await renderer.still(job.frame),!Task.isCancelled else {return}
                    job.present(sharp,true)
                    job.measured(RoomTiming(mode:job.frame.mode,edge:edge,quickMS:quickMS,settledMS:RenderReport.now()-job.start))
                }
            } catch {
                if session==generation {job.failed(error.localizedDescription)}
            }
        }
    }
}
