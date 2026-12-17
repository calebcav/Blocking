import Foundation

enum OutputSize:Int,CaseIterable,Codable,Sendable {
    case hd=1280,fullHD=1920,qhd=2560,uhd=3840
    var label:String {
        switch self {
        case .hd:return "HD"
        case .fullHD:return "Full HD"
        case .qhd:return "QHD"
        case .uhd:return "4K"
        }
    }
}

// Response is independent of the pigment and texture. Automatic uses the
// prop and texture to select a finish. Older scenes need no migration.
enum SurfaceResponse:String,CaseIterable,Codable,Sendable {
    case matte="Matte",satin="Satin",gloss="Gloss",metal="Metal",mirror="Mirror"

    // Normal-incidence reflection, roughness, metallic tint and diffuse
    // transport weight. The last value controls what reaches another surface.
    func coefficients(_ bounce:Float)->[Float] {
        switch self {
        case .matte:return [0,1,0,bounce]
        case .satin:return [0.04,0.44,0,bounce]
        case .gloss:return [0.055,0.17,0,bounce]
        case .metal:return [0.87,0.23,1,0]
        case .mirror:return [0.96,0,0,0]
        }
    }
    static func automatic(_ texture:Surface?,_ fallback:Self)->Self {
        switch texture {
        case .grain,.parquet:return .satin
        case .stone,.tiles:return .gloss
        case .linen,.check,.stripe:return .matte
        default:return fallback
        }
    }
}

extension Item {
    var automaticResponse:SurfaceResponse {
        let base:SurfaceResponse
        switch kind {
        case .monitor,.wallTV,.laptop,.window,.mug,.vase,.counter,.sink:base = .gloss
        case .coffee,.dining,.console,.island,.wallCabinet,.bookcase,.fridge,.microwave,.oven,.table,.desk,.bench,.shelf,.door,.camera,.key:base = .satin
        default:base=finish?.wood==true ? .satin:.matte
        }
        return .automatic(texture,base)
    }
}

extension Setup {
    // Only exact mirrors need a secondary ray in Standard. The framed
    // mirror tags its glass in the mesh, leaving the stand and rim opaque.
    var mirrorMask:[UInt8]? {
        guard floorResponse == .mirror || wallResponse == .mirror ||
              items.contains(where:{$0.kind == .mirror || $0.response == .mirror}) else {return nil}
        var flags:[UInt8]=[floorResponse == .mirror ? 1:0,wallResponse == .mirror ? 1:0,0]
        flags += items.map{$0.kind != .mirror && $0.response == .mirror ? 1:0}
        return flags
    }

    // Slots 0, 1 and 2 describe the room floor, walls and ceiling. The
    // remaining records follow the same owner indices as geometry().
    func cinemaMaterials()->[Float] {
        let walls=Float(environment.bounce/100)
        var data=(floorResponse ?? .automatic(flooringTexture,.satin)).coefficients(1)
        data += (wallResponse ?? .automatic(wallTexture,.matte)).coefficients(walls)
        data += SurfaceResponse.matte.coefficients(1)
        for item in items {
            // Boards and flags have their own model in the lighting pass.
            let weight:Float=item.kind == .wall ? walls:(item.kind.lightControl || item.kind == .window || item.kind.aimable ? 0:1)
            data += (item.response ?? item.automaticResponse).coefficients(weight)
        }
        return data
    }
}

// Changing power sources must never edit a shot, its undo history or the
// camera's saved quality. On battery, Cinematic is a temporary per-camera opt-in.
struct RenderPolicy:Equatable {
    private(set) var onBattery:Bool
    private var enabled=Set<UUID>()
    init(onBattery:Bool){self.onBattery=onBattery}
    mutating func update(onBattery next:Bool){
        guard next != onBattery else {return}
        onBattery=next
        enabled.removeAll()
    }
    func cinematic(_ scene:Setup)->Bool {
        onBattery ? enabled.contains(scene.cam.id):scene.framing.cinematic
    }
    mutating func select(_ cinema:Bool,for scene:inout Setup) {
        if !onBattery {scene.framing.cinematic=cinema}
        else if cinema {enabled.insert(scene.cam.id)}
        else {enabled.remove(scene.cam.id)}
    }
    func frame(_ scene:Setup,thumbnail:Bool=false)->Setup {
        let mode=onBattery && thumbnail ? false:cinematic(scene)
        guard mode != scene.framing.cinematic else {return scene}
        var copy=scene
        copy.framing.cinematic=mode
        return copy
    }
}
