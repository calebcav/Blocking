import Foundation

enum DoorStyle:String,Codable,CaseIterable,Sendable {
    case panels="Panelled",slab="Flush",reeded="Fluted",passage="Open passage"
}
enum WindowPanes:String,Codable,CaseIterable,Sendable {
    case classic="Classic",picture="Picture",studio="Studio grid",casement="Casement"
}
enum ArmPose:String,Codable,CaseIterable,Sendable {
    case rest="Relaxed",talk="Explaining",wave="Waving",listen="On a call"
}

extension Kind {
    var requiresWallMount:Bool {self == .wallTV || self == .wallCabinet}
    var counterUnit:Bool {self == .counter || self == .sink}
    // The sink's stored height includes the faucet.
    var worktopFraction:Double {self == .sink ? 0.75:1}
    var module:Bool {self == .section || self == .corner || self == .chaise}
    var seat:Bool {module || [.bench,.sofa,.chair,.lounge,.pouf,.stool].contains(self)}

    // Proportions stay local to the piece. The shared renderer applies the
    // actual dimensions, position, surface and selection ID in every view.
    func furnish(_ emit:(Double,Double,Double,Double,Double,Double,Int,Double,Double,Bool)->Void) {
        let walnut=0x784731,oak=0xC48C58,bronze=0xBD8351,cream=0xF1DFC2,ink=0x262635
        let sides=[-1.0,1.0]
        func part(_ x:Double,_ y:Double,_ z:Double,_ w:Double,_ h:Double,_ d:Double,
                  _ rgb:Int,_ form:Double = -0.025,_ pitch:Double=0,tint:Bool=false) {
            emit(x,y,z,w,h,d,rgb,form,pitch,tint)
        }
        func feet(_ height:Double,_ inset:Double=0.39) {
            for x in sides {for z in sides {
                part(x*inset,height/2,z*0.36,0.057,height,0.075,walnut,15)
            }}
        }
        switch self {
        case .section,.corner,.chaise,.lounge:
            let arm=self == .lounge,corner=self == .corner
            let deep=self == .chaise
            let cloth=arm ? 0xE19553:0x7E9D88
            feet(0.19)
            part(0,0.25,0,0.994,0.228,0.99,arm ? 0xC4753F:0x537B6B,-0.15,tint:true)
            let back=deep ? 0.14:0.24
            part(0,0.61,-0.5+back/2,0.99,0.75,back,cloth,-0.21,tint:true)
            let seatWidth=arm ? 0.664:corner ? 0.765:0.991
            let x=corner ? 0.108:0.0
            part(x,0.413,back/2,seatWidth,0.215,0.993-back,cloth,-0.19,tint:true)
            part(x,0.735,-0.5+back,seatWidth*0.97,0.505,back*0.81,arm ? 0xEDAB6C:0x95B29F,-0.215,-0.13,tint:true)
            if arm {
                for k in sides {part(k*0.416,0.49,0.046,0.17,0.502,0.895,cloth,-0.22,tint:true)}
            }
            if corner {
                part(-0.389,0.609,0.095,0.221,0.75,0.8,cloth,-0.22,tint:true)
                part(-0.214,0.693,-0.07,0.224,0.396,0.425,0xF6CB71,-0.2)
            }
        case .pouf:
            part(0,0.105,0,0.844,0.21,0.844,walnut,2)
            part(0,0.47,0,0.995,0.682,0.995,0xBB6652,2,tint:true)
            part(0,0.79,0,1,0.055,1,cream,2)
            part(0,0.872,0,0.99,0.255,0.99,0xD98566,2,tint:true)
        case .stool:
            feet(0.91,0.293)
            for k in sides {
                part(0,0.321,k*0.358,0.635,0.051,0.064,bronze)
                part(k*0.293,0.365,0,0.055,0.048,0.765,walnut)
            }
            part(0,0.927,0,1,0.146,1,oak,2,tint:true)
        case .coffee,.dining:
            let low=self == .coffee
            part(0,0.945,0,1,0.11,1,low ? oak:cream,2,tint:true)
            part(0,0.867,0,0.933,0.051,0.933,walnut,2)
            for k in low ? sides:[0.0] {
                part(k*0.26,0.448,0,low ? 0.235:0.318,0.85,low ? 0.54:0.318,walnut,2)
                part(k*0.26,0.044,0,low ? 0.26:0.47,0.088,low ? 0.576:0.47,bronze,2)
            }
        case .console:
            feet(0.217,0.431)
            part(0,0.59,0,1,0.82,0.945,oak,-0.065,tint:true)
            part(0,0.59,0.474,0.338,0.64,0.012,0x4B3029,0)
            part(0,0.58,0.484,0.337,0.055,0.028,oak)
            for k in sides {
                part(k*0.328,0.59,0.476,0.3,0.683,0.04,0xAA7045,-0.025,tint:true)
                part(k*0.208,0.611,0.51,0.022,0.168,0.049,bronze)
            }
        case .bookcase:
            part(0,0.5,-0.456,0.997,1,0.08,walnut)
            for k in sides {part(k*0.478,0.5,0,0.044,1,1,oak,tint:true)}
            for level in 0...4 {
                let y=0.018+Double(level)*0.241
                part(0,y,0,0.958,0.036,1,oak,tint:true)
                if level==4 {break}
                let side=level%2==0 ? 1.0:-1.0
                for (j,color) in [0x385C65,0xE0B65F,0xF0D7B5,0xB65A45,0x567564].enumerated() {
                    let height=0.123+Double((j+level)%3)*0.025
                    part(side*(0.403-Double(j)*0.066),y+0.018+height/2,0.04,0.063,height,0.695,color)
                }
                part(-0.258*side,y+0.072,0,0.29,0.11,0.75,level%2==0 ? 0x6F9593:cream,-0.06)
            }
        case .recordPlayer:
            feet(0.176)
            part(0,0.439,0,1,0.602,1,oak,-0.05,tint:true)
            part(-0.089,0.772,0,0.749,0.09,0.936,ink,2)
            part(-0.089,0.824,0,0.263,0.022,0.327,0xEF8A56,2)
            part(-0.089,0.865,0,0.038,0.069,0.046,cream,2)
            part(0.37,0.875,-0.31,0.117,0.25,0.146,ink,2)
            part(0.37,0.939,-0.024,0.037,0.088,0.612,cream)
            part(0.37,0.907,0.299,0.084,0.143,0.127,ink)
        case .speaker:
            part(0,0.5,-0.018,1,1,0.96,walnut,-0.04,tint:true)
            part(0,0.5,0.461,0.9,0.942,0.039,ink)
            for (y,w) in [(0.332,0.731),(0.758,0.38)] {
                part(0,y,0.482,w,w*0.595,0.036,0x525161,1)
                part(0,y,0.496,w*0.51,w*0.31,0.026,y>0.5 ? bronze:0x17151D,1)
            }
        case .succulent:
            part(0,0.219,0,0.76,0.438,0.76,0xCE7453,2,tint:true)
            part(0,0.421,0,0.82,0.08,0.82,0xEDAE80,2,tint:true)
            part(0,0.469,0,0.708,0.04,0.708,walnut,2)
            for j in 0..<9 {
                let angle=Double(j)*2.4,r=j<6 ? 0.286:0.122
                part(r*cos(angle),j<6 ? 0.621:0.775,r*sin(angle),0.286,0.412,0.29,j%2==0 ? 0x529574:0x88B785,1)
            }
        case .floorLamp:
            part(0,0.016,0,0.647,0.032,0.647,ink,2)
            part(0,0.457,0,0.062,0.893,0.062,bronze,2,tint:true)
            part(0,0.861,0,1,0.267,1,0xFFCB7A,2)
            for y in [0.732,0.989] {part(0,y,0,1,0.019,1,bronze,2,tint:true)}
        case .island:
            part(0,0.055,0,0.846,0.11,0.792,ink)
            part(0,0.5,0,0.928,0.834,0.856,0x4A7576,-0.04,tint:true)
            part(0,0.956,0,1,0.088,1,cream,-0.05)
            for k in sides {
                part(k*0.225,0.51,0.435,0.438,0.695,0.038,0x608887,tint:true)
                part(k*0.16,0.786,0.477,0.149,0.017,0.05,bronze)
            }
        case .counter,.sink,.wallCabinet:
            // Scale the whole base from the worktop, including the door reveals
            // and drawer pulls. Only the sink extends above this plane.
            let upper=self == .wallCabinet,top=worktopFraction
            let low=upper ? 0.0:0.09,high=upper ? 1.0:0.912
            let mid=(low+high)/2,span=high-low
            let depth=upper ? 0.78:0.89
            part(0,mid*top,(depth-1)/2,0.998,span*top,depth,0x3E5854,-0.015,tint:true)
            if !upper {
                part(0,0.045*top,-0.06,0.998,0.09*top,0.77,0x283C3B)
                part(0,0.956*top,0,1,0.088*top,1,0xE7DDCD,-0.014)
            }
            let count=self == .counter ? 3:2
            let step=1/Double(count),front=depth-0.5,thickness=upper ? 0.113:0.055
            for j in 0..<count {
                let x=(Double(j)+0.5)*step-0.5
                part(x,mid*top,front+thickness/2,0.973*step,(span-0.032)*top,thickness,0x527169,-0.018,tint:true)
                part(x,mid*top,front+thickness,0.79*step,(span-0.15)*top,thickness*0.33,0x628078,-0.012,tint:true)
                let pull=front+thickness*1.46
                if upper {
                    part(x*0.29,0.17,pull,0.024,0.167,0.069,0xEEBE71,-0.021)
                } else {
                    part(x,0.79*top,pull,step*0.38,0.021*top,0.037,0xEEBE71,-0.019)
                }
            }
            if self == .sink {
                part(0,0.755,0.035,0.72,0.019,0.667,0xACB5B3,-0.058)
                part(0,0.765,0.035,0.629,0.012,0.535,0x63747A,-0.04)
                part(0,0.772,0.035,0.074,0.004,0.13,0x485357,2)
                part(0,0.76,-0.387,0.079,0.024,0.138,bronze,2)
                part(0,0.872,-0.387,0.042,0.242,0.074,0xD19B60,2)
                part(0,0.981,-0.218,0.043,0.038,0.411,0xD19B60,-0.053)
                part(0,0.949,-0.051,0.044,0.071,0.076,bronze,2)
                part(0.054,0.818,-0.387,0.112,0.018,0.039,0xEEBE71,-0.021)
            }
        case .screen:
            for j in -5...5 {part(Double(j)*0.085,0.5,0,0.04,0.966,0.536,oak,tint:true)}
            for y in [0.017,0.983] {part(0,y,0,1,0.034,1,walnut)}
        default:break
        }
    }
}

struct BuildBrush:Equatable {
    var turns=0
    var repeatPlacement=false
    var finish:Finish?
    mutating func rotate(){turns=(turns+1)%4}
}

extension Kind {
    var takesPaint:Bool {!rig && !person && self != .flag}
    var canTurnBeforePlacement:Bool {
        !rig && !requiresWallMount && ![Kind.art,.window,.door].contains(self)
    }
    var cabinet:Bool {[Kind.counter,.island,.sink,.oven,.fridge,.shelf,.console,.bookcase].contains(self)}
    var floorPiece:Bool {seat || cabinet || [.table,.desk,.dining,.bed,.coffee,.screen,.floorLamp].contains(self)}
}

extension Item {
    var worktopHeight:Double {
        get {h*kind.worktopFraction}
        set {h=newValue/kind.worktopFraction}
    }
    func span(on axis:P)->Double {
        let v=axis.rotate(-yaw*rad)
        return (abs(v.x)*w+abs(v.z)*d)/2
    }
    // Separating axes handle rotated furniture as well as the straight grid.
    func overlaps(_ other:Item)->Bool {
        for yawAngle in [yaw,other.yaw] {
            for axis in [P(1,0),P(0,1)] {
                let n=axis.rotate(yawAngle*rad)
                if abs((p-other.p).dot(n))>=span(on:n)+other.span(on:n)-0.005 {return false}
            }
        }
        return true
    }
    func neighbor(_ kind:Kind,side:Double)->Item {
        var next=Item(kind,0,0,yaw)
        next.h=h
        if kind == .corner {next.rightArm=side>0}
        next.finish=finish;next.texture=texture;next.response=response
        next.p=p+P(side*(w+next.w)/2,(next.d-d)/2).rotate(yaw*rad)
        return next
    }
}

extension Setup {
    func obstruction(for o:Item)->Item? {
        items.first{$0.id != o.id && ($0.kind.floorPiece || $0.kind == .wall) && o.overlaps($0)}
    }
    // Keep the moving unit's width, finish and identity. Older sinks have a
    // deeper cabinet and a slightly lower basin, so aligning backs alone fails.
    func alignedWorktop(_ unit:Item,manual:Bool=false)->Item? {
        guard unit.kind.counterUnit else {return nil}
        var closest:Item?,distance=manual ? 1.5:0.46
        for base in items where base.id != unit.id && base.kind.counterUnit {
            if manual {
                guard base.kind == .counter else {continue}
            } else if cos((unit.yaw-base.yaw)*rad)<0.99999 {continue}
            for side in [-1.0,1.0] {
                var next=unit
                next.p=base.p+P(side*(unit.w+base.w)/2,0).rotate(base.yaw*rad)
                let delta=(next.p-unit.p).length
                guard delta<distance else {continue}
                next.yaw=base.yaw
                next.d=base.d
                next.worktopHeight=base.worktopHeight
                guard next.h<=120,insideRoom(next),obstruction(for:next)==nil else {continue}
                closest=next;distance=delta
            }
        }
        return closest
    }
    // Match the backs of connected sections, even with a deeper chaise.
    // Small corrections only, so a drag can always pull the piece free.
    func snappedFurniture(_ o:Item)->(item:Item,joined:Bool) {
        guard o.kind.floorPiece else {return (o,false)}
        if let match=alignedWorktop(o) {return (match,true)}
        var best=o,dist=0.46
        var joined=false
        func suggest(_ p:P,_ connection:Bool) {
            let delta=(o.p-p).length
            if delta>=dist {return}
            var candidate=o
            candidate.p=p
            guard insideRoom(candidate),obstruction(for:candidate)==nil else {return}
            best=candidate;dist=delta;joined=connection
        }
        if o.kind.module || o.kind.cabinet {
            for base in items where base.id != o.id && (o.kind.module ? base.kind.module:base.kind.cabinet) {
                guard abs(sin((o.yaw-base.yaw)*rad))<0.001 else {continue}
                for side in [-1.0,1.0] {
                    let offset=P(side*(base.w+o.w)/2,(o.d-base.d)/2)
                    suggest(base.p+offset.rotate(base.yaw*rad),true)
                }
            }
        }
        if joined {return (best,true)}
        for edge in shell {
            let n=edge.normal
            guard abs(sin(2*(edge.angle-o.yaw*rad)))<0.001 else {continue}
            let offset=o.span(on:n)+0.07
            let distance=(o.p-edge.a).dot(n)
            if abs(distance-offset)<0.32 {
                suggest(edge.closest(o.p,margin:o.span(on:edge.axis))+n*offset,false)
            }
        }
        return (best,false)
    }
    func extensionPiece(for base:Item,kind:Kind,side:Double)->Item? {
        guard items.count<180,base.kind.module,kind.module else {return nil}
        let next=base.neighbor(kind,side:side)
        guard insideRoom(next),obstruction(for:next)==nil else {return nil}
        return next
    }
}

enum RoomLook:String,CaseIterable {
    case sand="Dune",forest="Grove",loft="Loft",night="Dusk"
    var wall:Finish {
        switch self {
        case .sand:return .custom(0xECD6B9)
        case .forest:return .custom(0x88A698)
        case .loft:return .custom(0xCCD0D0)
        case .night:return .custom(0x475164)
        }
    }
    var floor:Finish {
        switch self {
        case .sand:return .birch
        case .forest:return .oak
        case .loft:return .custom(0xACA69D)
        case .night:return .walnut
        }
    }
}

extension Setup {
    mutating func apply(_ look:RoomLook) {
        paint=look.wall;flooring=look.floor
        flooringTexture=look == .loft ? .stone:look == .forest ? .parquet:.natural
        wallTexture = .natural
    }
}

extension Setup {
    // Infer a run from shared edges instead of storing links that can go stale
    // when a piece is moved, resized, duplicated or deleted.
    func sectionRun(_ start:Item)->Set<UUID> {
        guard start.kind.module else {return []}
        var todo=[start],joined:Set<UUID>=[start.id]
        let pieces=items.filter{$0.kind.module}
        while let current=todo.popLast() {
            for candidate in pieces where !joined.contains(candidate.id) {
                guard cos((current.yaw-candidate.yaw)*rad)>0.99999 else {continue}
                let local=(candidate.p-current.p).rotate(-current.yaw*rad)
                if abs(abs(local.x)-(current.w+candidate.w)/2)<0.015 &&
                    abs(local.z-(candidate.d-current.d)/2)<0.015 {
                    joined.insert(candidate.id)
                    todo.append(candidate)
                }
            }
        }
        return joined
    }
    mutating func matchFabric(_ base:Item) {
        let ids=sectionRun(base)
        for i in items.indices where ids.contains(items[i].id) {
            items[i].finish=base.finish
            items[i].texture=base.texture
            items[i].response=base.response
        }
    }
}
