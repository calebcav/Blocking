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
            case .kitchen:return [.counter,.sink,.wallCabinet,.island,.stool,.fridge,.oven,.microwave,.mug,.vase,.succulent]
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
            if kind == .wallCabinet {tags+=" upper kitchen cabinets cupboard wall mounted overhead"}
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

// The shelf and the stage share window coordinates. No pasteboard session or
// thumbnail follows the mouse. Only the release can modify the project.
@MainActor final class ShelfDrag:ObservableObject {
    struct Sample:Equatable {
        let kind:Kind
        let point:CGPoint
        var released=false

        func local(in rect:CGRect)->CGPoint {
            return CGPoint(x:point.x-rect.minX,y:point.y-rect.minY)
        }
    }
    @Published private(set) var sample:Sample?
    private var cancelled=false
    private var grabbing=false
    func grip(_ active:Bool) {
        if active {
            if !grabbing {NSCursor.closedHand.push()}
            else {NSCursor.closedHand.set()}
        } else if grabbing {NSCursor.pop()}
        grabbing=active
    }
    func move(_ kind:Kind,_ point:CGPoint) {
        guard !cancelled else {return}
        grip(true)
        sample=Sample(kind:kind,point:point)
    }
    func release(_ point:CGPoint) {
        defer {cancelled=false}
        guard let sample,!sample.released else {return}
        grip(false)
        self.sample=Sample(kind:sample.kind,point:point,released:true)
    }
    func cancel(untilRelease:Bool=false) {
        grip(false)
        cancelled=untilRelease && sample != nil
        sample=nil
    }
}

// Draw blocked placements above the whole editor, outside the stage's clip.
// The preference carries window coordinates from the active stage only.
struct BlockedDrop:PreferenceKey,Equatable {
    let item:Item
    let point:CGPoint
    let orbit:Orbit?
    let scale:Double
    static var defaultValue:BlockedDrop? {nil}
    static func reduce(value:inout BlockedDrop?,nextValue:()->BlockedDrop?) {
        if let next=nextValue() {value=next}
    }
}

private let blockedRed=Color(hex:0xFF8078)

private struct FloatingModel:View,Equatable {
    let item:Item
    let orbit:Orbit
    let scale:Double
    var body:some View {
        let model=item.floatingModel(orbit:orbit,scale:scale)
        Image(decorative:model.image,scale:1).resizable()
            .frame(width:model.size.width,height:model.size.height)
            .shadow(color:.black.opacity(0.45),radius:5,y:3)
            .offset(y:-model.lift).opacity(0.91)
    }
}

struct BlockedDropView:View {
    let drop:BlockedDrop
    // Keep the model's local coordinates stable so only its position changes
    // with the pointer, without rendering a fresh mesh for every mouse event.
    private var model:Item {
        var item=drop.item
        item.p=P(0,0)
        return item
    }
    var body:some View {
        GeometryReader {proxy in
            let frame=proxy.frame(in:.global)
            let at=CGPoint(x:drop.point.x-frame.minX,y:drop.point.y-frame.minY)
            let item=drop.item
            Canvas {ctx,_ in
                if drop.orbit==nil {
                    if item.kind.rig || item.kind.person {
                        ctx.fill(Path(ellipseIn:CGRect(x:at.x-13,y:at.y-13,width:26,height:26)),with:.color(item.kind.color))
                        ctx.draw(Text(Image(systemName:item.kind.symbol)).foregroundColor(ink),at:at)
                    } else {
                        item.drawPlan(in:ctx,at:at,unit:drop.scale,chosen:false)
                    }
                }
                var outline=Path()
                for (i,sign) in [P(-1,-1),P(1,-1),P(1,1),P(-1,1)].enumerated() {
                    let v=P(sign.x*item.w/2,sign.z*item.d/2).rotate(item.yaw*rad)
                    let q=drop.orbit.map{P(v.dot($0.right),v.dot($0.direction)*$0.sine)} ?? v
                    let p=CGPoint(x:at.x+q.x*drop.scale,y:at.y+q.z*drop.scale)
                    if i==0 {outline.move(to:p)} else {outline.addLine(to:p)}
                }
                outline.closeSubpath()
                ctx.fill(outline,with:.color(blockedRed.opacity(0.26)))
                ctx.stroke(outline,with:.color(blockedRed),style:StrokeStyle(lineWidth:2,lineJoin:.round,dash:[6,3]))
            }
            if let orbit=drop.orbit {
                FloatingModel(item:model,orbit:orbit,scale:drop.scale).equatable().position(at)
            }
            let below=at.y+min(90,max(32,item.extent.z*drop.scale+21))
            Label("Can’t place here",systemImage:"nosign")
                .font(.system(size:12,weight:.bold,design:.rounded)).foregroundStyle(blockedRed)
                .padding(.vertical,7).padding(.horizontal,11).background(ink,in:Capsule())
                .overlay(Capsule().stroke(blockedRed.opacity(0.8),lineWidth:1.2))
                .shadow(color:.black.opacity(0.32),radius:5,y:3).fixedSize()
                .position(x:bound(at.x,82,frame.width-82),y:bound(below>frame.height-22 ? at.y-35:below,22,frame.height-22))
        }
    }
}

struct PropTile:View {
    let kind:Kind
    let active:Bool
    let favorite:Bool
    let star:()->Void
    let choose:()->Void
    @EnvironmentObject private var shelf:ShelfDrag
    @GestureState private var dragging=false
    @LocalState private var hover=false

    private var tileLabel:some View {
        let accent=active ? butter:kind.module ? mint:aqua
        let tint=accent.opacity(active ? 0.21:hover ? 0.15:0.045)
        let border=active ? butter:hover ? accent.opacity(0.6):hairline
        let shape=RoundedRectangle(cornerRadius:13)
        return VStack(spacing:1) {
            Image(decorative:Library.image(kind),scale:2).resizable().scaledToFit().frame(height:55)
                .shadow(color:.black.opacity(0.43),radius:4,y:5)
                .offset(y:hover || active ? -3:1).scaleEffect(hover ? 1.065:1)
            Text(kind.catalogName).font(.system(size:11,weight:.semibold,design:.rounded))
                .lineLimit(1).minimumScaleFactor(0.85)
        }.padding(.horizontal,3).frame(maxWidth:.infinity).frame(height:88)
            .foregroundStyle(active ? butter:Color.white.opacity(0.92))
            .background(LinearGradient(colors:[tint,.clear],startPoint:.top,endPoint:.bottom))
            .background(raised).clipShape(shape)
            .overlay(shape.stroke(border,lineWidth:active ? 2:1))
            .contentShape(Rectangle())
    }

    private var placementDrag:some Gesture {
        DragGesture(minimumDistance:4,coordinateSpace:.global)
            .updating($dragging){_,active,_ in active=true}
            .onChanged{shelf.move(kind,$0.location)}
            .onEnded{shelf.release($0.location)}
    }

    private var placementHelp:String {
        let hint=kind.module ? "Snap together or extend in the inspector":"Click to place or drag into the room"
        return "\(kind.catalogName)  ·  \(feet(kind.size[0])) × \(feet(kind.size[1]))  ·  \(hint)"
    }

    var body:some View {
        ZStack(alignment:.topTrailing) {
            Button(action:choose){tileLabel}.buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected:[])
                .highPriorityGesture(placementDrag)
                .onChange(of:dragging){if !dragging,shelf.sample?.released != true {shelf.cancel()}}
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
        .help(placementHelp)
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
    @EnvironmentObject private var shelf:ShelfDrag
    @Binding var scene:Setup
    @Binding var selection:UUID?
    @Binding var pending:Kind?
    let brush:BuildBrush
    let map:StageMap
    let snap:Bool
    var ghost:Binding<PlacementPreview?>?=nil
    var movingModel=false
    @LocalState private var hover:CGPoint?
    @LocalState private var turning=false
    @LocalState private var lifting:HeightDrag?
    func place(_ k:Kind,at location:CGPoint,dragged:Bool=false)->Bool{
        let paint=dragged && pending != k ? BuildBrush():brush
        guard Library.props.contains(k),scene.items.count<180,
              let prop=map.preview(k,location,snap,brush:paint).placed else{return false}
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
        if o.kind == .wallCabinet {return ("Bottom "+feet(scene.elevation(o)),mint)}
        guard o.kind.floorPiece else {return nil}
        if !scene.insideRoom(o) {return ("Outside room",amber)}
        if let other=scene.obstruction(for:o) {return ("Overlaps "+other.title,amber)}
        if snap,scene.snappedFurniture(o).joined {return ("Edges aligned",mint)}
        return nil
    }
    private func preview(_ kind:Kind,_ point:CGPoint,dragged:Bool=false) {
        guard let ghost else {return}
        let paint=dragged && pending != kind ? BuildBrush():brush
        let next=map.preview(kind,point,snap,brush:paint,previous:ghost.wrappedValue)
        if ghost.wrappedValue != next {ghost.wrappedValue=next}
    }
    func receive(_ sample:ShelfDrag.Sample?,in rect:CGRect) {
        guard let sample else {
            hover=nil;ghost?.wrappedValue=nil
            return
        }
        let point=sample.local(in:rect)
        if sample.released {
            hover=nil;ghost?.wrappedValue=nil
            if rect.contains(sample.point) {_=place(sample.kind,at:point,dragged:true)}
        } else {
            hover=point
            preview(sample.kind,point,dragged:true)
        }
    }
    @ViewBuilder private func footprint(_ o:Item,_ hover:CGPoint)->some View {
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
        if let (message,color)=cue {
            Text(message).font(.caption.bold()).foregroundStyle(color)
                .padding(.horizontal,10).padding(.vertical,6).background(ink,in:Capsule())
                .position(x:bound(hover.x,80,map.size.width-80),y:bound(hover.y+32,18,map.size.height-58))
                .allowsHitTesting(false)
        }
    }
    func body(content:Content)->some View {
        content.overlay {
            if let hover,let item=ghost?.wrappedValue?.placed {
                footprint(item,hover).allowsHitTesting(false)
            }
            if shelf.sample==nil,let k=pending {
                Color.clear.contentShape(Rectangle()).onContinuousHover{phase in
                    if case .active(let point)=phase {
                        hover=point
                        preview(k,point)
                    } else {hover=nil;ghost?.wrappedValue=nil}
                }.onTapGesture{location in _=place(k,at:location)}
                    .onChange(of:brush){if let hover {preview(k,hover)}}
                    .onChange(of:snap){if let hover {preview(k,hover)}}
            } else if shelf.sample==nil,let obj=scene.items.first(where:{$0.id==selection}) {
                if obj.kind.heightRange != nil,let view=map.view {
                    heightHandle(obj,view)
                }
                if obj.rotatable,map.view?.orbit.hides(obj,in:scene) != true {
                    rotation(obj)
                }
            }
        }.onChange(of:pending){hover=nil;ghost?.wrappedValue=nil}
        .onChange(of:movingModel){shelf.grip(movingModel)}
        .background {
            GeometryReader {proxy in
                let frame=proxy.frame(in:.global)
                if let hover,let sample=ghost?.wrappedValue,!sample.allowed {
                    let at=CGPoint(x:frame.minX+hover.x,y:frame.minY+hover.y)
                    Color.clear.preference(key:BlockedDrop.self,value:BlockedDrop(item:sample.item,point:at,
                                           orbit:map.view?.orbit,scale:map.view?.scale ?? map.unit))
                }
                Color.clear.onChange(of:shelf.sample){_,sample in
                    receive(sample,in:frame)
                    if sample?.released==true {shelf.cancel()}
                }
            }
        }
        .onDisappear{shelf.cancel()}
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
