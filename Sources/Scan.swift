import Foundation

// Deliberately small interchange format shared with the iPhone companion.
// Meters in RoomPlan world space, yaw in radians.
struct Scan: Codable {
    struct Part:Codable {
        var kind:String
        var x:Double,z:Double,width:Double,height:Double,depth:Double,yaw:Double
    }
    var parts:[Part]
    func makeSetup() throws -> Setup {
        let bad=CocoaError(.fileReadCorruptFile)
        let walls=parts.filter{$0.kind=="Wall"}
        guard let longest=walls.max(by:{$0.width<$1.width}),longest.width>0.5,walls.count>=2,parts.count<=177 else {throw bad}
        let ft=1/0.3048
        var set=[Item]()
        var lower=P(1e6,1e6),upper=P(-1e6,-1e6)
        for p in parts {
            guard let k=Kind(rawValue:p.kind),!k.rig,(0.01...32).contains(p.width),(0.01...7.5).contains(p.height),abs(p.x)<100,abs(p.z)<100,abs(p.yaw)<10,abs(p.depth)<32 else {throw bad}
            var o=Item(k,0,0)
            o.p=P(p.x*ft,p.z*ft).rotate(-longest.yaw)
            let angle=p.yaw-longest.yaw
            o.yaw=atan2(sin(angle),cos(angle))/rad
            o.w=p.width*ft;o.h=p.height*ft;o.d=max(p.depth*ft,0.13)
            if k == .wall {
                let e=o.extent
                lower=P(min(lower.x,o.p.x-e.x),min(lower.z,o.p.z-e.z))
                upper=P(max(upper.x,o.p.x+e.x),max(upper.z,o.p.z+e.z))
            }
            set.append(o)
        }
        var s=Setup()
        s.width=upper.x-lower.x;s.depth=upper.z-lower.z;s.ceiling=longest.height*ft
        s.items=Array(s.items.prefix(3))
        s.items[0].p=P(s.width*0.5,s.depth*0.81)
        s.items[1].p=P(s.width*0.23,s.depth*0.55)
        s.items[2].p=P(s.width*0.5,s.depth*0.34)
        for var o in set {o.p=o.p-lower;s.items.append(o)}
        s.fit()
        guard s.valid else {throw bad}
        return s
    }
}
