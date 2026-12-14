import CoreGraphics
import Foundation
import ImageIO
import CryptoKit

@main struct Reference {
    static func main() throws {
        let project=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Apartment.json")))
        let dir=URL(fileURLWithPath:CommandLine.arguments[1])
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        func record(_ frame:CGImage,_ name:String) throws {
            let digest=SHA256.hash(data:frame.dataProvider!.data! as Data).map{String(format:"%02x",$0)}.joined()
            print(name,digest)
            let dest=CGImageDestinationCreateWithURL(dir.appendingPathComponent(name+".png") as CFURL,"public.png" as CFString,1,nil)!
            CGImageDestinationAddImage(dest,frame,nil)
            guard CGImageDestinationFinalize(dest) else {throw CocoaError(.fileWriteUnknown)}
        }
        func clock()->Double {ProcessInfo.processInfo.systemUptime*1000}
        let s=project.live
        func room(_ degrees:Double,lit:Bool=false,sharp:Bool=false)->CGImage {
            let orbit=Orbit(yaw:degrees,elevation:36,lit:lit)
            let v=RoomView(s,orbit,CGSize(width:960,height:640))
            return s.dollhouse(v,selection:nil,resolution:(sharp ? 1350.0:464.0)/960,samples:sharp ? 12:1)
        }
        for lit in [false,true] {
            let label=lit ? "Lit":"Studio"
            try record(room(36,lit:lit),label)
            var times=[Double]()
            for i in 0..<24 {
                let t=clock()
                _=room(Double(i)*15+6,lit:lit)
                times.append(clock()-t)
            }
            times.sort()
            let t=clock()
            let image=room(36,lit:lit,sharp:true)
            print(label,"CPU 24 moving frames (ms), median", (times[11]+times[12])/2,"p95",times[22],"sharp render ms",clock()-t)
            try record(image,label+"-sharp")
        }
        for shot in project.shots {
            try record(shot.setup.render(width:800,samples:12),shot.name)
        }
        let lab=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Lighting-lab.json")))
        for shot in lab.shots where shot.setup.environment.fog>0 {
            var budget=PreviewBudget(),geometry=RoomGeometry()
            var times=[Double](),edges=[Int]()
            for i in 0..<52 {
                let started=clock()
                let orbit=Orbit(yaw:Double(i)*15+6,elevation:36,lit:true)
                let view=RoomView(shot.setup,orbit,CGSize(width:960,height:640))
                let rows=geometry.prepare(shot.setup,orbit)
                let input=shot.setup.roomInput(view,selection:nil,resolution:budget.edge/960,rows:rows)
                _=input.cpu(1)
                let elapsed=clock()-started
                budget.sample(milliseconds:elapsed)
                if i>=4 {times.append(elapsed);edges.append(input.width)}
            }
            print(shot.name,"adaptive CPU",edges.min()!,"to",edges.max()!,"px · median / p95",FrameTimes(times).summary)
        }
        let cinema=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Cinematic.json")))
        for (index,shot) in cinema.shots.enumerated(){
            let t=clock()
            let image=shot.setup.render(width:800,samples:12)
            print(shot.name,"800 px camera (ms)",Int(clock()-t))
            try record(image,"Cinema-"+String(index+1))
        }
    }
}
