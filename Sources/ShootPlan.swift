import Foundation
import ImageIO

struct ShootScene:Identifiable,Codable,Equatable,Sendable {
    var id=UUID()
    var name:String
}

enum ShotGroup:Equatable,Hashable {
    case all,planned,unassigned,scene(UUID)
    var id:UUID? {if case .scene(let id)=self {return id};return nil}
    func resolved(in scenes:[ShootScene])->Self {
        if self == .planned,scenes.isEmpty {return .all}
        if let id,!scenes.contains(where:{$0.id==id}) {return .all}
        return self
    }
    func title(in scenes:[ShootScene])->String {
        switch self {
        case .all:return "All shots"
        case .planned:return "All scenes"
        case .unassigned:return "Unassigned"
        case .scene(let id):return scenes.first{$0.id==id}?.name ?? "Scene"
        }
    }
}

struct ShotReference:Codable,Equatable,Sendable {
    var jpeg:Data
    var opacity=0.4

    // Bake in orientation and strip the original's metadata, including location.
    static func read(_ url:URL)throws->Self {
        let options:[CFString:Any]=[kCGImageSourceCreateThumbnailFromImageAlways:true,
                                    kCGImageSourceCreateThumbnailWithTransform:true,
                                    kCGImageSourceThumbnailMaxPixelSize:1280]
        guard let source=CGImageSourceCreateWithURL(url as CFURL,nil),
              let image=CGImageSourceCreateThumbnailAtIndex(source,0,options as CFDictionary) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return Self(jpeg:try encodeJPEG(image))
    }
    var image:CGImage? {
        guard jpeg.count<=4_000_000,let src=CGImageSourceCreateWithData(jpeg as CFData,nil),
              CGImageSourceGetType(src) as String? == "public.jpeg",
              let props=CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [CFString:Any],
              let w=props[kCGImagePropertyPixelWidth] as? Int,let h=props[kCGImagePropertyPixelHeight] as? Int,
              (1...1280).contains(w),(1...1280).contains(h) else {return nil}
        return CGImageSourceCreateImageAtIndex(src,0,nil)
    }
}

func encodeJPEG(_ image:CGImage)throws->Data {
    let data=NSMutableData()
    guard let dst=CGImageDestinationCreateWithData(data,"public.jpeg" as CFString,1,nil) else {throw CocoaError(.fileWriteUnknown)}
    CGImageDestinationAddImage(dst,image,[kCGImageDestinationLossyCompressionQuality:0.88] as CFDictionary)
    guard CGImageDestinationFinalize(dst) else {throw CocoaError(.fileWriteUnknown)}
    return data as Data
}

enum Equipment:String,CaseIterable,Codable,Sendable {
    case camera="Canon R6",lens="24–105 mm",tripod="Tripod",key="Nanlite FS-300B",softbox="Softbox",stand="Light stand"
    case rgb="RGB fixture",reflector="Reflector",diffusion="Diffusion",flag="Black flag"
    var initial:Int {
        switch self {case .camera,.lens,.tripod,.key,.softbox,.stand:return 1;default:return 0}
    }
}

struct Inventory:Codable,Equatable,Sendable {
    private var counts:[String:Int]=[:]
    subscript(_ gear:Equipment)->Int {
        get {counts[gear.rawValue] ?? gear.initial}
        set {counts[gear.rawValue]=newValue==gear.initial ? nil:newValue}
    }
    var valid:Bool {counts.values.allSatisfy{(0...999).contains($0)}}
    func missing(for shot:Shot)->[String] {
        let required=shot.setup.requirements
        return Equipment.allCases.compactMap{gear in
            let short=required[gear,default:0]-self[gear]
            return short>0 ? "\(short) × \(gear.rawValue)":nil
        }
    }
}

extension Setup {
    var requirements:[Equipment:Int] {
        let rigs=cameras.count,fixtures=keys,white=fixtures.filter{$0.fixture.rgb==nil}.count
        return [.camera:rigs,.lens:rigs,.tripod:rigs,.key:white,.softbox:white,.stand:fixtures.count,.rgb:fixtures.count-white,
                .reflector:items.filter{$0.kind == .reflector}.count,.flag:items.filter{$0.kind == .flag}.count,
                .diffusion:items.filter{$0.kind == .diffusion}.count]
    }
}

extension Shot {
    var moving:Bool {setup.cameraMove.keys.count>1}
    var seconds:Double {duration ?? (moving ? setup.cameraMove.seconds:3)}
    var displayTitle:String {name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ? "Untitled shot":name}
    func sample(_ normalized:Double)->Setup {moving ? setup.frame(at:bound(normalized,0,1)):setup}
    var cameraLine:String {
        let scene=sample(0)
        return "Cam \(scene.cam.cameraLetter)  ·  \(Int(scene.focal.rounded())) mm  ·  \(scene.framing.ratio.rawValue)"
    }
}

// One timeline drives the player, shot numbers, equipment list and exports.
struct ShotSequence:Sendable {
    struct Clip:Identifiable,Sendable {
        let shot:Shot,scene:String,number:Int,start:Double
        var id:UUID {shot.id}
        var indexLabel:String {String(format:"%02d",number)}
        var end:Double {start+shot.seconds}
        func sample(at time:Double)->Setup {shot.sample((time-start)/shot.seconds)}
    }
    let clips:[Clip]
    var duration:Double {clips.last?.end ?? 0}
    var peak:[Equipment:Int] {
        clips.reduce(into:[:]){peak,clip in peak.merge(clip.shot.setup.requirements,uniquingKeysWith:max)}
    }
    func at(_ time:Double)->Clip? {clips.first{time<$0.end} ?? clips.last}
    init(_ project:Project,group:ShotGroup = .all) {
        let groups=Dictionary(grouping:project.shots,by:\.sceneID)
        var result=[Clip](),time=0.0
        func add(_ id:UUID?,_ name:String) {
            switch group {
            case .all:break
            case .planned:guard id != nil else {return}
            case .scene,.unassigned:guard group.id==id else {return}
            }
            for shot in groups[id] ?? [] {
                result.append(Clip(shot:shot,scene:name,number:result.count+1,start:time))
                time+=shot.seconds
            }
        }
        for scene in project.scenes ?? [] {add(scene.id,scene.name)}
        add(nil,"Unassigned")
        clips=result
    }
}

extension Project {
    var kit:Inventory {
        get {inventory ?? Inventory()}
        set {inventory=newValue==Inventory() ? nil:newValue}
    }
    var planValid:Bool {
        let ids=Set((scenes ?? []).map(\.id))
        guard ids.count==(scenes?.count ?? 0),inventory?.valid != false else {return false}
        return shots.allSatisfy{shot in
            guard shot.takeLog?.valid != false,shot.sceneID.map(ids.contains) != false,(0.5...120).contains(shot.seconds) else {return false}
            if let ref=shot.reference {return (0...1).contains(ref.opacity) && ref.image != nil}
            return true
        }
    }
    mutating func addScene(_ name:String)->UUID {
        let clean=name.trimmingCharacters(in:.whitespacesAndNewlines)
        let scene=ShootScene(name:clean.isEmpty ? "Scene \((scenes?.count ?? 0)+1)":clean)
        scenes=(scenes ?? [])+[scene]
        return scene.id
    }
    mutating func removeScene(_ id:UUID) {
        scenes?.removeAll{$0.id==id}
        for i in shots.indices where shots[i].sceneID==id {shots[i].sceneID=nil}
    }
    mutating func assign(_ id:UUID,to scene:UUID?) {
        guard scene==nil || scenes?.contains(where:{$0.id==scene})==true,
              let i=shots.firstIndex(where:{$0.id==id}),shots[i].sceneID != scene else {return}
        var shot=shots.remove(at:i)
        shot.sceneID=scene
        shots.append(shot)
    }
    mutating func shift(_ id:UUID,by step:Int) {
        guard let i=shots.firstIndex(where:{$0.id==id}) else {return}
        let siblings=shots.indices.filter{shots[$0].sceneID==shots[i].sceneID}
        guard let j=siblings.firstIndex(of:i),siblings.indices.contains(j+step) else {return}
        shots.swapAt(i,siblings[j+step])
    }
    mutating func move(_ id:UUID,before target:UUID) {
        guard id != target,let i=shots.firstIndex(where:{$0.id==id}),
              let j=shots.firstIndex(where:{$0.id==target}) else {return}
        var shot=shots.remove(at:i)
        let to=i<j ? j-1:j
        shot.sceneID=shots[to].sceneID
        shots.insert(shot,at:to)
    }

    // Keep repeated takes and preserve local edits when an imported ID collides.
    @discardableResult mutating func mergePlan(_ other:Project)->UUID? {
        var active:UUID?
        if inventory==nil {inventory=other.inventory}
        for scene in other.scenes ?? [] where scenes?.contains(where:{$0.id==scene.id}) != true {
            scenes=(scenes ?? [])+[scene]
        }
        var available=shots
        for var shot in other.shots {
            if let i=available.firstIndex(where:{local in
                var copy=shot;copy.id=local.id
                return copy==local
            }) {
                shot=available.remove(at:i)
            } else {
                if shots.contains(where:{$0.id==shot.id}) {shot.id=UUID()}
                shots.append(shot)
            }
            if active==nil,shot.setup==other.live {active=shot.id}
        }
        return active
    }
}
