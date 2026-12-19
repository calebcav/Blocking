import SwiftUI

// The preview and the separate Settings window share a single benchmark.
@MainActor final class RendererSettings:ObservableObject {
    @Published var report:RenderReport?
    @Published var latest:RoomTiming?
    private var comparing=false

    func compare(again:Bool=false) {
        guard !comparing,again || report==nil else {return}
        comparing=true
        report=nil
        Task {
            let result=await Task.detached(priority:.utility) {
                RenderReport.run(url:Bundle.main.url(forResource:"Apartment",withExtension:"json"),gpu:MetalRoom.shared)
            }.value
            report=result
            comparing=false
        }
    }
}

struct RendererPanel:View {
    @Binding var appearance:StudioAppearance
    @Binding var mode:MotionMode
    @ObservedObject var renderer:RendererSettings

    var body:some View {
        VStack(alignment:.leading,spacing:18) {
            HStack {
                Label("Appearance",systemImage:"circle.lefthalf.filled").font(.headline)
                Spacer()
                AppearancePicker(appearance:$appearance).labelsHidden().pickerStyle(.segmented).frame(width:260)
            }
            Divider()
            HStack {
                Label("3D room renderer",systemImage:"speedometer").font(.title2.bold())
                Spacer()
                if let report=renderer.report {
                    let active=report.resolve(mode)
                    Text(active.rawValue+(mode == .automatic && active != .cpu ? " max":""))
                        .font(.callout.weight(.semibold)).foregroundStyle(butter)
                        .accessibilityLabel("Active renderer, "+active.rawValue)
                }
            }
            VStack(alignment:.leading,spacing:9) {
                LabelCap("While moving the view")
                HStack(spacing:5) {
                    ForEach(MotionMode.allCases,id:\.self){choice in
                        Button {mode=choice} label: {
                            Text(choice.rawValue).frame(maxWidth:.infinity)
                        }.buttonStyle(StudioButton(active:mode==choice,bold:true))
                            .accessibilityAddTraits(mode==choice ? .isSelected:[])
                            .disabled(choice == .metal && renderer.report?.metalReady != true)
                    }
                }
                Text(mode == .automatic
                     ? "Automatic adjusts the preview resolution to keep movement smooth."
                     : "This fixes the maximum preview resolution while you move the room.")
                Text("The sharp view, camera monitor and exports always use the CPU.")
            }.font(.callout).foregroundStyle(soft)

            VStack(alignment:.leading,spacing:7) {
                LabelCap("Last room update")
                if let last=renderer.latest {
                    let backend=last.mode == .metal ? "Metal":"CPU"
                    Text(String(format:"%@   ·   %d px in %.1f ms   ·   sharp after %.0f ms",backend,last.edge,last.quickMS,last.settledMS)).monospacedDigit()
                } else {
                    Text("Move the 3D room to measure a frame.").foregroundStyle(soft)
                }
            }.frame(maxWidth:.infinity,alignment:.leading).padding(14)
                .background(shelfColor,in:RoundedRectangle(cornerRadius:12))

            Divider()
            HStack {
                VStack(alignment:.leading,spacing:5) {
                    Text("Example apartment").font(.headline)
                    Text("24 frames  ·  Median / 95th percentile").font(.callout).foregroundStyle(soft)
                }
                Spacer()
                Button("Copy results") {
                    guard let report=renderer.report else {return}
                    let clipboard=NSPasteboard.general
                    clipboard.clearContents()
                    clipboard.setString(report.summary,forType:.string)
                }.help("Copy CPU and Metal timings and image checks for this Mac")
                Button("Run again"){renderer.compare(again:true)}
            }.disabled(renderer.report==nil)
            if let report=renderer.report {
                timings(report)
            } else {
                HStack(spacing:10) {
                    ProgressView().controlSize(.small)
                    Text("Comparing room views…")
                }.frame(maxWidth:.infinity,minHeight:164)
            }
        }.padding(24).frame(width:570,alignment:.leading).background(ink)
    }

    private func timings(_ r:RenderReport)->some View {
        VStack(alignment:.leading,spacing:12) {
            Grid(alignment:.leading,horizontalSpacing:20,verticalSpacing:9){
                GridRow {
                    Text("Long edge").frame(maxWidth:.infinity,alignment:.leading)
                    Text("CPU").frame(maxWidth:.infinity,alignment:.leading)
                    Text("Metal").frame(maxWidth:.infinity,alignment:.leading)
                }.foregroundStyle(soft)
                GridRow {Text("464 px");Text(r.baseline?.summary ?? "—");Text(r.gpuBase?.summary ?? "—")}
                GridRow {Text("928 px");Text(r.cpu?.summary ?? "—");Text(r.gpu?.summary ?? "—")}
            }.monospacedDigit()
            if let ms=r.sharpMS {
                Text(String(format:"Sharp frame   %.0f ms to render, after the 145 ms pause",ms)).foregroundStyle(soft)
            }
            if let name=r.gpuName {Text(name).bold()}
            if r.compared>0 {Text(r.comparison).font(.caption)}
            if let note=r.note {Text(note).font(.callout).foregroundStyle(amber).lineLimit(4).textSelection(.enabled)}
        }.frame(minHeight:164,alignment:.topLeading)
    }
}
