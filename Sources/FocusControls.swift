import SwiftUI

/// The same lens is editable from the tripod, the small monitor and the full monitor.
struct LensControls:View {
    @Binding var s:Setup
    var wide=false

    var includeIris=true

    private var distance:Binding<Double> {
        Binding(get:{s.focusPlane?.distance ?? s.optics.manualFeet},
                set:{s.setFocusDistance($0)})
    }
    // More slider travel at apartment distances. Typing keeps fractional inches.
    private var pull:Binding<Double> {
        Binding(get:{log(distance.wrappedValue)},
                set:{s.setFocusDistance((exp($0)*12).rounded()/12)})
    }
    private var modes:some View {
        HStack(spacing:2) {
            ForEach(FocusMode.allCases,id:\.self) { mode in
                let active=s.optics.mode==mode
                Button{s.changeFocus(mode)} label:{
                    Text(mode.rawValue).font(.system(size:12,weight:.semibold,design:.rounded))
                        .foregroundStyle(active ? midnight:soft)
                        .frame(maxWidth:.infinity,minHeight:25)
                        .background(active ? gold:Color.clear,in:RoundedRectangle(cornerRadius:6))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected:[])
            }
        }.padding(3).background(raised,in:RoundedRectangle(cornerRadius:9))
    }
    private var focus:some View {
        VStack(alignment:.leading,spacing:4) {
            HStack {
                Text("Focus distance").foregroundStyle(soft)
                Spacer()
                if s.focusPlane != nil {
                    LengthField(label:"Focus distance",value:distance,limits:LensSettings.distances)
                } else {
                    Text("—").frame(height:25)
                }
            }
            if s.focusPlane != nil {
                Slider(value:pull,in:log(LensSettings.distances.lowerBound)...log(LensSettings.distances.upperBound))
                    .accessibilityLabel("Focus distance").accessibilityValue(feet(distance.wrappedValue))
                    .help("Drag to pull focus manually or click a point in the camera monitor.")
            }
            HStack(spacing:6) {
                Image(systemName:"scope").foregroundStyle(mint)
                if let plane=s.focusPlane {
                    Text("In focus ≈").foregroundStyle(soft)
                    Text(plane.rangeLabel).monospacedDigit()
                } else {
                    Text("Subject outside focus range").foregroundStyle(amber)
                }
            }.font(.caption)
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:wide ? 7:9) {
            if wide {LabelCap("Focus").frame(height:15)} else {LabelCap("Depth of field")}
            modes
            if s.optics.mode != .sharp {
                if includeIris {
                    ApertureControl(s:$s)
                    Text(s.cameraSettings.manual ? "Simulated f-stops  ·  Manual exposure":"Simulated f-stops  ·  Fixed exposure")
                        .font(.caption).foregroundStyle(soft)
                }
                focus
            } else if wide {
                Text("Everything in focus").fontWeight(.medium)
                Text("Select Subject to follow the eyes.").font(.caption).foregroundStyle(soft)
            }
            if !wide {
                Label("Click the monitor to focus",systemImage:"viewfinder").font(.caption).foregroundStyle(soft)
            }
        }
    }
}

struct ApertureControl:View {
    @Binding var s:Setup
    private var aperture:Binding<Double> {
        Binding(get:{Double(LensSettings.stops.firstIndex(of:s.optics.aperture) ?? 4)},
                set:{s.setAperture(LensSettings.stops[Int($0.rounded())],keepSharp:s.cameraSettings.manual)})
    }
    var body:some View {
        HStack(spacing:8){
            Text("Aperture").foregroundStyle(soft)
            Slider(value:aperture,in:0...Double(LensSettings.stops.count-1),step:1)
                .accessibilityLabel("Aperture").accessibilityValue(LensSettings.label(s.optics.aperture))
            Text(LensSettings.label(s.optics.aperture)).monospacedDigit().frame(width:43,alignment:.trailing)
        }.help("Lower f-numbers blur more of the foreground and background. Manual exposure also changes brightness.")
    }
}
