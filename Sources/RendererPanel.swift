import SwiftUI

struct RendererPanel:View {
    @Binding var mode:MotionMode
    let report:RenderReport?
    let latest:RoomTiming?
    let rerun:()->Void
    @Environment(\.dismiss) var dismiss
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Label("3D room renderer",systemImage:"speedometer").font(.title2.bold())
                Spacer()
                Button("Done"){dismiss()}.keyboardShortcut(.defaultAction)
            }
            Text("During movement").font(.headline)
            HStack(spacing:4){
                ForEach(MotionMode.allCases,id:\.self){choice in
                    Button(choice.rawValue){mode=choice}.buttonStyle(StudioButton(active:mode==choice,bold:true))
                        .disabled(choice == .metal && report?.metalReady != true)
                }
            }
            let active=report?.resolve(mode) ?? .cpu
            Text("Active    "+active.rawValue+(mode == .automatic && active != .cpu ? " maximum":"")).foregroundStyle(butter)
            if mode == .automatic {
                Text("Moving previews adapt to the time each frame takes in this room.").font(.callout).foregroundStyle(soft)
            }
            Text("The sharp still view, camera monitor and exports always use the CPU.").foregroundStyle(soft)
            if let last=latest {
                VStack(alignment:.leading,spacing:5){
                    LabelCap("Last room update")
                    let backend=last.mode == .metal ? "Metal":"CPU"
                    Text(String(format:"%@   ·   %d px in %.1f ms   ·   sharp after %.0f ms",backend,last.edge,last.quickMS,last.settledMS)).monospacedDigit()
                }
            }
            Divider()
            HStack {
                LabelCap("Example apartment")
                Spacer()
                if let report {
                    Button("Copy results"){
                        let clipboard=NSPasteboard.general
                        clipboard.clearContents()
                        clipboard.setString(report.summary,forType:.string)
                    }.help("Copy CPU and Metal timings and image checks for this Mac")
                }
                Button("Run again",action:rerun).disabled(report==nil)
            }
            if let r=report {
                Text("24 orbit frames    ·    Median / 95th percentile").font(.callout).foregroundStyle(soft)
                Grid(alignment:.leading,horizontalSpacing:32,verticalSpacing:8){
                    GridRow {Text("Long edge");Text("CPU");Text("Metal")}
                    GridRow {Text("464 px");Text(r.baseline?.summary ?? "—");Text(r.gpuBase?.summary ?? "—")}
                    GridRow {Text("928 px");Text(r.cpu?.summary ?? "—");Text(r.gpu?.summary ?? "—")}
                }.monospacedDigit()
                if let ms=r.sharpMS {
                    Text(String(format:"Sharp frame   %.0f ms to render, after the 145 ms pause",ms)).foregroundStyle(soft)
                }
                if let name=r.gpuName {Text(name).bold()}
                if r.compared>0 {Text(r.comparison).font(.caption)}
                if let note=r.note {Text(note).font(.callout).foregroundStyle(amber).lineLimit(4).textSelection(.enabled)}
            } else {
                HStack{ProgressView().controlSize(.small);Text("Comparing room views…")}.frame(height:100)
            }
        }.padding(24).frame(width:570,alignment:.leading).background(ink)
    }
}
