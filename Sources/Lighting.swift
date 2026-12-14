import Foundation

struct SunSettings:Codable,Equatable,Sendable {
    var enabled=false
    var latitude=41.88,longitude = -87.63
    var zone="America/Chicago"
    var instant=Date(timeIntervalSince1970:1782079200) // June 21, 2026, 17:00 CDT
    var planBearing=0.0 // World bearing of the top of the plan, clockwise from north.
    var amount=55.0
    var timeZone:TimeZone {TimeZone(identifier:zone) ?? .gmt}
    var valid:Bool {
        (-90...90).contains(latitude) && (-180...180).contains(longitude) &&
        (0...360).contains(planBearing) && (0...100).contains(amount) &&
        TimeZone(identifier:zone) != nil && abs(instant.timeIntervalSince1970)<1e11
    }
    var position:SolarPosition {SolarPosition(self)}
    var activePosition:SolarPosition? {enabled ? position:nil}
}

struct SolarPosition:Equatable,Sendable {
    let altitude:Double,azimuth:Double
    let toward:SIMD3<Double>
    // Apply the low-sun fade once at each window, to both sky and beam.
    var daylightScale:Double {bound(toward.y*5,0,1)}
    init(_ s:SunSettings){
        // NOAA fractional-year approximation. Work in UTC so the selected
        // civil time and daylight saving offset have exactly one conversion.
        var cal=Calendar(identifier:.gregorian)
        cal.timeZone = .gmt
        let t=s.instant
        let day=cal.ordinality(of:.day,in:.year,for:t) ?? 1
        let n=Double(cal.range(of:.day,in:.year,for:t)?.count ?? 365)
        let minutes=t.timeIntervalSince(cal.startOfDay(for:t))/60
        let g=2*Double.pi/n*(Double(day-1)+(minutes/60-12)/24)
        let eq=229.18*(0.000075+0.001868*cos(g)-0.032077*sin(g)-0.014615*cos(2*g)-0.040849*sin(2*g))
        let decl=0.006918-0.399912*cos(g)+0.070257*sin(g)-0.006758*cos(2*g)+0.000907*sin(2*g)-0.002697*cos(3*g)+0.00148*sin(3*g)
        let hour=((minutes+eq)/4+s.longitude-180)*rad,lat=s.latitude*rad
        let east = -cos(decl)*sin(hour)
        let north=cos(lat)*sin(decl)-sin(lat)*cos(decl)*cos(hour)
        let up=sin(lat)*sin(decl)+cos(lat)*cos(decl)*cos(hour)
        altitude=asin(bound(up,-1,1))/rad
        azimuth=(atan2(east,north)/rad+360).truncatingRemainder(dividingBy:360)
        let angle=(azimuth-s.planBearing)*rad
        toward=SIMD3(sin(angle)*hypot(east,north),up,-cos(angle)*hypot(east,north))
    }
}

struct LightingSettings:Codable,Equatable,Sendable {
    var bounce=0.0,fog=0.0
    var sun=SunSettings()
    var valid:Bool {(0...100).contains(bounce) && (0...100).contains(fog) && sun.valid}
}

enum WindowTreatment:String,CaseIterable,Codable,Sendable {
    case open="Open",drapes="Curtains",blinds="Blinds",sheer="Sheer"
    var code:Double {
        switch self {case .open:return 0;case .drapes:return 1;case .blinds:return 2;case .sheer:return 3}
    }
}

struct RGBLight:Equatable,Sendable,Codable {
    var hue=206.0,saturation=85.0
    var valid:Bool {(0...360).contains(hue) && (0...100).contains(saturation)}
    var srgb:SIMD3<Double> {
        let h=hue/60,c=saturation/100,x=c*(1-abs(h.truncatingRemainder(dividingBy:2)-1))
        let v:SIMD3<Double>
        switch Int(h) {
        case 1:v=SIMD3(x,c,0)
        case 2:v=SIMD3(0,c,x)
        case 3:v=SIMD3(0,x,c)
        case 4:v=SIMD3(x,0,c)
        case 5:v=SIMD3(c,0,x)
        default:v=SIMD3(c,x,0)
        }
        return v+SIMD3(repeating:1-c)
    }
    var linear:SIMD3<Double> {srgb*srgb}
    var hex:Int {
        let v=srgb*255
        return Int(v.x.rounded())<<16 | Int(v.y.rounded())<<8 | Int(v.z.rounded())
    }
}

struct LightReading:Codable,Equatable,Sendable {
    var nearFeet:Double,farFeet:Double,nearLux:Double,farLux:Double,dimmer:Double
    var temperature:Double?,diameter:Double?,color:RGBLight?
    var valid:Bool {
        guard (2700...6500).contains(temperature ?? 4300),(1...100).contains(diameter ?? 36),
              color?.valid != false,(0.25...160).contains(nearFeet),farFeet>nearFeet,farFeet<=160,
              (0.1...1000000).contains(nearLux),farLux>0,farLux<nearLux,(1...100).contains(dimmer) else {return false}
        return (0.1...5).contains(exponent)
    }
    var exponent:Double {log(nearLux/farLux)/log(farFeet/nearFeet)}
}

struct FixtureCurve:Equatable,Sendable {
    let one:Double,first:Double,second:Double
    func lux(atFeet d:Double)->Double {
        let m=max(0.10,d*0.3048)
        return m<=2 ? one*pow(m,-first):one*pow(2,-first)*pow(m/2,-second)
    }
    init(_ light:KeyLight) {
        if let read=light.reading,read.valid {
            first=read.exponent;second=first
            one=read.nearLux*pow(read.nearFeet*0.3048,first)*light.power/read.dimmer
            return
        }
        // FS-300B technical data, Light Only. Modifier loss is a user
        // estimate. Fit the two intervals separately to honor all three rows.
        let rows:[(Double,SIMD3<Double>)]=[(2700,SIMD3(9220,2380,1160)),(3200,SIMD3(11150,2891,1406)),
                                           (5600,SIMD3(11130,2881,1394)),(6500,SIMD3(9780,2527,1221))]
        let k=light.kelvin
        let lo=rows.last(where:{$0.0<k}) ?? rows[0]
        let hi=rows.first(where:{$0.0>=k}) ?? rows[3]
        let a=lo.1+(hi.1-lo.1)*((k-lo.0)/max(1,hi.0-lo.0))
        one=a.x*light.power/100*pow(2,-(light.loss ?? 1))
        first=log2(a.x/a.y)
        second=log(a.y/a.z)/log(1.5)
    }
}

extension KeyLight {
    var rgbColor:RGBLight {
        get {rgb ?? RGBLight()}
        set {rgb=newValue}
    }
    var calibrated:Bool {reading != nil || loss != nil}
    var outputName:String {
        if reading != nil {return "Measured"}
        if rgb != nil {return "Relative RGB"}
        return loss==nil ? "Relative":"Reference"
    }
    var curve:FixtureCurve {FixtureCurve(self)}
    var emission:SIMD3<Double> {
        let tint=rgb?.linear ?? ExposureSettings.sourceRGB(kelvin)
        if !calibrated {return tint}
        return tint/max(0.05,0.2126*tint.x+0.7152*tint.y+0.0722*tint.z)
    }
}

extension Item {
    var treatment:WindowTreatment {
        get {shade ?? .open}
        set {shade=newValue == .open ? nil:newValue}
    }
    var openingPercent:Double {
        get {opening ?? 55}
        set {opening=newValue}
    }
    var modifierAmount:Double {
        get {modifier ?? (kind == .flag ? 0:kind == .reflector ? 85:65)}
        set {modifier=newValue}
    }
    var lightingValid:Bool {
        if kind != .window && (shade != nil || opening != nil) {return false}
        if !kind.lightControl && modifier != nil {return false}
        return (0...100).contains(openingPercent) && (0...100).contains(modifierAmount)
    }
}

extension Kind {
    var lightControl:Bool {self == .reflector || self == .diffusion || self == .flag}
}

extension Setup {
    var environment:LightingSettings {
        get {atmosphere ?? LightingSettings()}
        set {atmosphere=newValue==LightingSettings() ? nil:newValue}
    }
    func windowAzimuth(_ item:Item)->Double {
        let facing=mountedWindow(item).yaw
        return (environment.sun.planBearing-facing+720).truncatingRemainder(dividingBy:360)
    }
    func sunFacing(_ item:Item)->Bool {
        let pos=environment.sun.position
        return pos.altitude>0 && cos((windowAzimuth(item)-pos.azimuth)*rad)>0
    }
    // Past the last softbox, transmit a scene header and fixed strides
    // for fixture photometry, the windows and secondary emitting surfaces.
    func lightingExtras(_ lights:[Item])->[Double] {
        let env=environment
        let sun=env.sun.activePosition
        let daylight=sun?.daylightScale ?? 1
        var data=[Double](repeating:0,count:7)
        if let sun,daylight>0 {
            let v=sun.toward
            let strength=env.sun.amount*0.108
            let tint=ExposureSettings.sourceRGB(3000+2600*min(1,v.y*2.6))*strength
            data=[v.x,v.y,v.z,tint.x,tint.y,tint.z,0]
        }
        data[6]=env.fog*0.0009
        for item in lights {
            let f=item.fixture
            if f.calibrated {
                let c=f.curve
                data += [c.one,c.first,c.second]
            } else {data += [0,0,0]}
        }
        let panes=daylight>0 ? items.filter{$0.daylightLevel>0}.map{mountedWindow($0)}:[]
        data.append(Double(panes.count))
        for window in panes {
            let a=window.yaw*rad
            let p=window.p+P(0,window.d*0.68+0.015).rotate(a)
            data += [p.x,windowY(window),p.z,a,window.w*0.94,window.h*0.93,window.daylightLevel/100*daylight,
                     window.treatment.code,window.openingPercent/100]
        }
        let countIndex=data.count
        data.append(0)
        func surface(_ p:P,_ y:Double,_ w:Double,_ h:Double,_ angle:Double,_ color:Int,_ amount:Double,_ role:Int,_ thickness:Double) {
            let r=Double(color>>16)/255,g=Double((color>>8)&255)/255,b=Double(color&255)/255
            data += [p.x,y,p.z,angle,w,h,r*r,g*g,b*b,amount,Double(role),thickness]
            data[countIndex]+=1
        }
        if env.bounce>0 {
            for edge in shell {
                surface((edge.a+edge.b)*0.5,ceiling/2,edge.length,ceiling,edge.angle,paint?.rgb ?? 0xADAAA0,env.bounce/100,0,0)
            }
        }
        for o in items where (o.kind == .wall && env.bounce>0) || o.kind.lightControl {
            let a=o.yaw*rad
            let role=o.kind == .flag ? 3:o.kind == .diffusion ? 2:o.kind == .reflector ? 1:0
            let weight=role==0 ? env.bounce/100:o.modifierAmount/100
            guard weight>0 else {continue}
            let color=o.finish?.rgb ?? (role==0 ? 0xADAAA0:0xFFFFFF)
            for angle in [a,a + .pi] {surface(o.p,o.h/2,o.w,o.h,angle,color,weight,role,o.d)}
        }
        return data
    }
}

struct MeterSample:Identifiable,Sendable {
    let id:UUID
    let name:String,source:String
    let distance:Double,visibility:Double
    let lux:Double?
}

struct LightMeter:Sendable {
    let fixtures:[MeterSample]
    var total:Double {fixtures.reduce(0){$0+($1.lux ?? 0)}}
    var strongest:Double {fixtures.compactMap(\.lux).max() ?? 0}
    func suggestedStop(_ exposure:ExposureSettings)->Double {
        sqrt(total*Double(exposure.iso)/(250*Double(exposure.shutter)))
    }
    func offset(_ exposure:ExposureSettings,aperture:Double)->Double? {
        guard total>0 else {return nil}
        return 2*log2(suggestedStop(exposure)/aperture)
    }
}

extension Setup {
    // Treat each key as a separate flat-meter reading facing the source
    // at eye level. Do not count the stand-in's own head as an obstruction.
    func meter()->LightMeter {
        let active=keys.filter{$0.fixture.power>0}
        guard !active.isEmpty else {return LightMeter(fixtures:[])}
        let rows=geometry()
        var visible=[Float](repeating:0,count:active.count)
        blockingMeasure(lightParameters().map{Float($0)},rows,Int32(rows.count/shapeStride),
                        Float(headPoint.x),Float(eyes),Float(headPoint.z),Int32(actorIndex),&visible)
        return LightMeter(fixtures:zip(active,visible).map { light,factor in
            let f=light.fixture,d=lightDistance(light)
            let estimate=f.rgb==nil || f.reading != nil ? f.curve.lux(atFeet:d)*Double(factor):nil
            let source=f.rgb==nil && !f.calibrated ? "1 stop assumed":f.outputName
            return MeterSample(id:light.id,name:name(light),source:source,distance:d,visibility:Double(factor),lux:estimate)
        })
    }
}

extension SunSettings {
    var minute:Double {
        get {
            var cal=Calendar(identifier:.gregorian)
            cal.timeZone=timeZone
            return Double(cal.component(.hour,from:instant)*60+cal.component(.minute,from:instant))
        }
        set {
            var cal=Calendar(identifier:.gregorian)
            cal.timeZone=timeZone
            let t=Int(bound(newValue,0,1439))
            if let result=cal.date(bySettingHour:t/60,minute:t%60,second:0,of:instant){instant=result}
        }
    }
    mutating func locate(_ lat:Double,_ lon:Double,_ tz:String){
        let old=timeZone
        latitude=lat;longitude=lon;zone=tz
        var cal=Calendar(identifier:.gregorian)
        let components=cal.dateComponents(in:old,from:instant)
        cal.timeZone=timeZone
        var local=DateComponents()
        local.year=components.year;local.month=components.month;local.day=components.day
        local.hour=components.hour;local.minute=components.minute
        if let date=cal.date(from:local){instant=date}
    }
}
