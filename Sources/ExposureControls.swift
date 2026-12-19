import SwiftUI

struct ExposureControls:View {
    @Binding var s:Setup
    var wide=false

    private var mode:some View {
        HStack(spacing:2){
            ForEach([false,true],id:\.self){ manual in
                let active=s.cameraSettings.manual==manual
                Button{s.cameraSettings.manual=manual} label:{
                    Text(manual ? "Manual":"Fixed")
                        .font(.system(size:12,weight:.semibold,design:.rounded))
                        .foregroundStyle(active ? midnight:soft)
                        .frame(maxWidth:.infinity,minHeight:25)
                        .background(active ? gold:Color.clear,in:RoundedRectangle(cornerRadius:6))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected:[])
                .accessibilityLabel(manual ? "Manual exposure":"Fixed exposure")
                .help(manual ? "Link brightness to aperture, ISO and shutter speed.":"Hold camera brightness constant while adjusting depth of field.")
            }
        }.padding(3).background(raised,in:RoundedRectangle(cornerRadius:9))
    }

    private func setting(_ name:String,_ values:[Int],_ value:Binding<Int>,_ label:String)->some View {
        let index=Binding<Double>(get:{
            Double(values.firstIndex(of:value.wrappedValue) ?? 0)
        },set:{value.wrappedValue=values[Int($0.rounded())]})
        return HStack(spacing:7) {
            Text(name).foregroundStyle(soft).frame(width:54,alignment:.leading)
            Slider(value:index,in:0...Double(values.count-1),step:1)
                .accessibilityLabel(name).accessibilityValue(label)
            Text(label).monospacedDigit().frame(width:53,alignment:.trailing)
        }.disabled(!s.cameraSettings.manual).opacity(s.cameraSettings.manual ? 1:0.48)
        .help(s.cameraSettings.manual ? "Adjust "+name.lowercased():"Select Manual exposure to adjust "+name.lowercased()+".")
    }
    var body:some View {
        VStack(alignment:.leading,spacing:wide ? 6:9){
            HStack(spacing:8) {
                LabelCap("Exposure")
                Spacer()
                if s.cameraSettings.manual {
                    Text(s.exposureLabel+" stops").font(.caption.monospacedDigit()).foregroundStyle(butter)
                        .help("Exposure change relative to f/4, ISO 800 and 1/50 s")
                }
                Button {
                    s.resetCameraResponse()
                }label:{
                    Image(systemName:"arrow.counterclockwise").frame(width:16,height:16)
                }.buttonStyle(.plain).foregroundStyle(soft)
                    .help("Reset to f/4, ISO 800, 1/50 s and 5600 K. Keep the current focus and exposure modes.")
                    .accessibilityLabel("Reset exposure and white balance")
            }
            mode
            ApertureControl(s:$s)
            setting("ISO",ExposureSettings.sensitivities,$s.cameraSettings.iso,String(s.cameraSettings.iso))
            setting("Shutter",ExposureSettings.shutters,$s.cameraSettings.shutter,"1/"+String(s.cameraSettings.shutter))
            if !wide {
                Text(s.cameraSettings.manual ? "Stops relative to f/4 · ISO 800 · 1/50 s":"Use Manual to link brightness to camera settings.")
                    .font(.caption).foregroundStyle(soft).fixedSize(horizontal:false,vertical:true)
                Divider()
                WhiteBalanceControl(s:$s)
                HStack(spacing:6){
                    ForEach([3200,4300,5600,6500],id:\.self){ value in
                        Button {s.cameraSettings.kelvin=value} label:{
                            Text(String(value)).frame(maxWidth:.infinity).monospacedDigit()
                        }.buttonStyle(.bordered).controlSize(.small)
                        .tint(s.cameraSettings.kelvin==value ? butter:.gray)
                        .accessibilityLabel(String(value)+" kelvin")
                    }
                }
            }
        }
    }
}

struct WhiteBalanceControl:View {
    @Binding var s:Setup
    var wide=false
    var body:some View {
        let kelvin=Binding<Double>(get:{Double(s.cameraSettings.kelvin)},set:{s.cameraSettings.kelvin=Int(($0/100).rounded())*100})
        VStack(spacing:4) {
            HStack{
                if wide {LabelCap("White balance")} else {Text("White balance").foregroundStyle(soft)}
                Spacer()
                Text(String(s.cameraSettings.kelvin)+" K").monospacedDigit()
            }
            HStack(spacing:7){
                Circle().fill(Color(hex:0x84BFFF)).frame(width:7,height:7)
                Slider(value:kelvin,in:Double(ExposureSettings.temperatures.lowerBound)...Double(ExposureSettings.temperatures.upperBound))
                    .accessibilityLabel("White balance").accessibilityValue(String(s.cameraSettings.kelvin)+" kelvin")
                Circle().fill(amber).frame(width:7,height:7)
            }
        }.help("Lower settings cool the camera image. Higher settings warm it. The lights keep their own colors.")
    }
}

private let histogramBackground=Color(light:0xE1E5EF,dark:.black.opacity(0.30))

struct HistogramView:View {
    let levels:CameraHistogram?
    var body:some View {
        VStack(spacing:4) {
            HStack{
                LabelCap("Histogram")
                Spacer()
                Text("Clipped "+(levels?.clipLabel ?? "—")).font(.caption.monospacedDigit())
                    .foregroundStyle((levels?.clipped ?? 0)>0 ? amber:soft)
            }
            Canvas { ctx,size in
                guard let levels,let peak=levels.bins.max(),peak>0 else {return}
                let width=size.width/Double(levels.bins.count)
                var bars=Path()
                for (i,count) in levels.bins.enumerated() {
                    let h=sqrt(Double(count)/Double(peak))*size.height
                    bars.addRect(CGRect(x:Double(i)*width,y:size.height-h,width:width,height:h))
                }
                ctx.fill(bars,with:.linearGradient(Gradient(colors:[soft,mint,butter]),startPoint:.zero,endPoint:CGPoint(x:size.width,y:0)))
                for i in 1...3 {
                    let x=size.width*Double(i)/4
                    ctx.fill(Path(CGRect(x:x,y:0,width:1,height:size.height)),with:.color(studioText.opacity(0.18)))
                }
            }.frame(height:54).padding(.horizontal,4).padding(.top,4)
                .background(histogramBackground,in:RoundedRectangle(cornerRadius:5)).clipped()
        }.help("Displayed brightness from shadows to highlights. Clip counts pixels with any color channel at 255.")
    }
}
