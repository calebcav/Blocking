import Foundation
import CoreGraphics
import ImageIO
import AVFoundation

var checks=0
func check(_ condition:Bool,_ label:String){
    if !condition {
        FileHandle.standardError.write(Data(("Failed check "+String(checks+1)+" – "+label+"\n").utf8))
        exit(1)
    }
    checks+=1
}
MainActor.assumeIsolated {checkAppearance()}
let s=Setup()
check(s.valid && s.issues.isEmpty,"initial room")
check(abs(s.span-5.0619)<0.001,"R6 4K projection")
check(feet(1.999)=="2′ 0″","round inches")
do {
    for (text,inches) in [("12 6",150.0),("12'6\"",150),("12′ 6″",150),("12 ft 6 in",150),
                          ("12 feet 6 inches",150),(" 12’ 6” ",150),("150\"",150),("12.5",150),
                          ("6'",72),("0 8",8),("2' 12\"",36),("5' 8 1/2\"",68.5),
                          ("6 1/2\"",6.5),("1/4 in",0.25),("0′ 0.24″",0.24),("0",0)] {
        let result=LengthInput.parse(text)
        check(result != nil && abs(result!*12-inches)<0.000001,"measurement "+text)
    }
    for bad in ["","  ","'","ft","12' -4\"","1/0 in","6 feet 4 feet","1..5","12 3 4","NaN","-1","1e999","7 yards","3\" 2'"] {
        check(LengthInput.parse(bad)==nil,"reject malformed size "+bad)
    }
    check(LengthInput.display(12.5)=="12′ 6″","format combined value")
    check(LengthInput.display(2.8)=="2′ 9.6″","show fractional inches on existing objects")
    check(LengthInput.display(0.02)=="0′ 0.24″","show nonzero depth on thin objects")
    check(LengthInput.display(11.99999)=="12′ 0″","round across a foot boundary")
    check((0...1200).allSatisfy{n in
        let size=Double(n)/12
        return abs((LengthInput.parse(LengthInput.display(size)) ?? -1)-size)<0.000001
    },"round trip every whole inch through 100 feet")
    let limit=12+7.0/12
    check(snapLength(limit,step:0.5,limit:limit)==limit,"reach wall inside the last half-foot grid cell")
    check(snapLength(12.51,step:0.5,limit:limit)==12.5,"retain nearby grid point")
    check(abs(snapLength(4.16,step:1.0/12,limit:limit)-(4+2.0/12))<1e-9,"inch snapping")
    var edited=s
    edited.width=LengthInput.parse("16′ 7″")!
    edited.depth=LengthInput.parse("12 11")!
    edited.items[3].w=LengthInput.parse("6 ft 3.5 in")!
    let saved=try Project.read(JSONEncoder().encode(Project(live:edited)))
    check(saved.live==edited && LengthInput.display(saved.live.items[3].w)=="6′ 3.5″","save sub-inch measurements")
}
var copy=s
copy.items[0].p=P(0.5,5)
check(!copy.issues.isEmpty,"wall clearance")
copy=s
copy.items[1].p=s.cam.p
check(copy.issues.contains("Stand footprints overlap"),"gear collision")
copy=s
copy.items.append(Item(.wall,7.5,7,30))
check(copy.obstruction(from:s.cam.p,height:s.cam.h)?.kind == .wall,"rotated line of sight")
let positions=s.candidates(span:5)
check(!positions.isEmpty,"shot finder")
for p in positions {
    copy=s;copy.items[0].p=p
    check(abs(copy.span-5)<0.0001 && copy.standIssue(copy.cam)==nil && copy.obstruction(from:p,height:copy.cam.h)==nil,"candidate framing")
}
let project=Project(live:s,shots:[Shot(name:"Portrait",setup:copy)])
let data=try JSONEncoder().encode(project)
let read=try Project.read(data)
check(read==project,"save and restore")
var invalid=project
invalid.live.items=[]
let bad=try JSONEncoder().encode(invalid)
check((try? Project.read(bad))==nil,"bad project")
let rotation=0.38
func part(_ k:String,_ x:Double,_ z:Double,_ w:Double,_ d:Double,_ yaw:Double)->Scan.Part{
    let p=P(x,z).rotate(rotation)+P(1,-0.5)
    return Scan.Part(kind:k,x:p.x,z:p.z,width:w,height:2.5,depth:d,yaw:yaw+rotation)
}
let scan=Scan(parts:[part("Wall",2,0,4,0,0),part("Wall",2,3,4,0,0),part("Wall",0,1.5,3,0,.pi/2),part("Wall",4,1.5,3,0,.pi/2),part("Sofa",2,0.75,2,0.9,0)])
let scanned=try JSONDecoder().decode(Scan.self,from:JSONEncoder().encode(scan)).makeSetup()
check(scanned.valid && abs(scanned.width-4/0.3048-0.13)<0.001 && abs(scanned.depth-3/0.3048-0.13)<0.001,"RoomPlan alignment and scale")
check(abs(scanned.items.last!.p.x-scanned.width*0.5)<0.001,"furniture alignment")
check((try? Scan(parts:[]).makeSetup())==nil,"reject empty scan")
func pixels(_ scene:Setup)->Data{scene.render(width:320,samples:4).dataProvider!.data! as Data}
let initial=pixels(s)
check(initial.count==320*180*4 && Set(initial).count>90,"nonempty frame")
for key in [\Setup.focal,\.pan,\.tilt,\.ambient] {
    var change=s;change[keyPath:key]*=0.8
    if change[keyPath:key]==0 {change[keyPath:key]=9}
    check(initial != pixels(change),"render adjustment")
}
for key in [\KeyLight.diameter,\.kelvin,\.power] {
    var change=s;change.items[1].fixture[keyPath:key]*=0.8
    check(initial != pixels(change),"fixture render adjustment")
}
let png=try s.png()
try png.write(to:URL(fileURLWithPath:".build/shot.png"))
let img=CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithData(png as CFData,nil)!,0,nil)!
check(img.width==1280 && img.height==720,"PNG export")
print("\(checks) checks passed · \(positions.count) clear positions")
for degree in [-45.0,45,-90,90] {
    guard let p=s.keyPlacement(s.keys[0],degrees:degree) else {fatalError("Missing usable side")}
    copy=s;copy.items[1].p=p
    check(abs(copy.keyAngle(copy.keys[0])-abs(degree))<0.001 && copy.issues.isEmpty,"lighting placement")
}
copy=s;copy.ceiling=7
check(copy.keyPlacement(copy.keys[0],degrees:45)==nil,"ceiling clearance")
print("\(checks) total including light placement")
if CommandLine.arguments.contains("--examples") {
    var setups=[Shot]()
    for (label,angle,temp) in [("Front left",-45.0,4300.0),("Side right",90.0,5600.0),("Rim left",-110.0,3000.0)] {
        var demo=s
        guard let whereTo=s.keyPlacement(s.keys[0],degrees:angle) else {fatalError("Example unavailable")}
        demo.items[1].p=whereTo;demo.items[1].fixture.kelvin=temp
        setups.append(Shot(name:label,setup:demo))
        try demo.png().write(to:URL(fileURLWithPath:"Examples/"+label.replacingOccurrences(of:" ",with:"-")+".png"))
    }
    let example=Project(live:setups[0].setup,shots:setups)
    let encoded=try JSONEncoder().encode(example)
    _=try Project.read(encoded)
    try encoded.write(to:URL(fileURLWithPath:"Examples/Three-looks.json"))
    print("Saved three example setups")
}

let view=RoomView(s,Orbit(),CGSize(width:960,height:790))
let roomImage=s.dollhouse(view,selection:s.cam.id,resolution:1,samples:16)
let path=URL(fileURLWithPath:".build/Room.png")
let output=CGImageDestinationCreateWithURL(path as CFURL,"public.png" as CFString,1,nil)!
CGImageDestinationAddImage(output,roomImage,nil)
check(CGImageDestinationFinalize(output),"dollhouse export")
for gear in [s.cam,s.actor,s.keys[0]] {
    let height=gear.kind == .actor ? s.eyes:gear.h
    check(s.pick(view.project(gear.p,height),in:view)==gear.id,"pick "+gear.kind.rawValue)
}
check(s.pick(CGPoint(x:5,y:5),in:view)==nil,"empty space starts orbit")
let initialProject=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Three-looks.json")))
check(initialProject.shots.count==3,"v1 project")
var legacy=project
legacy.live.focal=200
let restored=try Project.read(JSONEncoder().encode(legacy))
check(restored.live.focal==200,"preserve previous focal length")
var wide=s,narrow=s
wide.focal=Setup.zoomRange.lowerBound;narrow.focal=Setup.zoomRange.upperBound
check(wide.focal==24 && narrow.focal==105 && abs(wide.span/narrow.span-105.0/24)<0.000001,"lens limits")
for angle in [0.0,36,90,154,180,245,270,329] {
    let orbit=Orbit(yaw:angle,elevation:41,zoom:1.33,pan:CGSize(width:-7,height:15))
    let v=RoomView(s,orbit,CGSize(width:513,height:380))
    let a=v.project(P(2,3),3.1),b=v.project(P(6,1),3.1)
    let move=v.floorDelta(CGSize(width:b.x-a.x,height:b.y-a.y))
    check((move-P(4,-2)).length<0.0001,"inverse floor projection")
    var solo=s;solo.items=Array(s.items.prefix(3))
    solo.items.append(Item(.table,11,8,52))
    let table=solo.items.last!
    check(solo.pick(v.project(table.p,table.h),in:v)==table.id,"pick rotated table")
    solo.move(table.id,to:P(2.23,5.6),snap:true)
    check(solo.items.last!.p==P(2.25,5.5),"snap move")
    solo.move(table.id,to:P(-1,35),snap:false)
    let stop=solo.items.last!
    check(solo.insideRoom(stop) && abs(stop.p.x-table.extent.x-0.07)<0.00001 && abs(stop.p.z+table.extent.z+0.07-s.depth)<0.00001,"rotated table stops at both walls")
}
var bare=Orbit()
bare.walls=false
let bareView=RoomView(s,bare,view.size)
check(s.geometry(bare).count<s.geometry(Orbit()).count,"wall cutaway")
check(s.pick(bareView.project(s.cam.p,s.cam.h),in:bareView)==s.cam.id,"wall toggle picks")
check(pixels(s)==initial,"orbit leaves camera unchanged")
print("\(checks) checks passed including 3D navigation, selection and zoom")

var chair=s.placed(.chair,at:P(2.17,3.62),snap:true)
check(chair.p == P(2.25,3.5),"drop snapping")
chair.turn(362,snap:true)
check(chair.yaw==0,"turn past 360")
chair.turn(-56,snap:true)
check(chair.yaw == -60,"rotate 15 degree steps")
check((view.ground(view.project(chair.p))-chair.p).length<0.001,"drop location")
for point in [P(0,6),P(7,0),P(7,12),P(15,6)] {
    let window=s.placed(.window,at:point,snap:true)
    check(P(0,1).rotate(window.yaw*rad).dot(P(7.5,6)-window.p)>0,"window faces inward")
}
var day=s
let idx=day.items.firstIndex(where:{$0.kind == .window})!
day.items[idx].daylight=65
check(initial != pixels(day),"daylight visible in camera")
var night=day
night.items[idx].daylight=0
check(initial != pixels(night),"missing value lights example room")
day.paint = .cream
day.flooring = .oak
day.items[3].finish = .lagoon
let edited=Project(live:day)
let loaded=try Project.read(JSONEncoder().encode(edited))
check(edited==loaded,"roundtrip materials and daylight")
var history=History()
history.record(project,edited,now:1,gesture:false)
check(history.restore(edited,redo:false)==project,"undo scene edit")
history.record(edited,project,now:2,gesture:false)
check(history.restore(project,redo:true)==edited,"redo scene edit")
history.record(project,edited,now:3,gesture:false)
var moved=edited
moved.live.items[3].p.x+=0.5
history.record(edited,moved,now:4,gesture:true)
let half=moved
moved.live.items[3].p.x+=0.5
history.record(half,moved,now:4.1,gesture:true)
check(history.restore(moved,redo:false)==edited,"coalesce a continuous drag")
for kind in Kind.allCases where !kind.fixed {
    let bytes=kind.thumbnail().dataProvider!.data! as Data
    check(bytes.contains(255) && bytes.contains(0),"catalog icon "+kind.rawValue)
}
var litOrbit=Orbit()
litOrbit.lit=true
let litView=RoomView(day,litOrbit,CGSize(width:900,height:740))
let stage=day.dollhouse(litView,selection:nil,resolution:1,samples:12)
check((stage.dataProvider!.data! as Data) != (day.dollhouse(RoomView(day,Orbit(),litView.size),selection:nil,resolution:1,samples:12).dataProvider!.data! as Data),"lit room")
let litOut=CGImageDestinationCreateWithURL(URL(fileURLWithPath:".build/Lighting.png") as CFURL,"public.png" as CFString,1,nil)!
CGImageDestinationAddImage(litOut,stage,nil)
check(CGImageDestinationFinalize(litOut),"set lighting preview")
print("\(checks) total checks passed")
for mode in [nil,Optional(view)] {
    let map=StageMap(size:view.size,s:s,view:mode)
    let goal=P(10.31,7.27)
    let pick=map.placed(.plant,map.project(goal),true)
    check(pick?.p==P(10.25,7.25),"catalog location")
    check(map.placed(.chair,CGPoint(x:-1000,y:-1000),true)==nil,"reject outside drop")
    let projected=map.project(P(0.1,4.4),5.1)
    let pane=map.placed(.window,projected,true)
    check(pane?.yaw==90 && pane?.daylight==55,"attach left window")
}
var wrong=day
wrong.items[idx].daylight=105
check(!wrong.valid,"validate window level")
print("\(checks) total including shelf placement")

// Curved geometry must pick as a whole item across angles and poses.
for seated in [true,false] {
    for yaw in [0.0,80.0,170.0,245.0] {
        var pose=s
        pose.items=Array(s.items.prefix(3))
        pose.seated=seated;pose.faceCamera=false;pose.items[2].yaw=yaw
        let camera=RoomView(pose,Orbit(yaw:33,elevation:22),view.size)
        check(pose.pick(camera.project(pose.actor.p,pose.eyes),in:camera)==pose.actor.id,"sculpted portrait hit")
    }
}
let precision=s.render(width:352,samples:12)
check(precision.width==352 && precision.height==198,"resolved monitor dimensions")
let rgba=roomImage.dataProvider!.data! as Data
check(stride(from:3,to:rgba.count,by:4).contains(where:{rgba[$0]>0 && rgba[$0]<255}),"antialiased cutaway transparency")
for kind in Kind.allCases where !kind.fixed {
    var model=s
    var prop=Item(kind,7.5,6,33)
    prop.finish = .walnut
    model.items=Array(model.items.prefix(3))+[prop]
    let geometry=model.geometry(Orbit())
    check(geometry.count%shapeStride==0 && geometry.allSatisfy{$0.isFinite},"valid model for "+kind.rawValue)
}
print("\(checks) total including styled props and close-ups")
let defaultMix=s.monitor(.all)
check(defaultMix==s && s.items[idx].daylightLevel==55,"example window starts on")
check(s.monitor(.without).items[idx].daylightLevel==0 && s.items[idx].daylight==nil,"comparison leaves original unchanged")
check(night.items[idx].daylightLevel==0,"preserve saved zero")
let isolated=s.monitor(.windows)
check(isolated.keys.allSatisfy{$0.fixture.power==0} && isolated.ambient==0,"windows solo")
let soloPixels=pixels(isolated)
let unlit=pixels(night.monitor(.windows))
let cheek=(70*320+142)*4
check(Int(soloPixels[cheek+2])>Int(unlit[cheek+2])+15,"offscreen window actually lights the subject")
var shade=isolated
shade.items.append(Item(.wall,3,4,90))
check(shade.items.last!.kind == .wall && pixels(shade)[cheek+2]<soloPixels[cheek+2],"wall occludes daylight")
var walled=isolated
var wall=Item(.wall,0.16,4,90)
wall.d=0.4;walled.items.append(wall)
walled.items[idx].yaw = -90
check(pixels(walled)[cheek+2]>20,"inward light clears scanned wall")
for pose in Pose.allCases {
    var scene=s
    scene.pose=pose
    let target=scene.headPoint
    check(abs((target-scene.cam.p).angle-scene.aim)<0.001,"camera aims at head")
    let params=scene.lightParameters()
    check(params[11]==target.x && params[12]==scene.eyes && params[13]==target.z,"key tracks head")
    let poseScene=try Project.read(JSONEncoder().encode(Project(live:scene)))
    check(poseScene.live.pose==pose && poseScene.live.valid,"pose persistence")
    if pose != .standing {
        let floor=scene.eyes
        scene.positionSubject(on:scene.items[3])
        check(scene.support?.kind == .sofa && scene.eyes>floor,"surface height")
        check(!scene.issues.contains("Subject inside furniture or wall"),"sofa allowed")
        scene.move(scene.actor.id,to:P(8,6),snap:true)
        check(scene.support==nil,"leave surface")
    }
    if pose.horizontal {
        let preview=scene.render(width:352,samples:12)
        check(preview.width==352 && scene.distance>0,"horizontal preview")
    }
}
print("\(checks) total including daylight and poses")
for pose in [Pose.back,.prone] {
    var figure=s
    figure.pose=pose
    figure.positionSubject(on:figure.items[3])
    let g=figure.geometry()
    let head=stride(from:0,to:g.count,by:shapeStride).first{g[$0+11]==10 && g[$0+13]==2}
    check(head != nil,"lying subject keeps sculpted face")
    let i=head!
    check(abs(Double(g[i+1])-figure.eyes)<0.02 && (P(Double(g[i]),Double(g[i+2]))-figure.headPoint).length<0.02,"face and light target match on cushion")
}
print("\(checks) checks passed")

do {
// Layout, stacking, casting, and imported geometry use identical project data.
let exampleData=try Data(contentsOf:URL(fileURLWithPath:"Examples/Three-looks.json"))
let prior=try Project.read(exampleData)
check(prior.live.rooms==nil && prior.shots.count==3,"load v1 before layout and look fields")
let living=Zone(name:"Lounge",points:[P(0,0),P(14,0),P(14,12),P(4,12),P(4,10),P(0,10)])
let kitchen=Zone(name:"Kitchen",points:[P(14,0),P(14,12),P(23,12),P(23,2),P(21,0)])
check(living.simple && kitchen.simple && !living.overlaps(kitchen),"adjacent, opposite winding, bevel")
check(living.contains(P(9,5)) && !living.contains(P(2,11)),"L-plan recess")
check(living.triangles.count==4 && abs(living.triangles.reduce(0){$0+abs(Zone(name:"",points:$1).area)}-160)<0.001,"concave floor area")
check(!Zone(name:"",points:[P(0,0),P(5,4),P(5,0),P(0,3)]).simple,"crossed walls")
check(living.overlaps(Zone(name:"",points:[P(1,1),P(2,2),P(4,0)])),"nested room")
var flat=Setup()
flat.width=23;flat.rooms=[living,kitchen]
check(flat.valid && flat.withinPlan(P(20,5)) && !flat.withinPlan(P(1,11)),"floor membership")
var badPlan=flat;badPlan.rooms=[living,living]
check(!badPlan.valid,"duplicate room")
badPlan.rooms=[living,kitchen];badPlan.width=15
check(!badPlan.valid,"out of range room")
var through=flat
through.items=Array(through.items.prefix(3))
through.items[0].p=P(18,6);through.items[2].p=P(10,6)
check(through.obstruction(from:through.cam.p,height:through.cam.h)?.kind == .wall,"shared wall blocks lens")
var portal=flat.placed(.door,at:P(13.75,6),snap:true)
check(portal.p==P(14,6) && abs(portal.yaw)==90,"door snaps to partition")
through.items.append(portal)
check(through.obstruction(from:through.cam.p,height:through.cam.h)?.kind == .door,"door closed")
let closedPixels=pixels(through)
through.items[3].swing=90
check(through.obstruction(from:through.cam.p,height:through.cam.h)==nil && pixels(through) != closedPixels,"through an open doorway")
check(through.standIssue(Item(.camera,14,4)) != nil,"no tripod on the jamb")
var pane=flat.placed(.window,at:P(5,0),snap:true)
pane.sill=1.25
check(flat.windowY(pane)==3.25,"lowered window")
var lower=s;lower.items[idx].sill=0.25
check(lower.lightParameters() != s.lightParameters() && pixels(lower) != initial,"window light follows sill")
var stack=Setup()
let table=Item(.table,6,7)
stack.items.append(table)
let books=stack.placed(.books,at:P(6.5,7),snap:true)
stack.items.append(books)
let mug=stack.placed(.mug,at:books.p,snap:true)
stack.items.append(mug)
check(mug.parent==books.id && books.parent==table.id && stack.elevation(mug)==table.h+books.h,"stack through two levels")
let overhead=RoomView(stack,Orbit(),CGSize(width:800,height:600))
let stage=StageMap(size:overhead.size,s:stack,view:overhead)
let onTable=stage.placed(.vase,overhead.project(P(5,7),table.h),true)
check(onTable?.parent==table.id,"place on projected tabletop")
var moved=stack
let tableIndex=stack.items.count-3
moved.items[tableIndex].p=P(8,7)
moved.items[tableIndex].yaw=90
moved.settle(from:stack)
check(moved.items.last!.p==P(8,6.5) && moved.items.last!.yaw==90,"nested props move and turn with table")
moved.items.remove(at:tableIndex)
moved.settle(from:stack)
check(moved.valid && moved.elevation(mug)==books.h,"removing support drops contents")
moved.move(mug.id,to:P(9,9),snap:false)
check(moved.items.last!.parent==nil,"move off surface")
var circular=stack
circular.items[circular.items.count-2].parent=books.id
check(!circular.valid,"parent cycle rejected")
let source=try String(contentsOfFile:"Examples/Gem.obj",encoding:.utf8)
var gem=try Mesh.read(source,name:"Gem",at:P(7.5,6))
check(gem.mesh?.count==22 && gem.w==3,"quads and negative OBJ indices")
for bad in ["f 0 0 0","v nan 0 0\nf 1 1 1","v 0 0 0\nf 1 2 3","v 0 0 0"]{
    check((try? Mesh.read(bad,name:"Bad",at:P(1,1)))==nil,"malformed OBJ")
}
var meshScene=s
meshScene.items.append(gem)
let meshView=RoomView(meshScene,Orbit(yaw:0,elevation:60,walls:false),CGSize(width:900,height:660))
check(meshScene.pick(meshView.project(gem.p,gem.h/2),in:meshView)==gem.id,"select OBJ triangle")
let withoutMesh=pixels(s)
gem.h=6
meshScene.items[meshScene.items.count-1]=gem
check(pixels(meshScene) != withoutMesh,"mesh in monitor")
var cast=s
var second=Item(.extra,9,5,30)
second.individualPose = .sitting;second.tracks=false
second.look=Look(skin:.brown,hair:.bun,outfit:.jacket,top:.clay,bottom:.walnut)
cast.items.append(second)
cast.pose = .prone
let first=cast.actor
cast.focus(second.id)
check(cast.actor.id==second.id && cast.pose == .sitting && !cast.faceCamera && cast.actor.look==second.look,"change camera subject")
check(cast.tracking(first.id).pose == .prone && cast.tracking(first.id).faceCamera,"other pose retained")
cast.focus(first.id)
check(cast.pose == .prone && cast.actorIDs.count==2 && cast.valid,"restore focus")
for surface in Surface.allCases {
    var edited=s;edited.wallTexture=surface
    check(surface == .natural || pixels(edited) != initial,"wall finish "+surface.rawValue)
}
// A usable set with furniture on both sides of the shared wall.
flat.flooring = .oak
flat.paint = .cream
flat.items[3].texture = .linen
flat.items[2].label="Avery"
flat.items[2].p=P(6.25,1.9)
flat.pose = .sitting
flat.items[0].p=P(7.5,9.8)
flat.items[0].h=4.25
flat.items[1].p=P(3,6)
flat.focal=35;flat.pan = -6
second.p=P(8.45,1.9);second.tracks=true;second.label="Morgan"
flat.items.append(second)
portal.swing=75
flat.items.append(portal)
let counter=Item(.counter,17,1.1)
flat.items += [counter,Item(.fridge,20.95,2.7),Item(.oven,21.8,5.35,-90)]
flat.items.append(flat.resting(Item(.microwave,15.8,1.15)))
flat.items.append(flat.resting(Item(.vase,18.5,1.25)))
flat.items += [Item(.table,18.5,8),Item(.chair,18.25,6.2),Item(.chair,18.25,9.85,180)]
flat.items.append(flat.resting(Item(.laptop,18.6,7.9,12)))
flat.items.append(flat.resting(Item(.mug,17.4,8.25)))
flat.items.append(Item(.desk,2.1,1.45))
flat.items.append(flat.resting(Item(.lamp,2.1,1.45)))
flat.items.append(Item(.bench,7.5,5))
flat.items.append(flat.resting(Item(.books,6.5,5)))
gem.w=0.7;gem.d=0.6;gem.h=0.46;gem.p=P(8.5,5);gem.finish = .lagoon
flat.items.append(flat.resting(gem))
var alternate=flat.tracking(second.id)
alternate.focal=65;alternate.pan=0
let example=Project(live:flat,shots:[Shot(name:"Two-shot",setup:flat),Shot(name:"Morgan",setup:alternate)])
let bundled=try JSONEncoder().encode(example)
let again=try Project.read(bundled)
check(again==example && again.live.valid,"portable apartment with cast, stacking, doors and embedded faces")
do {
    var library=Project(live:flat)
    check(again.savedRooms==nil && !library.liveIsSaved,"older projects start without saved rooms")
    let id=library.saveRoom("  Apartment  ")!
    check(library.liveIsSaved && library.shots.isEmpty && library.savedRooms?.first?.name=="Apartment","save a named room without a shot")
    check(library.saveRoom(" ")==nil && library.saveRoom("apartment")==nil,"blank and duplicate names cannot overwrite a room")
    library.use(s)
    check(library.shots.isEmpty && !library.liveIsSaved,"a saved room needs no backup shot when switching")
    let other=library.saveRoom("Living room")!
    let stored=try Project.read(JSONEncoder().encode(library))
    check(stored==library && stored.savedRooms?.last?.setup==flat,"rooms survive project and workspace round trips with all contents")
    library.live.width=18
    library.use(stored.savedRooms!.last!.setup,backup:false)
    check(library.live==flat && library.shots.isEmpty,"opening a saved room restores its setup without changing the shot list")
    library.shots=example.shots
    library.live.ceiling=12
    check(library.savedRooms?.last?.setup==flat,"editing a reopened set leaves the saved copy intact")
    library.renameRoom(id,to:"Living room")
    check(library.savedRooms?.last?.name=="Apartment","reject conflicting room rename")
    library.renameRoom(id,to:"  Loft ")
    library.updateRoom(id)
    check(library.savedRooms?.last?.name=="Loft" && library.savedRooms?.last?.setup==library.live && library.shots==example.shots,"rename and update a room independently of shots")
    let prior=library
    library.removeRoom(id)
    check(library.live==prior.live && library.shots==prior.shots && library.savedRooms?.map(\.id)==[other],"deleting a room affects only the saved copy")
    var edits=History()
    edits.record(prior,library,now:1,gesture:true)
    check(edits.restore(library,redo:false)==prior && edits.restore(prior,redo:true)==library,"undo and redo room deletion")
    library.removeRoom(other)
    check(library.savedRooms==nil,"remove final saved room")
    library.use(s)
    check(library.shots.last?.setup==prior.live && library.shots.count==prior.shots.count+1,"unsaved setups still receive the existing backup when starting over")

    var imported=stored
    imported.live=alternate
    imported.updateRoom(id)
    imported.mergeRooms(stored.savedRooms!)
    let merged=imported
    imported.mergeRooms(stored.savedRooms!)
    check(imported==merged && merged.savedRooms?.count==3 && merged.savedRooms?.last?.name=="Apartment (2)","repeated import handles name and ID conflicts once")
    check(merged.savedRooms?[1].setup==alternate && merged.savedRooms?.last?.setup==flat && merged.savedRooms?.last?.id != id,"preserve local and imported versions of a room")
    for i in 0..<4 {
        var bad=stored
        switch i {
        case 0:bad.savedRooms?[0].id=id
        case 1:bad.savedRooms?[0].name="APARTMENT"
        case 2:bad.savedRooms?[0].name=""
        default:bad.savedRooms?[0].setup.items=[]
        }
        check((try? Project.read(JSONEncoder().encode(bad)))==nil,"reject malformed room \(i)")
    }
}
try bundled.write(to:URL(fileURLWithPath:".build/Apartment.json"))
let wideView=RoomView(flat,Orbit(yaw:27,elevation:40),CGSize(width:1300,height:850))
let apt=flat.dollhouse(wideView,selection:nil,resolution:1,samples:16)
let dest=CGImageDestinationCreateWithURL(URL(fileURLWithPath:".build/Apartment.png") as CFURL,"public.png" as CFString,1,nil)!
CGImageDestinationAddImage(dest,apt,nil)
check(CGImageDestinationFinalize(dest),"export multi-room preview")
try flat.png().write(to:URL(fileURLWithPath:".build/Two-shot.png"))
let below=overhead.ground(overhead.project(P(5,7),table.h))
let above=stack.dragPoint(mug,ground:below,in:overhead)
check((above-P(5,7)).length<0.001,"drag picks raised surface")
var turned=cast
turned.rotate(turned.items.count-1,67,snap:false)
check(turned.items.last?.tracks==false && turned.items.last?.yaw==67,"manual extra rotation")
var free=s
free.move(free.items[idx].id,to:P(3.3,4.6),snap:false)
check(free.items[idx].p==P(3.3,4.6),"window free movement")
let lineModel="v 0 0 0\nv 1 1 1\nv 2 2 2\nf 1 2 3"
check((try? Mesh.read(lineModel,name:"flat",at:P(0,0)))==nil,"reject degenerate geometry")
var partition=s
partition.items=Array(s.items.prefix(3))
partition.items.append(Item(.wall,7.5,7))
let entry=partition.placed(.door,at:P(7.5,7),snap:true)
partition.items.append(entry)
partition.items[4].swing=90
check(partition.obstruction(from:partition.cam.p,height:partition.cam.h)==nil,"freestanding wall cut")
var partial=flat
partial.rooms=[living,Zone(name:"Bay",points:[P(14,3),P(17,3),P(17,9),P(14,9)])]
check(partial.layoutValid,"partial shared edge")
var backwards=living
backwards.points.reverse()
check(backwards.simple && backwards.triangles.count==4 && backwards.overlaps(living),"reversed concave layout")
let testLook=alternate.actor.look
let recolored=pixels(alternate)
var neutral=alternate
neutral.items[2].look=nil
check(testLook != nil && pixels(neutral) != recolored,"subject look reaches camera")
print("\(checks) checks passed including Phase 1")
}

// A TV mounted on a wall is also selectable in plan and emits the same screen
// color in the shot and the 3D room. The mount height is the bottom of the bezel.
do {
    var room=Setup()
    room.items=Array(room.items.prefix(3))
    let clean=pixels(room)
    let cabinet=Item(.shelf,7.5,0.72)
    room.items.append(cabinet)
    var set=room.placed(.monitor,at:cabinet.p,snap:false)
    set.finish = .walnut
    check(set.parent==cabinet.id,"standing TV rests on cabinet")
    var tv=room.tvPlacement(set,onWall:true)!
    check(tv.id==set.id && tv.kind == .wallTV && tv.parent==nil && tv.finish==set.finish,"mount retains TV styling")
    check(room.elevation(tv)>cabinet.h,"new mount clears original cabinet")
    check(tv.yaw==0 && tv.p.z==tv.d/2 && tv.h<set.h && !tv.rotatable,"thin flush mount")
    let restored=room.tvPlacement(tv,onWall:false)!
    check(restored.parent==cabinet.id && abs(restored.d-set.d)<0.001 && abs(restored.h-set.h)<0.001,"return to TV stand")
    room.items.removeLast()
    tv.sill=3.5
    room.items.append(tv)
    check(room.valid && room.elevation(tv)==3.5,"mount height")
    check(pixels(room) != clean,"screen visible to camera")
    let scene=try Project.read(JSONEncoder().encode(Project(live:room)))
    check(scene.live==room,"mounted TV round trip")
    let view=RoomView(room,Orbit(yaw:23,elevation:34),CGSize(width:960,height:740))
    let target=view.project(tv.p,room.elevation(tv)+tv.h/2)
    check(room.pick(target,in:view)==tv.id,"pick wall TV")
    let map=StageMap(size:view.size,s:room,view:view)
    let placement=map.placed(.wallTV,target,false)!
    check((placement.p-tv.p).length<0.001 && abs(room.elevation(placement)-3.5)<0.001,"drop on visible wall")
    let raised=map.wallPanel(tv,at:view.project(P(6,tv.p.z),5+tv.h/2),snap:true)!
    check(raised.id==tv.id && raised.p.x==6 && raised.sill==5,"drag mounted screen across and up")
    let plan=StageMap(size:view.size,s:room,view:nil)
    let side=plan.placed(.wallTV,plan.project(P(0.15,4)),true)!
    check(side.yaw==90 && side.p.x==side.d/2,"mount from plan")
    room.move(tv.id,to:P(14.7,5),snap:false)
    let right=room.items.last!
    check(right.yaw == -90 && abs(right.p.x+right.d/2-room.width)<0.001 && right.sill==3.5,"slide to right wall in free mode")
    check(Orbit().hides(right,in:room) && !Orbit(yaw:-25).hides(right,in:room),"room cutaway hides TV and wall together")
    var larger=room
    larger.width=20;larger.settle(from:room)
    check(abs(larger.items.last!.p.x+right.d/2-20)<0.001,"mount follows resized room")
    let copyID=larger.duplicate(larger.items.last!)
    check(larger.items.last?.id==copyID && larger.items.last?.sill==3.5 && larger.valid,"duplicate mount")
    var partition=Setup()
    var divider=Item(.wall,8,6)
    divider.h=5
    partition.items.append(divider)
    let mounted=partition.placed(.wallTV,at:P(8,5.5),snap:false)
    partition.items.append(mounted)
    check(mounted.wallID==divider.id && abs(mounted.yaw)==180 && abs(mounted.p.z+(divider.d+mounted.d)/2-6)<0.001,"reverse divider face")
    check(abs(partition.elevation(mounted)+mounted.h-5)<0.001,"respect divider height")
    var shifted=partition
    let wallIndex=shifted.items.count-2
    shifted.items[wallIndex].p=P(11,6)
    shifted.items[wallIndex].yaw=90
    shifted.settle(from:partition)
    let attached=shifted.items.last!
    check(attached.wallID==divider.id && attached.yaw == -90 && abs(attached.p.x+(divider.d+attached.d)/2-11)<0.001,"mount follows divider")
    var unit=room
    unit.rooms=[Zone(name:"A",points:[P(0,0),P(7,0),P(7,12),P(0,12)]),Zone(name:"B",points:[P(7,0),P(15,0),P(15,12),P(7,12)])]
    let a=unit.placed(.wallTV,at:P(6.75,8),snap:false)
    let b=unit.placed(.wallTV,at:P(7.25,8),snap:false)
    check(a.yaw == -90 && b.yaw==90 && a.p.x<6.84 && b.p.x>7.16,"mount on either side of shared wall")
    var tiny=room
    tiny.width=3;tiny.depth=3;tiny.fit();tiny.settle(from:room)
    check(tiny.valid && tiny.issues.contains("Check TV size against wall"),"keep oversized TV and flag clearance")
    var demo=Setup()
    demo.items.removeAll{$0.kind == .art}
    var wallScreen=demo.placed(.wallTV,at:P(6.5,0),snap:true)
    wallScreen.sill=3.75
    demo.items.append(wallScreen)
    let camera=RoomView(demo,Orbit(),CGSize(width:960,height:740))
    let dest=CGImageDestinationCreateWithURL(URL(fileURLWithPath:".build/WallTV.png") as CFURL,"public.png" as CFString,1,nil)!
    CGImageDestinationAddImage(dest,demo.dollhouse(camera,selection:nil,resolution:1,samples:14),nil)
    check(CGImageDestinationFinalize(dest),"render mounted TV")
    try JSONEncoder().encode(Project(live:demo)).write(to:URL(fileURLWithPath:".build/walltv.json"))
    try demo.png().write(to:URL(fileURLWithPath:".build/TVFrame.png"))
    print("\(checks) checks passed including wall TVs")
}

do {
    func sameHeading(_ a:Double,_ b:Double)->Bool {abs(atan2(sin(a-b),cos(a-b)))<0.0001}
    var setup=Setup()
    setup.items[0].p=P(11,9)
    let person=setup.actor
    let start=setup.actorAngle
    check(person.rotatable && setup.cam.rotatable && setup.keys[0].rotatable,"primary subject can turn independently of gear")
    check(!setup.canDuplicate(person) && person.kind.fixed,"primary subject stays protected")
    setup.setFaceCamera(false)
    check(!setup.faceCamera && sameHeading(start,setup.actorAngle),"unlock keeps visible heading")
    setup.setFaceCamera(true)
    let before=pixels(setup)
    let aim=setup.aim,key=setup.keys[0],cam=setup.cam
    setup.quarterTurn(2)
    check(!setup.faceCamera && sameHeading(setup.actorAngle,start+90*rad),"quarter turn starts from actual facing")
    check(setup.actor.id==person.id && setup.cam==cam && setup.keys[0]==key && setup.aim==aim,"turning preserves camera target and gear")
    check(before != pixels(setup),"subject turns in monitor")
    let fixed=setup.actorAngle
    setup.items[0].p=P(2,8)
    check(setup.actorAngle==fixed,"manual pose holds after moving camera")
    setup.setFaceCamera(true)
    check(sameHeading(setup.actorAngle,(setup.cam.p-person.p).angle),"resume facing camera")
    for pose in Pose.allCases {
        var rig=setup
        rig.pose=pose
        rig.rotate(2,52,snap:true)
        check(rig.actor.yaw==45 && sameHeading(rig.actorAngle,45*rad),"manual snap for "+pose.rawValue)
        check(rig.faceCamera==pose.horizontal,"preserve only independent head tracking for "+pose.rawValue)
        rig.rotate(2,-143,snap:false)
        check(sameHeading(rig.actorAngle,-143*rad),"free turn for "+pose.rawValue)
        let size=CGSize(width:800,height:620)
        let views:[RoomView?]=[nil,RoomView(rig,Orbit(),size),RoomView(rig,Orbit(yaw:-126,elevation:15),size)]
        for view in views {
            let stage=StageMap(size:size,s:rig,view:view)
            let handle=stage.turnDirection(rig.actor)
            let angle=stage.turnDegrees(rig.actor,offset:handle*33)
            check(abs(handle.length-1)<0.0001 && sameHeading(angle*rad,rig.actorAngle),"handle tracks body across views")
            let origin=stage.project(rig.actor.p)
            let desired=stage.project(rig.actor.p+P(0,pose.horizontal ? -1:1).rotate(29*rad))
            let turn=stage.turnDegrees(rig.actor,offset:P(desired.x-origin.x,desired.y-origin.y))
            check(sameHeading(turn*rad,29*rad),"pointer maps to facing from either view")
        }
    }
    var extra=Item(.extra,9,6)
    extra.individualPose = .sitting
    setup.items.append(extra)
    let primary=setup.actorAngle
    let otherStart=setup.tracking(extra.id).actorAngle
    setup.quarterTurn(setup.items.count-1)
    check(setup.faceCamera && setup.actorAngle==primary && setup.actor.id==person.id,"turning extra keeps primary facing and focus")
    let other=setup.tracking(extra.id)
    check(!other.faceCamera && sameHeading(other.actorAngle,otherStart+90*rad),"extra turns from visible facing")
    setup.rotate(2,-67,snap:false)
    let saved=try Project.read(JSONEncoder().encode(Project(live:setup)))
    check(!saved.live.faceCamera && saved.live.actor.yaw == -67 && saved.live.tracking(extra.id).actorAngle==other.actorAngle,"manual turns persist independently")
    var undo=History()
    let initial=Project(live:s)
    var turned=initial
    turned.live.quarterTurn(2)
    undo.record(initial,turned,now:1,gesture:false)
    check(undo.restore(turned,redo:false)==initial,"undo restores camera-facing behavior")
    print("\(checks) checks passed including subject turns")
}
do {
    let project=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Practical-lights.json")))
    let demo=project.live
    let tvIndex=demo.items.firstIndex(where:{$0.kind == .wallTV})!
    let lampIndex=demo.items.firstIndex(where:{$0.kind == .lamp})!
    check(project.shots.count==4 && demo.issues.isEmpty && demo.pose == .sitting,"practical lighting example")
    let dark=project.shots[0].setup,tv=project.shots[1].setup,lamp=project.shots[2].setup
    check(demo.monitor(.all,mutePracticals:true)==dark && demo==project.shots[3].setup,"mute only affects monitor")
    check(demo.monitor(.windows)==dark.monitor(.windows),"windows solo removes practicals")
    check(tv.monitor(.all,mutePracticals:true)==dark && lamp.monitor(.all,mutePracticals:true)==dark,"matched key, window and camera")
    let off=pixels(dark),screen=pixels(tv),warm=pixels(lamp),both=pixels(demo)
    let left=(73*320+130)*4,right=(73*320+158)*4
    check(Int(screen[left+2])>Int(off[left+2])+40 && screen[left+2]>screen[right+2],"TV lights left cheek from off camera")
    check(Int(warm[right])>Int(off[right])+55 && warm[right]>warm[left],"lamp lights right cheek")
    check(both[left+2]>warm[left+2] && both[right]>screen[right],"lights combine")
    var test=tv
    test.items.append(Item(.flag,1.2,3.42,90))
    check(pixels(test)[left+2]<screen[left+2]/2,"flag blocks TV without hiding face")
    test=tv
    test.items[tvIndex].practical?.dimmer=10
    let dim=pixels(test)
    check(dim[left+2]>off[left+2] && dim[left+2]<screen[left+2],"panel dimming")
    test.items[tvIndex].practical?.dimmer=0
    check(pixels(test)==off,"zero brightness matches off")
    test.items[tvIndex].practical?.dimmer=101
    check(!test.valid,"reject invalid brightness")
    test=tv
    test.items[tvIndex].practical?.tone = .rose
    check(pixels(test)[left+2]<screen[left+2],"screen color changes skin")
    test.items[tvIndex].yaw = -90
    check(pixels(test)[left+2]==off[left+2],"screen emits from front only")
    test=demo
    let table=test.items.firstIndex(where:{$0.id==demo.items[lampIndex].parent})!
    test.items[table].h+=0.6
    let oldY=demo.lightParameters().suffix(11).dropFirst().first!
    check(abs(test.lightParameters().suffix(11).dropFirst().first!-oldY-0.6)<0.001,"lamp light follows support height")
    test=dark
    var stand=Item(.monitor,0.6,4.8,90)
    stand.h=6.6
    test.items.append(stand)
    check(pixels(test)[left+2]>off[left+2]+10,"freestanding screen lights nearby subject")
    let decoded=try Project.read(JSONEncoder().encode(project))
    check(decoded==project,"practical settings persist per shot")
    let legacy=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Apartment.json")))
    check(legacy.live.items.contains(where:{$0.kind == .lamp && $0.practical==nil}),"older project retains decorative light")
    let orbit=Orbit(yaw:55,lit:true)
    let room=RoomView(demo,orbit,CGSize(width:320,height:200))
    check(demo.roomInput(room,selection:nil,resolution:1).cpu(12) != dark.roomInput(room,selection:nil,resolution:1).cpu(12),"3D lighting responds")
    for (index,shot) in project.shots.enumerated() {
        try shot.setup.png().write(to:URL(fileURLWithPath:".build/practical-\(index).png"))
    }
    print("\(checks) checks passed including practical lights")
}
do {
    let apartment=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Apartment.json"))).live
    func uploaded(_ input:RoomInput)->GPUFrame {
        let scene=blockingMakeScene(input.args,input.rows,input.count,Int32(input.width),Int32(input.height))!
        defer {blockingFreeScene(scene)}
        var owners=[Int32](repeating:-2,count:input.width*input.height)
        var bytes=[UInt8](repeating:0,count:owners.count*4)
        testUpload(scene,&owners,&bytes)
        return GPUFrame(rgba:bytes,owners:owners)
    }
    var report=RenderReport()
    check(report.resolve(.automatic) == .cpu && report.resolve(.metal) == .cpu,"safe renderer during startup")
    try report.validate(apartment,draw:uploaded)
    print("CPU upload reference",report.comparison, "maximum channel delta", report.maxChannelDelta)
    check(report.matches && report.maxChannelDelta<=1 && report.maxSilhouette==0,"uploaded scene buffers match all CPU references")
    check(report.compared==7 && report.picks>=7 && report.misses==0,"projected object IDs match picking")
    report.cpu=FrameTimes([3,3,4,5,7])
    check(report.recommended == .sharp && report.resolve(.cpu) == .cpu,"sharp motion on capable CPU, manual override")
    report.gpu=FrameTimes([3,3,4,6,19])
    check(report.recommended == .sharp,"reject slow tails")
    report.gpu=FrameTimes([1,1,2,3,4])
    check(report.recommended == .metal && report.metalReady,"prefer verified faster GPU")
    var mismatch=report
    mismatch.compared=6
    check(!mismatch.metalReady && mismatch.recommended == .sharp,"require the seventh lighting comparison before selecting Metal")
    mismatch=report
    mismatch.maxSilhouette=0.005
    check(!mismatch.metalReady,"reject frame silhouette mismatch")
    mismatch=report
    mismatch.maxOutliers=0.01
    check(!mismatch.metalReady,"reject local color discrepancies")
    report.misses=1
    check(report.recommended == .sharp && report.resolve(.metal) == .cpu,"picking discrepancy disables Metal")
    report.misses=0
    report.note="Frame failed"
    check(!report.metalReady && report.resolve(.metal) == .cpu,"runtime fallback")
    report.cpu=FrameTimes([5,6,7,18])
    check(report.recommended == .cpu,"use 464 px when 928 px is too slow")
    print("\(checks) checks passed including renderer selection and input buffers")
}
do {
    let first=s.keys[0]
    var pair=s
    let secondID=pair.addKey()!
    let secondIndex=pair.items.firstIndex(where:{$0.id==secondID})!
    let second=pair.items[secondIndex]
    check(pair.valid && pair.keys.count==2 && pair.keys[0]==first && second.id != first.id,"add independent key")
    check(second.p.x>s.actor.p.x && !pair.issues.contains("Stand footprints overlap"),"clear opposite side")
    check(pair.name(first)=="Key 1" && pair.name(second)=="Key 2","light selector labels")
    check(pair.keys.allSatisfy{$0.rotatable && $0.manualTilt==nil && !$0.kind.fixed && !$0.blocks},"movable light stands follow face")
    let two=pixels(pair)
    check(two != initial && pair.lightParameters()[7]==2,"second key contributes in camera")
    pair.items[secondIndex].fixture.power=0
    check(pixels(pair)==initial,"dimming the added off-camera key leaves first key unchanged")
    pair.items[secondIndex].fixture=KeyLight(power:34,kelvin:6500,diameter:20)
    pair.items[secondIndex].h=5.5
    check(pixels(pair) != two && pair.keys.first==first,"per-light dimmer, temperature and height")
    let solo=pair.monitor(.windows)
    check(solo.keys.allSatisfy{$0.fixture.power==0} && solo.ambient==0 && pair.keys[1].fixture.power==34,"window solo mutes every key transiently")
    let edited=pair.keys[1]
    let duplicate=pair.duplicate(edited)!
    check(pair.keys.last?.id==duplicate && pair.keys.last?.fixture==edited.fixture && pair.keys.last?.h==edited.h,"duplicate light and settings")
    pair.items.removeAll{$0.id==duplicate}
    let matched=pair
    pair.items.removeAll{$0.id==first.id}
    check(pair.valid && pair.keys==[edited] && pair.actor==s.actor,"remove original without changing the second")
    check(pixels(pair) != pixels(matched),"removal updates camera")
    pair.items.removeAll{$0.kind == .key}
    check(pair.valid && pair.actor==s.actor && pair.cam==s.cam && pair.keys.isEmpty && pair.issues.isEmpty,"remove last key")
    let noLights=pair
    var dim=s
    dim.items[1].fixture.power=0
    check(pixels(noLights)==pixels(dim) && noLights.lightParameters()[7]==0,"no phantom key or stray lighting")
    check(noLights.candidates(span:5).count>=s.candidates(span:5).count,"camera placement respects removed gear")
    pair.quarterTurn(pair.actorIndex)
    check(!pair.faceCamera && pair.actor.id==s.actor.id && pair.items[2].kind == .sofa,"rotation after deletion")
    pair.pose = .sitting
    pair.positionSubject(on:pair.items[2])
    let extra=Item(.extra,9,5)
    pair.items.append(extra)
    pair.focus(extra.id)
    check(pair.actor.id==extra.id && pair.tracking(s.actor.id).pose == .sitting && pair.valid,"tracking with no key")
    let added=pair.addKey()
    check(added != nil && pair.keys.count==1 && pair.actor.id==extra.id && pair.valid,"restore a key after deleting all")
    let project=Project(live:noLights,shots:[Shot(name:"Two keys",setup:matched),Shot(name:"Empty",setup:noLights)])
    let decoded=try Project.read(JSONEncoder().encode(project))
    check(project==decoded && decoded.version==2,"multi-key and zero-key shot round trip")
    var bad=project
    bad.shots[0].setup.items[secondIndex].fixture.kelvin=8000
    check((try? Project.read(JSONEncoder().encode(bad)))==nil,"reject invalid per-light settings")
    let old=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Three-looks.json")))
    check(old.version==2 && Set(old.shots.map{$0.setup.keys[0].fixture.kelvin}).count>1,"legacy shots keep different color temperatures")
    var history=History()
    history.record(Project(live:s),Project(live:noLights),now:1,gesture:true)
    check(history.restore(Project(live:noLights),redo:false).live==s,"undo removing last key")
    let orbit=Orbit(yaw:15,elevation:39,lit:true)
    let view=RoomView(matched,orbit,CGSize(width:720,height:480))
    let full=matched.roomInput(view,selection:edited.id,resolution:0.5)
    let removed=noLights.roomInput(view,selection:nil,resolution:0.5)
    check(full.cpu(12) != removed.cpu(12),"lit 3D redraw handles multiple and zero keys")
    check(matched.pick(view.project(edited.p,edited.h),in:view)==edited.id,"second key is selectable in 3D")
    let minimum=Project(live:noLights)
    var bare=minimum
    bare.live.items=[s.cam,s.actor]
    check(bare.live.valid && (try? Project.read(JSONEncoder().encode(bare)))==bare,"camera and subject alone form a valid scene")
    print("\(checks) checks passed including key light management")
}
do {
    var rig=s
    for viewAngle in [16.0,40,78] {
        let view=RoomView(s,Orbit(yaw:135,elevation:viewAngle),CGSize(width:850,height:610))
        let movement=view.project(s.cam.p,6).y-view.project(s.cam.p,s.cam.h).y
        let lift=HeightDrag(s.cam,in:view)
        lift.apply(movement,to:&rig,snap:false)
        check(abs(rig.cam.h-6)<0.00001 && rig.cam.p==s.cam.p,"lens follows vertical drag independently of orbit")
        check(rig.pitch != s.pitch && pixels(rig) != initial,"vertical movement changes the actual camera view")
        lift.apply(20000,to:&rig,snap:false)
        check(rig.cam.h==0.5,"lowest tripod position")
        lift.apply(-20000,to:&rig,snap:false)
        check(rig.cam.h==9,"highest tripod position")
        lift.apply(movement,to:&rig,snap:true)
        check(rig.cam.h==6,"snapped height uses original drag start")
    }
    rig.adjustHeight(rig.cam.id,inches:1)
    check(abs(rig.cam.h-6-1.0/12)<0.00001 && rig.cam.p==s.cam.p,"one-inch height adjustment")
    let before=rig.cam
    let stand=rig.keys[0]
    let view=RoomView(rig,Orbit(),CGSize(width:900,height:650))
    HeightDrag(stand,in:view).apply(60,to:&rig,snap:true)
    check(rig.keys[0].h<stand.h && rig.keys[0].p==stand.p && rig.cam==before,"independent stand height")
    let saved=try Project.read(JSONEncoder().encode(Project(live:rig)))
    check(saved.live==rig && rig.actor==s.actor,"height and subjects persist")
    print("\(checks) checks passed including tripod height")
}
do {
    func sameAngle(_ a:Double,_ b:Double)->Bool {abs(atan2(sin(a-b),cos(a-b)))<0.0002}
    var rig=s
    rig.pan=14
    rig.tilt = -6
    let viewBefore=rig.aim,pitchBefore=rig.pitch,first=rig.keys[0]
    rig.setFollowing(0,false)
    check(sameAngle(rig.aim,viewBefore) && sameAngle(rig.pitch,pitchBefore),"switching to manual preserves tracking offsets")
    rig.quarterTurn(0)
    check(sameAngle(rig.aim,viewBefore+90*rad) && sameAngle(rig.pitch,pitchBefore),"camera rotates from actual heading without tilting")
    check(rig.keys[0]==first && rig.cam.p==s.cam.p && rig.actor==s.actor && pixels(rig) != initial,"camera turn changes framing in place")
    rig.aimVertically(0,degrees:24)
    let held=rig.aim
    rig.move(rig.cam.id,to:P(3,9),snap:false)
    rig.move(rig.actor.id,to:P(9,5),snap:false)
    check(rig.aim==held && sameAngle(rig.pitch,24*rad),"camera holds both axes after translation")
    rig.setFollowing(0,true)
    check(rig.cam.manualTilt==nil && sameAngle(rig.aim,(rig.headPoint-rig.cam.p).angle+14*rad),"tracking restores previous framing offset")
    rig.recenterCamera()
    check(rig.pan==0 && rig.tilt==0 && sameAngle(rig.aim,(rig.headPoint-rig.cam.p).angle),"Find angles recenters the camera")

    var lit=s
    lit.ambient=0
    lit=lit.monitor(.without)
    let reference=pixels(lit)
    let angle=lit.heading(first),pitch=lit.tiltAngle(first)
    let leftCheek=(70*320+142)*4
    lit.quarterTurn(1)
    check(sameAngle(lit.heading(lit.keys[0]),angle+90*rad) && sameAngle(lit.tiltAngle(lit.keys[0]),pitch),"key turns from face direction")
    lit.quarterTurn(1)
    let away=pixels(lit)
    check(Int(reference[leftCheek])>Int(away[leftCheek])+15,"aiming the actual softbox away darkens the face")
    check(lit.cam==s.cam && lit.keys[0].p==first.p,"camera and stand stay put during light turn")
    lit.setFollowing(1,true)
    check(pixels(lit)==reference,"follow restores original lighting")
    lit.aimVertically(1,degrees:85)
    check(sameAngle(lit.heading(lit.keys[0]),angle) && pixels(lit)[leftCheek]<reference[leftCheek],"vertical light aim changes illumination independently")
    lit.rotate(1,-53,snap:true)
    check(lit.keys[0].yaw == -60 && lit.keys[0].manualTilt==85,"turn snaps to 15 degrees without changing tilt")
    let manual=lit.keys[0]
    _=lit.addKey()
    let automatic=lit.keys[1]
    let target=lit.heading(automatic)
    lit.move(lit.actor.id,to:P(8.5,5),snap:false)
    check(!sameAngle(target,lit.heading(automatic)) && lit.keys[0]==manual && lit.keys[1].manualTilt==nil,"each key follows independently")
    let args=lit.lightParameters()
    check(args[7]==2 && args[22]==lit.headPoint.x && args[23]==lit.eyes && args[24]==lit.headPoint.z,"second key still points at the subject")
    check(sameAngle(P(args[11]-manual.p.x,args[13]-manual.p.z).angle,manual.yaw*rad) && args[12]>manual.h,"first beam uses its own heading and elevation")
    lit.rotate(0,137,snap:false)
    lit.aimVertically(0,degrees:-13)
    let saved=Project(live:lit,shots:[Shot(name:"Manual",setup:lit),Shot(name:"Follow",setup:s)])
    let restored=try Project.read(JSONEncoder().encode(saved))
    check(saved==restored && pixels(restored.live)==pixels(lit),"manual rig aim persists per shot")
    lit.items[1].manualTilt=91
    check(!lit.valid,"reject out-of-range manual tilt")
    let legacy=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Apartment.json")))
    check(([legacy.live]+legacy.shots.map(\.setup)).allSatisfy{$0.items.allSatisfy{$0.manualTilt==nil}},"existing shots keep tracking")
    for gear in [restored.live.cam]+restored.live.keys {
        let scene=restored.live,size=CGSize(width:900,height:630)
        for view in [nil,RoomView(scene,Orbit(),size),RoomView(scene,Orbit(yaw:-142,elevation:12),size)] {
            let map=StageMap(size:size,s:scene,view:view)
            let dir=map.turnDirection(gear)
            let degrees=map.turnDegrees(gear,offset:dir*33)
            check(sameAngle(scene.heading(gear),degrees*rad),"rotation handle maps to actual gear heading at each orbit")
            let a=map.project(gear.p,gear.h),b=map.project(gear.p+P(0,1).rotate(38*rad),gear.h)
            let drag=map.turnDegrees(gear,offset:P(b.x-a.x,b.y-a.y))
            check(sameAngle(drag*rad,38*rad),"drag direction in floor plan and 3D")
        }
    }
    let orbit=Orbit(lit:true)
    let v=RoomView(s,orbit,CGSize(width:320,height:220))
    var turned=s
    turned.rotate(1,-90,snap:false)
    check(turned.roomInput(v,selection:nil,resolution:1).cpu(12) != s.roomInput(v,selection:nil,resolution:1).cpu(12),"lit 3D and anti-aliased pass use manual light")
    let before=turned.geometry(orbit)
    turned.quarterTurn(0)
    check(turned.geometry(orbit) != before,"3D camera body turns with monitor")
    var history=History()
    history.record(Project(live:s),Project(live:turned),now:1,gesture:true)
    check(history.restore(Project(live:turned),redo:false).live==s,"undo gear turns restores following")
    print("\(checks) checks passed including independent camera and softbox aim")
}
do {
    var budget=PreviewBudget()
    budget.sample(milliseconds:100)
    check(budget.edge==928,"one slow frame does not lower resolution")
    for _ in 0..<12 {budget.sample(milliseconds:24)}
    check(budget.edge==464,"bounded adaptive preview")
    for _ in 0..<40 {budget.sample(milliseconds:4)}
    check(budget.edge==928,"preview detail recovers when scene is faster")
    var cache=RoomGeometry()
    for file in ["Apartment","Practical-lights"] {
        var room=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/"+file+".json"))).live
        for walls in [true,false] {
            for yaw in [-175.0,-121,-99,-90,-89,-41,0,4,21,68,91,162,179] {
                let orbit=Orbit(yaw:yaw,walls:walls,lit:yaw>30)
                check(cache.prepare(room,orbit)==room.geometry(orbit),"orbital cutaways match uncached geometry")
            }
        }
        room.quarterTurn(0)
        let orbit=Orbit(yaw:179,walls:false,lit:true)
        check(cache.prepare(room,orbit)==room.geometry(orbit),"camera turn invalidates cached vertices")
    }
    print("\(checks) checks passed including orbit geometry and automatic resolution")
}

do {
    let demo=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Focus.json")))
    let frames=demo.shots.map(\.setup)
    check(frames.count==4 && demo.live==frames[1] && frames.allSatisfy{$0.pose == .sitting && $0.issues.isEmpty},"four usable portrait setups")
    let portrait=frames[1],wide=frames[0].focusPlane!,tight=portrait.focusPlane!,closed=frames[2].focusPlane!
    check(s.optics.mode == .subject && s.optics.aperture==4,"new scene uses f/4 and eye focus")
    check(wide.distance==tight.distance && tight.distance==closed.distance,"zoom and iris preserve focus distance")
    check(abs(tight.distance-5.90)<0.01 && abs(tight.near-5.74)<0.02 && abs(tight.far!-6.06)<0.02,"85 mm f/4 eye plane and depth limits")
    check(wide.near<tight.near && wide.far!>tight.far!,"zooming in narrows depth")
    check(closed.near<tight.near && closed.far!>tight.far! && closed.radius<tight.radius,"stopping down increases depth")
    let crop=FocusPlane(distance:tight.distance,focalMM:85,aperture:4,crop:0.625)
    check(crop.near>tight.near && crop.far!<tight.far!,"smaller acceptable blur circle on cropped sensor")
    let deep=FocusPlane(distance:40,focalMM:24,aperture:16,crop:1)
    check(deep.far==nil && deep.rangeLabel.hasSuffix("∞"),"depth range can include infinity")
    var wall=s
    wall.items=[s.cam,s.actor]
    wall.items[1].p=P(1,4)
    wall.rotate(0,180,snap:false)
    wall.aimVertically(0,degrees:0)
    for u in [0.08,0.5,0.93] {
        check(abs((wall.focusDepth(u:u,v:0.5) ?? 0)-wall.cam.p.z)<0.001,"off-axis clicks use axial distance on a flat wall")
    }
    check(wall.focusDepth(u:-0.1,v:0.2)==nil && wall.focusDepth(u:0.5,v:1.1)==nil,"clicks must stay inside the monitor")
    wall.aimVertically(0,degrees:-35)
    let floor=wall.focusDepth(u:0.5,v:0.5)!
    check(abs(floor-wall.cam.h/sin(35*rad))<0.001,"pitched focus ray reaches the floor")
    check(wall.focusDepth(u:0.5,v:0.95)!<floor,"monitor y axis points down")
    let face=portrait.focusDepth(u:0.43,v:0.43)!
    let art=portrait.focusDepth(u:0.08,v:0.36)!
    check(abs(face-tight.distance)<0.1 && art-face>4,"click the face in front of the wall art")
    var scene=portrait
    scene.setFocusDistance(art)
    check(scene==frames[3] && scene.cam==portrait.cam && scene.keys==portrait.keys,"focus click only changes focus")
    let saved=try Project.read(JSONEncoder().encode(demo))
    check(saved==demo,"lens and manual distance saved per shot")
    check(scene.monitor(.windows,mutePracticals:true).optics==scene.optics,"light comparisons preserve the lens")
    scene.changeFocus(.subject)
    scene.changeFocus(.manual)
    scene.items[0].p.z-=1
    check(scene.focusPlane?.distance==tight.distance,"manual holds the captured eye distance")
    scene.changeFocus(.subject)
    check(scene.focusPlane!.distance<tight.distance-0.9,"subject focus follows the tripod")
    let other=Item(.extra,8,7)
    scene.items.append(other)
    scene.focus(other.id)
    check(scene.actor.id==other.id && scene.focusPlane!.distance<3,"subject focus follows the new actor")
    for pose in Pose.allCases {
        var rest=portrait
        rest.pose=pose
        if pose != .standing {rest.positionSubject(on:rest.items[3])}
        for follow in [true,false] {
            rest.faceCamera=follow
            check(rest.focusPlane != nil && abs(rest.focusPlane!.distance-rest.distance)<2,"focus on posed head, including head turns")
        }
    }
    scene.rotate(0,0,snap:false)
    scene.aimVertically(0,degrees:0)
    check(scene.focusPlane==nil,"subject behind camera gives no invalid plane")
    scene.setFocusDistance(4.5)
    scene.setFocusDistance(0)
    scene.setFocusDistance(.nan)
    scene.setAperture(-1)
    check(scene.optics.manualFeet==4.5 && scene.optics.aperture==4,"invalid controls ignored")
    scene.optics.aperture=0
    check(!scene.valid && (try? Project.read(JSONEncoder().encode(Project(live:scene))))==nil,"invalid aperture rejected on load")
    scene.optics.aperture=4
    scene.optics.manualFeet=999
    check(!scene.valid,"out-of-range manual focus rejected")
    let old=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Apartment.json")))
    check(old.live.lens==nil && old.shots.allSatisfy{$0.setup.focusPlane==nil},"legacy scenes and shots open all sharp")
    var legacy=old.live
    legacy.changeFocus(.subject)
    legacy.changeFocus(.sharp)
    check(pixels(legacy)==pixels(old.live),"all sharp reproduces the legacy render")
    legacy.setAperture(5.6)
    check(legacy.optics.mode == .subject && legacy.focusPlane != nil,"explicit iris edit enables blur")
    let stop=StillStop()
    stop.cancel()
    let cancelled=portrait.render(width:160,samples:12,stop:stop).dataProvider!.data! as Data
    check(cancelled.allSatisfy{$0==0},"superseded lens pass skips the pixels")
    let oldCancelled=old.live.render(width:160,samples:12,stop:stop).dataProvider!.data! as Data
    check(oldCancelled.allSatisfy{$0==0},"superseded all-sharp pass skips the pixels")
    // Peak contrast across the edge of the print and the eye. Sampling a
    // whole patch makes this independent of one pixel's lens jitter.
    let data=frames.dropFirst().map { [UInt8]($0.render(width:640,samples:16).dataProvider!.data! as Data) }
    func contrast(_ bytes:[UInt8],_ x:Range<Int>,_ y:Range<Int>)->Double {
        var total=0
        for col in x {
            var peak=0
            for row in y {
                let n=4*(640*row+col)
                peak=max(peak,abs(Int(bytes[n])-Int(bytes[n+4*640])))
            }
            total+=peak
        }
        return Double(total)/Double(x.count)
    }
    let printEdges=data.map{contrast($0,20..<140,136..<190)}
    let eyes=data.map{contrast($0,268..<280,120..<190)}
    check(printEdges[2]>printEdges[1] && printEdges[1]>printEdges[0]*1.3,"rendered art sharpens when stopping down or refocusing")
    check(eyes[0]>eyes[2]*1.3 && eyes[1]>eyes[2]*1.3,"eye detail softens when focusing on art")
    check(pixels(portrait)==pixels(portrait),"stable sampling between identical frames")
    print("\(checks) checks passed including depth of field, monitor picking and saved lens settings")
}

do {
    let sample=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Exposure.json")))
    let frames=sample.shots.map(\.setup)
    let base=sample.live
    check(frames.count==4 && frames[0]==base && frames.allSatisfy{$0.valid && $0.issues.isEmpty},"four usable exposure comparisons")
    check(frames.allSatisfy{$0.captureScene==base.captureScene},"ISO, shutter and WB can reuse the linear frame")
    check(base.cameraGain==SIMD3<Float>(repeating:1) && base.exposureLabel=="0.0","reference camera response")
    check(frames[1].cameraGain==SIMD3<Float>(repeating:2) && frames[1].exposureLabel=="+1.0","double ISO adds one stop")
    check(frames[2].cameraGain==SIMD3<Float>(repeating:0.5) && frames[2].exposureLabel=="-1.0","halve shutter time removes one stop")
    var linked=frames[1]
    linked.cameraSettings.shutter=100
    check(linked.cameraGain==base.cameraGain && pixels(linked)==pixels(base),"ISO and shutter cancel exactly")
    linked.setAperture(8)
    check(linked.cameraGain==SIMD3<Float>(repeating:0.25) && linked.exposureLabel=="-2.0","aperture area controls exposure")
    check(linked.captureScene != base.captureScene,"lens change retraces for depth of field")
    linked.cameraSettings.manual=false
    check(linked.cameraGain==base.cameraGain && linked.cameraSettings.iso==1600 && linked.cameraSettings.shutter==100,"fixed exposure remembers manual controls")
    linked.cameraSettings.kelvin=3200
    check(linked.cameraGain==frames[3].cameraGain && linked.cameraGain.x<1 && linked.cameraGain.z>1,"white balance stays active in fixed exposure")
    linked.cameraSettings.kelvin=7000
    check(linked.cameraGain.x>1 && linked.cameraGain.z<1,"high camera Kelvin warms the image")
    let reference=ExposureSettings.sourceRGB(5600)
    for source in [2700,3200,4300,5600,6500] {
        let multiplier=ExposureSettings(kelvin:source).whiteBalance
        let color=multiplier*ExposureSettings.sourceRGB(Double(source))
        check(abs(color.x/color.y-reference.x/reference.y)<1e-8 && abs(color.z/color.y-reference.z/reference.y)<1e-8,"matching white balance compensates the key tint")
    }
    var saved=try Project.read(JSONEncoder().encode(sample))
    check(saved==sample,"shot round trip with manual exposure and white balance")
    saved.live.setFocusDistance(5)
    saved.live.cameraSettings.kelvin=3200
    saved.live.cameraSettings.iso=3200
    saved.live.setAperture(11)
    saved.live.resetCameraResponse()
    check(saved.live.cameraSettings==base.cameraSettings && saved.live.optics.aperture==4 && saved.live.focusPlane?.distance==5,"reset preserves manual focus and exposure modes")
    check(frames[1].monitor(.windows,mutePracticals:true).cameraSettings==frames[1].cameraSettings,"monitor mix preserves exposure")
    check(frames[3].lightParameters()==base.lightParameters() && frames[3].geometry()==base.geometry(),"camera white balance leaves all set lights unchanged")
    var invalid=sample
    invalid.live.cameraSettings.iso=0
    check(!invalid.live.valid && (try? Project.read(JSONEncoder().encode(invalid)))==nil,"reject invalid ISO")
    invalid=sample
    invalid.shots[0].setup.cameraSettings.shutter=0
    check((try? Project.read(JSONEncoder().encode(invalid)))==nil,"reject zero shutter denominator in saved shot")
    invalid=sample
    invalid.live.cameraSettings.kelvin=12000
    check(!invalid.live.valid,"reject unsupported white balance")
    invalid.live.cameraSettings.kelvin=5687
    check(!invalid.live.valid,"reject fractional preset steps")
    let old=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Focus.json")))
    check(old.live.exposure==nil && old.shots.allSatisfy{$0.setup.cameraGain==SIMD3<Float>(repeating:1)},"older lens settings keep fixed response")
    var legacy=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Practical-lights.json"))).live
    let original=legacy
    legacy.cameraSettings.manual=true
    legacy.setAperture(8,keepSharp:true)
    check(legacy.optics.mode == .sharp && legacy.captureScene==original.captureScene && pixels(legacy) != pixels(original),"all sharp can change exposure independently")
    legacy.resetCameraResponse()
    check(legacy.optics.mode == .sharp && pixels(legacy)==pixels(original),"all sharp returns to original look")
    var history=History()
    history.record(sample,Project(live:frames[3],shots:sample.shots),now:5,gesture:true)
    check(history.restore(Project(live:frames[3],shots:sample.shots),redo:false)==sample,"undo camera settings")
    func bytes(_ img:CGImage)->Data {img.dataProvider!.data! as Data}
    func totals(_ img:CGImage)->SIMD3<Int> {
        let data=[UInt8](bytes(img))
        var sum=SIMD3<Int>(repeating:0)
        for i in stride(from:0,to:data.count,by:4) {
            for c in 0...2 {sum[c]+=Int(data[i+c])}
        }
        return sum
    }
    for mode in [FocusMode.subject,.sharp] {
        var shot=base
        shot.changeFocus(mode)
        let sensor=shot.capture(width:320,samples:12)
        let images=frames.map{sensor.develop($0.cameraGain)}
        let rgb=images.map(totals)
        check(rgb[1].y>rgb[0].y && rgb[0].y>rgb[2].y,"changing ISO and shutter changes the actual monitor in both lens modes")
        check(rgb[3].x<rgb[0].x && rgb[3].z>rgb[0].z,"camera white balance changes the rendered color")
        for i in frames.indices {
            shot.cameraSettings=frames[i].cameraSettings
            check(bytes(shot.render(width:320,samples:12))==bytes(images[i]),"retained monitor matches direct render")
        }
        shot.cameraSettings=ExposureSettings(manual:true,iso:25600,shutter:25)
        let blown=CameraHistogram(sensor.develop(shot.cameraGain))
        let reference=CameraHistogram(images[0])
        check(blown.clipped>reference.clipped && blown.bins.last!>reference.bins.last!,"histogram identifies highlights at the output ceiling")
        check(bytes(sensor.develop(base.cameraGain))==bytes(images[0]),"recover highlights without losing the original sensor samples")
        let stop=StillStop()
        stop.cancel()
        check(bytes(sensor.develop(base.cameraGain,stop:stop)).allSatisfy{$0==0},"cancelled development skips work")
    }
    let levels=CameraHistogram(base.makeImage([0,0,0,255, 255,255,255,255, 255,40,0,255, 100,100,100,255],4,1))
    check(levels.bins.count==64 && levels.bins.reduce(0,+)==4 && levels.bins[0]==1 && levels.bins[63]==1 && levels.clipped==2 && levels.clipLabel=="50.0%","histogram counts each clipped pixel once")
    let png=try frames[3].png()
    let exported=CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithData(png as CFData,nil)!,0,nil)!
    let color=totals(exported)
    let normal=totals(base.render(width:1280,samples:24))
    check(exported.width==1280 && color.x<normal.x && color.z>normal.z,"white balance in high quality PNG")
    print("\(checks) checks passed including exposure, retained sensor frames, white balance and histogram")
}

do {
    let study=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Camera-moves.json")))
    let master=study.live
    let cameras=master.cameras
    check(cameras.map(\.cameraLetter)==["A","B"] && master.cam==cameras[0],"stable camera letters")
    check(study.shots.count==2 && study.shots[1].setup.cam.id==cameras[1].id,"example has two camera views")
    var rig=master
    rig.activateCamera(cameras[1].id)
    check(rig==study.shots[1].setup && rig.cameraSettings.iso==2000 && rig.framing.ratio == .vertical,"switch restores exposure and crop")
    check(rig.cameraMove.style == .handheld && rig.cameraMove.keys.count==2 && !rig.grids && rig.framing.safe,"restore guides and move with camera")
    let angle=rig.aim
    rig.items[0].h=6
    rig.rotate(0,-71,snap:false)
    rig.aimVertically(0,degrees:-15)
    rig.sensor=62.5;rig.focal=82
    rig.setFocusDistance(4.5)
    let edited=rig
    rig.activateCamera(cameras[0].id)
    check(rig.cam==master.cam && rig.cameraProfile==master.cameraProfile && rig.cameraMove==master.cameraMove,"new settings stay with B")
    check(rig.keys==master.keys && rig.actor==master.actor,"both tripods share the set")
    check(abs(rig.heading(rig.cameras[1])+71*rad)<0.001 && rig.tiltAngle(rig.cameras[1]) == -15*rad,"inactive camera keeps its aim")
    rig.activateCamera(cameras[1].id)
    check(rig==edited && angle != rig.aim,"camera switch is reversible")
    let c=rig.addCamera(at:P(12.3,10.5))!
    check(rig.valid && rig.cam.id==c && rig.cam.cameraLetter=="C" && rig.cameraMove.keys.isEmpty,"place third camera without copying motion")
    rig.removeCamera(c)
    check(rig.cam.id==master.cam.id && rig.cameras.count==2 && rig.valid,"remove active camera safely")
    rig.removeCamera(cameras[1].id)
    rig.removeCamera(cameras[0].id)
    check(rig.cameras.count==1 && rig.cam.id==master.cam.id && rig.valid,"last camera stays protected")
    var crowded=s
    let second=crowded.addCamera()!
    check(crowded.valid && crowded.standIssue(crowded.cam)==nil && crowded.cam.id==second && crowded.cam.p != s.cam.p,"automatic second camera placement")
    crowded.items[0].p=s.cam.p
    check(crowded.issues.contains("Stand footprints overlap"),"other tripods count in clearance")
    var visible=s
    visible.items=[s.cam,s.actor]
    visible.items[1].p=P(1,1)
    visible.rotate(0,180,snap:false);visible.aimVertically(0,degrees:0)
    let clear=pixels(visible)
    _=visible.addCamera(at:P(7.5,6.5))
    visible.activateCamera(s.cam.id)
    check(clear != pixels(visible) && visible.focusDepth(u:0.5,v:0.5)!<5,"another tripod can enter the shot")
    let restored=try Project.read(JSONEncoder().encode(study))
    check(restored==study && restored.live.frame(at:0.34)==master.frame(at:0.34),"moves and presets survive project round trips")
    let old=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Focus.json")))
    check(old.live.framing==Framing() && old.live.cameraMove.keys.isEmpty && old.live.cameras.count==1,"old projects open in 16:9 on camera A")
    var broken=master
    let inactive=broken.items.firstIndex(where:{$0.inactive != nil})!
    broken.items[inactive].inactive?.focal=0
    check(!broken.valid,"validate inactive lenses")
    broken=master;broken.items[inactive].slot=0
    check(!broken.valid,"reject duplicate slots")
    broken=master;broken.items[inactive].inactive=nil
    check(!broken.valid,"reject a second camera without controls")
    broken=master;broken.cameraMove.seconds=0
    check(!broken.valid,"reject invalid duration")
    broken=master;broken.cameraMove.keys[1].time=0
    check(!broken.valid,"reject unsorted or duplicate keys")
    broken=master;broken.cameraMove.keys[0].focus=0
    check(!broken.valid,"reject invalid focus keys")

    var frame=s
    let plain=frame.captureScene
    frame.framing.safe=true;frame.framing.center=true;frame.grids.toggle()
    check(plain==frame.captureScene && pixels(frame)==pixels(s),"composition guides do not reach pixels or restart tracing")
    for ratio in FrameRatio.allCases {
        frame.framing.ratio=ratio
        let dimensions=ratio.pixels(edge:1280)
        let image=frame.render(width:320,samples:4)
        check(abs(Double(image.width)/Double(image.height)-ratio.value)<0.02,"raster shape "+ratio.rawValue)
        check(max(dimensions.width,dimensions.height)==1280 && abs(Double(dimensions.width)/Double(dimensions.height)-ratio.value)<0.004,"export dimensions "+ratio.rawValue)
        check(abs(frame.span-s.span*ratio.widthFraction)<0.0001,"framing span "+ratio.rawValue)
        let stage=CGSize(width:460,height:400)
        let rect=ratio.fit(stage)
        let center=ratio.sensorPoint(CGPoint(x:230,y:200),in:stage)!
        check(abs(center.x-0.5)<0.0001 && abs(center.y-0.5)<0.0001 && rect.width<=stage.width+0.001 && rect.height<=stage.height+0.001,"active image fits monitor")
        check(ratio.sensorPoint(.zero,in:stage)==nil,"ignore focus clicks in matte")
        let target=ratio.sensorPoint(CGPoint(x:rect.minX+rect.width*0.73,y:rect.minY+rect.height*0.87),in:stage)!
        let ref=s.focusDepth(u:0.5+0.23*ratio.widthFraction,v:0.5+0.37*min(1,FrameRatio.video.value/ratio.value))!
        check(abs(frame.focusDepth(u:target.x,v:target.y)!-ref)<0.002,"off-center picking matches the source crop "+ratio.rawValue)
    }
    for ratio in [FrameRatio.scope,.vertical] {
        frame.framing.ratio=ratio
        let data=try frame.png()
        let image=CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithData(data as CFData,nil)!,0,nil)!
        check(image.width==ratio.pixels(edge:1280).width && image.height==ratio.pixels(edge:1280).height,"native cropped PNG")
    }

    var move=master
    let start=move.frame(at:0),middle=move.frame(at:0.5),end=move.frame(at:1)
    check(middle.focal==35 && abs(middle.cam.h-4.16)<0.001 && (middle.cam.p-(start.cam.p+end.cam.p)*0.5).length<0.001,"dolly, height and zoom midpoint")
    check(move.frame(at:0.1).cam.p.x<start.cam.p.x+0.1 && move==master,"ease in without modifying live set")
    check(middle.cam.manualTilt==nil && abs(middle.aim-(middle.headPoint-middle.cam.p).angle)<0.001,"subject tracking follows during move")
    check(pixels(middle) != pixels(start) && pixels(middle) != pixels(end),"camera move changes the rendered image")
    move.cameraMove.style = .handheld
    check(move.frame(at:0).cam.p==start.cam.p && move.frame(at:1).cam.p==end.cam.p,"handheld honors exact endpoints")
    check(move.frame(at:0.4)==move.frame(at:0.4) && move.frame(at:0.4).aim != master.frame(at:0.4).aim,"repeatable continuous handheld motion")
    move.cameraMove.seconds=11
    check(move.cameraMove.keys==master.cameraMove.keys,"duration retimes existing keys")
    var turn=s
    turn.rotate(0,170,snap:false)
    turn.aimVertically(0,degrees:-10)
    turn.setFocusDistance(3)
    turn.markCamera(at:0)
    turn.rotate(0,-170,snap:false)
    turn.aimVertically(0,degrees:10)
    turn.setFocusDistance(6)
    turn.markCamera(at:1)
    let half=turn.frame(at:0.5)
    check(abs(abs(half.aim)-Double.pi)<0.001 && abs(half.pitch)<0.001,"pan takes short arc across 180")
    check(abs(half.optics.manualFeet-4)<0.0001,"focus pull interpolates in diopters")
    turn.markCamera(at:0.5)
    turn.focal=83;turn.markCamera(at:0.5)
    check(turn.cameraMove.keys.map(\.time)==[0,0.5,1] && turn.frame(at:0.5).focal==83,"insert or update an intermediate key")
    turn.cameraMove.remove(at:0.5)
    check(turn.cameraMove.keys.count==2 && turn.valid,"remove an intermediate key")
    for shot in study.shots {
        check((0...60).allSatisfy{shot.setup.frame(at:Double($0)/60).valid},"every sample is a valid saved setup")
    }
    print("\(checks) checks passed including camera switching, composition, native crops and motion")
}

do {
    var scene=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Camera-moves.json"))).live
    let a=scene.cam.id,b=scene.cameras[1].id
    let c=scene.addCamera(at:P(2.5,10))!
    scene.activateCamera(a)
    let ordered=scene
    scene.activateCamera(b);scene.activateCamera(c);scene.activateCamera(a)
    check(ordered==scene,"cycling three cameras preserves identity and order")
    scene.removeCamera(c)
    let native=scene.captureScene
    scene.framing.matte=true
    check(scene.captureScene==native,"export matte never changes sensor samples")
    for ratio in [FrameRatio.scope,.vertical] {
        scene.framing.ratio=ratio
        scene.framing.safe=true;scene.framing.center=true
        let bytes=try scene.png()
        let image=CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithData(bytes as CFData,nil)!,0,nil)!
        check(image.width==1280 && image.height==720,"matted file uses 16:9 canvas")
        let data=[UInt8](image.dataProvider!.data! as Data)
        func lit(_ x:Int,_ y:Int)->Bool {
            let p=y*image.bytesPerRow+4*x
            return data[p]>0 || data[p+1]>0 || data[p+2]>0
        }
        check(lit(640,360) && !lit(0,0) && !lit(1279,719),"dark matte around the active picture")
        check(lit(640,25)==(ratio == .vertical) && lit(15,360)==(ratio == .scope),"correct bar direction")
    }
    print("\(checks) checks passed including optional matted PNGs and camera order")
}

do {
    let project=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Lighting-lab.json")))
    let looks=project.shots.map(\.setup)
    check(looks.count==6 && looks.allSatisfy{$0.valid && $0.issues.isEmpty},"Light Lab six clear setups")
    check(project.live==looks[4],"Light Lab opens on the blinds")
    var sun=SunSettings()
    check(sun.minute==17*60 && sun.timeZone.identifier=="America/Chicago","default example local time")
    sun.minute=13*60
    check((71...73).contains(sun.position.altitude) && (180...191).contains(sun.position.azimuth),"June afternoon sun in Chicago")
    let chicago=sun.position
    sun.planBearing=90
    check(abs(chicago.toward.z-sun.position.toward.x)<0.0001 && abs(chicago.toward.y-sun.position.toward.y)<0.0001,"north rotation around vertical")
    sun.locate(34.05,-118.24,"America/Los_Angeles")
    check(sun.minute==13*60 && sun.position.altitude>75,"zone change preserves local clock")
    sun.minute=0
    check(sun.position.altitude<0,"below horizon at midnight")
    var windows=looks[3].monitor(.windows)
    let win=windows.items.firstIndex{$0.kind == .window}!
    check(windows.sunFacing(windows.items[win]),"window looks toward sun")
    let sunlit=pixels(windows)
    windows.environment.sun.enabled=false
    let sky=pixels(windows)
    check(sunlit != sky,"sun enters through opening")
    windows.environment.sun.enabled=true
    windows.environment.sun.planBearing+=180
    check(!windows.sunFacing(windows.items[win]) && pixels(windows)==sky,"window facing away only sees sky")
    windows.environment.sun.planBearing-=180
    windows.environment.sun.minute=0
    check(pixels(windows)==pixels(windows.monitor(.without)),"midnight cuts direct beam and diffuse sky")
    windows.environment.sun.minute=60
    let nightSky=pixels(windows)
    check(nightSky != sky && nightSky==pixels(windows.monitor(.without)),"1 am has no window light")
    windows.environment.sun.enabled=false
    check(pixels(windows)==sky,"manual daylight remains independent of time")
    windows.environment.sun.enabled=true
    windows.environment.sun.minute=20*60
    let lowSun=windows.environment.sun.position.daylightScale
    check(lowSun>0 && lowSun<1,"daylight fades as the sun approaches the horizon")
    windows.environment.sun.minute=looks[3].environment.sun.minute
    check(pixels(windows)==sunlit,"scrubbing back to daylight restores window output")

    var late=project.live
    late.environment.sun.minute=60
    let room=RoomView(late,Orbit(yaw:20,elevation:40,lit:true),CGSize(width:240,height:150))
    for treatment in WindowTreatment.allCases {
        late.items[win].treatment=treatment
        let muted=late.monitor(.without)
        check(late.lightParameters()==muted.lightParameters(),"1 am removes sky, beam and bounce for "+treatment.rawValue)
        check(late.geometry()==muted.geometry(),"1 am removes pane and fabric glow for "+treatment.rawValue)
        check(pixels(late)==pixels(muted),"1 am camera with haze for "+treatment.rawValue)
        let input=late.roomInput(room,selection:nil,resolution:1)
        let reference=muted.roomInput(room,selection:nil,resolution:1)
        check(input.cpu(1)==reference.cpu(1) && input.cpu(12)==reference.cpu(12),"1 am moving and still room for "+treatment.rawValue)
    }
    check(pixels(late) != pixels(late.monitor(.windows)),"indoor lights still illuminate the night scene")
    let savedNight=try Project.read(JSONEncoder().encode(Project(live:late))).live
    check(savedNight.environment.sun.minute==60 && savedNight.items[win].daylightLevel==project.live.items[win].daylightLevel && pixels(savedNight)==pixels(late),"night round trip preserves time and daylight setting")
    windows.environment.sun=looks[3].environment.sun
    let dark=pixels(windows.monitor(.without))
    for treatment in [WindowTreatment.drapes,.blinds,.sheer] {
        windows.items[win].treatment=treatment
        windows.items[win].openingPercent=0
        check(pixels(windows)==dark,"closed "+treatment.rawValue+" cuts window light")
        windows.items[win].openingPercent=50
        let partial=pixels(windows)
        check(partial != dark && partial != sunlit,"part open "+treatment.rawValue)
        windows.items[win].openingPercent=100
        check(pixels(windows)==(treatment == .sheer ? sky:sunlit),"fully open "+treatment.rawValue)
    }
    let direct=pixels(looks[0]),cream=pixels(looks[1]),teal=pixels(looks[2])
    let face=(69*320+182)*4
    check(cream[face]>direct[face] && cream[face]>teal[face],"wall color changes shadow cheek")
    check(looks[0].meter().total==looks[2].meter().total,"direct meter excludes wall bounce")
    var fog=looks[4]
    let haze=pixels(fog)
    fog.environment.fog=0
    check(haze != pixels(fog) && haze==pixels(looks[4]),"volumetric haze is deterministic")
    fog.optics.mode = .subject
    let clear=pixels(fog)
    fog.environment.fog=18
    check(pixels(fog) != clear,"atmosphere with lens sampling")
    var rgb=looks[5]
    check(rgb.meter().fixtures.last?.lux==nil,"relative RGB excluded from lux")
    let blue=pixels(rgb)
    rgb.items[rgb.items.count-1].fixture.rgb=RGBLight(hue:0,saturation:100)
    check(pixels(rgb) != blue && rgb.keys.last?.fixture.rgb?.hex==0xff0000,"RGB color changes the shot")
    check(RGBLight(hue:360,saturation:0).hex==0xffffff,"zero saturation gives neutral")
    var light=KeyLight()
    light.kelvin=5600;light.power=100;light.loss=0
    for (i,lux) in [11130.0,2881,1394].enumerated(){
        check(abs(light.curve.lux(atFeet:Double(i+1)/0.3048)-lux)<0.001,"reference at "+String(i+1)+" m")
    }
    // Measure an unobscured white receiver perpendicular to the beam.
    // This compares the native shader with both pieces of the Swift curve.
    func rayLux(_ fixture:KeyLight,_ distance:Double)->Double {
        var stage=Setup()
        stage.ambient=0
        stage.items=Array(stage.items.prefix(3))
        stage.items[0].p=P(0,0)
        stage.items[0].h=4
        stage.items[1].p=P(0,0)
        stage.items[1].h=4
        stage.items[1].fixture=fixture
        stage.items[1].manualTilt=0
        var args=stage.lightParameters().map{Float($0)}
        args[3]=0;args[4]=0
        let box:[Float]=[0,4,Float(distance+0.051),1,1,0.1,0,1,1,1,0,0,0,-1,0,0,0,0]
        var rgb=[Float](repeating:0,count:3)
        blockingCapture(args,box,1,nil,1,1,16,&rgb,nil)
        return 250*(0.2126*Double(rgb[0])+0.7152*Double(rgb[1])+0.0722*Double(rgb[2]))
    }
    for d in [1.0,2,3] {
        check(abs(rayLux(light,d/0.3048)-light.curve.lux(atFeet:d/0.3048))<0.05,"rendered reference curve")
    }
    light.loss=1;light.power=50
    check(abs(light.curve.lux(atFeet:1/0.3048)-11130/4.0)<0.001,"modifier and power scale")
    let r=LightReading(nearFeet:3,farFeet:6,nearLux:800,farLux:200,dimmer:50)
    light.loss=nil;light.reading=r
    check(light.valid && abs(r.exponent-2)<1e-6,"two measured readings")
    check(abs(light.curve.lux(atFeet:3)-800)<0.001 && abs(light.curve.lux(atFeet:6)-200)<0.001 && abs(light.curve.lux(atFeet:12)-50)<0.001,"fitted far falloff")
    check(abs(rayLux(light,3)-800)<0.01 && abs(rayLux(light,6)-200)<0.01,"native renderer honors measured distances")
    var rig=looks[0]
    rig.items[1].fixture=light
    rig.items[1].p=rig.headPoint+P(-6,0)
    rig.items[1].h=rig.eyes
    rig.items[win].daylight=0
    let meter=rig.meter()
    check(abs(meter.total-200)<0.1,"on-axis direct meter")
    check(abs(meter.suggestedStop(ExposureSettings())-sqrt(12.8))<0.001,"incident f-number")
    let bright=pixels(rig)
    rig.items[1].fixture.power=25
    check(abs(rig.meter().total-100)<0.1 && pixels(rig) != bright,"photometry dims preview and reading together")
    var second=Item(.key,rig.headPoint.x+6,rig.headPoint.z)
    second.fixture=light;second.h=rig.eyes
    rig.items.append(second)
    let pair=rig.meter()
    check(abs(pair.total-300)<0.1 && abs(pair.strongest/pair.fixtures[0].lux!-2)<0.001,"2 to 1 measured ratio")
    rig.items.removeLast()
    rig.items[1].manualTilt=0;rig.items[1].yaw = -90
    check(rig.meter().total<0.01,"aimed away from flat meter")
    rig.items[1].manualTilt=nil
    var board=Item(.flag,rig.headPoint.x-2.6,rig.headPoint.z,90)
    board.h=7
    rig.items.append(board)
    check(rig.meter().total==0,"flag blocks direct measurement")
    let negative=pixels(rig)
    rig.items[rig.items.count-1].modifierAmount=0
    check(negative != pixels(rig),"negative fill reduces ambient")
    for kind in [Kind.reflector,.diffusion] {
        var item=Item(kind,rig.headPoint.x+(kind == .reflector ? 2.6:-2.6),rig.headPoint.z+0.6,90)
        item.h=7
        rig.items[rig.items.count-1]=item
        let modified=pixels(rig)
        rig.items[rig.items.count-1].modifierAmount=0
        check(modified != pixels(rig),kind.rawValue+" redirects light")
    }
    var complex=project.live
    complex.items[1].fixture=light
    complex.items.append(Item(.reflector,12,6,92))
    complex.items.append(Item(.diffusion,4,6,86))
    complex.items.append(Item(.flag,10,9,45))
    complex.items.append(Item(.lamp,11,9))
    let saved=try Project.read(JSONEncoder().encode(Project(live:complex)))
    check(saved.live==complex && pixels(saved.live)==pixels(complex),"lighting project round trip")
    let view=RoomView(complex,Orbit(yaw:25,lit:true),CGSize(width:220,height:150))
    let input=complex.roomInput(view,selection:nil,resolution:1)
    let upload=blockingMakeScene(input.args,input.rows,input.count,Int32(input.width),Int32(input.height))!
    var owners=[Int32](repeating:-2,count:input.width*input.height)
    var bytes=[UInt8](repeating:0,count:owners.count*4)
    testUpload(upload,&owners,&bytes)
    blockingFreeScene(upload)
    check(zip(bytes,input.cpu(1)).allSatisfy{abs(Int($0)-Int($1))<=1},"Phase 3 upload matches CPU")
    check(input.cpu(12) != input.cpu(1),"lit refinement with all source types")
    complex.items[1].fixture.reading?.farFeet=2
    check(!complex.valid,"reject reversed readings")
    complex.items[1].fixture=light
    complex.environment.sun.latitude=91
    check(!complex.valid,"reject bad latitude")
    complex.environment.sun.latitude=40; complex.environment.sun.zone="Invalid"
    check(!complex.valid,"reject unknown time zone")
    complex.environment.sun=SunSettings()
    complex.items[win].openingPercent=200
    check(!complex.valid,"reject invalid window transmission")
    print("\(checks) checks passed including Light Lab, calibration, sun, bounce, modifiers, RGB and haze")
}

do {
    let demo=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Cinematic.json")))
    let shots=demo.shots.map(\.setup)
    check(shots.count==6 && shots.allSatisfy{$0.valid && $0.issues.isEmpty},"cinematic studies have clear placements")
    check(demo.live==shots[3] && demo.live.framing.cinematic,"example opens on softbox reflection")
    let legacy=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Lighting-lab.json")))
    check(legacy.shots.allSatisfy{!$0.setup.framing.cinematic && $0.setup.framing.output == .hd},"legacy cameras keep Standard at HD")
    var s=shots[0]
    let original=s
    s.framing.cinematic=true
    check(s==shots[1] && s.captureScene != original.captureScene,"cinematic alone changes the matched camera")
    check(s.render(width:160,samples:1).dataProvider!.data! as Data == original.render(width:160,samples:1).dataProvider!.data! as Data,"instant preview stays fast")
    let refined=pixels(s)
    check(refined != pixels(original) && refined==pixels(s),"deterministic cinematic refinement")
    let orbit=RoomView(s,Orbit(lit:true),CGSize(width:220,height:145))
    check(s.roomInput(orbit,selection:nil,resolution:1).cpu(1)==original.roomInput(orbit,selection:nil,resolution:1).cpu(1),"cinematic leaves moving room unchanged")
    let sensor=s.captureScene
    s.framing.output = .uhd;s.framing.matte=true;s.framing.safe=true
    check(sensor==s.captureScene && refined==pixels(s),"export size and mattes leave sensor alone")
    let current=s.cam.id
    let other=s.addCamera(at:P(12,7))!
    s.framing.cinematic=false;s.framing.output = .qhd
    s.activateCamera(current)
    check(s.framing.cinematic && s.framing.output == .uhd,"original camera restores render options")
    s.activateCamera(other)
    check(!s.framing.cinematic && s.framing.output == .qhd,"parked camera independent quality")
    s.floorResponse = .gloss;s.wallResponse = .matte
    s.items[s.actorIndex+1].response = .satin
    let project=Project(live:s,shots:demo.shots)
    let saved=try Project.read(JSONEncoder().encode(project))
    check(project==saved,"render and surface options survive save and load")
    var mirror=shots[3]
    let panel=mirror.items.firstIndex{$0.response == .mirror}!
    mirror.items[panel].response = .matte
    check(mirror==shots[2] && pixels(mirror) != pixels(shots[3]),"matched mirror pair")
    var finishes=Set<Data>()
    for response in SurfaceResponse.allCases {
        mirror.items[panel].response=response
        finishes.insert(pixels(mirror))
    }
    check(finishes.count==SurfaceResponse.allCases.count,"distinct matte, satin, gloss, metal and mirror")
    let ceramic=shots[4],polished=shots[5]
    check(ceramic.focusPlane != nil && pixels(ceramic) != pixels(polished),"manual focus with glossy table and metal vase")
    for r in FrameRatio.allCases {
        for output in OutputSize.allCases {
            var f=Framing(ratio:r)
            f.output=output
            let size=f.exportSize
            check(max(size.width,size.height)==output.rawValue && abs(Double(size.width)/Double(size.height)-r.value)<0.004,"native size "+output.label+" "+r.rawValue)
            f.matte=true
            check(f.exportSize==(output.rawValue,output.rawValue*9/16),"matted size "+output.label+" "+r.rawValue)
        }
    }
    var export=demo.live
    export.framing.ratio = .vertical
    export.framing.output = .fullHD
    export.framing.matte=true
    let stop=StillStop()
    let encoded=try export.png(stop:stop)
    let decoded=CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithData(encoded as CFData,nil)!,0,nil)!
    check(stop.progress==1 && decoded.width==1920 && decoded.height==1080,"Full HD render completes with native progress")
    let data=decoded.dataProvider!.data! as Data
    check(data[540*decoded.bytesPerRow+4]==0 && data[540*decoded.bytesPerRow+960*4]>0,"black pillarbox, visible middle")
    let cancelled=StillStop()
    cancelled.cancel()
    do {
        _=try export.png(stop:cancelled)
        check(false,"cancelled export should throw")
    }catch is CancellationError {check(cancelled.progress==0,"cancel avoids encoding a partial PNG")}
    var night=legacy.live.monitor(.windows)
    night.environment.sun.minute=60
    night.framing.cinematic=true
    check(pixels(night)==pixels(night.monitor(.without)),"no nighttime daylight through cinematic bounce or haze")
    print("\(checks) checks passed including per-camera quality, materials and high-resolution PNGs")
}

do {
    // A front plate and a red plate behind the lens. Only the front plate
    // faces the beam. Red light can return only via two diffuse hits.
    func plates(_ front:Float,_ back:Float,_ mirror:Bool=false)->[Float] {
        var stage=Setup()
        stage.ambient=0
        stage.items=Array(stage.items.prefix(3))
        stage.items[1].p=P(0,0);stage.items[1].h=0
        stage.items[1].manualTilt=0;stage.items[1].yaw=0
        stage.items[1].fixture.power=mirror ? 0:60
        var args=stage.lightParameters().map{Float($0)}
        args.replaceSubrange(0..<6,with:[0,0,0,0,0,0.01])
        let shapes:[Float]=[
            0,0,3, 100,100,0.1,0, 0.88,0.88,0.88,0,0,0,0,0,0,0,0,
            0,0,-1, 100,100,0.1,0, 0.92,0.10,0.10,mirror ? 1:0,0,0,1,0,0,0,0]
        var materials=stage.cinemaMaterials()
        materials.replaceSubrange(12..<16,with:(mirror ? SurfaceResponse.mirror:.matte).coefficients(front))
        materials.replaceSubrange(16..<20,with:SurfaceResponse.matte.coefficients(back))
        var rgb=[Float](repeating:0,count:3)
        blockingCinema(args,shapes,2,materials,1,1,24,1,0,&rgb,nil)
        return rgb
    }
    let direct=plates(0,0),one=plates(0,1),two=plates(1,1)
    check(direct==one && direct[0]>0,"unlit rear plate adds no direct energy")
    check(two[0]>one[0]+0.001 && two[0]-one[0]>10*(two[1]-one[1]),"two-bounce red color transfer")
    let mirror=plates(0,0,true)
    check(mirror[0]>0.7 && mirror[1]<0.02,"mirror sees a red emitter behind the camera")
    print("\(checks) checks passed including isolated two-bounce transport and off-camera reflection")
}

do {
    var room=Setup()
    let placed=room.placed(.mirror,at:P(3,6),snap:false)
    check(placed.rotatable && !placed.hangs && room.elevation(placed)==0,"mirror starts on its feet")
    check(abs(placed.yaw*rad-(room.cam.p-placed.p).angle)<0.001,"glass initially faces active camera")
    var mirror=room.placed(.mirror,at:P(7.5,2),snap:false)
    mirror.finish = .oak
    mirror.texture = .grain
    room.items=[room.cam,room.actor,mirror,Item(.window,7.5,11.9,180)]
    room.items[1].p=P(1,1)
    room.items[0].p=P(7.5,6)
    room.items[0].h=3
    room.items[0].yaw=180
    room.items[0].manualTilt=0
    room.lens=nil
    room.framing.cinematic=true
    room.ambient=0
    room.items[3].sill=0.85
    room.items[3].daylight=100
    // A pane to the right of the reflected camera. The window behind
    // the lens is visible only through the mirror.
    func pane(_ s:Setup,_ samples:Int=4,_ x:Int=190)->Int {
        let frame=s.render(width:320,samples:samples).dataProvider!.data! as Data
        let offset=4*(320*90+x)
        return frame[offset..<offset+3].reduce(0){$0+Int($1)}
    }
    check(room.valid && pane(room)>690,"mirror reflects off-camera window even with a wood grain frame")
    var standard=room
    standard.framing.cinematic=false
    check(pane(standard,1)>690 && pane(standard,12)>690,"live and refined Standard frames reflect off-camera light")
    check(pane(standard,1,170)<100 && pane(room,4,170)<100,"active camera appears against the window in both reflections")
    check(pane(standard.monitor(.without))<90,"Standard reflection follows monitor light comparison")
    check(standard.render(width:320,samples:1).dataProvider!.data! as Data == room.render(width:320,samples:1).dataProvider!.data! as Data,"one mirror pass while editing in either mode")
    var focused=standard
    focused.setFocusDistance(13.7)
    check(pane(focused,1)>680 && pane(focused,8)>680 && pane(focused.monitor(.without))<90,"aperture samples also see the mirror")
    check(abs((standard.focusDepth(u:0.5,v:0.5) ?? 0)-3.92)<0.01,"focus selection still hits the physical mirror")
    var panel=standard
    panel.items[2]=Item(.wall,7.5,2)
    panel.items[2].response = .mirror
    check(pane(panel,1)>690 && pane(panel.monitor(.without))<90,"Mirror finish works on a partition in Standard")
    panel.items[2].response = .matte
    let plain=pixels(panel)
    for finish in [SurfaceResponse.gloss,.satin,.metal] {
        panel.items[2].response=finish
        check(panel.mirrorMask==nil && pixels(panel)==plain,"Standard skips "+finish.rawValue+" shading")
    }
    panel.floorResponse = .mirror
    panel.wallResponse = .mirror
    check(Array(panel.mirrorMask!.prefix(3))==[1,1,0],"mirror mask maps floor and walls separately from ceiling")
    panel=standard
    panel.items[2].yaw=180
    check(pane(panel)<590,"Standard respects the opaque back")
    let png=standard.exportImage()
    let bytes=png.dataProvider!.data! as Data
    check(png.width==1280 && bytes[(360*1280+760)*4]>230 && bytes[(360*1280+680)*4]<30,"Standard export contains the reflection and camera silhouette")
    room.quarterTurn(2)
    room.quarterTurn(2)
    let back=pixels(room),center=4*(320*90+175)
    check(abs(abs(room.items[2].yaw)-180)<0.001 && Int(back[center])>Int(back[center+2])+15 && back[center+2]<200,"turning a mirror reveals the warm oak backing")
    let wall=room.panelPlacement(mirror,onWall:true)!
    room.items[2]=wall
    check(wall.wallMounted && wall.hangs && !wall.rotatable && wall.id==mirror.id && wall.finish==mirror.finish,"mount retains framed mirror")
    check(room.elevation(wall)==1.5 && wall.p.z==wall.d/2 && wall.d<mirror.d && pane(room)>690,"mounted mirror reflects and sits flush")
    standard.items[2]=wall
    check(pane(standard,1)>690 && pane(standard.monitor(.without))<90,"wall-mounted mirror reflects while editing in Standard")
    room.items[3].daylight=0
    check(pane(room)<90,"reflection responds to switching off window light")
    let view=RoomView(room,Orbit(yaw:23,elevation:34),CGSize(width:960,height:740))
    let map=StageMap(size:view.size,s:room,view:view)
    let raised=map.wallPanel(wall,at:view.project(P(6,wall.p.z),5),snap:true)!
    check(raised.id==mirror.id && raised.p.x==6 && raised.sill==2,"move mirror horizontally and vertically in 3D")
    room.items[2]=raised
    room.move(mirror.id,to:P(14.7,5),snap:false)
    let right=room.items[2]
    check(right.yaw == -90 && right.sill==2 && abs(right.p.x+right.d/2-room.width)<0.001,"mirror follows side wall")
    let copy=room.duplicate(right)
    check(copy != nil && room.items.last!.wallMounted && room.items.last!.id != right.id,"duplicate mounted mirror")
    let stand=room.panelPlacement(right,onWall:false)!
    check(stand.rotatable && stand.sill==nil && stand.wallID==nil && stand.d==mirror.d && stand.finish==mirror.finish,"return mirror to stand")
    room.items[2]=stand
    let saved=try Project.read(JSONEncoder().encode(Project(live:room)))
    check(saved.live==room,"standing and mounted mirrors survive project save")
    print("\(checks) checks passed including mirror placement, mounting and off-camera reflections")
}

do {
    // Two parallel, angled mirrors turn the view right and then forward.
    // Only a second reflection can reach the off-axis red emitter.
    var scene=Setup()
    scene.items=[scene.cam,scene.actor,Item(.wall,1,1)]
    scene.ambient=0
    var args=scene.lightParameters().map{Float($0)}
    args.replaceSubrange(0..<6,with:[0,0,0,0,0,0.01])
    let yaw = -Float.pi/4
    let shapes:[Float]=[
        0,0,3, 2,2,0.04,yaw, 1,1,1,0,0,0,0,0,7,0,0,
        3,0,3, 2,2,0.04,yaw, 1,1,1,0,0,0,1,0,7,0,0,
        3,0,6, 2,2,0.04,0, 1,0,0,1,0,0,2,0,0,0,0]
    var rgb=[Float](repeating:0,count:3)
    blockingCapture(args,shapes,3,nil,1,1,8,&rgb,nil)
    check(rgb==[0,0,0],"Standard terminates after one reflection")
    blockingCinema(args,shapes,3,scene.cinemaMaterials(),1,1,12,1,0,&rgb,nil)
    check(rgb[0]>0.8 && rgb[1]<0.01,"Cinematic follows the second mirror to the red emitter")
}

do {
    var scene=Setup()
    let a=scene.cam.id
    var modes=RenderPolicy(onBattery:false)
    check(!modes.cinematic(scene) && !RenderPolicy(onBattery:true).cinematic(scene),"new cameras default to Standard on either power source")
    modes.select(true,for:&scene)
    scene.framing.output = .uhd
    check(modes.frame(scene).framing.cinematic && scene.framing.cinematic,"plugged-in selection is a camera setting")
    let original=scene
    modes.update(onBattery:true)
    let preview=modes.frame(scene)
    check(!modes.cinematic(scene) && !preview.framing.cinematic && preview.framing.output == .uhd,"unplugging selects Standard without changing export size")
    check(!RenderPolicy(onBattery:true).frame(original).framing.cinematic,"reopening a Cinematic camera on battery starts in Standard")
    check(preview.captureScene != original.captureScene && original==scene,"power transitions invalidate the monitor without changing the saved camera")
    modes.select(true,for:&scene)
    modes.update(onBattery:true)
    check(modes.frame(scene)==original && !modes.frame(scene,thumbnail:true).framing.cinematic,"battery opt-in survives repeated source notifications and keeps thumbnails cheap")
    let b=scene.addCamera()!
    check(!modes.cinematic(scene) && scene.framing.cinematic,"another camera still defaults to Standard while unplugged")
    scene.activateCamera(a)
    check(modes.cinematic(scene),"battery choice belongs to one camera")
    modes.select(false,for:&scene)
    scene.removeCamera(b)
    check(scene==original && !modes.cinematic(scene),"battery mode changes leave the stored camera untouched")
    modes.update(onBattery:false)
    check(modes.frame(scene)==original,"reconnecting restores saved Cinematic")
    modes.select(false,for:&scene)
    modes.update(onBattery:true)
    modes.select(true,for:&scene)
    check(modes.cinematic(scene) && !scene.framing.cinematic,"temporary Cinematic is available on battery")
    modes.update(onBattery:false)
    check(!modes.cinematic(scene),"plugging back in also restores saved Standard")
    modes.update(onBattery:true)
    check(!modes.cinematic(scene),"a new battery session forgets earlier opt-ins")
    print("\(checks) checks passed including Standard mirrors and battery-aware rendering")
}


do {
    let sample=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Shoot-plan.json")))
    let seq=ShotSequence(sample)
    check(seq.clips.count==6 && seq.duration==18,"shoot plan duration")
    check(seq.at(0)?.number==1 && seq.at(3)?.number==2 && seq.at(18)?.number==6,"hard cuts and last frame")
    let clip=seq.clips[2]
    check(clip.shot.moving && clip.sample(at:clip.start+2)==clip.shot.setup.frame(at:0.5),"retime motion across shot duration")
    check(seq.clips[1].sample(at:4)==sample.shots[1].setup,"static shot holds")
    check(seq.peak[.camera]==2 && seq.peak[.lens]==2 && seq.peak[.key]==1 && seq.peak[.stand]==2 && seq.peak[.rgb]==1,"maximum simultaneous gear count")
    check(sample.kit.missing(for:sample.shots[0]).isEmpty && sample.kit.missing(for:clip.shot).count==3,"kit defaults and second camera shortage")
    let a=sample.scenes![0].id,b=sample.scenes![1].id
    check(ShotSequence(sample,group:.scene(a)).duration==9.5,"filter by scene")
    check(ShotSequence(sample,group:.unassigned).clips.isEmpty,"empty group")
    let legacy=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Apartment.json")))
    check(ShotSequence(legacy,group:.unassigned).clips.count==2 && legacy.shots[0].seconds==3,"legacy setup available without a scene")
    let oldMove=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Camera-moves.json"))).shots[0]
    check(oldMove.seconds==oldMove.setup.cameraMove.seconds,"legacy duration uses camera move")
    var p=sample
    p.scenes?.swapAt(0,1)
    check(ShotSequence(p).clips.first?.id==sample.shots[3].id,"scene order controls cuts")
    let first=p.shots[0].id
    p.assign(first,to:b)
    check(ShotSequence(p,group:.scene(b)).clips.last?.id==first,"assign at end of scene")
    p.shift(first,by:-1)
    check(ShotSequence(p,group:.scene(b)).clips[2].id==first,"nudge within scene")
    p.move(first,before:sample.shots[1].id)
    check(ShotSequence(p,group:.scene(a)).clips.first?.id==first,"drag across scenes")
    p.removeScene(a)
    check(ShotSequence(p,group:.unassigned).clips.count==3 && p.shots.count==6,"remove scene keeps shots")
    let c=p.addScene("  Kitchen  ")
    p.assign(first,to:c)
    check(p.scenes?.last?.name=="Kitchen","named scene")
    p.kit[.tripod]=2
    check(p.kit.missing(for:clip.shot).count==2,"change available equipment")
    let tmp=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at:tmp,withIntermediateDirectories:true)
    defer {try? FileManager.default.removeItem(at:tmp)}
    let imageURL=tmp.appendingPathComponent("ref.jpg")
    try encodeJPEG(s.render(width:128,samples:1)).write(to:imageURL)
    p.shots[0].reference=try ShotReference.read(imageURL)
    p.shots[0].reference?.opacity=0.35
    p.shots[0].notes="First take"
    try FileManager.default.removeItem(at:imageURL)
    let roundTrip=try Project.read(JSONEncoder().encode(p))
    check(roundTrip==p && roundTrip.shots[0].reference?.image?.width==128,"embedded reference survives source removal")
    var undo=History()
    undo.record(sample,p,now:1,gesture:false)
    check(undo.restore(p,redo:false)==sample && undo.restore(sample,redo:true)==p,"shoot plan undo and redo")
    var merged=legacy
    merged.mergePlan(p)
    let original=merged
    let planned=ShotSequence(merged,group:.planned)
    check(planned.clips.count==4 && planned.clips.allSatisfy{$0.shot.sceneID != nil},"all scenes excludes unassigned takes")
    merged.mergePlan(p)
    check(original==merged && merged.planValid && merged.shots.count==8 && merged.kit==p.kit,"merging preserves scenes, references and gear")
    var dupe=p.shots[0]
    dupe.id=UUID()
    p.shots.append(dupe)
    merged.mergePlan(p)
    check(merged.shots.count==9,"intentional repeated take survives import")
    var changed=p
    changed.shots[0].notes="Another take"
    merged.mergePlan(changed)
    check(merged.shots.count==10 && Set(merged.shots.map(\.id)).count==10,"conflicting shot UUIDs remapped")
    for i in 0..<6 {
        var bad=p
        switch i {
        case 0:bad.shots[0].duration=0
        case 1:bad.shots[0].sceneID=UUID()
        case 2:bad.scenes?.append(p.scenes![0])
        case 3:bad.shots[0].reference?.opacity=2
        case 4:bad.shots[0].reference?.jpeg=Data([0])
        default:bad.kit[.lens] = -1
        }
        check((try? Project.read(JSONEncoder().encode(bad)))==nil,"invalid plan metadata \(i)")
    }
    var mini=Project(shots:[sample.shots[0],sample.shots[2]],scenes:sample.scenes)
    mini.shots[0].duration=1.5
    mini.shots[1].duration=0.5
    let sequence=ShotSequence(mini)
    for output in PlanOutput.allCases {
        let url=tmp.appendingPathComponent(output.filename)
        try Data("previous file".utf8).write(to:url)
        try await output.write(sequence,kit:mini.kit,to:url){_ in }
        if output == .movie {
            let asset=AVURLAsset(url:url)
            let seconds=try await asset.load(.duration).seconds
            let tracks=try await asset.loadTracks(withMediaType:.video)
            check(abs(seconds-2)<0.001 && tracks.count==1,"mixed static and moving movie duration")
            let size=try await tracks[0].load(.naturalSize)
            check(size.width==960 && size.height==540,"movie frame bounds")
        } else {
            let pdf=CGPDFDocument(url as CFURL)
            check(pdf?.numberOfPages==(output == .boards ? 1:2),"readable printable \(output.rawValue)")
        }
    }
    let originalURL=tmp.appendingPathComponent("existing.pdf")
    let sentinel=Data("existing work".utf8)
    try sentinel.write(to:originalURL)
    let cancel=Task {
        try await PlanOutput.boards.write(sequence,kit:mini.kit,to:originalURL){_ in
            withUnsafeCurrentTask{$0?.cancel()}
        }
    }
    do {try await cancel.value;check(false,"export cancelled")} catch is CancellationError {}
    check((try? Data(contentsOf:originalURL))==sentinel,"cancelled PDF export preserves existing file")
    print("\(checks) checks passed including scenes, shot order, gear, references, PDFs and QuickTime")
}

do {
    var plan=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Shoot-plan.json")))
    check(plan.shots.allSatisfy{$0.takeLog==nil},"old plans start with empty logs")
    let move=plan.shots[2]
    var end=move.sample(1)
    end.cameraMove=CameraMove()
    let match=Shot(name:"Hold",setup:end)
    check(SetChange.between(move,match).isEmpty,"compare the last mark of a move to the next start")
    check(!SetChange.between(match,move).isEmpty,"reverse changeover uses the first mark of the move")
    var room=Setup()
    let initial=Shot(name:"Wide",setup:room)
    room.items[0].h+=1
    room.focal=85
    room.items.removeAll{$0.kind == .key}
    let close=Shot(name:"Close",setup:room)
    let changes=SetChange.between(initial,close)
    check(changes.contains{$0.id=="tripod-A"} && changes.contains{$0.id=="camera" && $0.after?.contains("85 mm")==true},"camera height and zoom changed")
    check(changes.contains{$0.title=="Key 1" && $0.after==nil} && SetChange.between(close,initial).contains{$0.title=="Key 1" && $0.before==nil},"removed and added key")
    check(!changes.contains{$0.id==room.actor.id.uuidString},"no spurious subject changes")
    var ensemble=initial.setup
    ensemble.items.append(Item(.extra,9,6))
    let extra=ensemble.items.last!.id
    _=ensemble.addCamera()
    let onB=Shot(name:"B",setup:ensemble)
    ensemble.activateCamera(initial.setup.cam.id)
    let cut=SetChange.between(onB,Shot(name:"A",setup:ensemble))
    check(cut.contains{$0.id=="camera"} && !cut.contains{$0.id.hasPrefix("tripod-") && ($0.before==nil || $0.after==nil)},"switching cameras keeps both tripods")
    ensemble.cameraSettings.kelvin=3200
    ensemble.sensor=100
    let coverage=SetChange.between(initial,Shot(name:"Reverse",setup:ensemble))
    check(coverage.contains{$0.id=="tripod-B" && $0.before==nil} && coverage.contains{$0.id==extra.uuidString && $0.before==nil},"include other cameras and cast marks")
    check(coverage.contains{$0.id=="exposure" && $0.after?.contains("3200 K")==true} && coverage.contains{$0.id=="camera"},"white balance and sensor crop affect setup")
    for i in plan.shots.indices {plan.shots[i].filmed=i==1}
    let scene=ShotGroup.scene(plan.scenes![0].id)
    let seq=ShotSequence(plan,group:scene)
    check(seq.nextUnfilmed(after:plan.shots[0].id)?.id==move.id,"skip filmed shots")
    check(seq.nextUnfilmed(after:move.id)?.id==plan.shots[0].id,"wrap within scene")
    plan.shots[0].filmed=true
    check(ShotSequence(plan,group:scene).nextUnfilmed(after:move.id)==nil,"stop when scene is complete")
    let before=plan
    var shot=move
    shot.filmed=nil
    let ref=ShotReference(jpeg:try encodeJPEG(room.render(width:128,samples:1)))
    let first=shot.logTake(now:Date(timeIntervalSince1970:0))
    shot.takeLog?.entries[0].still=ref
    shot.takeLog?.entries[0].clip="C0001"
    shot.takeLog?.entries[0].rating = .circle
    shot.takeLog?.entries[0].notes="First, \"great\"\nlook"
    check(shot.takes[0].id==first && shot.filmed==nil && shot.reference==move.reference,"logging independent of filmed status and artistic reference")
    _=shot.logTake()
    shot.takeLog?.entries.removeLast()
    _=shot.logTake()
    shot.takeLog?.entries[1].clip="  =1+1"
    check(shot.takes.map(\.number)==[1,3],"deleted take numbers are not reused")
    shot.setup=room
    check(shot.takes[0].plannedSetup==move.sample(0).setupSummary && shot.takes[0].plannedSetup != room.setupSummary,"snapshot persists after replanning")
    shot.filmed=true
    let copy=shot.duplicateForPlan()
    check(copy.id != shot.id && copy.filmed==nil && copy.takeLog==nil && copy.setup==shot.setup,"duplicate starts with clean slate")
    plan.shots[2]=shot
    let loaded=try Project.read(JSONEncoder().encode(plan))
    check(loaded==plan && loaded.shots[2].takes[0].still?.image?.width==128,"embedded take log round trip")
    var history=History()
    history.record(before,plan,now:1,gesture:false)
    check(history.restore(plan,redo:false)==before && history.restore(before,redo:true)==plan,"undo and redo logged takes")
    var merged=Project()
    merged.mergePlan(plan)
    merged.mergePlan(plan)
    check(merged.shots.flatMap(\.takes).count==2,"import preserves log without duplicating it")
    let csv=ShotSequence(plan,group:scene).takeCSV()
    check(csv.contains("\"First, \"\"great\"\"\nlook\"") && csv.contains("\"'  =1+1\""),"CSV escapes multiline notes and formulas")
    check(csv.contains("1970-01-01T00:00:00Z") && csv.contains("\"C0001\",\"Circled\"") && csv.contains("\"Yes\"") && !csv.contains(ref.jpeg.base64EncodedString()),"CSV includes ratings and UTC time without image bytes")
    check(!ShotSequence(plan,group:.scene(plan.scenes![1].id)).takeCSV().contains("C0001"),"CSV scoped to selected scene")
    for i in 0...3 {
        var malformed=plan
        switch i {
        case 0:malformed.shots[2].takeLog?.entries[1].id=first
        case 1:malformed.shots[2].takeLog?.nextNumber=3
        case 2:malformed.shots[2].takeLog?.entries[0].still?.jpeg=Data()
        default:malformed.shots[2].takeLog?.entries.append(shot.takes[0])
        }
        check((try? Project.read(JSONEncoder().encode(malformed)))==nil,"reject malformed take log \(i)")
    }
    print("\(checks) checks passed including changeovers, take logs, continuity and CSV")
}

do {
    let loft=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Studio-loft.json")))
    let suite=loft.live
    check(suite.valid && suite.issues.isEmpty && suite.items.filter{$0.kind.module}.count==3,"playable modular loft")
    check(suite.support?.kind == .section && suite.actor.look?.gesture == .talk && suite.actor.look?.glasses==true,"loft subject posed")
    var colors=suite
    var end=suite.items.first{$0.kind == .chaise}!
    end.texture = .check;end.finish = .sage
    colors.items.append(Item(.corner,13,12))
    colors.matchFabric(end)
    check(colors.items.filter{$0.kind.module && $0.texture == .check && $0.finish == .sage}.count==3 &&
        colors.items.last?.finish==nil,"match attached sections without repainting separate seats")
    check(end.neighbor(.corner,side:1).rightArm==true && end.neighbor(.corner,side:-1).rightArm==false,"end arms face away from the sofa")
    check(suite.setupSummary.contains("Explaining"),"include gestures in continuity cues")
    check(suite.paint?.rgb==0xEBDDC5 && suite.flooring == .oak,"custom and legacy color decode")
    for color in Finish.allCases+[.custom(0x1A0203),.custom(0),.custom(0xFFFFFF)] {
        let data=try JSONEncoder().encode(color)
        let restored=try JSONDecoder().decode(Finish.self,from:data)
        check(restored==color && String(decoding:data,as:UTF8.self)=="\""+color.rawValue+"\"","portable color "+color.rawValue)
    }
    for bad in ["#fad","#zzzzzz","#+4FFFF","color","#DDDDDDDD"] {
        check(Finish(rawValue:bad)==nil,"reject malformed color "+bad)
    }
    var stage=Setup()
    stage.items=Array(stage.items.prefix(3))
    var base=Item(.section,5,4)
    base.finish = .custom(0xC17B51);base.texture = .check;base.h=3.2
    stage.items.append(base)
    let chaise=stage.extensionPiece(for:base,kind:.chaise,side:1)!
    check(chaise.p==P(8,5.125) && chaise.finish==base.finish && chaise.texture==base.texture && chaise.h==base.h,"deeper chaise matches back and style")
    check(stage.placed(.chaise,at:P(8.25,5.26),snap:true).p==chaise.p,"magnetic edge alignment")
    check(stage.placed(.chaise,at:P(8.25,5.26),snap:false).p==P(8.25,5.26),"free placement ignores magnetic alignment")
    stage.items.append(chaise)
    check(stage.extensionPiece(for:base,kind:.section,side:1)==nil,"extend blocked by existing module")
    check(stage.extensionPiece(for:base,kind:.section,side:-1) != nil,"free end of sofa available")
    check(stage.extensionPiece(for:Item(.section,1.5,4),kind:.section,side:-1)==nil,"refuse extending outside room")
    stage.move(chaise.id,to:P(8.15,5.14),snap:true)
    check(stage.items.last?.p==chaise.p,"alignment ignores self when dragging")
    stage.items.removeLast()
    stage.items[3].yaw=90
    let rotated=stage.placed(.section,at:P(5.12,7.1),snap:true,brush:BuildBrush(turns:1,finish:.sage))
    check(abs(rotated.yaw-90)<0.001 && (rotated.p-P(5,7)).length<0.001 && rotated.finish == .sage,"rotated sections match in local coordinates")
    let map=StageMap(size:CGSize(width:680,height:550),s:stage,view:nil)
    let mark=P(10,7)
    var brush=BuildBrush(repeatPlacement:true,finish:.clay)
    brush.rotate()
    let preview=map.placed(.coffee,map.project(mark),true,brush:brush)!
    let repeated=map.placed(.coffee,map.project(mark),true,brush:brush)!
    check(preview.id != repeated.id && preview.yaw==90 && preview.p==mark && repeated.finish == .clay,"fresh IDs and matching paint for repeated placement")
    let room=RoomView(stage,Orbit(),map.size)
    let three=StageMap(size:map.size,s:stage,view:room)
    let in3D=three.placed(.coffee,room.project(mark),true,brush:brush)!
    check(in3D.p==preview.p && in3D.yaw==preview.yaw && in3D.finish==preview.finish,"3D preview matches floor plan")
    stage.items.append(in3D)
    let turntable=stage.placed(.recordPlayer,at:mark,snap:true)
    check(turntable.parent==in3D.id && stage.elevation(turntable)==in3D.h,"new props and supports")
    stage.pose = .sitting
    stage.positionSubject(on:stage.items[3])
    let old=stage
    stage.items[3].p=P(8,4);stage.items[3].yaw=0
    stage.settle(from:old)
    check(stage.support?.id==base.id && abs(stage.actorAngle)<0.001,"carry and turn a seated subject with a module")
    var person=stage
    person.move(stage.actor.id,to:P(12,9),snap:false);person.settle(from:stage)
    check(person.support==nil,"drag away to leave a seat")
    let window=stage.placed(.window,at:P(0,5),snap:true)
    var frames=Set<[Float]>()
    for pattern in WindowPanes.allCases {
        var copy=stage
        var pane=window;pane.panes=pattern;copy.items.append(pane)
        frames.insert(copy.geometry())
    }
    check(frames.count==WindowPanes.allCases.count,"distinct window grids")
    var doorway=stage.placed(.door,at:P(6,0),snap:true)
    var doors=Set<[Float]>()
    for style in DoorStyle.allCases {
        var copy=stage
        doorway.doorStyle=style;copy.items.append(doorway)
        doors.insert(copy.geometry())
        check(copy.barriers.contains{$0.0.id==doorway.id} == (style != .passage),"passage has no blocking leaf "+style.rawValue)
    }
    check(doors.count==DoorStyle.allCases.count,"distinct door styles")
    var poses=Set<[Float]>()
    for gesture in ArmPose.allCases {
        var copy=suite
        copy.items[copy.actorIndex].look?.gesture=gesture
        let pieces=copy.geometry()
        check(pieces.allSatisfy{$0.isFinite},"finite gesture geometry "+gesture.rawValue)
        poses.insert(pieces)
    }
    check(poses.count==ArmPose.allCases.count,"gesture variants")
    var samples=Set<Data>()
    for finish in [Surface.check,.stripe,.parquet,.natural] {
        var copy=suite
        copy.items[copy.items.firstIndex{$0.kind == .section}!].texture=finish
        samples.insert(pixels(copy))
    }
    check(samples.count==4,"pattern rendering in the camera")
    for look in RoomLook.allCases {
        var copy=suite
        copy.apply(look)
        let loaded=try Project.read(JSONEncoder().encode(Project(live:copy)))
        check(loaded.live==copy && copy.items==suite.items,"non-destructive room look "+look.rawValue)
    }
    let saved=try Project.read(JSONEncoder().encode(loft))
    check(saved==loft,"modular scene round trip")
    print("\(checks) checks passed including the catalog, modular furniture, paint, patterns, posing and trim")
}

do {
    let base=Setup()
    var draft=RoomOutline(base)
    check(draft.result(base)==base,"opening shape editor preserves a legacy rectangle")
    draft.resize(width:20,depth:15)
    check(draft.points[2]==P(20,15) && draft.result(base)?.rooms==nil,"implicit rectangle follows grid dimensions")
    for shape in RoomShape.allCases {
        for (width,depth,step) in [(3.0,3.0,1.0),(16.25,12.75,0.25),(80,79,1.0/12)] {
            let p=shape.points(from:P(0,0),to:P(width,depth),step:step)
            let zone=Zone(name:"Test",points:p)
            let count=zone.triangles.reduce(0.0){$0+abs(Zone(name:"",points:$1).area)}
            check(zone.simple && abs(count-abs(zone.area))<0.0001,"triangulate \(shape.rawValue) at \(width) ft")
        }
        var test=RoomOutline(base)
        test.preset(shape,step:0.5)
        let result=test.result(base)!
        let project=Project(live:result,shots:[Shot(name:shape.rawValue,setup:result)])
        let saved=try Project.read(JSONEncoder().encode(project))
        check(saved==project && result.valid && result.geometry(Orbit()).allSatisfy{$0.isFinite},"render and reopen \(shape.rawValue)")
        check(result.items.map(\.id)==base.items.map(\.id),"preserve set inventory on \(shape.rawValue)")
    }
    draft.preset(.ell,step:0.5)
    let ell=draft.result(base)!
    check(ell.withinPlan(P(3,13)) && !ell.withinPlan(P(17,13)),"L recess is empty space")
    for view in [nil,RoomView(ell,Orbit(),CGSize(width:700,height:500))] {
        let map=StageMap(size:CGSize(width:700,height:500),s:ell,view:view)
        check(map.placed(.chair,map.project(P(17,13)),true)==nil && map.placed(.chair,map.project(P(3,13)),true) != nil,"same L footprint in both editors")
    }
    let atRecess=ell.placed(.window,at:P(12,12),snap:true)
    check(ell.withinPlan(atRecess.p) && abs(atRecess.p.x-12)<0.2,"fixture mounts inside recessed wall")
    let old=draft.points
    draft.flip(horizontal:true)
    check(!draft.result(base)!.withinPlan(P(3,13)),"mirror recess across grid")
    draft.flip(horizontal:true)
    check(draft.points==old,"mirror twice")
    draft.split(0,at:P(9.5,0.08))
    check(draft.corner==1 && draft.points[1]==P(9.5,0) && draft.problem==nil,"insert intermediate corner on wall")
    draft.move(1,to:P(9.5,3.25))
    check(draft.problem==nil && draft.result(base)?.withinPlan(P(9.5,1))==false,"corner makes a custom recess")
    draft.removeCorner()
    check(draft.points==old,"remove intermediate corner")
    draft.begin()
    for mark in [P(0,0),P(9,10),P(0,9),P(8,0)] {draft.append(mark)}
    check(draft.problem != nil && !draft.close() && draft.result(base)==nil,"invalid drawing stays in the draft")
    draft.discard()
    check(draft.points==old && !draft.drawing,"discard restores original outline")
    draft.begin()
    for p in [P(0,0),P(0,12),P(6,15),P(10,12),P(10,0)] {draft.append(p)}
    check(draft.close() && draft.rooms.count==1,"draw clockwise outline")
    draft.split(4,at:P(5,0))
    check(draft.points.last==P(5,0) && draft.problem==nil,"split closing wall in original drawing order")
    draft.removeCorner()
    draft.rename(0,"Living")
    let savedRoom=draft.rooms[0]
    draft.begin(adding:true)
    for p in [P(10,0),P(20,0),P(20,12),P(10,12)] {draft.append(p)}
    check(draft.close() && draft.rooms.count==2 && draft.rooms[0]==savedRoom,"append adjoining room")
    draft.move(0,to:P(6,1))
    check(draft.problem != nil && draft.result(base)==nil,"reject room overlap after editing")
    draft.move(0,to:P(10,0))
    draft.resize(width:17,depth:15)
    check(draft.result(base)==nil,"grid shrink cannot silently clip an outline")
    let beforeFlip=draft.points
    draft.flip(horizontal:true)
    check(draft.result(base)==nil && draft.points[0].x==20,"flipping preserves corners outside the resized grid")
    draft.flip(horizontal:true)
    check(draft.points==beforeFlip,"restore after flipping with smaller grid")
    draft.resize(width:20,depth:15)
    draft.preset(.bay,step:0.25)
    check(draft.rooms[0]==savedRoom && draft.result(base)?.valid==true,"reshape a single room within its bounds")
    draft.removeRoom(1);draft.removeRoom(0)
    check(draft.implicit && draft.result(base)?.rooms==nil,"deleting final outline restores full grid")
    draft.begin(adding:true)
    for p in [P(0,0),P(9.25,0),P(9.25,10),P(0,10)] {draft.append(p)}
    check(draft.close() && draft.rooms.count==1,"first drawn room replaces the implicit floor")
    draft.begin(adding:true)
    check(draft.snap(P(9.27,0.03),step:0.5,unit:22)==P(9.25,0),"snap to off-grid shared corner")
    check((draft.snap(P(12.08,5.16),step:1.0/12,unit:22)-P(145.0/12,62.0/12)).length<0.00001,"one inch precision")
    for p in [P(9.25,0),P(18,1),P(16,10),P(9.25,10)] {draft.append(p)}
    draft.resize(width:19,depth:9)
    check(draft.problem != nil && !draft.close(),"reject drawing outside resized grid")
    draft.move(2,to:P(16,9));draft.move(3,to:P(9.25,9))
    check(draft.problem != nil && !draft.close(),"drawing also checks existing rooms against the grid")
    draft.resize(width:19,depth:10)
    check(draft.problem==nil && draft.close() && draft.result(base)?.valid==true,"close a room with a partial shared wall")
    let firstRoom=draft.rooms[0],lastRoom=draft.rooms[1]
    draft.split(0,at:P(13,0.4))
    draft.corner=nil
    let inserted=draft.points
    draft.removeCorner()
    check(draft.points==inserted,"Delete without a selection leaves a finished room alone")
    draft.corner=3
    draft.removeCorner(at:1)
    check(draft.rooms==[firstRoom,lastRoom] && draft.corner==nil,"right-click deletes only the targeted point and rejoins its wall")
    draft.corner=1
    draft.removeCorner()
    check(draft.points.count==3 && !draft.canRemoveCorner,"selected corner deletion stops at a triangle")
    let triangle=draft.points
    draft.removeCorner(at:0)
    check(draft.points==triangle && draft.result(base)?.valid==true,"a closed room needs at least three points")
    draft.begin()
    let line=[P(1,1),P(3,1),P(5,1),P(5,5)]
    for p in line {draft.append(p)}
    draft.removeCorner()
    check(draft.points==Array(line.dropLast()),"Delete backs up one point while drawing")
    draft.corner=1
    draft.removeCorner()
    check(draft.points==[line[0],line[2]] && draft.corner==nil,"a selected drawing point takes priority over the endpoint")
    draft.removeCorner(at:0)
    check(draft.points==[line[2]],"right-click can remove the starting point")
    draft.removeCorner()
    draft.removeCorner()
    check(draft.drawing && draft.points.isEmpty && !draft.canRemoveCorner,"deleting through the start keeps drawing active")
    draft.discard()
    check(draft.points==triangle && draft.rooms[0]==firstRoom,"discarding an emptied drawing preserves both rooms")
    print("\(checks) checks passed including presets, free drawing, corner editing and custom floor plans")
}

do {
    var base=Setup()
    base.markCamera(at:0)
    var edit=RoomOutline(base)
    let rect=edit.points
    edit.selectWall(0)
    check(edit.wall==0 && edit.corner==nil && edit.result(base)==base,"select a wall without changing the scene")
    edit.dragWall(by:P(2.21,4),end:.b,step:0.5)
    check(edit.points==[P(0,0),P(17,0),rect[2],rect[3]] && edit.width==17,"extend B along the wall and grow the grid")
    edit.movingEnd = .a
    edit.setLength(19.25)
    check(edit.offset==P(2.25,0) && edit.width==19.25 && edit.points[1]==P(19.25,0),"extend A to the left")
    let resized=edit.result(base)!
    check(resized.valid && resized.cam.p==base.cam.p+edit.offset && resized.cameraMove.keys[0].p==resized.cam.p,"keep the camera path aligned when the grid grows")
    check(resized.actor.p-resized.cam.p==base.actor.p-base.cam.p,"preserve blocking relative to the camera")
    edit=RoomOutline(base)
    edit.selectWall(3)
    edit.dragWall(by:P(-2,5),end:nil,step:0.25)
    check(edit.points==[P(0,0),P(17,0),P(17,12),P(0,12)] && edit.offset==P(2,0),"slide closing edge without adding points")
    edit.dragWall(by:P(3,-1.5),end:.b,step:0.25)
    check(edit.offset==P(2,1.5) && edit.selectedWall?.length==13.5 && edit.result(base)!.valid,"extend the closing wall through the first point")
    edit.setLength(120)
    check(edit.depth==80 && edit.maxLength==80 && edit.result(base)!.valid,"respect the maximum grid size")
    edit=RoomOutline(base)
    edit.preset(.octagon,step:0.5)
    edit.selectWall(0)
    let diagonal=edit.selectedWall!
    edit.setLength(4.125)
    let short=edit.selectedWall!
    check(short.a==diagonal.a && abs(short.length-4.125)<1e-8 && abs(short.axis.dot(diagonal.axis)-1)<1e-8,"exact diagonal length preserves the angle")
    edit.dragWall(by:short.normal*0.6,end:nil,step:0.25)
    let slide=edit.selectedWall!
    check(abs(slide.length-short.length)<1e-8 && abs((slide.a-short.a).dot(short.normal)-0.5)<1e-8 && edit.problem==nil,"slide a diagonal by the snapped perpendicular distance")
    edit.split(0,at:(slide.a+slide.b)*0.5)
    check(edit.wall==nil && edit.corner==1 && edit.points.count==9,"inserting a point leaves wall editing")
    edit.removeCorner()
    edit.selectWall(1)
    edit.begin()
    for p in [P(0,0),P(10,0),P(10,8),P(0,8)] {edit.append(p)}
    edit.selectWall(0)
    edit.split(0,at:P(5,0))
    check(edit.drawing && edit.corner==1 && edit.points[1]==P(5,0),"insert within a drawn segment instead of appending")
    edit.removeCorner()
    edit.selectWall(1)
    edit.dragWall(by:P(20,0),end:nil,step:0.25)
    check(edit.points[1]==P(15,0) && edit.points[2]==P(15,8) && edit.width==15,"keep unfinished wall edits in the drawing grid")
    edit.discard()
    check(edit.wall==nil && edit.points.count==8 && edit.problem==nil,"discard unfinished wall edits")
    print("\(checks) checks passed including wall selection, length, movement and grid expansion")
}

do {
    var room=Setup()
    room.items=Array(room.items.prefix(3))
    let chair=Item(.chair,3,6)
    var divider=Item(.wall,7.5,6,90)
    divider.w=10;divider.d=0.3
    room.items+=[divider,chair]
    room.move(chair.id,to:P(12,8),snap:false)
    let slide=room.items.last!
    check(abs(slide.p.x-(7.5-0.15-chair.w/2))<1e-6 && slide.p.z==8,"fast drag slides along divider instead of crossing it")
    room.move(chair.id,to:P(11,4),snap:true)
    check(room.items.last!.p==P(slide.p.x,4) && room.insideRoom(room.items.last!),"snap cannot push the chair into the divider")
    room.move(chair.id,to:P(2,2),snap:false)
    check(room.items.last!.p==P(2,2),"chair moves back away from contact")
    var entrance=Item(.door,7.5,6,90)
    entrance.doorStyle = .passage
    room.items.insert(entrance,at:3)
    room.move(chair.id,to:P(4,6),snap:false)
    room.move(chair.id,to:P(12,6),snap:false)
    check(room.items.last!.p==P(12,6),"drag through an open passage when the footprint fits")
    room.items[3].doorStyle = .panels
    room.move(chair.id,to:P(4,6),snap:false)
    check(room.items.last!.p.x>8,"closed door blocks the same move")

    for snap in [true,false] {
        var draft=RoomOutline(Setup())
        draft.preset(.ell,step:0.5)
        var shape=draft.result(Setup())!
        shape.items.append(Item(.table,4,9,32))
        let table=shape.items.last!
        shape.move(table.id,to:P(14,10),snap:snap)
        let result=shape.items.last!
        check(shape.insideRoom(result) && result.p.x+result.extent.x<=9.00001,"rotated table respects concave cutout")
        for view in [nil,RoomView(shape,Orbit(),CGSize(width:800,height:600))] {
            let map=StageMap(size:CGSize(width:800,height:600),s:shape,view:view)
            let placed=map.placed(.chair,map.project(P(8.96,9)),snap)
            check(placed.map{shape.insideRoom($0) && $0.p.x<8.2}==true,"shelf drag resolves against cutout in both editors")
        }
    }
    var bay=RoomOutline(Setup())
    bay.preset(.octagon,step:0.5)
    var set=bay.result(Setup())!
    let diagonal=Item(.chair,7,6,-32)
    set.items.append(diagonal)
    set.move(diagonal.id,to:P(0,0),snap:false)
    check(set.insideRoom(set.items.last!) && set.items.last!.p.x<5 && set.items.last!.p.z<4,"rotated chair contacts angled wall")
    var pair=Setup()
    pair.rooms=[Zone(name:"A",points:[P(0,0),P(7,0),P(7,12),P(0,12)]),
                Zone(name:"B",points:[P(7,0),P(15,0),P(15,12),P(7,12)])]
    check(!pair.insideRoom(Item(.sofa,7,5)),"shared wall blocks a footprint with all corners on valid floors")
    pair.items.append(chair)
    pair.move(chair.id,to:P(13,6),snap:false)
    check(pair.items.last!.p.x+chair.w/2<7 && pair.insideRoom(pair.items.last!),"cannot tunnel between adjacent rooms")
    var tiny=Setup()
    tiny.width=3;tiny.depth=3
    let small=StageMap(size:CGSize(width:400,height:400),s:tiny,view:nil)
    check(small.placed(.sofa,small.project(P(1.5,1.5)),true)==nil,"reject impossible shelf drops")
    var actor=Setup()
    actor.storedPose = .prone
    actor.move(actor.actor.id,to:P(4,0),snap:true)
    check(actor.insideRoom(actor.actor) && actor.actor.p.z>=actor.actor.h/2,"prone actor keeps full length inside")
    for gear in [actor.cam]+actor.keys {
        actor.move(gear.id,to:P(15,12),snap:false)
        check(actor.insideRoom(actor.items.first{$0.id==gear.id}!),"gear stays within room")
    }
    var carried=Setup()
    carried.items=Array(carried.items.prefix(3))
    let desk=Item(.desk,5,7)
    carried.items.append(desk)
    let speaker=carried.placed(.speaker,at:P(5.95,7),snap:false)
    check(speaker.parent==desk.id,"overhanging speaker attaches to desk")
    carried.items.append(speaker)
    let prior=carried
    carried.move(desk.id,to:P(15,6),snap:false)
    carried.settle(from:prior)
    let movedDesk=carried.items[3],movedSpeaker=carried.items[4]
    check(carried.insideRoom(movedSpeaker) && movedDesk.p.x>12 && abs((movedSpeaker.p-movedDesk.p).x-0.95)<1e-6,"overhanging speaker limits the desk drag")
    var seated=Setup()
    seated.items=Array(seated.items.prefix(3))
    seated.items.append(chair)
    seated.pose = .sitting;seated.faceCamera=false
    seated.items[seated.actorIndex].p=chair.p
    let beforeSeat=seated
    seated.move(chair.id,to:P(4,12),snap:false)
    seated.settle(from:beforeSeat)
    check(seated.actor.p.z>8 && seated.insideRoom(seated.actor) && seated.support?.id==chair.id,"seated body stops the chair short of the wall")
    print("\(checks) checks passed including swept wall contact, passages and shelf placement")
}

do {
    var layout=RoomOutline(Setup())
    layout.preset(.ell,step:0.5)
    let scene=layout.result(Setup())!
    let size=CGSize(width:900,height:640)
    var brush=BuildBrush()
    brush.rotate();brush.finish = .slate
    for view in [nil,RoomView(scene,Orbit(),size)] {
        let map=StageMap(size:size,s:scene,view:view)
        let valid=map.preview(.chair,map.project(P(4,6)),true,brush:brush)
        check(valid.placed != nil,"valid model can be placed")
        let outside=P(12.13,9.21)
        let cutout=map.preview(.chair,map.project(outside),true,brush:brush,previous:valid)
        check(!cutout.allowed && cutout.placed==nil && (cutout.item.p-outside).length<0.0001,"cutout keeps the model at the cursor without snapping or permitting a drop")
        check(cutout.item.id==valid.item.id && cutout.item.finish == .slate && cutout.item.yaw==90,"blocked preview preserves identity, finish and orientation")
        let point=CGPoint(x:-50,y:size.height+130)
        let beyond=map.preview(.chair,point,false,brush:brush,previous:cutout)
        check(beyond.item.id==valid.item.id && beyond.placed==nil && (beyond.item.p-map.world(point)).length<0.0001,"model follows the pointer beyond the clipped stage")
        let again=map.preview(.chair,map.project(P(4,6)),true,brush:brush,previous:beyond)
        check(again==valid,"return to a valid spot restores placement")
    }
    let plan=StageMap(size:size,s:scene,view:nil)
    for kind in Kind.allCases where kind != .actor && kind != .custom {
        let blocked=plan.preview(kind,plan.project(P(12,10)),true)
        check(!blocked.allowed && blocked.item.kind==kind,"all shelf pieces show blocked state in floor cutout "+kind.rawValue)
        let preview=blocked.item.floatingModel(orbit:Orbit(yaw:143,elevation:30,walls:false),scale:14)
        let data=preview.image.dataProvider!.data! as Data
        check(data.contains(255) && data.contains(0),"isolated model remains visible at rear of room "+kind.rawValue)
    }
    let rect=StageMap(size:size,s:Setup(),view:nil)
    check(!rect.preview(.chair,rect.project(P(-0.02,3)),true).allowed,"drop just outside floor is blocked")
    print("\(checks) checks passed including blocked model previews in both editors")
}

// The sink's stored height includes the faucet. A continuous counter needs
// both the same footprint depth and the same rendered work surface.
do {
    var kitchen=Setup()
    kitchen.items=Array(kitchen.items.prefix(3))
    let base=kitchen.placed(.counter,at:P(4.25,1),snap:true)
    kitchen.items.append(base)
    let sink=kitchen.placed(.sink,at:P(8.4,1.2),snap:true)
    check(sink.p==P(8.5,base.p.z) && sink.d==base.d && sink.worktopHeight==base.h && sink.h>base.h,"sink matches front, back and top of counter")
    kitchen.items.append(sink)
    for rows in [kitchen.geometry(),kitchen.geometry(Orbit())] {
        let offsets=stride(from:0,to:rows.count,by:shapeStride)
        for index in [3,4] {
            let width=Float(kitchen.items[index].w)
            let slab=offsets.first {i in
                guard Int(rows[i+13])==index else {return false}
                guard rows[i+3]==width else {return false}
                return rows[i+5]==Float(base.d)
            }
            check(slab != nil,"full-width kitchen worktop in both views")
            if let i=slab {
                check(abs(rows[i+1]+rows[i+4]/2-3)<0.0001 && rows[i+2]==Float(base.p.z),"worktop planes meet at three feet")
            }
        }
    }
    var old=sink
    old.d=2.2;old.h=3.96;old.p.z+=0.1;old.finish = .birch
    kitchen.items[4]=old
    let aligned=kitchen.alignedWorktop(old,manual:true)!
    check(aligned.id==old.id && aligned.finish == .birch && aligned.p==sink.p && aligned.d==2 && aligned.h==4,"align an existing sink without replacing it")
    kitchen.move(old.id,to:P(8.5,1.2),snap:false)
    check(kitchen.items[4].d==2.2 && kitchen.items[4].h==3.96,"free movement keeps a custom sink")
    kitchen.move(old.id,to:P(8.5,1.2),snap:true)
    check(kitchen.items[4]==aligned,"drag an older sink into alignment")
    kitchen.move(old.id,to:P(8.26,0.01),snap:true)
    check(kitchen.items[4]==aligned,"wall contact and the worktop snap agree while dragging")
    var rotated=Setup()
    rotated.items=Array(rotated.items.prefix(3))
    var custom=Item(.counter,2,3.5,90)
    custom.d=2.4;custom.h=3.25
    rotated.items.append(custom)
    let joined=rotated.placed(.sink,at:P(2.1,7.8),snap:true,brush:BuildBrush(turns:1))
    check(abs(joined.p.x-2)<0.001 && joined.p.z==7.75 && joined.d==custom.d && joined.worktopHeight==custom.h,"rotated custom worktop matches across a joint")

    let size=CGSize(width:960,height:700)
    let plan=StageMap(size:size,s:kitchen,view:nil)
    let upper=plan.placed(.wallCabinet,plan.project(P(2.76,0.45)),true,brush:BuildBrush(finish:.sage))!
    check(upper.p==P(3,0.5) && upper.wallMounted && !upper.rotatable && upper.finish == .sage,"snap upper to left edge of counter")
    check(upper.h==2.5 && upper.w==2.5 && upper.d==1 && kitchen.elevation(upper)==base.h+1.5,"upper cabinet dimensions and clearance")
    let bare=pixels(kitchen)
    kitchen.items.append(upper)
    check(pixels(kitchen) != bare,"upper cabinet renders in camera monitor")
    let view=RoomView(kitchen,Orbit(yaw:17,elevation:31),size)
    let map=StageMap(size:size,s:kitchen,view:view)
    let center=view.project(upper.p,5.75)
    check(kitchen.pick(center,in:view)==upper.id,"pick upper cabinet in 3D")
    check(!map.preview(.wallCabinet,center,true).allowed,"prevent stacking two cabinets in the same space")
    let neighbor=map.placed(.wallCabinet,view.project(P(5.31,0.5),5.93),true)!
    check(neighbor.p==P(5.5,0.5) && neighbor.sill==upper.sill,"3D drop aligns adjacent edges and height")
    var raised=kitchen
    raised.items[5].sill=4.75
    let raisedMap=StageMap(size:size,s:raised,view:nil)
    let beside=raisedMap.placed(.wallCabinet,raisedMap.project(P(5.5,0.5)),true)!
    check(beside.sill==4.75,"adjacent upper height takes priority over the counter below")
    let aboveSink=map.wallPanel(upper,at:view.project(P(8.5,0.5),6.25),snap:true)!
    check(aboveSink.sill==5 && aboveSink.id==upper.id && aboveSink.p.x==8.5,"raise and slide cabinet above sink")
    check(map.wallPanel(upper,at:view.project(P(8.5,0.5),3.5),snap:true)==nil,"reject mounting through sink")
    let id=kitchen.duplicate(upper)
    let copy=kitchen.items.last!
    check(copy.id==id && copy.id != upper.id && copy.p==neighbor.p && copy.finish==upper.finish,"duplicate extends row and copies finish")
    check(!kitchen.canDuplicate(upper),"no room at either end of selected cabinet")
    var blocked=kitchen
    blocked.items.append(Item(.window,8.5,0.12))
    check(blocked.adjacentCabinet(copy,side:1)==nil,"window blocks extending cabinet row")
    blocked.items[blocked.items.count-1]=Item(.fridge,8.5,1.4)
    check(blocked.adjacentCabinet(copy,side:1)==nil,"tall appliance blocks extending cabinet row")
    kitchen.move(copy.id,to:P(14.8,6),snap:false)
    let moved=kitchen.items.last!
    check(moved.p==P(14.5,6) && moved.yaw == -90 && moved.sill==copy.sill && Orbit().hides(moved,in:kitchen),"plan drag follows wall and cutaway")
    let reopened=try Project.read(JSONEncoder().encode(Project(live:kitchen)))
    check(kitchen.valid && reopened.live==kitchen,"kitchen project round trip")
    var partition=Setup()
    partition.items=Array(partition.items.prefix(3))
    var wall=Item(.wall,7,6)
    wall.h=6;partition.items.append(wall)
    let cabinet=partition.placed(.wallCabinet,at:P(7,5.5),snap:true)
    check(cabinet.wallID==wall.id && cabinet.sill==3.5 && abs(cabinet.yaw)==180,"upper cabinet clamps to divider height")
    partition.items.append(cabinet)
    var turned=partition
    turned.items[3].yaw=90
    turned.settle(from:partition)
    check(turned.items.last!.wallID==wall.id && turned.items.last!.yaw == -90,"wall cabinet follows divider")
    var angled=Setup()
    angled.items=Array(angled.items.prefix(3))
    angled.rooms=[Zone(name:"Kitchen",points:[P(0,0),P(15,3),P(15,12),P(0,12)])]
    let diagonal=StageMap(size:size,s:angled,view:nil)
    let first=diagonal.placed(.wallCabinet,diagonal.project(P(5,1.5)),true)!
    angled.items.append(first)
    let second=angled.adjacentCabinet(first,side:1)!
    check(abs((second.p-first.p).length-first.w)<0.001 && second.yaw==first.yaw && abs(first.yaw)>10,"cabinet row follows an angled wall")
    print("\(checks) checks passed including sink alignment and wall cabinets")
}

do {
    var scene=Setup()
    let first=scene.actor.id
    let extra=Item(.extra,10,4)
    scene.items.append(extra)
    scene.rotate(scene.actorIndex,170,snap:false)
    scene.markActor(first,at:0.2)
    scene.items[scene.actorIndex].p=P(5.5,5.25)
    check(!scene.hasMotion && scene.frame(at:0)==scene,"unfinished path leaves live position alone")
    scene.rotate(scene.actorIndex,-170,snap:false)
    scene.markActor(first,at:0.8)
    scene.markActor(extra.id,at:1)
    scene.items[scene.items.count-1].p=P(12,6)
    scene.markActor(extra.id,at:0)
    let original=scene
    let start=scene.frame(at:0),middle=scene.frame(at:0.5),end=scene.frame(at:1)
    check(scene.hasMotion && scene==original && scene.cameraMove.keys.isEmpty,"cast plays without camera keys or project edits")
    check(start.actor.p==P(7.5,4.25) && end.actor.p==scene.actor.p,"hold first and last mark")
    check((middle.actor.p-P(6.5,4.75)).length<1e-6 && abs(abs(middle.actor.yaw)-180)<1e-6,"interpolate position and short turn")
    check(middle.items.last!.p==P(11,5) && middle.tracking(extra.id).faceCamera,"independent actor clock and facing")
    check(middle.aim==(middle.headPoint-middle.cam.p).angle && middle.focusPlane?.distance==middle.eyeFocus,"aim and focus follow sampled eyes")
    check(start.heading(start.keys[0]) != end.heading(end.keys[0]) && pixels(start) != pixels(end),"lights and camera rendering use sampled cast")
    scene.focus(extra.id)
    check(scene.frame(at:0.5).actor.p==P(11,5) && scene.frame(at:0.5).tracking(first).actor.p==middle.actor.p,"tracking switch preserves paths by identity")
    let copy=scene.duplicate(scene.items.first{$0.id==first}!)!
    check(scene.items.first{$0.id==copy}!.marks.isEmpty,"new cast member starts without another person's path")
    scene=original
    scene.markActor(first,at:0.5)
    scene.markActor(first,at:0.5)
    check(scene.actor.marks.map(\.time)==[0.2,0.5,0.8],"insert and update one actor mark")
    scene.items[scene.actorIndex].marks.remove(at:1)
    check(scene==original,"remove mark leaves all other tracks intact")
    scene.markCamera(at:0)
    scene.items[0].p.x+=1
    scene.markCamera(at:1)
    var edit=RoomOutline(scene)
    edit.selectWall(0);edit.movingEnd = .a;edit.setLength(17)
    let expanded=edit.result(scene)!
    check(expanded.actor.marks[1].p==scene.actor.marks[1].p+edit.offset && expanded.frame(at:0.5).cam.p==scene.frame(at:0.5).cam.p+edit.offset,"expanding left translates actors and camera tracks together")
    var invalid=scene
    invalid.items[0].actorPath=scene.actor.marks
    check(!invalid.valid,"only people have actor marks")
    invalid=scene;invalid.items[invalid.actorIndex].marks.reverse()
    check(!invalid.valid,"reject unsorted actor marks")
    invalid=scene;invalid.items[invalid.actorIndex].marks[0].p=P(-8,4)
    check(!invalid.valid,"reject invalid actor positions")
    var shot=Shot(name:"Cross",setup:original,duration:10)
    check(shot.moving && shot.sample(0.5)==middle && shot.timedCues.map(\.title)==["0.00 s","2.00 s","8.00 s","10.00 s"],"actor-only shot retimes cue sheet")
    let seq=ShotSequence(Project(shots:[shot]))
    check(seq.at(5)!.sample(at:5)==middle && seq.duration==10,"sequence samples cast when tripod is static")
    _=shot.logTake()
    check(shot.takes.first!.plannedSetup==start.setupSummary,"take uses start mark")
    check(SetChange.between(shot,Shot(name:"Live",setup:original.frame(at:0).captureScene)).contains{$0.id==first.uuidString},"on-set comparison uses last actor position")
    print("\(checks) checks passed including timed actor paths, tracking and on-set cues")
}

do {
    var scene=Setup()
    scene.setFocusDistance(3);scene.markFocus(at:0.25)
    scene.setFocusDistance(6);scene.markFocus(at:0.75)
    check(scene.hasMotion && scene.frame(at:0.5).optics.manualFeet==4,"focus-only move interpolates reciprocal distance")
    check(scene.frame(at:0).optics.manualFeet==3 && scene.frame(at:1).optics.manualFeet==6,"hold focus outside pull")
    check(Shot(name:"Rack",setup:scene).moving && pixels(scene.frame(at:0)) != pixels(scene.frame(at:1)),"focus-only motion reaches the renderer")
    scene.setFocusDistance(10);scene.markCamera(at:0)
    scene.items[0].p.x+=1.5;scene.markCamera(at:1)
    scene.markActor(scene.actor.id,at:0)
    scene.items[scene.actorIndex].p.z+=1;scene.markActor(scene.actor.id,at:1)
    let middle=scene.frame(at:0.5)
    check(middle.cam.p.x==8.25 && middle.actor.p.z==4.75 && middle.optics.manualFeet==4,"independent focus track overrides camera focus without adding tripod keys")
    scene.changeFocus(.subject);scene.markFocus(at:0.75)
    let rack=scene.frame(at:0.5),af=scene.frame(at:0.9)
    check(abs(rack.optics.manualFeet-2/(1.0/3+1/rack.eyeFocus))<1e-6 && af.optics.mode == .subject && af.focusPlane?.distance==af.eyeFocus,"rack to moving subject then keep tracking")
    scene.changeFocus(.sharp)
    check(scene.frame(at:0.5).focusPlane==nil,"all sharp bypasses pull")
    scene.changeFocus(.subject)
    let active=scene.cam.id,move=scene.cameraMove
    _=scene.addCamera(at:P(5,10))
    check(scene.cameraMove.focusMarks.isEmpty && scene.frame(at:0.5).actor.p==middle.actor.p,"second camera shares only the cast track")
    scene.activateCamera(active)
    check(scene.cameraMove==move && scene.valid,"restore independent focus track on camera switch")
    scene.cameraMove.focusMarks.remove(at:1)
    check(scene.frame(at:0.5).optics.manualFeet==10,"unfinished pull leaves legacy camera focus intact")
    scene.cameraMove.pull=[FocusMark(time:0,distance:0)]
    check(!scene.valid,"reject out-of-range focus marks")
    scene.cameraMove.pull=[FocusMark(time:0,distance:3),FocusMark(time:0,distance:4)]
    check(!scene.valid,"reject duplicate focus times")

    var base=Setup()
    base.items[0].p=P(7.5,9)
    base.items[base.actorIndex].p=P(7.5,3)
    for preset in MovePreset.allCases {
        var take=base
        guard let path=base.preset(preset) else {check(false,"generate "+preset.rawValue);continue}
        take.cameraMove=path
        let a=take.frame(at:0),b=take.frame(at:1)
        check(take.valid && path.keys.count==2 && a.cam.p==base.cam.p && a.cam.p != b.cam.p,"preset begins on live mark "+preset.rawValue)
        switch preset {
        case .push:check(b.distance<a.distance,"push in")
        case .pull:check(b.distance>a.distance,"pull back")
        case .left:check(b.cam.p.x<a.cam.p.x,"slide left")
        case .right:check(b.cam.p.x>a.cam.p.x,"slide right")
        case .dollyZoom:
            check(b.distance<a.distance && abs(a.focal/a.axialDepth(a.headPoint,height:a.eyes)-b.focal/b.axialDepth(b.headPoint,height:b.eyes))<0.001,"dolly zoom holds apparent size")
        }
    }
    check(MovePreset.allCases.allSatisfy{Setup().preset($0) != nil},"built-in moves fit the initial room")
    var wide=base;wide.focal=24
    check(wide.preset(.dollyZoom)==nil,"avoid a dolly zoom beyond the wide end of the lens")
    let saved=base.preset(.left)!
    var shifted=base
    shifted.items[0].p.x+=1;shifted.items[0].h+=0.5
    let reused=shifted.anchoredMove(saved)!
    check(reused.keys[1].p==saved.keys[1].p+P(1,0) && reused.keys[1].height==saved.keys[1].height+0.5,"reuse saved shot move at new tripod")
    shifted.items[0].p.x=2
    check(shifted.anchoredMove(saved)==nil,"reject translated move beyond wall")
    print("\(checks) checks passed including independent focus pulls and movement presets")
}

do {
    var scene=Setup()
    scene.framing.ratio = .scope
    let sphere=scene
    scene.framing.squeeze = .x133
    check(abs(scene.span/sphere.span-1.33)<1e-6 && scene.captureScene.fov==scene.fov,"desqueeze changes horizontal coverage and monitor rays")
    check(pixels(scene) != pixels(sphere) && scene.framing.exportSize==sphere.framing.exportSize,"anamorphic rendering keeps requested delivery size")
    let target=scene.focusDepth(u:0.6,v:0.7)
    let source=sphere.focusDepth(u:0.633,v:0.766)
    check(target != nil && source != nil && abs(target!-source!)<0.002,"focus picking matches desqueezed crop")
    scene.framing.squeeze = .x200
    check(abs(scene.span/sphere.span-2.39/(16.0/9))<1e-6,"center crop caps desqueezed coverage")
    scene.framing.ratio = .video
    check(scene.fov==s.fov,"16:9 delivery crops away additional width")

    for lens in Anamorphic.allCases {
        var gate=Setup()
        gate.framing.selectSqueeze(lens)
        check(abs(gate.span/s.span-lens.rawValue)<0.001 && gate.framing.ratio==lens.native,"use entire desqueezed gate for "+lens.label)
        gate.framing.selectSqueeze(nil)
        check(gate.framing==Framing(),"return native gate to 16:9")
        gate.framing.ratio = .scope
        gate.framing.selectSqueeze(lens)
        check(gate.framing.ratio == .scope,"keep selected delivery ratio")
    }
    let cubeText="""
    # swap red and blue
    TITLE "Test"
    LUT_3D_SIZE 2
    0 0 0
    0 0 1 # red
    0 1 0
    0 1 1
    1 0 0
    1 0 1
    1 1 0
    1 1 1
    """
    var cube=try ColorCube.parse(cubeText,name:"Swap")
    var bytes:[UInt8]=[25,90,199,255,255,0,0,255]
    cube.apply(to:&bytes)
    check(bytes==[199,90,25,255,0,0,255,255],"red-fastest trilinear color transform and alpha")
    cube.amount=0.5
    cube.apply(to:&bytes)
    check(bytes==[112,90,112,255,128,0,128,255],"blend LUT with developed sRGB")
    var domain:[UInt8]=[64,128,195,255]
    let ranged=try ColorCube.parse("DOMAIN_MIN 0.26 0.26 0.26\nDOMAIN_MAX 0.74 0.74 0.74\n"+cubeText,name:"Range")
    ranged.apply(to:&domain)
    check(domain==[255,129,0,255],"per-channel LUT domain and edge clamping")
    for malformed in ["","LUT_1D_SIZE 2\n0 0 0\n1 1 1","LUT_3D_SIZE 66",cubeText+"\n1 1 1",cubeText+"\nDOMAIN_MAX 2 2 2",
                      String(cubeText.dropLast(6)),cubeText.replacingOccurrences(of:"1 1 1",with:"1 nan 1"),"DOMAIN_MAX 1 0 1\n"+cubeText] {
        check((try? ColorCube.parse(malformed,name:"Bad"))==nil,"reject malformed or unsupported cube")
    }
    scene=sphere
    scene.framing.cube=cube
    let graded=pixels(scene)
    check(graded != pixels(sphere) && scene.captureScene==sphere.captureScene,"LUT changes pixels without invalidating retained sensor data")
    let monitor=scene.captureScene.capture(width:320,samples:4).develop(scene.cameraGain,cube:cube)
    check((monitor.dataProvider!.data! as Data)==graded,"monitor and export use identical development")
    scene.framing.cube?.enabled=false
    check(pixels(scene)==pixels(sphere),"bypass LUT restores original pixels")
    scene.framing.cube?.amount=1.1
    check(!scene.valid,"reject invalid LUT strength")

    let story=try Project.read(Data(contentsOf:URL(fileURLWithPath:"Examples/Cinematography.json")))
    let example=story.live
    var amber=try ColorCube.read(URL(fileURLWithPath:"Examples/Amber.cube"))
    amber.amount=0.75
    check(example.framing.cube==amber && story.shots[0].setup==example && story.shots[1].moving,"editable example embeds its look and actor-only alternate")
    check(story.shots[0].timedCues.count==7 && example.motionCount==7,"example includes camera, focus and actor cues")
    let restored=try Project.read(JSONEncoder().encode(story))
    check(restored==story && restored.live.frame(at:0.4)==example.frame(at:0.4),"portable project round trip includes paths, squeeze and color")
    for shot in story.shots {
        check((0...60).allSatisfy{shot.sample(Double($0)/60).valid},"all sampled cinematography frames remain valid")
    }
    var camera=example
    _=camera.addCamera()
    camera.framing.cube=nil;camera.framing.squeeze=nil
    camera.activateCamera(example.cam.id)
    check(camera.framing==example.framing && camera.cameraMove==example.cameraMove,"LUT and squeeze are per-camera")
    let tmp=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at:tmp,withIntermediateDirectories:true)
    defer {try? FileManager.default.removeItem(at:tmp)}
    let sheet=tmp.appendingPathComponent("marks.pdf")
    try await PlanOutput.sheets.write(ShotSequence(story),kit:story.kit,to:sheet){_ in}
    check((CGPDFDocument(sheet as CFURL)?.numberOfPages ?? 0)>=2,"setup sheets with timed cues paginate correctly")
    var short=story.shots[1]
    short.duration=0.5
    let movie=tmp.appendingPathComponent("cast.mov")
    try await PlanOutput.movie.write(ShotSequence(Project(shots:[short],scenes:story.scenes)),kit:story.kit,to:movie){_ in}
    let asset=AVURLAsset(url:movie)
    let tracks=try await asset.loadTracks(withMediaType:.video)
    let rate=try await tracks[0].load(.nominalFrameRate)
    check(abs(rate-24)<0.01,"actor-only shot exports at 24 fps")
    print("\(checks) checks passed including anamorphic framing, LUTs, cinematography example and exports")
}

do {
    let dev=AppEdition.dev,release=AppEdition.production
    let id=UUID().uuidString
    let devInfo=["CFBundleIdentifier":dev.rawValue,"BlockingLocalBuild":id]
    let legacy=["CFBundleIdentifier":release.rawValue,"BlockingLocalBuild":id]
    check(release.rawValue=="local.caleb.Blocking" && dev.rawValue != release.rawValue,
          "keep the existing workspace domain for production")
    check(dev.name=="Blocking Dev" && release.name=="Blocking","distinct app and export names")
    check(dev.rebuildID(devInfo)==id,"development recognizes its own rebuild")
    check(dev.rebuildID(legacy)==nil && release.rebuildID(legacy)==nil && release.rebuildID(devInfo)==nil,
          "production and legacy builds cannot trigger a restart")
    check(dev.rebuildID(nil)==nil && dev.rebuildID(["CFBundleIdentifier":dev.rawValue])==nil &&
          dev.rebuildID(["CFBundleIdentifier":dev.rawValue,"BlockingLocalBuild":"bad"])==nil,
          "ignore missing or incomplete development builds")
    print("\(checks) checks passed including separate development and production identities")
}

do {
    let installed=AppVersion("0.2.0")!
    check(AppVersion.installed("0.1")==AppVersion("0.1.0"),"recognize original installs")
    check(AppVersion("0.10.0")! > installed && AppVersion("1.0.0")! > AppVersion("0.99.12")!,"numeric release ordering")
    for raw in ["v0.2.0","0.2","1.2.3-beta","1.02.3","1.-1.0","1.0.0/other","1.2.3.4","1.2.+3"] {
        check(AppVersion(raw)==nil,"reject invalid stable version "+raw)
    }
    func response(_ tag:String,draft:Bool=false,preview:Bool=false,asset:String="Blocking-0.10.0-macOS.zip",
                  state:String="uploaded",digest:String?=nil)throws->ProductionRelease {
        var file=["name":asset,"state":state,"browser_download_url":"https://example.com/other.zip"]
        file["digest"]=digest
        let diskImage=["name":"Blocking-0.10.0-macOS.dmg","state":"uploaded","digest":"sha256:"+String(repeating:"1",count:64)]
        let body:[String:Any]=["tag_name":tag,"draft":draft,"prerelease":preview,"assets":[diskImage,file]]
        return try ProductionRelease.result(data:JSONSerialization.data(withJSONObject:body),status:200,installed:installed)
    }
    let next=AppVersion("0.10.0")!
    let hash=String(repeating:"ab09",count:16),digest="sha256:"+hash
    check(try response("v0.10.0",digest:digest) == .newer(next,sha256:hash),"pin the source ZIP digest even when the DMG is listed first")
    check(try response("v0.10.0",asset:"other.zip",digest:digest) == .newer(next,sha256:nil),"ignore unrelated asset digest")
    check(try response("v0.10.0",state:"new",digest:digest) == .newer(next,sha256:nil),"ignore incomplete uploads")
    check(try response("v0.10.0") == .newer(next,sha256:nil),"manual fallback without a digest")
    for invalid in ["sha256:abc","sha1:"+hash,"sha256:"+String(repeating:"z",count:64),digest+"0"] {
        check(try response("v0.10.0",digest:invalid) == .newer(next,sha256:nil),"reject malformed release digest")
    }
    check(try response("v0.2.0") == .current,"same version")
    check(try response("v0.1.0") == .current,"never offer a downgrade")
    check(try response("v1.0.0",draft:true) == .unavailable,"skip drafts")
    check(try response("v1.0.0",preview:true) == .unavailable,"skip prereleases")
    check((try? response("v0.5.0/x"))==nil && (try? response("v1.0.0-beta"))==nil,"reject unexpected tags")
    check(ProductionRelease.download(next).absoluteString=="https://github.com/calebcav/Blocking/releases/download/v0.10.0/Blocking-0.10.0-macOS.zip","fixed repository and asset URL")
    check(try ProductionRelease.result(data:Data(),status:404,installed:installed) == .unavailable,"empty release feed")
    for code in [200,403,429,500] {
        check((try? ProductionRelease.result(data:Data(),status:code,installed:installed))==nil,"reject malformed or failed release check")
    }
    print("\(checks) checks passed including production update selection")
}

do {
    let fm=FileManager.default
    let root=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer {try? fm.removeItem(at:root)}
    let folder=root.appendingPathComponent("Applications")
    let source=root.appendingPathComponent("Download/Blocking.app")
    let installed=folder.appendingPathComponent("Blocking.app")
    func fixture(_ url:URL,_ version:String,edition:AppEdition = .production)throws {
        let mac=url.appendingPathComponent("Contents/MacOS")
        try fm.createDirectory(at:mac,withIntermediateDirectories:true)
        let info=["CFBundleIdentifier":edition.rawValue,"CFBundleShortVersionString":version,"CFBundleExecutable":"Blocking"]
        let bytes=try PropertyListSerialization.data(fromPropertyList:info,format:.xml,options:0)
        try bytes.write(to:url.appendingPathComponent("Contents/Info.plist"))
        let executable=mac.appendingPathComponent("Blocking")
        try Data("fixture".utf8).write(to:executable)
        try fm.setAttributes([.posixPermissions:0o755],ofItemAtPath:executable.path)
    }
    try fixture(source,"0.2.0")
    check(try InstallPlan(source:source,folder:folder).previous==nil,"first install")
    let original=AppVersion("0.1.0")!,next=AppVersion("0.2.0")!
    func update(_ from:AppVersion,_ to:AppVersion)throws->InstallPlan {
        try InstallPlan(source:source,replacing:installed,installed:from,expected:to)
    }
    check((try? update(original,next))==nil,"in-app update cannot create a second installation")
    try fixture(installed,"0.1")
    check(try update(original,next).destination==installed,"update the running copy")
    check((try? update(original,AppVersion("0.3.0")!))==nil,"reject mismatched release version")
    check((try? update(next,next))==nil,"reject unexpected installed version")
    let upgrade=try InstallPlan(source:source,folder:folder)
    check(upgrade.previous==AppVersion("0.1.0"),"upgrade older production")
    do { _=try upgrade.install();check(false,"reject unsigned candidate") }
    catch InstallPlan.Failure.invalid {}
    check(try InstallPlan.inspect(installed,replacement:false)==AppVersion("0.1.0"),"verification failure preserves existing app")
    try fixture(installed,"0.2.0")
    check((try? update(next,next))==nil,"never reinstall the current version from inside the app")
    try fixture(installed,"0.3.0")
    check((try? InstallPlan(source:source,folder:folder))==nil,"refuse downgrade")
    try fixture(installed,"0.1",edition:.dev)
    check((try? InstallPlan(source:source,folder:folder))==nil,"protect Dev even when renamed")
    try fm.removeItem(at:installed)
    try fm.createSymbolicLink(at:installed,withDestinationURL:source)
    check((try? InstallPlan(source:source,folder:folder))==nil,"refuse a symlink destination")
    print("\(checks) checks passed including production installer safeguards")
}
