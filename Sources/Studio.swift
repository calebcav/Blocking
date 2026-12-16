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
        case furniture="Seating",tables="Tables",decor="Decor",lighting="Lighting",kitchen="Kitchen",build="Structure",favorites="Favorites"
        var icon:String {
            switch self {
            case .furniture:return "sofa.fill"
            case .tables:return "cabinet.fill"
            case .decor:return "leaf.fill"
            case .lighting:return "lightbulb.fill"
            case .kitchen:return "fork.knife"
            case .build:return "door.left.hand.open"
            case .favorites:return "heart.fill"
            }
        }
        var props:[Kind] {
            switch self {
            case .furniture:return [.extra,.sofa,.lounge,.section,.corner,.chaise,.pouf,.chair,.stool,.bench,.bed]
            case .tables:return [.coffee,.desk,.dining,.table,.console,.bookcase,.shelf,.bed,.bench,.counter,.island,.crate]
            case .lighting:return [.camera,.key,.floorLamp,.lamp,.reflector,.diffusion,.flag,.window,.monitor,.wallTV]
            case .decor:return [.plant,.succulent,.rug,.art,.mirror,.recordPlayer,.speaker,.books,.vase,.mug,.curtain,.laptop,.monitor,.wallTV,.crate]
            case .kitchen:return [.island,.sink,.stool,.counter,.fridge,.oven,.microwave,.mug,.vase,.succulent]
            case .build:return [.wall,.door,.window,.screen,.curtain,.art,.wallTV,.mirror,.rug,.flag,.extra]
            case .favorites:return []
            }
        }
    }
    static let props=Kind.allCases.filter{$0 != .actor && $0 != .custom}
    static func matches(_ text:String)->[Kind] {
        let words=text.lowercased().split(whereSeparator:\.isWhitespace)
        return props.filter{kind in
            var tags=kind.rawValue+" "+kind.catalogName
            if kind.module {tags+=" sectional modular sofa couch"}
            if kind == .extra {tags+=" actor person subject"}
            if kind == .sofa {tags+=" couch"}
            if kind == .camera {tags+=" camera tripod"}
            if kind == .key {tags+=" softbox nanlite"}
            if kind == .recordPlayer {tags+=" vinyl record player"}
            if kind == .monitor || kind == .wallTV {tags+=" television monitor"}
            return words.allSatisfy{tags.lowercased().contains($0)}
        }
    }
    @MainActor private static var images=[Kind:CGImage]()
    @MainActor static func image(_ kind:Kind)->CGImage {
        if let cached=images[kind] {return cached}
        let image=kind.thumbnail()
        images[kind]=image
        return image
    }
}
extension Kind {
    var catalogName:String {self == .key ? "Key light":self == .camera ? "R6 tripod":rawValue}
}

struct PropTile:View {
    let kind:Kind
    let active:Bool
    let favorite:Bool
    let star:()->Void
    let choose:()->Void
    @LocalState private var hover=false
    var body:some View {
        let accent=active ? butter:kind.module ? mint:aqua
        ZStack(alignment:.topTrailing) {
            Button(action:choose){
                VStack(spacing:1) {
                    Image(decorative:Library.image(kind),scale:2).resizable().scaledToFit().frame(height:55)
                        .shadow(color:.black.opacity(0.43),radius:4,y:5)
                        .offset(y:hover || active ? -3:1).scaleEffect(hover ? 1.065:1)
                    Text(kind.catalogName).font(.system(size:11,weight:.semibold,design:.rounded))
                        .lineLimit(1).minimumScaleFactor(0.85)
                }.padding(.horizontal,3).frame(maxWidth:.infinity).frame(height:88)
                .foregroundStyle(active ? butter:Color.white.opacity(0.92))
                .background(LinearGradient(colors:[accent.opacity(active ? 0.21:hover ? 0.15:0.045),.clear],startPoint:.top,endPoint:.bottom))
                .background(raised).clipShape(RoundedRectangle(cornerRadius:13))
                .overlay(RoundedRectangle(cornerRadius:13).stroke(active ? butter:hover ? accent.opacity(0.6):hairline,lineWidth:active ? 2:1))
                .contentShape(Rectangle())
            }.buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected:[])
                .draggable("BlockingProp/"+kind.rawValue){Image(decorative:Library.image(kind),scale:2)}
                .contextMenu {Button(favorite ? "Remove from Favorites":"Add to Favorites",action:star)}
            if kind.module {
                Image(systemName:"link").font(.system(size:10,weight:.bold)).foregroundStyle(mint)
                    .padding(6).frame(maxWidth:.infinity,alignment:.leading).allowsHitTesting(false)
            }
            if hover || favorite {
                Button(action:star) {
                    Image(systemName:favorite ? "heart.fill":"heart").font(.system(size:11,weight:.semibold))
                        .foregroundStyle(favorite ? Color(hex:0xFF998F):.white).frame(width:23,height:23)
                        .background(ink.opacity(0.76),in:Circle())
                }.buttonStyle(.plain).padding(3).accessibilityLabel(favorite ? "Unfavorite":"Favorite")
            }
        }.onHover{hover=$0}.animation(.easeOut(duration:0.13),value:hover)
        .help(kind.catalogName+"  ·  "+feet(kind.size[0])+" × "+feet(kind.size[1])+"  ·  "+(kind.module ? "Snap together or extend in the inspector":"Click to place or drag into the room"))
    }
}

struct BuildCatalog:View {
    let kinds:[Kind]
    let pending:Kind?
    let favorites:Set<Kind>
    let star:(Kind)->Void
    let choose:(Kind)->Void
    let empty:String
    @LocalState private var page=0
    var body:some View {
        GeometryReader {geo in
            let capacity=max(1,Int((geo.size.width+8)/98))
            let paging=kinds.count>capacity
            let count=paging ? max(1,Int((geo.size.width-72)/98)):capacity
            let last=max(0,(kinds.count-1)/count)
            let current=min(page,last)
            let start=current*count
            HStack(spacing:8){
                if kinds.isEmpty {
                    Text(empty).font(.callout).foregroundStyle(soft).frame(maxWidth:.infinity)
                } else {
                    if paging {
                        ToolIcon(icon:"chevron.left",title:"Previous page"){page=current-1}.disabled(current==0)
                    }
                    ForEach(kinds.dropFirst(start).prefix(count),id:\.self){k in
                        PropTile(kind:k,active:pending==k,favorite:favorites.contains(k),star:{star(k)},choose:{choose(k)})
                            .frame(maxWidth:128)
                    }
                    if paging {
                        Spacer(minLength:0)
                        ToolIcon(icon:"chevron.right",title:"Next page"){page=current+1}.disabled(current==last)
                    }
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.center)
        }.frame(height:88)
            .onChange(of:kinds){page=0}
    }
}

struct BuildControls:View {
    let kind:Kind
    @Binding var brush:BuildBrush
    let cancel:()->Void
    @LocalState private var painting=false
    var body:some View {
        HStack(spacing:4) {
            Text(kind.catalogName).font(.system(size:13,weight:.bold,design:.rounded)).foregroundStyle(butter)
                .padding(.leading,8)
            Divider().frame(height:18).padding(.horizontal,5)
            if kind.canTurnBeforePlacement {
                Button{brush.rotate()}label:{Label("90°",systemImage:"rotate.left")}
                    .buttonStyle(StudioButton(bold:true)).help("Rotate before placing (⌘R)")
            }
            if kind.takesPaint {
                Button{painting.toggle()}label:{
                    if let finish=brush.finish {Circle().fill(Color(hex:finish.rgb)).frame(width:16,height:16)}
                    else {Image(systemName:"paintpalette.fill")}
                }.buttonStyle(StudioButton(bold:true)).help("Choose a finish before placing")
                    .popover(isPresented:$painting){Palette(title:"Finish",finish:$brush.finish).padding().frame(width:310)}
            }
            Button{brush.repeatPlacement.toggle()}label:{Label("Repeat",systemImage:"square.on.square")}
                .buttonStyle(StudioButton(active:brush.repeatPlacement,bold:true))
                .help("Keep placing copies until you press Escape")
            ToolIcon(icon:"xmark",title:"Done placing (Esc)",action:cancel)
        }.padding(5).fixedSize().background(ink.opacity(0.97),in:RoundedRectangle(cornerRadius:15))
            .overlay(RoundedRectangle(cornerRadius:15).stroke(hairline)).shadow(color:.black.opacity(0.28),radius:6,y:4)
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
                Text(finish.map{$0.rawValue.first=="#" ? $0.rawValue:$0.rawValue.capitalized} ?? "Original").foregroundStyle(.secondary)
                ColorPicker("Custom "+title,selection:Binding(get:{Color(hex:finish?.rgb ?? 0xF8E9D0)},set:{color in
                    guard let rgb=NSColor(color).usingColorSpace(.sRGB) else {return}
                    let r=Int((rgb.redComponent*255).rounded()),g=Int((rgb.greenComponent*255).rounded())
                    let b=Int((rgb.blueComponent*255).rounded())
                    finish = .custom((r<<16)|(g<<8)|b)
                }),supportsOpacity:false).labelsHidden().help("Pick a custom color")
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
    let brush:BuildBrush
    let map:StageMap
    let snap:Bool
    var ghost:Binding<Item?>?=nil
    @LocalState private var hover:CGPoint?
    @LocalState private var turning=false
    @LocalState private var lifting:HeightDrag?
    func place(_ k:Kind,at location:CGPoint,dragged:Bool=false)->Bool{
        let paint=dragged && pending != k ? BuildBrush():brush
        guard Library.props.contains(k),scene.items.count<180,let prop=map.placed(k,location,snap,brush:paint) else{return false}
        ghost?.wrappedValue=nil
        if k == .camera {selection=scene.addCamera(at:prop.p)}
        else {
            var next=scene
            next.items.append(prop)
            scene=next
            selection=prop.id
        }
        if dragged || !paint.repeatPlacement || scene.items.count>=180 {pending=nil}
        hover=nil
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
    private func feedback(_ o:Item)->(String,Color)? {
        if let id=o.parent,let surface=scene.items.first(where:{$0.id==id}) {return ("On "+surface.title,mint)}
        guard o.kind.floorPiece else {return nil}
        if !scene.insideRoom(o) {return ("Outside room",amber)}
        if let other=scene.obstruction(for:o) {return ("Overlaps "+other.title,amber)}
        if snap,scene.snappedFurniture(o).joined {return ("Edges aligned",mint)}
        return nil
    }
    private func preview(_ kind:Kind,_ point:CGPoint) {
        guard let ghost else {return}
        var item=map.placed(kind,point,snap,brush:brush)
        if let id=ghost.wrappedValue?.id {item?.id=id}
        if ghost.wrappedValue != item {ghost.wrappedValue=item}
    }
    func body(content:Content)->some View {
        content.overlay {
            if let k=pending {
                Color.clear.contentShape(Rectangle()).overlay {
                    if let hover,let o=map.placed(k,hover,snap,brush:brush) {
                        let cue=feedback(o)
                        let tint=cue?.1 ?? butter
                        Canvas {ctx,_ in
                            var path=Path()
                            let h=o.wallMounted ? scene.elevation(o)+o.h/2:(o.hangs && o.kind != .door ? scene.windowY(o):scene.elevation(o)+0.04)
                            for (i,p) in [P(-1,-1),P(1,-1),P(1,1),P(-1,1)].enumerated() {
                                let corner=map.project(o.p+P(p.x*o.w/2,p.z*o.d/2).rotate(o.yaw*rad),h)
                                if i==0 {path.move(to:corner)} else {path.addLine(to:corner)}
                            }
                            path.closeSubpath()
                            ctx.fill(path,with:.color(tint.opacity(0.26)))
                            ctx.stroke(path,with:.color(tint),lineWidth:2)
                        }
                        if ghost==nil {
                            Image(decorative:Library.image(k),scale:2).opacity(0.87)
                                .position(map.project(o.p,o.hangs ? 5.1:o.h/2))
                        }
                        if let (message,color)=cue {
                            Text(message).font(.caption.bold()).foregroundStyle(color)
                                .padding(.horizontal,10).padding(.vertical,6).background(ink,in:Capsule())
                                .position(x:bound(hover.x,80,map.size.width-80),y:bound(hover.y+32,18,map.size.height-58))
                                .allowsHitTesting(false)
                        }
                    }
                }.onContinuousHover{phase in
                    if case .active(let point)=phase {
                        hover=point
                        preview(k,point)
                    } else {hover=nil;ghost?.wrappedValue=nil}
                }.onTapGesture{location in _=place(k,at:location)}
                    .onChange(of:brush){if let hover {preview(k,hover)}}
                    .onChange(of:snap){if let hover {preview(k,hover)}}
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
            return place(k,at:p,dragged:true)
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
