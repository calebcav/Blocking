import SwiftUI
import AppKit

extension Color {
    init(hex:Int) {self.init(red:Double(hex>>16)/255,green:Double((hex>>8)&255)/255,blue:Double(hex&255)/255)}
}
let ink=Color(hex:0x171923)
let butter=Color(hex:0xFFCF70)
let shelfColor=Color(hex:0x242631)
let soft=Color(hex:0xB6B9CC)
let raised=Color(hex:0x313440)
let hairline=Color.white.opacity(0.085)

struct StudioButton:ButtonStyle {
    var active=false
    var bold=false
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration:Configuration)->some View {
        configuration.label
            .font(.system(size:12,weight:.semibold,design:.rounded))
            .padding(.horizontal,11).frame(height:32)
            .foregroundStyle(active ? ink:(bold ? .white:soft))
            .background(active ? butter:(bold ? raised:Color.clear),in:RoundedRectangle(cornerRadius:10))
            .contentShape(Rectangle())
            .opacity(!enabled ? 0.34:configuration.isPressed ? 0.72:1)
            .scaleEffect(configuration.isPressed ? 0.95:1)
            .animation(.easeOut(duration:0.1),value:configuration.isPressed)
    }
}

struct ToolIcon:View {
    let icon:String
    let title:String
    var active=false
    var action:()->Void
    @LocalState private var hover=false
    var body:some View {
        Button(action:action){Image(systemName:icon).frame(width:13)}
            .buttonStyle(StudioButton(active:active,bold:hover))
            .onHover{hover=$0}.help(title).accessibilityLabel(title)
    }
}

struct LabelCap:View {
    let title:String
    init(_ title:String){self.title=title}
    var body:some View {
        Text(title.uppercased()).font(.system(size:10,weight:.bold,design:.rounded)).tracking(1.3).foregroundStyle(soft)
    }
}

enum Library {
    enum Group:String,CaseIterable {
        case furniture="Furniture",lighting="Lighting",decor="Decor",kitchen="Kitchen",build="Structure"
        var props:[Kind] {
            switch self {
            case .furniture:return [.extra,.sofa,.chair,.bench,.table,.desk,.shelf,.bed,.mirror,.monitor,.wallTV,.flag]
            case .lighting:return [.camera,.key,.reflector,.diffusion,.flag,.window,.lamp,.monitor,.wallTV]
            case .decor:return [.plant,.rug,.art,.mirror,.curtain,.lamp,.books,.vase,.mug,.laptop,.crate]
            case .kitchen:return [.counter,.fridge,.oven,.microwave,.mug,.vase,.books,.crate]
            case .build:return [.wall,.door,.window,.curtain,.art,.wallTV,.rug,.flag,.extra]
            }
        }
    }
    static let props=Kind.allCases.filter{$0 != .actor && $0 != .custom}
    static let images=Dictionary(uniqueKeysWithValues:props.map{($0,$0.thumbnail())})
}
struct PropTile:View {
    let kind:Kind
    let active:Bool
    let choose:()->Void
    @LocalState private var hover=false
    var body:some View {
        Button(action:choose){
            VStack(spacing:2){
                if let image=Library.images[kind] {
                    Image(decorative:image,scale:2).resizable().scaledToFit().frame(height:54)
                        .shadow(color:.black.opacity(0.36),radius:4,y:4)
                        .offset(y:hover ? -4:0)
                }
                Text(kind == .key ? "Key light":kind.rawValue).font(.system(size:11,weight:.medium,design:.rounded)).lineLimit(1)
            }.padding(.horizontal,3).frame(maxWidth:.infinity).frame(height:86)
            .foregroundStyle(active ? butter:Color.white.opacity(0.88))
            .background(active ? butter.opacity(0.13):hover ? Color(hex:0x414452):raised,in:RoundedRectangle(cornerRadius:13))
            .overlay(RoundedRectangle(cornerRadius:13).stroke(active ? butter:hairline,lineWidth:active ? 1.6:1))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover{hover=$0}.animation(.easeOut(duration:0.13),value:hover)
        .help(kind == .mirror ? "Place a mirror to see its reflection in the camera monitor":"Click to place or drag into the room")
        .draggable("BlockingProp/"+kind.rawValue){
            if let image=Library.images[kind] { Image(decorative:image,scale:2) }
        }
    }
}

struct Palette:View {
    let title:String
    @Binding var finish:Finish?
    var body:some View {
        VStack(alignment:.leading,spacing:9){
            HStack {
                Text(title).fontWeight(.semibold)
                Spacer()
                Text(finish?.rawValue.capitalized ?? "Original").foregroundStyle(.secondary)
            }
            HStack(spacing:0) {
                ForEach([nil]+Finish.allCases.map{Optional($0)},id:\.self){choice in
                    Button {finish=choice} label:{
                        ZStack {
                            Circle().fill(choice.map{Color(hex:$0.rgb)} ?? raised).frame(width:19,height:19)
                            if choice==nil { Image(systemName:"arrow.uturn.backward").font(.caption2) }
                            if finish==choice {Circle().stroke(butter,lineWidth:1.6).frame(width:24,height:24)}
                        }.frame(maxWidth:.infinity,minHeight:25).contentShape(Rectangle())
                    }.buttonStyle(.plain).help(choice?.rawValue.capitalized ?? "Original")
                }
            }
        }
    }
}

struct StageTools:ViewModifier {
    @Binding var scene:Setup
    @Binding var selection:UUID?
    @Binding var pending:Kind?
    let map:StageMap
    let snap:Bool
    var ghost:Binding<Item?>?=nil
    @LocalState private var hover:CGPoint?
    @LocalState private var turning=false
    @LocalState private var lifting:HeightDrag?
    func place(_ k:Kind,at location:CGPoint)->Bool{
        guard Library.props.contains(k),scene.items.count<180,let prop=map.placed(k,location,snap) else{return false}
        ghost?.wrappedValue=nil
        if k == .camera {selection=scene.addCamera(at:prop.p)}
        else {
            var next=scene
            next.items.append(prop)
            scene=next
            selection=prop.id
        }
        pending=nil;hover=nil
        return true
    }
    func heightHandle(_ item:Item,_ view:RoomView)->some View {
        let anchor=view.project(item.p,item.h)
        let room=map.size
        // Reserve space for the full rotation ring, even when the knob
        // points directly toward the height control.
        let originX=bound(anchor.x,46,room.width-46)
        let right=originX<170 || (originX>room.width/2 && originX+170<room.width)
        let offset=right ? 110.0 : -110.0
        let center=CGPoint(x:bound(originX+offset,60,room.width-60),y:bound(anchor.y,25,room.height-25))
        let color=item.kind == .camera ? aqua:butter
        return ZStack(alignment:.topLeading){
            Path {line in
                line.move(to:anchor)
                line.addLine(to:center)
            }.stroke(color,lineWidth:1.5).allowsHitTesting(false)
            HStack(spacing:5){
                Image(systemName:"arrow.up.and.down").font(.system(size:13,weight:.bold))
                    .foregroundStyle(ink).frame(width:24,height:24).background(color,in:Circle())
                Text(LengthInput.display(item.h)).font(.system(size:12,weight:.semibold,design:.rounded).monospacedDigit())
                    .foregroundStyle(.white).padding(.trailing,6)
            }.padding(4).background(ink,in:Capsule())
                .overlay(Capsule().stroke(color,lineWidth:lifting==nil ? 1:2))
                .shadow(color:.black.opacity(0.4),radius:4,y:2)
                .contentShape(Capsule())
                .accessibilityLabel(item.kind == .camera ? "Tripod height":"Light height")
                .accessibilityValue(LengthInput.display(item.h))
                .help("Drag up or down to change height. Hold Option and press ↑ or ↓ for one inch.")
                .gesture(DragGesture(minimumDistance:1,coordinateSpace:.named("heightTool"))
                    .onChanged{event in
                        if lifting==nil {lifting=HeightDrag(item,in:view)}
                        lifting?.apply(event.translation.height,to:&scene,snap:snap)
                    }.onEnded{_ in lifting=nil})
                .position(center)
        }.frame(width:room.width,height:room.height,alignment:.topLeading)
            .coordinateSpace(name:"heightTool")
    }
    func rotation(_ o:Item)->some View {
        let y=o.kind.person ? scene.tracking(o.id).surfaceHeight:
            (o.hangs ? scene.windowY(o):scene.elevation(o)+o.h)
        let point=map.project(o.p,y)
        let center=CGPoint(x:bound(point.x,46,map.size.width-46),y:bound(point.y-(o.kind.person || o.kind.aimable ? 0:10),47,map.size.height-47))
        let axis=map.turnDirection(o)
        let knob=CGPoint(x:center.x+33*axis.x,y:center.y+33*axis.z)
        return ZStack(alignment:.topLeading){
            Circle().stroke(.black.opacity(0.34),lineWidth:3).frame(width:66,height:66).position(center).allowsHitTesting(false)
            Circle().stroke(butter.opacity(0.93),lineWidth:1.35).frame(width:66,height:66).position(center).allowsHitTesting(false)
            if turning {
                Text("\(Int(scene.rotationDegrees(o).rounded()))°").font(.caption.monospacedDigit()).padding(4).background(ink,in:Capsule()).position(center).allowsHitTesting(false)
            }
            Image(systemName:"arrow.counterclockwise").font(.system(size:13,weight:.bold))
                .foregroundStyle(ink).frame(width:25,height:25).background(butter,in:Circle()).shadow(radius:3)
                .contentShape(Circle()).help("Drag to rotate · Click for 90°")
                .accessibilityLabel("Rotate "+scene.name(o))
                .gesture(DragGesture(minimumDistance:0,coordinateSpace:.named("stageTools")).onChanged{e in
                    guard hypot(e.translation.width,e.translation.height)>2,
                          let i=scene.items.firstIndex(where:{$0.id==o.id}) else{return}
                    turning=true
                    let offset=P(e.location.x-center.x,e.location.y-center.y)
                    guard offset.length>3 else {return}
                    scene.rotate(i,map.turnDegrees(o,offset:offset),snap:snap)
                }.onEnded {e in
                    if !turning,hypot(e.translation.width,e.translation.height)<=2,
                       let i=scene.items.firstIndex(where:{$0.id==o.id}) {
                        scene.quarterTurn(i)
                    }
                    turning=false
                }).position(knob)
        }.frame(width:map.size.width,height:map.size.height,alignment:.topLeading).coordinateSpace(name:"stageTools")
    }
    func body(content:Content)->some View {
        content.overlay {
            if let k=pending {
                Color.clear.contentShape(Rectangle()).overlay {
                    if let hover,let o=map.placed(k,hover,snap) {
                        Canvas {ctx,_ in
                            var path=Path()
                            let h=o.wallMounted ? scene.elevation(o)+o.h/2:(o.hangs && o.kind != .door ? scene.windowY(o):scene.elevation(o)+0.04)
                            for (i,p) in [P(-1,-1),P(1,-1),P(1,1),P(-1,1)].enumerated() {
                                let corner=map.project(o.p+P(p.x*o.w/2,p.z*o.d/2).rotate(o.yaw*rad),h)
                                if i==0 {path.move(to:corner)} else {path.addLine(to:corner)}
                            }
                            path.closeSubpath()
                            ctx.fill(path,with:.color(butter.opacity(0.28)))
                            ctx.stroke(path,with:.color(butter),lineWidth:2)
                        }
                        if ghost==nil,let image=Library.images[k] {
                            Image(decorative:image,scale:2).opacity(0.85)
                                .position(map.project(o.p,o.hangs ? 5.1:o.h/2))
                        }
                    }
                }.onContinuousHover{phase in
                    if case .active(let point)=phase {
                        hover=point
                        if let ghost {
                            var item=map.placed(k,point,snap)
                            if let id=ghost.wrappedValue?.id {item?.id=id}
                            if ghost.wrappedValue != item {ghost.wrappedValue=item}
                        }
                    } else {hover=nil;ghost?.wrappedValue=nil}
                }.onTapGesture{location in _=place(k,at:location)}
            } else if let obj=scene.items.first(where:{$0.id==selection}) {
                if obj.kind.heightRange != nil,let view=map.view {
                    heightHandle(obj,view)
                }
                if obj.rotatable,map.view?.orbit.hides(obj,in:scene) != true {
                    rotation(obj)
                }
            }
        }.onChange(of:pending){hover=nil;ghost?.wrappedValue=nil}
        .dropDestination(for:String.self){values,p in
            guard let name=values.first, name.hasPrefix("BlockingProp/"),
                  let k=Kind(rawValue:String(name.dropFirst("BlockingProp/".count))) else{return false}
            return place(k,at:p)
        }
    }
}

struct ShotTile:View {
    let name:String
    let active:Bool
    let setup:Setup
    @LocalState private var frame:CGImage?
    var body:some View {
        VStack(alignment:.leading,spacing:4){
            ZStack {
                Color.black
                if let frame {Image(decorative:frame,scale:1).resizable().scaledToFit()}
            }.frame(width:118,height:66).clipShape(RoundedRectangle(cornerRadius:9))
            Text(name).font(.caption).lineLimit(1).foregroundStyle(active ? butter:soft)
        }.frame(width:118)
        .task(id:setup) {
            let result=await Task.detached(priority:.utility){setup.render(width:240,samples:setup.framing.cinematic ? 4:3)}.value
            if !Task.isCancelled {frame=result}
        }
    }
}
