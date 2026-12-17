import Foundation
import CoreGraphics
import CoreText

enum PlanOutput:String,CaseIterable {
    case boards="Storyboard PDF",sheets="Setup sheets PDF",movie="QuickTime movie"
    var filename:String {
        switch self {
        case .boards:return AppEdition.current.name+" storyboard.pdf"
        case .sheets:return AppEdition.current.name+" setup sheets.pdf"
        case .movie:return AppEdition.current.name+" sequence.mov"
        }
    }
    func write(_ sequence:ShotSequence,kit:Inventory,to url:URL,progress:(Double)->Void) async throws {
        guard !sequence.clips.isEmpty else {throw CocoaError(.fileWriteUnknown)}
        let fm=FileManager.default
        let tmp=url.deletingLastPathComponent().appendingPathComponent(".\(UUID()).\(url.pathExtension)")
        defer {try? fm.removeItem(at:tmp)}
        if self == .movie {
            try await PlanMovie.write(sequence,to:tmp,progress:progress)
        } else {
            let pdf=try PlanPDF(tmp)
            try pdf.write(sequence,kit:kit,sheets:self == .sheets,progress:progress)
            guard CGPDFDocument(tmp as CFURL)?.numberOfPages==pdf.pages else {throw CocoaError(.fileWriteUnknown)}
        }
        try Task.checkCancellation()
        if fm.fileExists(atPath:url.path) {_=try fm.replaceItemAt(url,withItemAt:tmp)}
        else {try fm.moveItem(at:tmp,to:url)}
    }
}

// Letter-size pages. All drawing takes top-left coordinates in points.
private final class PlanPDF {
    let ctx:CGContext
    private(set) var pages=0
    let ink=CGColor(red:0.10,green:0.12,blue:0.18,alpha:1)
    let muted=CGColor(red:0.31,green:0.34,blue:0.42,alpha:1)
    let teal=CGColor(red:0.02,green:0.39,blue:0.42,alpha:1)
    let gold=CGColor(red:0.71,green:0.35,blue:0.05,alpha:1)
    let pale=CGColor(gray:0.92,alpha:1)
    let white=CGColor(gray:1,alpha:1)
    init(_ url:URL)throws {
        var rect=CGRect(x:0,y:0,width:612,height:792)
        guard let context=CGContext(url as CFURL,mediaBox:&rect,nil) else {throw CocoaError(.fileWriteUnknown)}
        ctx=context
    }
    func box(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ color:CGColor) {
        ctx.setFillColor(color);ctx.fill(CGRect(x:x,y:792-y-h,width:w,height:h))
    }
    func text(_ string:String,_ x:Double,_ y:Double,_ size:Double,_ width:Double,_ color:CGColor?=nil,bold:Bool=false) {
        let font=CTFontCreateWithName((bold ? "HelveticaNeue-Bold":"HelveticaNeue") as CFString,size,nil)
        func line(_ value:String)->CTLine {
            let attrs:[NSAttributedString.Key:Any]=[.init(kCTFontAttributeName as String):font,
                                                   .init(kCTForegroundColorAttributeName as String):color ?? ink]
            return CTLineCreateWithAttributedString(NSAttributedString(string:value,attributes:attrs))
        }
        let full=line(string.replacingOccurrences(of:"\n",with:" "))
        ctx.textPosition=CGPoint(x:x,y:792-y-size)
        CTLineDraw(CTLineCreateTruncatedLine(full,width,.end,line("…")) ?? full,ctx)
    }
    func page(_ title:String,_ detail:String) {
        pages+=1
        ctx.beginPDFPage(nil)
        box(32,30,6,18,gold)
        text("BLOCKING",46,31,12,90,bold:true)
        text(title,146,30,14,428,bold:true)
        box(32,57,548,1,pale)
        box(32,744,548,1,pale)
        text(detail,32,751,9,495,muted)
        text(String(format:"%02d",pages),554,750,10,26,muted,bold:true)
    }
    func picture(_ setup:Setup,_ x:Double,_ y:Double,_ width:Double,_ height:Double) {
        let rect=setup.framing.ratio.fit(CGSize(width:width,height:height))
        let frame=setup.render(width:Int(max(rect.width,rect.height)*2.3),samples:3)
        box(x,y,width,height,CGColor(gray:0.06,alpha:1))
        ctx.draw(frame,in:rect.offsetBy(dx:x,dy:792-y-height))
    }
    func card(_ clip:ShotSequence.Clip,_ slot:Int) {
        let x=Double(slot%2)*282+32,y=Double(slot/2)*222+72
        let shot=clip.shot
        picture(shot.sample(0),x,y,266,149)
        text("\(clip.indexLabel)    \(shot.displayTitle)",x,y+155,11,215,bold:true)
        text(String(format:"%.1f s",shot.seconds),x+222,y+155,10,44,teal,bold:true)
        text("\(clip.scene)   /   \(shot.cameraLine)",x,y+173,9,266,muted)
        text(shot.notes ?? "",x,y+188,9,266)
    }
    func diagram(_ s:Setup) {
        let scale=min(504/s.width,204/s.depth)
        let x=(612-s.width*scale)/2,y=414-s.depth*scale/2
        func point(_ p:P)->CGPoint {CGPoint(x:x+scale*p.x,y:792-y-scale*p.z)}
        func path(_ vertices:[P],fill:CGColor,border:CGColor) {
            ctx.beginPath();ctx.addLines(between:vertices.map(point));ctx.closePath()
            ctx.setFillColor(fill);ctx.setStrokeColor(border);ctx.drawPath(using:.fillStroke)
        }
        box(32,286,548,256,CGColor(gray:0.975,alpha:1))
        ctx.saveGState()
        ctx.clip(to:CGRect(x:32,y:792-542,width:548,height:256))
        ctx.setLineWidth(1.25)
        for zone in s.zones {path(zone.points,fill:white,border:ink)}
        func line(_ a:P,_ b:P,_ color:CGColor) {
            ctx.setStrokeColor(color);ctx.move(to:point(a));ctx.addLine(to:point(b));ctx.strokePath()
        }
        ctx.setLineWidth(0.35)
        for i in 1..<Int(s.width) {line(P(Double(i),0),P(Double(i),s.depth),pale)}
        for i in 1..<Int(s.depth) {line(P(0,Double(i)),P(s.width,Double(i)),pale)}
        ctx.setLineWidth(0.7)
        for item in s.items where !item.kind.rig && !item.kind.person && item.kind != .rug {
            let o=item.kind == .door ? item.leaf:item
            let a=o.w/2,b=o.d/2
            let corners=[P(-a,-b),P(a,-b),P(a,b),P(-a,b)].map{o.p+$0.rotate(o.yaw*rad)}
            path(corners,fill:o.kind == .window ? teal:pale,border:o.kind == .wall ? ink:muted)
        }
        func marker(_ p:P,_ name:String,_ color:CGColor) {
            let pos=point(p)
            ctx.setFillColor(color)
            ctx.fillEllipse(in:CGRect(x:pos.x-9,y:pos.y-9,width:18,height:18))
            text(name,pos.x-Double(name.count)*2.45,792-pos.y-5,8,18,white,bold:true)
        }
        ctx.setLineWidth(1.1)
        for o in s.cameras+s.keys {
            let color=o.kind == .camera ? teal:gold
            ctx.setLineDash(phase:0,lengths:[3,3])
            line(o.p,s.headPoint,color)
            ctx.setLineDash(phase:0,lengths:[])
            let v=P(0,1).rotate(s.heading(o))
            line(o.p,o.p+v*min(3,max(1.5,22/scale)),color)
        }
        if s.cameraMove.keys.count>1 {
            for i in 0..<20 {
                line(s.frame(at:Double(i)/20).cam.p,s.frame(at:Double(i+1)/20).cam.p,teal)
            }
        }
        for item in s.items where item.marks.count>1 {
            for (a,b) in zip(item.marks,item.marks.dropFirst()) {line(a.p,b.p,ink)}
            for mark in item.marks {
                let p=point(mark.p)
                ctx.setFillColor(ink)
                ctx.fillEllipse(in:CGRect(x:p.x-3,y:p.y-3,width:6,height:6))
            }
        }
        for o in s.cameras {marker(o.p,o.cameraLetter,teal)}
        for (i,o) in s.keys.enumerated(){marker(o.p,"\(i+1)",gold)}
        marker(s.headPoint,"S",ink)
        ctx.restoreGState()
        text("Grid 1 ft    ·    \(feet(s.width)) × \(feet(s.depth))    ·    Positions from upper left    ·    Heights from floor",32,549,9,548,muted)
    }
    func sheet(_ clip:ShotSequence.Clip,_ kit:Inventory) {
        let shot=clip.shot,s=shot.sample(0),settings=s.cameraSettings
        let footer=clip.scene+"    /    "+shot.displayTitle
        page("Setup sheet    /    "+clip.indexLabel,footer)
        text(shot.displayTitle,32,68,18,544,bold:true)
        picture(s,32,101,262,148)
        text(clip.scene,310,100,12,268,teal,bold:true)
        text(shot.cameraLine,310,124,11,268,bold:true)
        let exposure=settings.manual ? "ISO \(settings.iso)   1/\(settings.shutter) s":"Fixed exposure"
        text("\(LensSettings.label(s.optics.aperture))    \(exposure)    \(settings.kelvin) K",310,144,10,268)
        text("Focus   "+(s.focusPlane.map{feet($0.distance)} ?? "All sharp"),310,164,10,268)
        text(String(format:"%.1f s    %@",shot.seconds,shot.moving ? "Move  ·  first frame":"Static frame"),310,184,10,268)
        let sun=s.environment.sun
        if sun.enabled {
            let formatter=DateFormatter()
            formatter.timeZone=sun.timeZone;formatter.dateFormat="MMM d, yyyy   HH:mm z"
            text("Sun   "+formatter.string(from:sun.instant),310,204,10,268)
        }
        text(shot.filmed==true ? "FILMED":"TO SHOOT",310,229,9,265,teal,bold:true)
        text("LIGHTING PLAN     /     S  Subject      Letters  Cameras      Numbers  Lights      Dashed lines to subject",32,263,9,546,muted,bold:true)
        diagram(s)
        var y=573.0
        func row(_ value:String,_ color:CGColor,_ heavy:Bool=false) {
            if y>722 {
                ctx.endPDFPage()
                page("Setup sheet    /    "+clip.indexLabel+"    ·    continued",footer)
                y=76
            }
            text(value,32,y,9.5,548,color,bold:heavy)
            y+=14
        }
        func position(_ p:P,_ h:Double)->String {"X \(feet(p.x))    Y \(feet(p.z))    H \(feet(h))"}
        row("S    Eyes      "+position(s.headPoint,s.eyes),ink,true)
        for o in s.cameras+s.keys {
            let isCam=o.kind == .camera
            let offset=isCam ? hypot((o.p-s.headPoint).length,s.eyes-o.h):s.lightDistance(o)
            let label=isCam ? "Cam "+o.cameraLetter:s.name(o)
            let tilt=Int((s.tiltAngle(o)/rad).rounded())
            let yaw=Int((s.heading(o)/rad).rounded())
            row("\(label)    \(position(o.p,o.h))    To eyes \(feet(offset))    Yaw \(yaw)°    Tilt \(tilt)°",isCam ? teal:gold,true)
            if !isCam {
                let f=o.fixture
                let color=f.rgb.map{String(format:"#%06X",$0.hex)} ?? "\(Int(f.kelvin)) K"
                row("        \(Int(f.power))%    \(color)    \(Int(f.diameter))″ source    \(Int(s.keyAngle(o).rounded()))° from camera",muted)
            }
        }
        for o in s.items where o.kind == .window || o.kind.luminous || o.kind.lightControl {
            let value=o.kind == .window ? "Daylight \(Int(o.daylightLevel))%":o.practical.map{"\(Int($0.level*100))%   \($0.tone.rawValue)"} ?? ""
            row("\(s.name(o))    X \(feet(o.p.x))    Y \(feet(o.p.z))    \(value)",muted)
        }
        if shot.moving {
            row("TIMED MARKS",teal,true)
            for cue in shot.timedCues {row(cue.title+"    "+cue.value,ink)}
        }
        let missing=kit.missing(for:shot)
        for i in stride(from:0,to:missing.count,by:4) {
            row("Needed    "+missing[i...].prefix(4).joined(separator:"     ·     "),gold)
        }
        for issue in s.issues {row("Check    "+issue,gold)}
        if let notes=shot.notes,!notes.isEmpty {
            let font=CTFontCreateWithName("HelveticaNeue" as CFString,9.5,nil)
            let value=NSAttributedString(string:"Notes    "+notes,attributes:[.init(kCTFontAttributeName as String):font])
            let typesetter=CTTypesetterCreateWithAttributedString(value)
            var start=0
            while start<value.length {
                let count=CTTypesetterSuggestLineBreak(typesetter,start,545)
                guard count>0 else {break}
                row(value.attributedSubstring(from:NSRange(location:start,length:count)).string,ink)
                start+=count
            }
        }
        ctx.endPDFPage()
    }
    func write(_ sequence:ShotSequence,kit:Inventory,sheets:Bool,progress:(Double)->Void)throws {
        var boardOpen=false
        defer {
            if boardOpen {ctx.endPDFPage()}
            ctx.closePDF()
        }
        let count=sequence.clips.count
        for (i,clip) in sequence.clips.enumerated() {
            try Task.checkCancellation()
            autoreleasepool {
                if sheets {sheet(clip,kit)}
                else {
                    if i%6==0 {boardOpen=true;page("Storyboard",String(format:"%d shots    /    %.1f seconds",count,sequence.duration))}
                    card(clip,i%6)
                    if i%6==5 || i==count-1 {ctx.endPDFPage();boardOpen=false}
                }
            }
            progress(Double(i+1)/Double(count))
        }
    }
}
