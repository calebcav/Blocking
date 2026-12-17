import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let shapeStride=18

extension Setup {
    // Packed shapes: world center, full size, yaw, sRGB, emission, surface code, equipment, item index, pitch, texture, parent pitch and yaw.
    func geometry(_ orbit:Orbit?=nil,includeTripod:Bool=false) -> [Float] {
        let daylight=environment.sun.activePosition?.daylightScale ?? 1
        // The exterior seen through the pane fades from sky blue to dark glass.
        func glassChannel(_ night:Int,_ day:Int)->Int {
            night+Int((Double(day-night)*daylight).rounded())
        }
        let glass=glassChannel(0x11,0xC6)<<16 | glassChannel(0x1B,0xDC)<<8 | glassChannel(0x2C,0xF3)
        // Form codes shared with Forms.hpp: negative = edge fillet in feet,
        // 0 box, 1 ellipsoid, 2/3 cylinders, 4/5 reflector panels, 10–16 profiles.
        var owner = -1
        var baseHeight=0.0
        var rows=[Float]()
        let mirrorGlass=0xADD5E3, mirrorFrame=0x715140
        let plaster=paint?.rgb ?? 0xADAAA0, wood=0x9E6845, oak=0xBD926D, dark=0x221F21, linen=0xCFBDA0
        func triangle(_ a:SIMD3<Double>,_ b:SIMD3<Double>,_ c:SIMD3<Double>,_ color:Int,_ texture:Double=0) {
            let v:[Double]=[a.x,a.y,a.z,b.x,b.y,b.z,c.x,Double(color>>16)/255,Double((color>>8)&255)/255,Double(color&255)/255,c.y,100,0,Double(owner),c.z,texture,0,0]
            rows.append(contentsOf:v.map{Float($0)})
        }
        func add(_ p:P,_ y:Double,_ w:Double,_ h:Double,_ d:Double,_ angle:Double,_ color:Int,_ oval:Bool=false,_ glow:Double=0,_ gear:Bool=false,_ pitch:Double=0,_ form:Double=0,_ parentPitch:Double=0,_ parentYaw:Double=0,accent:Bool=false){
            let floor=owner<0 && y == -0.05
            let finish:Finish?
            if owner<0 {
                finish=floor ? flooring:(y>0.3 ? paint:nil)
            } else if accent {finish=nil}
            else {
                let o=items[owner]
                switch o.kind {
                case .actor,.extra:finish=nil
                case .flag:finish=o.modifier==nil ? o.finish:nil
                case .reflector,.diffusion:finish=color==0xEBE8DE ? o.finish:nil
                case .lamp,.books,.mug,.vase,.monitor,.wallTV,.laptop,.fridge,.oven,.microwave,.counter,.door:
                    finish=[0x583831,dark,0x263546,0x41728E,0xB48849,0x95663E,0xE7DDCD,0xEEBE71,0xF5E9CD].contains(color) ? nil:o.finish
                case .plant:finish=color==0xA65E41 ? o.finish:nil
                case .art,.window:finish=color==wood ? o.finish:nil
                case .mirror:finish=color==mirrorFrame ? o.finish:nil
                case .bed:finish=color==linen ? o.finish:nil
                case .sofa:finish=[0x366364,0x417978,0x4E8784].contains(color) ? o.finish:nil
                case .rug:finish=color==0xBC8466 ? o.finish:nil
                case .chair:finish=color==0xDBA350 ? o.finish:nil
                case .shelf:finish=[0xEDBB67,0x674033].contains(color) ? nil:o.finish
                default:finish=o.finish
                }
            }
            var c=finish?.rgb ?? color,emission=glow
            let source=owner>=0 ? items[owner].practical:nil
            let litSurface=source != nil && (color==0x41728E || color==0xFFCB7A)
            if litSurface,let light=source {
                let lamp=items[owner].kind.isLamp
                c=light.level>0 ? light.tone.rgb:(lamp ? finish?.rgb ?? 0xCEB99C:0x13202D)
                emission=light.level*(lamp ? 1.32:0.93)
            }
            let grain=finish==nil && (color==wood || color==oak || color==0xAE7652)
            let surface=accent ? nil:owner<0 ? (floor ? flooringTexture:wallTexture):items[owner].texture
            var texture:Double=owner>=0 && form==11 && items[owner].look?.outfit == .jacket ? 6:surfaceCode(surface,fallback:finish?.wood==true ? (floor ? 2:1):(grain ? 1:0))
            if owner>=0 && items[owner].kind == .mirror && color != mirrorFrame {
                texture=color==mirrorGlass ? 7:0
            }
            let values:[Double]=[p.x,y+baseHeight,p.z,w,h,d,angle,Double(c>>16)/255,Double((c>>8)&255)/255,Double(c&255)/255,emission,oval ? 1:form,gear ? 1:0,Double(owner),pitch,texture,parentPitch,parentYaw]
            rows.append(contentsOf:values.map{Float($0)})
        }
        let mid=P(width/2,depth/2)
        func wall(_ edge:Edge,_ height:Double,_ depth:Double,_ shell:Bool){
            for (o,low) in panels(edge,height:height,thickness:depth) {
                let point=o.p-edge.normal*(shell ? depth/2:0)
                add(point,low+o.h/2,o.w+(shell ? 0.12:0),o.h,o.d,edge.angle,shell && orbit != nil ? 0xE8DCCE:plaster)
                if shell && low==0 {add(o.p+edge.normal*0.03,0.155,o.w,0.31,0.06,edge.angle,0xF4E8D5)}
            }
        }
        if customPlan || items.contains(where:{$0.kind == .door}) {
            let floorColor=flooring?.rgb ?? (orbit==nil ? wood:0xC38F64)
            let texture=surfaceCode(flooringTexture,fallback:flooring==nil || flooring?.wood==true ? 2:0)
            for zone in zones {
                for face in zone.triangles {
                    func at(_ i:Int,_ y:Double)->SIMD3<Double>{SIMD3(face[i].x,y,face[i].z)}
                    triangle(at(0,0),at(1,0),at(2,0),floorColor,texture)
                    if orbit==nil {triangle(at(0,ceiling),at(1,ceiling),at(2,ceiling),plaster)}
                }
                for edge in zone.edges {
                    if orbit != nil {add((edge.a+edge.b)*0.5,-0.228,edge.length+0.09,0.45,0.12,edge.angle,0x815337)}
                    if let orbit, !orbit.walls || edge.normal.dot(orbit.direction)<0 {continue}
                    wall(edge,ceiling,0.16,true)
                }
            }
        } else if let orbit {
            add(mid,-0.25,width+0.46,0.44,depth+0.46,0,0x704735)
            add(mid,-0.05,width,0.10,depth,0,0xC38F64)
            if orbit.walls {
                let z=orbit.direction.z>=0 ? -0.11:depth+0.11
                let x=orbit.direction.x>=0 ? -0.11:width+0.11
                add(P(mid.x,z),ceiling/2,width+0.44,ceiling,0.22,0,0xECE0CD)
                add(P(x,mid.z),ceiling/2,0.22,ceiling,depth,0,0xCEDCD7)
                add(P(mid.x,z<0 ? 0.035:depth-0.035),0.17,width,0.34,0.07,0,0xFFEFDD)
                add(P(x<0 ? 0.035:width-0.035,mid.z),0.17,0.07,0.34,depth,0,0xFFEFDD)
            }
        } else {
            add(mid,-0.05,width,0.1,depth,0,wood)
            add(mid,ceiling+0.05,width,0.1,depth,0,plaster)
            for z in [-0.05,depth+0.05] {
                add(P(mid.x,z),ceiling/2,width+0.2,ceiling,0.1,0,plaster)
                add(P(mid.x,z<0 ? 0.03:depth-0.03),0.17,width,0.34,0.06,0,linen)
            }
            for x in [-0.05,width+0.05] {add(P(x,mid.z),ceiling/2,0.1,ceiling,depth,0,plaster)}
        }
        for (index,original) in items.enumerated() {
            owner=index
            baseHeight=elevation(original)
            if orbit?.hides(original,in:self)==true {continue}
            let item=mountedWindow(original)
            let w=item.w,h=item.h,d=item.d
            let a=item.yaw*rad
            func piece(_ x:Double,_ y:Double,_ z:Double,_ sx:Double,_ sy:Double,_ sz:Double,_ col:Int,_ ball:Bool=false,_ glow:Double=0,edge:Double=0,tilt:Double=0,form:Double=0){
                add(item.p+P(x*w,z*d).rotate(a),y*h,sx*w,sy*h,sz*d,a,col,ball,glow,false,tilt,edge>0 ? -edge:form)
            }
            func stand(_ rise:Double,_ rot:Double,_ accent:Int) {
                let run=w/2, tripod=item.kind == .camera
                let top=tripod ? 0.11:0.08
                for n in 0..<3 {
                    let angle=rot+Double(n)*2*Double.pi/3
                    let axis=P(0,1).rotate(angle)
                    let length=hypot(rise,run-top),tilt = -atan2(run-top,rise)
                    func tube(_ t:Double,_ part:Double,_ width:Double,_ color:Int){
                        let p=item.p+axis*(run+(top-run)*t)
                        add(p,t*rise+0.044,width,length*part,width,angle,color,false,0,true,tilt,2)
                    }
                    tube(0.5,1,tripod ? 0.071:0.052,0x222933)
                    tube(0.772,0.45,tripod ? 0.112:0.08,0x37404A)
                    tube(0.548,0.043,tripod ? 0.134:0.092,dark)
                    tube(0.928,0.032,tripod ? 0.119:0.094,accent)
                    if tripod {
                        tube(0.333,0.414,0.091,0x252D37)
                        tube(0.126,0.032,0.114,0x151A21)
                    } else {
                        add(item.p+axis*run*0.314,rise*0.309,0.043,hypot(run*0.628,rise*0.17),0.043,angle,0x505861,false,0,true,atan2(run*0.628,rise*0.17),2)
                    }
                    add(item.p+axis*run,0.056,0.147,0.11,0.17,angle,0x191F28,false,0,true,0,-0.05)
                }
                add(item.p,rise,0.34,0.162,0.34,rot,0x252930,false,0,true,0,2)
                add(item.p,rise+0.085,0.284,0.034,0.284,rot,accent,false,0,true,0,2)
            }
            switch item.kind {
            case .actor,.extra:
                let rig=tracking(item.id)
                let actorAngle=rig.actorAngle,actorScale=rig.actorScale,surfaceHeight=rig.surfaceHeight
                let pose=rig.pose,torsoLift=rig.torsoLift,support=rig.support,headTurn=rig.headTurn
                let look=item.look ?? Look()
                let rot=actorAngle
                let skin=look.skin.rgb,hair=look.hairColor?.rgb ?? 0x38272A,sweater=look.top?.rgb ?? 0x387376,rib=look.top?.rgb ?? 0x275358
                let pants=look.bottom?.rgb ?? 0x374154,sole=0xF4E4CD
                let scale=actorScale,base=surfaceHeight/scale
                let sitting=pose == .sitting,lying=pose.horizontal
                let drop=sitting ? 2.55-base:0.0
                let upperAngle=lying ? torsoLift:0
                let legAngle=lying && support?.kind == .sofa ? -0.24:0.0
                let headYaw=headTurn,torsoYaw=pose == .prone ? Double.pi:0.0
                let floorSeat=sitting && support==nil
                func body(_ x:Double,_ y:Double,_ z:Double,_ sx:Double,_ sy:Double,_ sz:Double,_ col:Int,_ form:Double=1,_ pitch:Double=0,_ turn:Double=0){
                    let pigment:Int = [0xD99470,0xC48063].contains(col) ? skin:col
                    let material=form<0 ? form*scale:form
                    if lying {
                        let head=y>4.85
                        let twist=head ? headYaw:torsoYaw
                        let cross=P(x,z).rotate(twist)
                        // Pivot the upper body around the pelvis, including neck
                        // and collar, so the head can rest on a sofa arm or pillow.
                        let legs=form==13 || col==sole || col==0xECE1C9 || col==0x252F40
                        let lift=legs ? legAngle:upperAngle
                        let vertical=(y-2.825)*sin(lift)+cross.z*cos(lift)
                        let along=0.075+(2.825-y)*cos(lift)+cross.z*sin(lift)
                        let offset=P(cross.x,along).rotate(rot)
                        add(item.p+offset*scale,(base+0.405+vertical)*scale,sx*scale,sy*scale,sz*scale,turn+twist,pigment,false,0,false,pitch,material,lift - .pi/2,rot)
                    } else {
                        add(item.p+P(x,z).rotate(rot)*scale,(y-drop)*scale,sx*scale,sy*scale,sz*scale,rot+turn,pigment,false,0,false,pitch,material)
                    }
                }
                // A sculpted vinyl stand-in, with the eye line fixed at 5.34 ft.
                body(0,4.736,0,0.412,0.59,0.45,skin,16)
                body(0,5.325,0,0.87,0.954,0.85,skin,10)
                body(0,5.276,0.419,0.106,0.102,0.081,0xD99470)
                // Swept fringe, back and temples.
                if look.hair != .none {
                    body(0,5.443,-0.112,0.96,0.794,0.822,hair)
                    body(0,5.618,0.049,0.915,0.432,0.722,hair)
                    if look.hair == .bun {body(0,5.752,-0.37,0.527,0.46,0.49,hair)}
                    if look.hair == .curls {
                        for i in 0..<12 {
                            let a=Double(i)*Double.pi/6
                            body(0.38*sin(a),5.601+0.036*cos(3*a),0.36*cos(a)-0.045,0.364,0.378,0.322,hair)
                        }
                        body(0,5.751,-0.067,0.73,0.332,0.71,hair)
                    }
                    if look.hair == .bob {
                        body(0,5.207,-0.252,0.973,0.915,0.628,hair)
                        for side in [-1.0,1.0] {body(0.421*side,5.235,0,0.196,0.954,0.541,hair)}
                    }
                    if look.hair == .swept {
                        body(-0.092,5.662,0.164,0.755,0.345,0.568,hair,1,0.17,.pi/2)
                        body(-0.191,5.617,0.309,0.486,0.24,0.31,hair,1,0.32,.pi/2)
                        body(0.299,5.564,0.156,0.319,0.321,0.435,hair)
                    }
                }
                if look.glasses==true {
                    for side in [-1.0,1.0] {
                        let x=side*0.189
                        for j in [-1.0,1.0] {
                            body(x,5.35+j*0.112,0.433,0.332,0.028,0.04,0x302935,-0.012)
                            body(x+j*0.152,5.35,0.433,0.028,0.23,0.04,0x302935,-0.012)
                        }
                        body(0.365*side,5.388,0.206,0.032,0.035,0.472,0x302935,-0.012,0,-side*0.25)
                    }
                    body(0,5.386,0.436,0.084,0.03,0.035,0x302935,-0.013)
                }
                body(0,3.761,0,1.51,1.93,0.866,sweater,11)
                if look.outfit == .jacket {
                    body(0,4.49,-0.232,1.04,0.448,0.631,rib)
                }
                body(0,4.683,0,0.587,0.129,0.554,rib,2)
                body(0,4.712,0,0.555,0.098,0.523,look.top?.rgb ?? 0x407B7A,2)
                body(0,2.891,0,1.195,0.17,0.71,rib,2)
                body(0,2.80,0,1.139,0.484,0.684,pants,-0.22)
                for k in [-1.0,1.0] {
                    body(0.421*k,5.256,-0.015,0.15,0.211,0.152,skin)
                    body(0.424*k,5.259,0.044,0.083,0.118,0.04,0xC48063)
                    if look.hair != .none {body(0.406*k,5.446,0.081,0.107,0.316,0.216,hair)}
                    if !lying,k<0,let gesture=look.gesture,gesture != .rest {
                        // The two sleeves meet at the elbow. All marks are in
                        // body coordinates, including on a chair or the floor.
                        let raised=gesture == .wave,phone=gesture == .listen
                        let elbowX=raised ? -1.335:phone ? -0.783:-0.77
                        let elbowY=raised ? 3.947:3.507
                        let elbowZ=phone ? 0.49:0.22
                        let wristX=raised ? -1.47:phone ? -0.55:-0.868
                        let wristY=raised ? 5.058:phone ? 4.875:3.998
                        let wristZ=raised ? 0.33:phone ? 0.057:1.305
                        func limb(_ x:Double,_ y:Double,_ z:Double,_ endX:Double,_ endY:Double,_ endZ:Double,
                                  _ width:Double,_ color:Int) {
                            let dx=x-endX,dy=y-endY,dz=z-endZ
                            let length=hypot(dy,hypot(dx,dz))
                            body((x+endX)/2,(y+endY)/2,(z+endZ)/2,width,length+0.222,width,color,12,
                                 atan2(hypot(dx,dz),dy),atan2(dx,dz))
                        }
                        body(-0.584,4.389,0,0.47,0.462,0.482,sweater)
                        if look.outfit == .tee {
                            let x=0.69*elbowX-0.177,y=0.69*elbowY+1.369,z=0.69*elbowZ
                            limb(-0.57,4.417,0,x,y,z,0.473,sweater)
                            limb(x,y,z,elbowX,elbowY,elbowZ,0.335,skin)
                        } else {limb(-0.57,4.417,0,elbowX,elbowY,elbowZ,0.461,sweater)}
                        body(elbowX,elbowY,elbowZ,0.35,0.369,0.35,look.outfit == .tee ? skin:sweater)
                        limb(elbowX,elbowY,elbowZ,wristX,wristY,wristZ,0.33,look.outfit == .tee ? skin:sweater)
                        body(wristX,wristY+0.152,wristZ,0.27,0.46,0.226,skin,1,raised || phone ? 0:1.08)
                        if raised {body(wristX+0.117,wristY+0.111,wristZ,0.128,0.252,0.143,skin,1,-0.46,.pi/2)}
                        if phone {body(-0.497,5.122,0.095,0.065,0.492,0.241,0x1E2430,-0.024)}
                    } else if sitting {
                        body(0.691*k,3.921,0.048,0.441,1.164,0.485,sweater,12,-0.13)
                        body(0.658*k,3.396,0.482,0.349,1.126,0.372,look.outfit == .tee ? skin:sweater,12,-1.29)
                        body(0.654*k,3.255,0.969,0.289,0.146,0.324,look.outfit == .tee ? skin:rib,2,-1.29)
                        body(0.639*k,3.199,1.183,0.23,0.368,0.212,skin,1,-1.29)
                    } else {
                        if look.outfit == .tee {
                            body(0.669*k,3.995,0.034,0.475,1.033,0.512,sweater,12,-0.11*k,.pi/2)
                            body(0.752*k,3.106,0.032,0.291,1.059,0.342,skin,13,-0.11*k,.pi/2)
                        } else {
                        body(0.678*k,3.607,0.01,0.471,1.837,0.553,sweater,12,-0.122*k,.pi/2)
                        body(0.785*k,2.724,0.01,0.303,0.174,0.366,rib,2)
                        }
                        body(0.796*k,2.502,0.036,0.244,0.373,0.30,skin)
                        body(0.733*k,2.526,0.166,0.123,0.19,0.125,skin)
                    }
                    let ankle=0.33*k
                    if sitting {
                        body(ankle,2.872,0.676,0.605,1.772,0.641,pants,13,-.pi/2)
                        if floorSeat {
                            body(ankle,2.844,2.12,0.502,1.582,0.55,pants,13,-.pi/2)
                            body(ankle,2.906,2.972,0.43,0.299,0.787,sole,-0.121,-.pi/2)
                            continue
                        }
                        let length=min(1.59,max(0.35,base+0.12))
                        body(ankle,2.91-length/2,1.392,0.532,length+0.21,0.54,pants,13)
                        let soleY=max(drop,2.55+0.12-length)
                        body(ankle,soleY+0.15,1.54,0.439,0.288,0.802,sole,-0.11)
                    } else {
                        body(ankle,1.583,0,0.624,2.786,0.682,pants,13)
                        body(ankle,0.264,0,0.398,0.14,0.416,0x252F40,2)
                        if pose == .prone {
                            body(ankle,0.084,0.04,0.454,0.83,0.319,sole,-0.143)
                        } else {
                            body(ankle,0.154,0.129,0.438,0.256,0.795,0xECE1C9,-0.126,0,k*0.081)
                            body(ankle,0.056,0.129,0.459,0.107,0.816,sole,-0.05,0,k*0.081)
                        }
                    }
                }
            case .key:
                let r=item.fixture.diameter/12
                let rot=heading(item)
                let down = -tiltAngle(item)
                let front=P(0,cos(down)).rotate(rot)
                let graphite=0x272B35
                stand(min(0.85,h*0.55),rot,0xD8994A)
                add(item.p,h/2,0.062,h,0.062,rot,graphite,false,0,true,0,2)
                add(item.p,h*0.271,0.09,h*0.54,0.09,rot,0x3C4450,false,0,true,0,2)
                for y in [0.53,0.78] {
                    add(item.p,h*y,0.133,0.149,0.133,rot,0x191F25,false,0,true,0,2)
                    add(item.p+P(0.081,0).rotate(rot),h*y,0.11,0.054,0.083,rot,0x161B20,false,0,true,0,-0.02)
                }
                func fixture(_ z:Double,_ w:Double,_ height:Double,_ d:Double,_ color:Int,_ shape:Double,_ emission:Double=0){
                    add(item.p+front*z,h-sin(down)*z,w,height,d,rot,color,false,emission,true,down,shape)
                }
                // Eight tapered fabric panels, a recessed diffuser and a rear COB housing.
                fixture(-r*0.181-0.35,0.547,0.518,0.838,0x323A43,-0.103)
                fixture(-r*0.181-0.761,0.456,0.412,0.063,0x191D25,-0.027)
                fixture(-r*0.181-0.806,0.25,0.136,0.036,0x698790,-0.017,0.12)
                for j in 0..<4 {fixture(-r*0.18-0.183-Double(j)*0.095,0.564,0.536,0.041,0x1D222B,-0.018)}
                fixture(-r*0.176,r*0.279,r*0.279,0.133,graphite,3)
                fixture(-r*0.164,r*0.297,r*0.297,0.045,0xD49B51,3)
                fixture(r*0.014,r,r,r*0.35,0x333844,4)
                fixture(r*0.197,r,r,r*0.038,0x222733,5)
                fixture(r*0.218,r*0.954,r*0.954,0.022,item.fixture.rgb?.hex ?? 0xFFF0CE,5,item.fixture.power*0.069)
            case .camera:
                guard includeTripod || orbit != nil || item.id != cam.id else {continue}
                let aim=heading(item),pitch=tiltAngle(item)
                let rise=max(0.16,h-0.53)
                stand(rise,aim,0x50ACAE)
                add(item.p,h-0.308,0.172,0.379,0.172,aim,0x1C232C,false,0,true,0,2)
                add(item.p,h-0.329,0.268,0.16,0.268,aim,0x35424C,false,0,true,0,2)
                let f=P(0,1).rotate(aim),right=P(1,0).rotate(aim)
                func cameraPart(_ x:Double,_ y:Double,_ z:Double,_ w:Double,_ height:Double,_ depth:Double,_ color:Int,_ shape:Double,_ glow:Double=0){
                    let offset=f*(z*cos(pitch)-y*sin(pitch))+right*x
                    add(item.p+offset,h+y*cos(pitch)+z*sin(pitch),w,height,depth,aim,color,false,glow,true,-pitch,shape)
                }
                let black=0x1D242D,alloy=0x3A4450
                cameraPart(0,-0.237,0,0.433,0.076,0.376,black,-0.025)
                cameraPart(0,0,0,0.719,0.414,0.312,alloy,-0.055)
                cameraPart(-0.287,0,0.08,0.211,0.448,0.463,black,-0.065)
                cameraPart(0,0.194,-0.057,0.267,0.156,0.302,black,-0.054)
                cameraPart(0,0.211,-0.214,0.173,0.108,0.059,0x101622,-0.028)
                cameraPart(0.064,-0.02,-0.168,0.502,0.344,0.058,black,-0.028)
                cameraPart(0.064,-0.02,-0.201,0.433,0.267,0.014,0x619599,-0.006,0.21)
                cameraPart(-0.255,0.201,0.028,0.124,0.098,0.119,0x4C5866,2)
                cameraPart(-0.257,-0.009,-0.174,0.118,0.118,0.062,0x10151D,3)
                cameraPart(0,0,0.353,0.352,0.352,0.46,black,3)
                for z in [0.211,0.452,0.584] {cameraPart(0,0,z,0.391,0.391,0.078,alloy,3)}
                cameraPart(0,0,0.529,0.382,0.382,0.023,0xBF5640,3)
                cameraPart(0,0,0.628,0.329,0.329,0.028,0x121D2C,3)
                cameraPart(0,0,0.646,0.24,0.24,0.016,0x32616C,3)
            case .lounge,.section,.corner,.chaise,.pouf,.stool,.coffee,.dining,.console,.bookcase,
                 .recordPlayer,.speaker,.succulent,.floorLamp,.island,.sink,.screen:
                item.kind.furnish {x,y,z,sx,sy,sz,rgb,form,pitch,tint in
                    let localX=item.rightArm==true ? -x:x
                    add(item.p+P(localX*w,z*d).rotate(a),y*h,sx*w,sy*h,sz*d,a,rgb,false,0,false,pitch,form,accent:!tint)
                }
            case .bench,.desk:
                let bench=item.kind == .bench
                for k in [-1.0,1.0] {for j in [-1.0,1.0] {
                    piece(k*0.39,0.43,j*0.357,bench ? 0.048:0.079,0.86,0.097,wood,form:15)
                }}
                piece(0,0.85,0,1,0.12,1,oak,edge:0.072)
                piece(0,0.951,0,0.99,0.098,0.99,bench ? 0x779088:oak,edge:0.073)
                if !bench {piece(0,0.279,0,0.858,0.058,0.804,wood,edge:0.034)}
            case .counter,.fridge,.oven,.microwave:
                let metal=0xB4C3C9,glass=0x263546
                let cabinet=item.kind == .counter
                piece(0,0.47,-0.04,0.98,0.94,0.91,cabinet ? 0x66807B:metal,edge:0.064)
                if cabinet {
                    piece(0,0.956,0,1,0.088,1,0xE7DDCD,edge:0.04)
                    for j in -1...1 {
                        piece(Double(j)*0.316,0.486,0.429,0.309,0.803,0.064,0x527169,edge:0.022)
                        piece(Double(j)*0.316,0.789,0.477,0.139,0.021,0.036,0xEEBE71,edge:0.013)
                    }
                } else if item.kind == .fridge {
                    piece(0,0.961,-0.04,0.98,0.078,0.91,metal,edge:0.074)
                    for (y,dy) in [(0.17,0.311),(0.663,0.653)] {
                        piece(0,y,0.43,0.976,dy,0.096,0xE4E8DE,edge:0.065)
                        piece(-0.371,y,0.499,0.034,dy*0.6,0.041,0x596571,edge:0.038)
                    }
                } else {
                    let range=item.kind == .oven
                    piece(0,0.405,0.429,0.934,0.641,0.046,glass,edge:0.03)
                    piece(0,0.68,0.478,0.803,0.043,0.064,metal,edge:0.026)
                    for i in -1...1 {piece(Double(i)*0.337,0.832,0.441,0.081,0.083,0.081,dark,form:3)}
                    piece(0,0.966,-0.032,0.997,0.065,0.936,range ? glass:metal,edge:0.033)
                    if range {for k in [-0.22,0.22] {for j in [-0.24,0.18] {
                        piece(k,1,j,0.312,0.012,0.321,0x536272,form:2)
                    }}}
                }
            case .mirror:
                // Frame, brass lip and glass face local +Z. Keep the backing
                // opaque and the freestanding feet inside the plan footprint.
                let stand=item.wallMounted ? 0.0:0.034
                let t=item.wallMounted ? 1:Item.mirrorThickness
                let y=(1+stand)/2,span=1-stand
                let rim=min(0.096,min(w,h)*0.12)
                piece(0,y,-0.08*t,1,span,0.84*t,mirrorFrame,edge:rim*0.69)
                piece(0,y,0.35*t,1-1.5*rim/w,span-1.5*rim/h,0.10*t,0xD2A46B,edge:rim*0.4)
                piece(0,y,0.44*t,1-2*rim/w,span-2*rim/h,0.12*t,mirrorGlass,edge:rim*0.3)
                if !item.wallMounted {
                    for sign in [-1.0,1.0] {
                        piece(sign*0.365,0.026,0,0.045,0.045,0.11,0xCB9B5F,edge:0.018)
                        piece(sign*0.365,0.007,0,0.092,0.014,1,mirrorFrame,edge:0.032)
                    }
                }
            case .wallTV:
                // Recessed bracket, slim bezel, screen and a small standby indicator.
                piece(0,0.5,-0.31,0.36,0.39,0.38,0x263546,edge:0.02)
                piece(0,0.5,0.138,1,1,0.544,0x242937,edge:0.026)
                piece(0,0.504,0.452,0.96,0.925,0.096,0x41728E,false,0.45,edge:0.009)
                piece(0.428,0.018,0.423,0.012,0.006,0.06,0xEEBE71,true,0.5)
            case .monitor,.laptop:
                let tv=item.kind == .monitor
                piece(0,0.04,0,tv ? 0.4:1,0.08,1,0x374356,edge:0.034)
                if tv {piece(0,0.109,0,0.053,0.138,0.243,dark)}
                let z=tv ? 0.0:-0.427
                piece(0,0.552,z,1,0.887,0.09,dark,edge:0.025)
                piece(0,0.554,z+0.051,0.946,0.81,0.022,0x41728E,false,0.45)
                if !tv {piece(0,0.081,-0.131,0.88,0.018,0.406,0x222735)}
            case .lamp:
                piece(0,0.036,0,0.582,0.072,0.582,0xB48849,form:2)
                piece(0,0.404,0,0.085,0.808,0.085,0x95663E,form:2)
                piece(0,0.779,0,0.908,0.44,0.908,0xFFCB7A,false,0.76,form:2)
                for y in [0.57,0.983] {piece(0,y,0,0.921,0.024,0.921,0xC69B64,form:2)}
            case .mug,.vase:
                if item.kind == .mug {
                    piece(-0.06,0.496,0,0.762,0.976,0.96,0xEEB95F,form:2)
                    piece(-0.06,0.987,0,0.646,0.012,0.814,0x583831,form:2)
                    for y in [0.25,0.77] {piece(0.372,y,0,0.215,0.112,0.13,0xEEB95F,edge:0.017)}
                    piece(0.464,0.51,0,0.085,0.604,0.11,0xEEB95F,edge:0.014)
                } else {
                    piece(0,0.367,0,1,0.733,1,0x95B2B4,true)
                    piece(0,0.76,0,0.464,0.48,0.464,0x95B2B4,form:2)
                    piece(0,0.993,0,0.358,0.016,0.358,dark,form:2)
                }
            case .crate,.books:
                if item.kind == .crate {
                    piece(0,0.458,0,0.967,0.916,0.967,oak,edge:0.033)
                    piece(0,0.935,0,1,0.13,1,wood,edge:0.021)
                    piece(0,0.705,0.49,0.225,0.094,0.018,dark,edge:0.011)
                } else {
                    for (i,tone) in [0x9B4829,0x45677A,0xD5A74F].enumerated(){
                        piece(0,(Double(i)+0.5)/3,0,1-0.056*Double(i),0.33,1,tone,edge:0.014)
                        piece(0,(Double(i)+0.5)/3,0.498,0.89-0.056*Double(i),0.21,0.01,0xEFE5C8)
                    }
                }
            case .curtain:
                piece(0,0.987,0,1,0.021,0.41,wood,form:0)
                for j in 0..<18 {
                    piece((Double(j)-8.5)/18,0.49,j%2==0 ? 0.08:-0.08,0.066,0.976,0.84,0x9D6571,edge:0.101)
                }
            case .custom:
                guard let mesh=item.mesh else {piece(0,0.5,0,1,1,1,oak);continue}
                let rgb=item.finish?.rgb ?? 0xC0AAA1
                mesh.coordinates.withUnsafeBytes { (bytes:UnsafeRawBufferPointer) in
                    for start in stride(from:0,to:bytes.count,by:18) {
                        func vertex(_ n:Int)->SIMD3<Double> {
                            func f(_ j:Int)->Double {
                                let k=start+n*6+j*2
                                return Double(Int(bytes[k])+Int(bytes[k+1])*256)/65535
                            }
                            let pos=item.p+P((f(0)-0.5)*w,(f(2)-0.5)*d).rotate(a)
                            return SIMD3(pos.x,baseHeight+f(1)*h,pos.z)
                        }
                        triangle(vertex(0),vertex(1),vertex(2),rgb,surfaceCode(item.texture,fallback:item.finish?.wood==true ? 1:0))
                    }
                }
            case .door:
                for k in [-1.0,1.0] {piece(0.49*k,0.5,0,0.055,1,2.6,wood,edge:0.02)}
                piece(0,1,0,1.035,0.024,2.6,wood,edge:0.02)
                if item.doorStyle == .passage {continue}
                let panel=item.leaf,turn=panel.yaw*rad
                add(panel.p,h*0.49,panel.w,h*0.98,panel.d,turn,oak,false,0,false,0,-0.02)
                for k in [-1.0,1.0] {
                    let knob=panel.p+P(w*0.362,k*(panel.d/2+0.065)).rotate(turn)
                    add(knob,h*0.47,0.177,0.177,0.17,turn,0xB48849,true)
                    if item.doorStyle == .reeded {
                        for j in -6...6 {
                            let p=panel.p+P(w*Double(j)*0.051,k*panel.d/2).rotate(turn)
                            add(p,h*0.49,w*0.028,h*0.894,0.06,turn,wood,false,0,false,0,-0.022)
                        }
                    }
                    if item.doorStyle == .slab || item.doorStyle == .reeded {continue}
                    for y in [0.24,0.72] {
                        let center=panel.p+P(0,k*panel.d/2).rotate(turn)
                        add(center,h*y,w*0.695,h*0.36,0.045,turn,oak,false,0,false,0,-0.02)
                    }
                }
            case .wall:
                wall(item.segment,h,d,false)
            case .reflector,.diffusion:
                let border=item.kind == .reflector ? 0x324B57:0x9A673D
                piece(0,0.5,0,0.976,0.986,0.38,0xEBE8DE,edge:0.022)
                for sign in [-1.0,1.0] {
                    piece(sign*0.49,0.5,0,0.024,1,1,border,edge:0.023)
                    piece(0,0.5+sign*0.492,0,0.98,0.016,1,border,edge:0.023)
                    piece(sign*0.45,0.024,0,0.075,0.027,5.6,0x303541,edge:0.018)
                }
            case .flag:
                piece(0,0.5,0,1,1,1,0x17181B,edge:0.045)
                for k in [-1.0,1.0] {
                    piece(0.483*k,0.5,0,0.031,1,1.03,0x34363B,edge:0.02)
                }
            case .rug:
                piece(0,0.5,0,1,1,1,0xBC8466,edge:0.019)
                for k in [-1.0,1.0] {
                    for n in [0.448,0.47] {
                        let t=n==0.448 ? 0.006:0.011
                        piece(n*k,1,0,t,0.06,n*2,0xE5CCAB)
                        piece(0,1,n*k,n*2,0.06,t,0xE5CCAB)
                    }
                }
            case .window,.art:
                let window=item.kind == .window
                let light=item.daylightLevel*daylight
                let y=windowY(item)/h
                piece(0,y,0,1,1,0.53,wood,edge:0.024)
                piece(0,y,0.32,0.948,0.934,0.13,window ? glass:0xF9EFE2,false,light*0.078)
                if window {
                    let opening=item.openingPercent/100
                    // The fabric is drawn just behind the emitter plane. Its
                    // matching aperture mask controls sky and direct sunlight.
                    if item.treatment == .drapes && opening<1 {
                        let panel=0.47*(1-opening)
                        for sign in [-1.0,1.0] {
                            for j in 0..<6 {
                                let x=sign*(0.47-(Double(j)+0.5)*panel/6)
                                piece(x,y,j%2==0 ? 0.71:0.62,panel/5.75,0.95,0.12,j%2==0 ? 0x786A6B:0x958381)
                            }
                        }
                    } else if item.treatment == .blinds && opening<1 {
                        for j in 0..<12 {
                            let level=y+((Double(j)+0.5)/12-0.5)*0.93
                            piece(0,level,0.71,0.94,(1-opening)*0.93/12,0.14,0xC6B59F)
                        }
                    } else if item.treatment == .sheer {
                        piece(0,y,0.71,0.94,0.93,0.08,0xECDED0,false,light*0.044*opening)
                    }
                    for k in [-1.0,1.0] {
                        piece(0.475*k,y,0.4,0.044,0.99,0.49,item.finish?.rgb ?? 0xFAECD7,edge:0.025)
                        piece(0,y+0.47*k,0.4,0.99,0.047,0.49,item.finish?.rgb ?? 0xFAECD7,edge:0.025)
                    }
                    let trim=item.finish?.rgb ?? 0xFAECD7
                    switch item.panes ?? .classic {
                    case .picture:break
                    case .casement,.classic:
                        piece(0,y,0.49,0.023,0.94,0.36,trim,edge:0.016)
                        if item.panes != .casement {piece(0,y+0.16,0.49,0.96,0.026,0.36,trim,edge:0.016)}
                    case .studio:
                        let steel=item.finish?.rgb ?? 0x30353B
                        for x in [-0.24,0,0.24] {piece(x,y,0.49,0.017,0.94,0.36,steel,edge:0.014)}
                        for row in [-0.155,0.155] {piece(0,y+row,0.49,0.96,0.021,0.36,steel,edge:0.014)}
                    }
                    piece(0,y-0.495,0.95,1.036,0.034,2.55,oak,edge:0.027)
                } else {
                    piece(0,y,0.4,0.82,0.77,0.04,0x9AB8AD)
                    piece(-0.145,y+0.092,0.43,0.26,0.36,0.014,0xFFDE91,true)
                    piece(-0.145,y-0.20,0.451,0.525,0.36,0.018,0xCE784C,true)
                    piece(0.135,y-0.19,0.467,0.54,0.60,0.012,0x3D706E,true)
                    piece(0,y-0.285,0.49,0.82,0.20,0.014,0x22494B)
                    piece(0,y-0.435,0.5,0.948,0.10,0.012,0xF9EFE2)
                }
            case .plant:
                piece(0,0.131,0,0.728,0.262,0.728,0xA65E41,form:14)
                piece(0,0.263,0,0.651,0.008,0.651,0x4C3626,form:2)
                piece(0,0.507,0,0.04,0.523,0.04,0x46603B,form:2)
                // Each leaf grows along its own pitched midrib.
                for n in 0..<15 {
                    let angle=Double(n)*2.39996+a
                    let t=Double(n)/14
                    let y=(0.30+0.438*t)*h
                    let reach=(0.47-0.235*t)*min(w,d)
                    let rise=(0.118+0.136*t)*h
                    let length=hypot(reach,rise),tilt=atan2(reach,rise)
                    let axis=P(0,reach).rotate(angle)
                    let shade=[0x315B42,0x73964B,0x426E44,0x56834B,0x8CA955][n%5]
                    add(item.p+axis*0.4,y+0.4*rise,0.025,length*0.8,0.025,angle,0x496C39,false,0,false,tilt,2)
                    add(item.p+axis*0.645,y+0.645*rise,min(w,d)*0.273,length*0.79,min(w,d)*0.071,angle,shade,true,0,false,tilt)
                }
            case .bed:
                piece(0,0.226,0,0.96,0.29,0.98,wood,edge:0.086)
                piece(0,0.563,0,0.965,0.428,0.969,0xFFEED9,edge:0.16)
                piece(0,0.63,0.13,1,0.394,0.735,linen,edge:0.185)
                piece(0,0.784,-0.19,1,0.137,0.123,0xF4E8D8,edge:0.14)
                piece(0,0.801,0.321,1.002,0.117,0.209,0x548984,edge:0.098)
                piece(0,0.54,-0.479,1,0.92,0.044,oak,edge:0.115)
                for k in [-1.0,1.0] {
                    piece(k*0.225,0.802,-0.344,0.411,0.227,0.191,0xFFFAE9,edge:0.21,tilt:0.12)
                    for j in [-1.0,1.0] {piece(k*0.415,0.088,j*0.419,0.054,0.176,0.04,wood,form:15)}
                }
            case .shelf:
                piece(0,0.555,-0.02,1,0.89,0.957,oak,edge:0.057)
                piece(0,0.545,0.46,0.947,0.807,0.021,0x674033,edge:0.012)
                for k in [-1.0,1.0] {
                    for j in [-1.0,1.0] {piece(k*0.41,0.068,j*0.343,0.051,0.136,0.13,wood,form:15)}
                    piece(k*0.234,0.545,0.47,0.461,0.793,0.064,0xAE7652,edge:0.029)
                    piece(k*0.06,0.586,0.535,0.033,0.135,0.069,0xEDBB67,edge:0.039)
                }
            case .chair,.table:
                let desk=item.kind == .table
                let level=desk ? 0.943:0.49
                for k in [-1.0,1.0] {
                    for j in [-1.0,1.0] {
                        let legWidth=min(w,d)*(desk ? 0.079:0.103)
                        let angle=atan2(k,j)+a
                        let p=item.p+P(k*0.382*w,j*0.362*d).rotate(a)
                        add(p,h*level/2,legWidth,h*level*1.017,legWidth,angle,wood,false,0,false,-0.093,15)
                    }
                }
                if desk {
                    piece(0,0.879,0,0.805,0.095,0.76,wood,edge:0.055)
                    piece(0,0.954,0,1,0.092,1,oak,edge:0.066)
                } else {
                    piece(0,0.467,0,0.982,0.098,0.956,wood,edge:0.115)
                    piece(0,0.533,0.036,0.933,0.115,0.836,0xDBA350,edge:0.139)
                    for k in [-1.0,1.0] {
                        piece(k*0.389,0.697,-0.388,0.075,0.443,0.068,wood,tilt:-0.092,form:2)
                    }
                    piece(0,0.871,-0.424,1,0.243,0.134,oak,edge:0.116,tilt:-0.11)
                }
            case .sofa:
                let frame=0x366364,cloth=0x4E8784
                for k in [-1.0,1.0] {
                    for j in [-1.0,1.0] {piece(k*0.426,0.094,j*0.364,0.038,0.20,0.091,wood,form:15)}
                }
                piece(0,0.237,0,0.971,0.179,0.961,frame,edge:0.16)
                piece(0,0.585,-0.373,0.984,0.785,0.254,frame,edge:0.226)
                for k in [-1.0,1.0] {
                    piece(k*0.449,0.449,0.025,0.102,0.569,0.951,0x417978,edge:0.253)
                    piece(k*0.199,0.419,0.116,0.395,0.222,0.759,cloth,edge:0.164)
                    piece(k*0.196,0.754,-0.243,0.389,0.475,0.26,cloth,edge:0.249,tilt:-0.134)
                    if pose.horizontal && support?.id==item.id {continue}
                    let pillow=k<0 ? 0xE9A352:0xF1E3C4
                    add(item.p+P(k*w*0.293,d*0.024).rotate(a),h*0.717,w*0.163,h*0.39,d*0.189,a-k*0.35,pillow,false,0,false,-0.19,-0.234)
                }
            }
        }
        return rows
    }
    func lightParameters()->[Double] {
        // Camera and fill, counted softboxes, lightingExtras, then practicals.
        // Keep in sync with Pass.configure in Trace.cpp.
        let lights=keys.filter{$0.fixture.power>0}
        var lighting=[cam.p.x,cam.h,cam.p.z,aim,pitch,fov,ambient*0.006,Double(lights.count)]
        for key in lights {
            let light=key.fixture,tint=light.emission
            var target=headPoint,height=eyes
            if key.manualTilt != nil {
                let pitch=tiltAngle(key)
                // Only the direction to this point matters. Keep the target
                // well separated from the origin when converted to Float.
                target=key.p+P(0,10*cos(pitch)).rotate(heading(key))
                height=key.h+10*sin(pitch)
            }
            lighting += [key.p.x,key.h,key.p.z,target.x,height,target.z,
                         light.radius,light.power*0.28,tint.x,tint.y,tint.z]
        }
        lighting += lightingExtras(lights)
        // Practical source layout shared with Pass.configure in Trace.cpp.
        // A zero-width source is a lamp. TV panels radiate only toward local +Z.
        let active=items.indices.filter{(items[$0].practical?.level ?? 0)>0}
        lighting.append(Double(active.count))
        for index in active {
            let o=items[index],a=o.yaw*rad
            guard let light=o.practical else {continue}
            let lamp=o.kind.isLamp,wall=o.kind == .wallTV
            let p=o.p+P(0,lamp ? 0:o.d*(wall ? 0.5:0.062)).rotate(a)
            let y=elevation(o)+o.h*(o.kind == .floorLamp ? 0.861:lamp ? 0.779:wall ? 0.504:0.554)
            let width=lamp ? 0:o.w*(wall ? 0.96:0.946)
            let height=o.h*(o.kind == .floorLamp ? 0.267:lamp ? 0.39:wall ? 0.925:0.81)
            lighting += [p.x,y,p.z,a,width,height,light.level*(lamp ? 5.8:1.45)]
            lighting += light.tone.linear
            lighting.append(Double(index))
        }
        return lighting
    }
    // Use the camera geometry, including objects outside the editor cutaway.
    func focusDepth(u:Double,v:Double)->Double? {
        guard (0...1).contains(u),(0...1).contains(v) else {return nil}
        let camera=[cam.p.x,cam.h,cam.p.z,aim,pitch,fov,1/framing.ratio.value].map{Float($0)}
        let rows=geometry()
        let depth=Double(blockingFocusDepth(camera,rows,Int32(rows.count/shapeStride),Float(u),Float(v)))
        return depth>0 ? depth:nil
    }
    func capture(width edge:Int,samples:Int,stop:StillStop?=nil)->SensorFrame {
        let (w,h)=framing.ratio.pixels(edge:edge)
        let lighting=lightParameters().map{Float($0)}
        let mirrors=mirrorMask
        let rows=geometry(includeTripod:mirrors != nil)
        let plane=focusPlane
        // Motion and the first response to an edit always use the fast path.
        let cinema=framing.cinematic && samples>=4
        let scale = !cinema && plane==nil && samples>=8 ? 2:1
        var rgb=[Float](repeating:0,count:3*w*h*scale*scale)
        if cinema {
            blockingCinema(lighting,rows,Int32(rows.count/shapeStride),cinemaMaterials(),Int32(w),Int32(h),Int32(samples),
                           Float(plane?.distance ?? 1),Float(plane?.radius ?? 0),&rgb,stop?.handle)
        } else if let plane {
            blockingLens(lighting,rows,Int32(rows.count/shapeStride),mirrors,Int32(w),Int32(h),Int32(samples),
                         Float(plane.distance),Float(plane.radius),&rgb,stop?.handle)
        } else {
            let n=scale==2 ? max(4,samples/3):samples
            blockingCapture(lighting,rows,Int32(rows.count/shapeStride),mirrors,Int32(w*scale),Int32(h*scale),Int32(n),&rgb,stop?.handle)
        }
        return SensorFrame(width:w,height:h,scale:scale,rgb:rgb)
    }
    func render(width w:Int,samples:Int,stop:StillStop?=nil)->CGImage {
        capture(width:w,samples:samples,stop:stop).develop(cameraGain,cube:framing.cube,stop:stop)
    }
    func makeImage(_ bytes:[UInt8],_ w:Int,_ h:Int)->CGImage {
        frameImage(bytes,w,h)
    }
    func exportImage(stop:StillStop?=nil)->CGImage {
        guard framing.matted else {return render(width:framing.output.rawValue,samples:24,stop:stop)}
        let (w,h)=framing.exportSize
        let fit=framing.ratio.fit(CGSize(width:w,height:h))
        let frame=render(width:Int(max(fit.width,fit.height).rounded()),samples:24,stop:stop)
        let x=(w-frame.width)/2,y=(h-frame.height)/2
        var bytes=[UInt8](repeating:0,count:4*w*h)
        for i in stride(from:3,to:bytes.count,by:4) {bytes[i]=255}
        let source=frame.dataProvider!.data!
        bytes.withUnsafeMutableBytes { target in
            let stride=frame.width*4
            let input=CFDataGetBytePtr(source)!
            for row in 0..<frame.height {
                target.baseAddress!.advanced(by:4*((row+y)*w+x))
                    .copyMemory(from:input.advanced(by:row*frame.bytesPerRow),byteCount:stride)
            }
        }
        return makeImage(bytes,w,h)
    }
    func png(stop:StillStop?=nil) throws -> Data {
        if stop?.cancelled==true {throw CancellationError()}
        let data=NSMutableData()
        guard let dst=CGImageDestinationCreateWithData(data,"public.png" as CFString,1,nil) else {throw CocoaError(.fileWriteUnknown)}
        let frame=exportImage(stop:stop)
        if stop?.cancelled==true {throw CancellationError()}
        CGImageDestinationAddImage(dst,frame,nil)
        guard CGImageDestinationFinalize(dst) else {throw CocoaError(.fileWriteUnknown)}
        if stop?.cancelled==true {throw CancellationError()}
        return data as Data
    }
}

private func frameImage(_ bytes:[UInt8],_ w:Int,_ h:Int)->CGImage {
    let provider=CGDataProvider(data:Data(bytes) as CFData)!
    return CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent)!
}

// Retain only the current monitor's light samples. ISO, shutter and camera
// white balance can change without tracing another ray or interrupting focus.
struct SensorFrame:Sendable {
    let id=UUID()
    let width:Int,height:Int,scale:Int
    fileprivate let rgb:[Float]
    func develop(_ gain:SIMD3<Float>,cube:ColorCube?=nil,stop:StillStop?=nil)->CGImage {
        var bytes=[UInt8](repeating:0,count:width*height*4)
        blockingDevelop(rgb,Int32(width),Int32(height),Int32(scale),gain.x,gain.y,gain.z,&bytes,stop?.handle)
        cube?.apply(to:&bytes,stop:stop)
        return frameImage(bytes,width,height)
    }
}

// The graph describes the displayed sRGB image, after the tone curve. Count
// individual pixels even if several color channels reach the ceiling at once.
struct CameraHistogram:Equatable,Sendable {
    let bins:[Int]
    let clipped:Int
    let count:Int
    var clipLabel:String {
        if clipped==0 || count==0 {return "0%"}
        let percent=Double(clipped)*100/Double(count)
        return percent<0.1 ? "<0.1%":String(format:"%.1f%%",percent)
    }
    init(_ image:CGImage) {
        var levels=[Int](repeating:0,count:64),clipped=0
        let data=image.dataProvider!.data!
        let pixels=CFDataGetBytePtr(data)!
        for y in 0..<image.height {
            let row=pixels.advanced(by:y*image.bytesPerRow)
            for x in 0..<image.width {
                let i=x*4
                let r=Int(row[i]),g=Int(row[i+1]),b=Int(row[i+2])
                let luma=54*r+183*g+19*b
                levels[luma>>10]+=1
                if max(r,g,b)==255 {clipped+=1}
            }
        }
        self.bins=levels
        self.count=image.width*image.height
        self.clipped=clipped
        withExtendedLifetime(data){}
    }
}
