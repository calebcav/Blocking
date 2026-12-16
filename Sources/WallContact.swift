import Foundation

// Sweep a rotated footprint against a finite wall. On each separating axis the
// moving center must stay outside the sum of the two projected half widths.
private struct WallContact {
    private struct Band {
        let axis:P,half:Double
    }
    private let center:P
    private let bands:[Band]

    init(_ body:Item,_ wall:Item,offset:P=P(0,0)) {
        center=wall.p-offset
        bands=[body.yaw,wall.yaw].flatMap {angle in
            [P(1,0),P(0,1)].map {unit in
                let axis=unit.rotate(angle*rad)
                return Band(axis:axis,half:body.span(on:axis)+wall.span(on:axis))
            }
        }
    }

    // Shelf placement and recovery after the room outline was changed.
    func separation(at p:P)->P? {
        var best=Double.infinity,shift=P(0,0)
        for band in bands {
            let d=(p-center).dot(band.axis),depth=band.half-abs(d)
            if depth<1e-7 {return nil}
            if depth<best {
                best=depth
                shift=band.axis*(d<0 ? -depth:depth)
            }
        }
        return shift
    }

    func hit(from p:P,delta:P)->(time:Double,normal:P)? {
        var entry = -Double.infinity,exit=1.0,normal=P(0,0)
        for band in bands {
            let x=(p-center).dot(band.axis),v=delta.dot(band.axis)
            if abs(v)<1e-9 {
                if abs(x)>=band.half-1e-7 {return nil}
                continue
            }
            let near=(-band.half-x)/v,far=(band.half-x)/v
            if min(near,far)>entry {
                entry=min(near,far)
                normal=band.axis*(v>0 ? -1:1)
            }
            exit=min(exit,max(near,far))
            if entry>=exit-1e-9 {return nil}
        }
        return entry >= -1e-7 ? (max(0,entry),normal):nil
    }
}

extension Setup {
    // Match the baseboards on the inside and the wall material on the outside.
    // Door openings are cut with the same panel routine as the renderer.
    private func wallSolids(for body:Item)->[Item] {
        let top=elevation(body)+body.h
        var result=[Item]()
        func add(_ edge:Edge,_ height:Double,_ thickness:Double,shell:Bool) {
            for (var slab,low) in panels(edge,height:height,thickness:thickness) where low<top {
                if shell {
                    slab.p=slab.p-edge.normal*((thickness-0.07)/2)
                    slab.d+=0.07
                }
                result.append(slab)
            }
        }
        for edge in shell {add(edge,ceiling,0.16,shell:true)}
        for item in items where item.id != body.id {
            if item.kind == .wall {add(item.segment,item.h,item.d,shell:false)}
            if item.kind == .door && item.doorStyle != .passage {result.append(item.leaf)}
        }
        return result
    }

    private func wallFootprint(_ item:Item)->Item {
        var body=item
        if item.kind.person {
            var rig=self
            if let index=items.firstIndex(where:{$0.id==item.id}) {rig.items[index]=item}
            else {rig.items.append(item)}
            rig.focus(item.id)
            body=rig.subjectFootprint
        } else if item.kind == .key {
            let radius=max(item.w/2,item.fixture.radius,0.362*item.fixture.radius+0.83)
            body.w=2*radius;body.d=body.w;body.yaw=0
        } else if item.kind == .camera {body.yaw=0}
        return body
    }
    private func coversFloor(_ body:Item)->Bool {
        let r=body.extent
        guard body.p.x>=r.x-1e-6,body.p.z>=r.z-1e-6,
              body.p.x<=width-r.x+1e-6,body.p.z<=depth-r.z+1e-6 else {return false}
        guard customPlan else {return true}
        guard withinPlan(body.p) else {return false}
        for x in [-0.5,0.5] {for z in [-0.5,0.5] {
            if !withinPlan(body.p+P(body.w*x,body.d*z).rotate(body.yaw*rad)) {return false}
        }}
        return true
    }
    func insideRoom(_ item:Item)->Bool {
        let body=wallFootprint(item)
        return coversFloor(body) && !wallSolids(for:body).contains{WallContact(body,$0).separation(at:body.p) != nil}
    }

    // Settle carries the entire support stack and seated people on release.
    // Sweep those same shapes together so an overhang stops the base as well.
    private func carried(by item:Item)->[Item] {
        guard item.kind.platform || item.kind.seat || item.kind == .bed else {return []}
        var ids:Set<UUID>=[item.id],parts=[Item]()
        if item.kind.platform {
            var children=items.filter{$0.parent != nil && $0.id != item.id}
            while !children.isEmpty {
                let next=children.filter{ids.contains($0.parent!)}
                guard !next.isEmpty else {break}
                parts+=next
                ids.formUnion(next.map(\.id))
                children.removeAll{ids.contains($0.id)}
            }
        }
        if item.kind.seat || item.kind == .bed {
            for person in items where person.kind.person {
                let rig=tracking(person.id)
                if rig.pose == .sitting && rig.support?.id==item.id {parts.append(person)}
            }
        }
        return parts
    }

    // Returning nil leaves an existing model at its previous position, or
    // rejects a drop when the model cannot fit in the available floor space.
    func clearOfWalls(_ item:Item,from previous:P?=nil)->Item? {
        guard !item.hangs else {return item}
        let parts=previous == nil ? []:carried(by:item)
        let turning=item.kind.person || parts.contains{$0.kind.person}
        func bodies(at target:Item)->[Item] {
            guard let previous,!parts.isEmpty else {return [wallFootprint(target)]}
            var moved=self
            if let index=moved.items.firstIndex(where:{$0.id==item.id}) {moved.items[index]=target}
            return [target]+parts.map{part in
                var next=part
                next.p=part.p+(target.p-previous)
                return moved.wallFootprint(next)
            }
        }
        var copy=item
        // A person facing the camera can turn as the wall slides them sideways.
        for _ in 0..<(turning ? 6:1) {
            let shapes=bodies(at:copy)
            var walls=[WallContact]()
            var low=P(0,0),high=P(width,depth)
            for body in shapes {
                let extent=body.extent,offset=body.p-copy.p
                low=P(max(low.x,extent.x-offset.x),max(low.z,extent.z-offset.z))
                high=P(min(high.x,width-extent.x-offset.x),min(high.z,depth-extent.z-offset.z))
                for wall in wallSolids(for:body) {walls.append(WallContact(body,wall,offset:offset))}
            }
            guard low.x<=high.x,low.z<=high.z else {return nil}
            func resolve(_ p:P)->P {
                var point=P(bound(p.x,low.x,high.x),bound(p.z,low.z,high.z))
                for _ in 0..<10 {
                    var changed=false
                    for wall in walls {
                        if let shift=wall.separation(at:point) {
                            point=point+shift
                            changed=true
                        }
                    }
                    if !changed {break}
                }
                return point
            }
            let goal=P(bound(copy.p.x,low.x,high.x),bound(copy.p.z,low.z,high.z))
            var target: P
            if let previous,withinPlan(previous) {
                // Resolve any initial penetration from older sets before
                // tracing the requested movement, even for a fast drag.
                var current=resolve(previous),remaining=goal-current
                for _ in 0..<5 {
                    guard remaining.length>1e-8 else {break}
                    var first=1.0,n=P(0,0)
                    for wall in walls {
                        if let hit=wall.hit(from:current,delta:remaining),hit.time<first {
                            first=hit.time;n=hit.normal
                        }
                    }
                    current=current+remaining*first
                    if first==1 {break}
                    remaining=remaining*(1-first)
                    remaining=remaining-n*remaining.dot(n)
                }
                target=current
            } else {target=resolve(goal)}
            guard !walls.contains(where:{$0.separation(at:target) != nil}) else {return nil}
            for var body in shapes {
                body.p=body.p+(target-copy.p)
                guard coversFloor(body) else {return nil}
            }
            copy.p=target
            if !turning || bodies(at:copy).allSatisfy({body in
                coversFloor(body) && !wallSolids(for:body).contains{WallContact(body,$0).separation(at:body.p) != nil}
            }) {return copy}
        }
        return nil
    }
}
