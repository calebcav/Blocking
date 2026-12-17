import Foundation

enum TakeRating:String,Codable,CaseIterable,Sendable {
    case unmarked="Unmarked",circle="Circled",reject="Rejected"
}

struct LoggedTake:Identifiable,Codable,Equatable,Sendable {
    var id=UUID()
    let number:Int
    let loggedAt:Date
    // A small text snapshot survives later edits to the shot or its camera move.
    let plannedSetup:String
    var clip=""
    var notes=""
    var rating=TakeRating.unmarked
    var still:ShotReference?
}

struct TakeLog:Codable,Equatable,Sendable {
    var nextNumber=1
    var entries:[LoggedTake]=[]
    var valid:Bool {
        guard nextNumber>0,nextNumber<Int.max,
              Set(entries.map(\.id)).count==entries.count else {return false}
        var last=0
        for entry in entries {
            guard entry.number>last,entry.number<nextNumber,
                  abs(entry.loggedAt.timeIntervalSince1970)<1e11 else {return false}
            if let still=entry.still,!(0...1).contains(still.opacity) || still.image==nil {return false}
            last=entry.number
        }
        return true
    }
}

extension Shot {
    var takes:[LoggedTake] {takeLog?.entries ?? []}
    mutating func logTake(now:Date=Date())->UUID {
        var log=takeLog ?? TakeLog()
        let entry=LoggedTake(number:log.nextNumber,loggedAt:now,plannedSetup:sample(0).setupSummary)
        log.entries.append(entry)
        log.nextNumber+=1
        takeLog=log
        return entry.id
    }

    func duplicateForPlan()->Shot {
        var copy=self
        copy.id=UUID()
        copy.name+=" copy"
        copy.filmed=nil
        copy.takeLog=nil
        return copy
    }
}

extension ShotSequence {
    func nextUnfilmed(after id:UUID)->Clip? {
        guard let index=clips.firstIndex(where:{$0.id==id}) else {return nil}
        return clips.dropFirst(index+1).first{$0.shot.filmed != true}
            ?? clips.prefix(index).first{$0.shot.filmed != true}
    }

    func takeCSV()->String {
        let date=ISO8601DateFormatter()
        func quoted(_ field:String)->String {
            // Quoting alone does not prevent a spreadsheet from evaluating a formula.
            let first=field.drop(while:{$0.isWhitespace}).first
            let prefix=first.map{"=+-@".contains($0)} == true ? "'":""
            return "\""+prefix+field.replacingOccurrences(of:"\"",with:"\"\"")+"\""
        }
        var rows=[["Scene","Shot #","Shot","Take","Logged (UTC)","Clip","Rating","Notes","Continuity still","Planned start at logging"]]
        for clip in clips {
            for take in clip.shot.takes {
                rows.append([clip.scene,String(clip.number),clip.shot.displayTitle,String(take.number),
                             date.string(from:take.loggedAt),take.clip,take.rating.rawValue,take.notes,
                             take.still == nil ? "No":"Yes",take.plannedSetup])
            }
        }
        return rows.map{$0.map(quoted).joined(separator:",")}.joined(separator:"\r\n")+"\r\n"
    }
}

struct SetCue:Identifiable,Equatable {
    let id:String,title:String,value:String
}

struct SetChange:Identifiable,Equatable {
    let id:String,title:String
    let before:String?,after:String?

    // A changeover goes from the previous move's final mark to this one's first.
    static func between(_ previous:Shot,_ next:Shot)->[SetChange] {
        let old=previous.sample(1).setCues,new=next.sample(0).setCues
        let prior=Dictionary(uniqueKeysWithValues:old.map{($0.id,$0)})
        let current=Set(new.map(\.id))
        var changes=new.compactMap{cue -> SetChange? in
            let from=prior[cue.id]
            guard from?.value != cue.value || from?.title != cue.title else {return nil}
            let before=from.map{$0.title==cue.title ? $0.value:$0.title+"  ·  "+$0.value}
            return SetChange(id:cue.id,title:cue.title,before:before,after:cue.value)
        }
        for cue in old where !current.contains(cue.id) {
            changes.append(SetChange(id:cue.id,title:cue.title,before:cue.value,after:nil))
        }
        return changes
    }
}

extension Setup {
    var setupSummary:String {setCues.map{$0.title+" · "+$0.value}.joined(separator:" | ")}
    var setCues:[SetCue] {
        func degrees(_ angle:Double)->String {"\(Int((angle/rad).rounded()))°"}
        func mark(_ item:Item)->String {"X \(feet(item.p.x))   Y \(feet(item.p.z))"}
        func rig(_ item:Item)->String {
            "\(mark(item))   H \(feet(item.h))  ·  Yaw \(degrees(heading(item)))  ·  Tilt \(degrees(tiltAngle(item)))"
        }
        let exposure=cameraSettings
        let focus=focusPlane.map{"Focus "+feet($0.distance)} ?? "All sharp"
        let settings=exposure.manual ? "1/\(exposure.shutter) s  ·  ISO \(exposure.iso)  ·  \(exposure.kelvin) K":"Fixed  ·  \(exposure.kelvin) K"
        let lens="\(Int(focal.rounded())) mm  ·  \(LensSettings.label(optics.aperture))  ·  \(framing.lensLabel)  ·  \(Int(sensor.rounded()))% sensor  ·  \(focus)"
        func person(_ scene:Setup)->String {
            let gesture=scene.actor.look?.gesture ?? .rest
            let action=scene.pose.horizontal || gesture == .rest ? "":"  ·  "+gesture.rawValue
            return "\(scene.pose.rawValue)\(action)  ·  \(mark(scene.actor))  ·  Eyes \(feet(scene.eyes)) high  ·  Facing \(degrees(scene.actorAngle))"
        }
        // Track the active lens separately from physical marks. Cutting from
        // A to B must not tell the operator to remove B's tripod.
        let rigs=cameras
        func tripod(_ camera:Item)->SetCue {
            let letter=camera.cameraLetter
            let mm=camera.inactive?.focal ?? focal
            let lens=rigs.count>1 ? "\(Int(mm.rounded())) mm  ·  ":""
            return SetCue(id:"tripod-"+letter,title:"Tripod "+letter,value:lens+rig(camera))
        }
        let tracked=actorIDs.count>1 ? "Tracked  ·  ":""
        var cues=[SetCue(id:"camera",title:"Camera \(cam.cameraLetter)",value:lens),
                  tripod(cam),SetCue(id:"exposure",title:"Exposure",value:settings),
                  SetCue(id:actor.id.uuidString,title:actor.title,value:tracked+person(self))]
        for item in items where item.kind == .extra {
            cues.append(SetCue(id:item.id.uuidString,title:item.title,value:person(tracking(item.id))))
        }
        for camera in rigs where camera.id != cam.id {cues.append(tripod(camera))}
        let sun=environment.sun
        if sun.enabled {
            let date=DateFormatter()
            date.timeZone=sun.timeZone
            date.dateFormat="MMM d, yyyy  h:mm a z"
            cues.append(SetCue(id:"sun",title:"Sun",value:"\(date.string(from:sun.instant))  ·  \(Int(sun.amount))%"))
        }
        for item in items {
            let value:String
            if item.kind == .key {
                let light=item.fixture
                let tone=light.rgb.map{String(format:"#%06X",$0.hex)} ?? "\(Int(light.kelvin)) K"
                value="\(Int(light.power))%  ·  \(tone)  ·  \(Int(light.diameter))″  ·  \(rig(item))"
            } else if item.kind == .window {
                let opening=item.treatment == .sheer ? "transmission":"open"
                let amount=item.treatment == .open ? "":" \(Int(item.openingPercent))% \(opening)"
                value="\(Int(item.daylightLevel))% daylight  ·  \(item.treatment.rawValue)\(amount)  ·  \(mark(item))"
            } else if let practical=item.practical {
                value="\(Int((100*practical.level).rounded()))%  ·  \(practical.tone.rawValue)  ·  \(mark(item))"
            } else if item.kind.lightControl {
                value="\(mark(item))  ·  \(Int(item.yaw))°  ·  \(Int(item.modifierAmount))%"
            } else {continue}
            cues.append(SetCue(id:item.id.uuidString,title:name(item),value:value))
        }
        let air="Fill \(Int(ambient))%  ·  Bounce \(Int(environment.bounce))%  ·  Haze \(Int(environment.fog))%"
        cues.append(SetCue(id:"environment",title:"Room",value:air))
        return cues
    }
}

extension Shot {
    // Shoot Plan can retime the whole shot without changing its saved tracks.
    var timedCues:[SetCue] {
        var rows=[(Double,SetCue)]()
        func add(_ time:Double,_ name:String,_ value:String) {
            let clock=String(format:"%.2f s",time*seconds)
            rows.append((time,SetCue(id:String(rows.count),title:clock,value:name+"  ·  "+value)))
        }
        func mark(_ p:P)->String {"X "+feet(p.x)+"   Y "+feet(p.z)}
        let move=setup.cameraMove
        if move.keys.count>1 {
            for key in move.keys {
                let info=mark(key.p)+"   H "+feet(key.height)+"  ·  \(Int(key.focal.rounded())) mm"
                add(key.time,"Cam "+setup.cam.cameraLetter,info)
            }
        }
        if move.focusMarks.count>1 && setup.optics.mode != .sharp {
            for key in move.focusMarks {add(key.time,"Focus",key.distance.map(feet) ?? "Follow eyes")}
        }
        for actor in setup.items where actor.marks.count>1 {
            for key in actor.marks {add(key.time,actor.title,mark(key.p))}
        }
        return rows.sorted{$0.0<$1.0}.map{$0.1}
    }
}
