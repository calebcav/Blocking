import SwiftUI

private struct LightSlider:View {
    let label:String
    @Binding var value:Double
    var limit=100.0
    var suffix="%"
    var body:some View {
        VStack(spacing:3){
            HStack {
                Text(label).foregroundStyle(soft)
                Spacer()
                Text(String(Int(value.rounded()))+suffix).monospacedDigit()
            }
            Slider(value:$value,in:0...limit,step:1).controlSize(.small).accessibilityLabel(label)
        }
    }
}

struct LightLab:View {
    @Binding var s:Setup
    @Binding var lit:Bool
    let select:(UUID)->Void
    @LocalState var tab=0
    var body:some View {
        VStack(alignment:.leading,spacing:14){
            HStack {
                Label("Light Lab",systemImage:"lightbulb.2.fill").font(.system(size:18,weight:.bold,design:.rounded))
                Spacer()
                Button{lit.toggle()}label:{Label("Light 3D room",systemImage:lit ? "checkmark.circle.fill":"circle")}
                    .buttonStyle(StudioButton(active:lit,bold:true))
                    .accessibilityAddTraits(lit ? .isSelected:[])
            }
            HStack(spacing:2){
                ForEach(0..<3){i in
                    Button{tab=i}label:{
                        Label(["Room","Sun","Meter"][i],systemImage:["cube","sun.max","gauge.medium"][i])
                            .font(.system(size:12,weight:.semibold,design:.rounded))
                            .foregroundStyle(i==tab ? midnight:soft)
                            .frame(maxWidth:.infinity,minHeight:27)
                            .background(i==tab ? gold:Color.clear,in:RoundedRectangle(cornerRadius:7))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(i==tab ? .isSelected:[])
                }
            }.padding(3).background(raised,in:RoundedRectangle(cornerRadius:10))
            switch tab {
            case 1:SunPanel(s:$s,select:select)
            case 2:MeterPanel(s:s,select:select)
            default:room
            }
        }.lineLimit(nil).padding(17).frame(width:354).background(panel)
    }
    var room:some View {
        VStack(alignment:.leading,spacing:13){
            LightSlider(label:"Ambient fill",value:$s.ambient)
            LightSlider(label:"Wall bounce",value:$s.environment.bounce)
            Palette(title:"Wall paint",finish:$s.paint)
            LightSlider(label:"Haze",value:$s.environment.fog)
            Divider()
            HStack {
                LabelCap("Fixtures")
                Spacer()
                Button{add(false)}label:{Label("Key",systemImage:"plus")}.buttonStyle(StudioButton(bold:true))
                Button{add(true)}label:{Label("RGB",systemImage:"plus")}.buttonStyle(StudioButton(bold:true))
            }.disabled(s.items.count>=180)
            if !s.keys.isEmpty {
                if s.keys.count<=3 {fixtures}
                else {ScrollView {fixtures}.frame(height:113)}
            }
            Text("Select a fixture to aim or calibrate it. Drag a reflector, diffusion panel or black flag from Lighting to shape the light.").font(.caption).foregroundStyle(soft).fixedSize(horizontal:false,vertical:true)
        }
    }
    var fixtures:some View {
        VStack(spacing:5){
            ForEach(s.keys){ key in
                Button{select(key.id)}label:{
                    HStack{
                        Circle().fill(key.fixture.rgb.map{Color(hex:$0.hex)} ?? butter).frame(width:10,height:10)
                        Text(s.name(key)).bold()
                        Text(key.fixture.outputName).foregroundStyle(soft).font(.caption)
                        Spacer()
                        Text("\(Int(key.fixture.power))%").monospacedDigit()
                        Image(systemName:"chevron.right").foregroundStyle(soft)
                    }.padding(8).background(raised,in:RoundedRectangle(cornerRadius:9))
                }.buttonStyle(.plain)
            }
        }
    }
    func add(_ rgb:Bool){
        var scene=s
        guard let id=scene.addKey() else {return}
        if rgb,let i=scene.items.firstIndex(where:{$0.id==id}) {scene.items[i].fixture.rgb=RGBLight()}
        s=scene
        select(id)
    }
}

private struct SunPanel:View {
    @Binding var s:Setup
    let select:(UUID)->Void
    var sun:Binding<SunSettings> {$s.environment.sun}
    // Editing either clock control opts into the sun simulation, including
    // in older shots that started with manual window light.
    var clock:Binding<SunSettings> {
        Binding(get:{sun.wrappedValue},set:{value in
            guard value.instant != sun.wrappedValue.instant else {return}
            var updated=value
            updated.enabled=true
            sun.wrappedValue=updated
        })
    }
    static let cities:[(String,Double,Double,String)]=[
        ("Chicago",41.88,-87.63,"America/Chicago"),("New York",40.71,-74.01,"America/New_York"),
        ("Los Angeles",34.05,-118.24,"America/Los_Angeles"),("Atlanta",33.75,-84.39,"America/New_York"),
        ("London",51.51,-0.13,"Europe/London"),("Sydney",-33.87,151.21,"Australia/Sydney")]
    func coordinate(_ name:String,_ value:Binding<Double>,_ limit:Double)->some View {
        HStack(spacing:4){
            Text(name).font(.caption).foregroundStyle(soft)
            TextField(name,value:Binding(get:{value.wrappedValue},set:{v in
                if v.isFinite {value.wrappedValue=bound(v,-limit,limit)}
            }),format:.number.precision(.fractionLength(0...5)))
                .multilineTextAlignment(.trailing).textFieldStyle(.roundedBorder)
        }
    }
    var location:some View {
        VStack(alignment:.leading,spacing:8){
            HStack {
                LabelCap("Location")
                Spacer()
                Menu("City presets"){
                    ForEach(Self.cities.indices,id:\.self){i in
                        let city=Self.cities[i]
                        Button(city.0){sun.wrappedValue.locate(city.1,city.2,city.3)}
                    }
                }.fixedSize()
            }
            HStack{
                coordinate("Latitude",sun.latitude,90)
                coordinate("Longitude",sun.longitude,180)
            }.help("Use negative values for south and west. Coordinates stay in the project.")
            Picker("Time zone",selection:Binding(get:{sun.wrappedValue.zone},set:{tz in
                let current=sun.wrappedValue
                sun.wrappedValue.locate(current.latitude,current.longitude,tz)
            })){
                ForEach(TimeZone.knownTimeZoneIdentifiers,id:\.self){zone in
                    Text(zone.replacingOccurrences(of:"_",with:" ")).tag(zone)
                }
            }
        }
    }
    var body:some View {
        let setting=s.environment.sun
        let pos=setting.position
        let panes=s.items.filter{$0.kind == .window}
        VStack(alignment:.leading,spacing:10){
            HStack {
                Toggle("Sunlight",isOn:sun.enabled).toggleStyle(.switch).controlSize(.small)
                Spacer()
                Text(pos.altitude>0 ? String(format:"%.0f° high   ·   %.0f° azimuth",pos.altitude,pos.azimuth):"Below horizon")
                    .font(.callout.monospacedDigit()).foregroundStyle(pos.altitude>0 ? butter:soft)
            }
            location
            DatePicker("Local time",selection:clock.instant,displayedComponents:[.date,.hourAndMinute])
                .environment(\.timeZone,setting.timeZone)
            VStack(spacing:0) {
                SunChart(setting:setting)
                Slider(value:clock.minute,in:0...1439,step:1).controlSize(.small).accessibilityLabel("Time of day")
                HStack{Text("Midnight");Spacer();Text("Noon");Spacer();Text("Midnight")}
                    .foregroundStyle(soft).font(.caption2)
            }
            LightSlider(label:"Top of plan clockwise from north",value:sun.planBearing,limit:360,suffix:"°")
            LightSlider(label:"Sun strength",value:sun.amount)
            Divider()
            if panes.isEmpty {
                Text("Add a window from Lighting to let sunlight in.").foregroundStyle(soft)
            } else {
                Menu("Window coverings  ·  \(panes.filter{s.sunFacing($0) && $0.daylightLevel>0}.count) of \(panes.count) face the sun"){
                    ForEach(Array(panes.enumerated()),id:\.element.id){i,w in
                        Button("Window \(i+1)   ·   \(Int(s.windowAzimuth(w).rounded()))°   ·   "+w.treatment.rawValue){select(w.id)}
                    }
                }
                Text(setting.enabled
                     ? (pos.altitude>0 ? "Window light fades at sunset and returns at sunrise.":"Night · Window light is off. Indoor lights and ambient fill stay on.")
                     : "Window light is manual. Change the date or time to follow the sun.")
                    .foregroundStyle(soft).font(.caption).fixedSize(horizontal:false,vertical:true)
            }
        }
    }
}

// Draw the sun's height at half-hour intervals on the same local-time axis
// as the scrubber. The dot uses the exact selected minute.
private struct SunChart:View {
    let setting:SunSettings
    var body:some View {
        Canvas { context,size in
            let horizon=size.height-5
            func point(_ minute:Double,_ angle:Double)->CGPoint {
                CGPoint(x:6+(size.width-12)*minute/1439,y:horizon-max(0,angle)/90*(horizon-4))
            }
            var line=Path(),sample=setting
            line.move(to:point(0,0))
            for i in 0...48 {
                let t=min(Double(i)*30,1439)
                sample.minute=t
                line.addLine(to:point(t,sample.position.altitude))
            }
            let dot=point(setting.minute,setting.position.altitude)
            context.stroke(line,with:.color(butter.opacity(0.8)),lineWidth:1.4)
            line.addLine(to:point(1439,0));line.closeSubpath()
            context.fill(line,with:.color(butter.opacity(0.14)))
            context.fill(Path(ellipseIn:CGRect(x:dot.x-4,y:dot.y-4,width:8,height:8)),with:.color(setting.position.altitude>0 ? butter:soft))
        }.frame(height:32).accessibilityHidden(true)
    }
}

private struct MeterPanel:View {
    let s:Setup
    let select:(UUID)->Void
    @LocalState private var meter:LightMeter?
    var body:some View {
        VStack(alignment:.leading,spacing:12){
            LabelCap("Direct light at the subject’s eyes")
            if let meter {
                if let offset=meter.offset(s.cameraSettings,aperture:s.optics.aperture) {
                    HStack(alignment:.firstTextBaseline){
                        Text(String(format:"%.0f lx",meter.total)).font(.system(size:25,weight:.bold,design:.rounded))
                        Spacer()
                        Text(String(format:"≈ f/%.1f",meter.suggestedStop(s.cameraSettings))).font(.title2.bold()).foregroundStyle(butter)
                    }
                    if !s.cameraSettings.manual {Text("Fixed preview · estimates use the saved ISO and shutter").font(.caption).foregroundStyle(soft)}
                    Text(String(format:"ISO %d   ·   1/%d s   ·   f/%.1f   ·   %+.1f stops",s.cameraSettings.iso,s.cameraSettings.shutter,s.optics.aperture,offset)).monospacedDigit().foregroundStyle(soft)
                } else {
                    Text("No direct reading").font(.headline)
                    Text("Enable a key, check its aim or calibrate an RGB fixture.").foregroundStyle(soft)
                }
                if !meter.fixtures.isEmpty {
                    ScrollView {
                        LazyVStack(spacing:5){
                            ForEach(meter.fixtures) { sample in
                                Button{select(sample.id)}label:{
                                    VStack(alignment:.leading,spacing:4){
                                        HStack {
                                            Text(sample.name).bold()
                                            Text(feet(sample.distance)).foregroundStyle(soft)
                                            Spacer()
                                            Text(sample.lux.map{String(format:"%.0f lx",$0)} ?? "Unmetered").monospacedDigit()
                                        }
                                        HStack {
                                            Text(sample.source)
                                            Spacer()
                                            if let lux=sample.lux,lux>0 {
                                                let ratio=meter.strongest/lux
                                                Text(String(format:"%.1f : 1   ·   %.1f stops",ratio,log2(ratio)))
                                            } else if sample.lux != nil {Text("Blocked or facing away")}
                                        }.foregroundStyle(soft).font(.caption)
                                    }.padding(9).background(raised,in:RoundedRectangle(cornerRadius:9))
                                }.buttonStyle(.plain)
                            }
                        }
                    }.frame(height:min(220,CGFloat(meter.fixtures.count)*61))
                }
                Text("Ratios compare the strongest fixture to each source. Readings face each light, then sum for a rough exposure. Sky, sun, bounce, practicals and unmetered RGB are excluded.").foregroundStyle(soft).font(.caption).fixedSize(horizontal:false,vertical:true)
                Text("Relative keys use an FS-300B estimate with one stop of loss. Select a light to enter your own readings.").foregroundStyle(soft).font(.caption).fixedSize(horizontal:false,vertical:true)
            } else {ProgressView().controlSize(.small)}
        }.task(id:s){
            let scene=s
            let value=await Task.detached(priority:.userInitiated){scene.meter()}.value
            if !Task.isCancelled {meter=value}
        }
    }
}

struct FixturePanel:View {
    @Binding var fixture:KeyLight
    @LocalState private var measuring=false
    var body:some View {
        Picker("Source",selection:Binding(get:{fixture.rgb != nil},set:{useRGB in
            guard useRGB != (fixture.rgb != nil) else {return}
            var f=fixture
            f.rgb=useRGB ? RGBLight():nil
            f.loss=nil
            f.reading=nil
            fixture=f
        })){
            Text("FS-300B").tag(false)
            Text("RGB").tag(true)
        }.pickerStyle(.segmented).labelsHidden().disabled(fixture.reading != nil)
        if let rgb=fixture.rgb {
            HStack{
                ForEach([0,30,60,120,175,208,240,285,325],id:\.self){h in
                    Button{fixture.rgb=RGBLight(hue:Double(h),saturation:90)}label:{
                        Circle().fill(Color(hue:Double(h)/360,saturation:0.9,brightness:1)).frame(width:17,height:17)
                    }.buttonStyle(.plain).accessibilityLabel("Hue \(h) degrees")
                }
                Spacer()
                RoundedRectangle(cornerRadius:5).fill(Color(hex:rgb.hex)).frame(width:29,height:23)
            }
            LightSlider(label:"Hue",value:$fixture.rgbColor.hue,limit:360,suffix:"°")
            LightSlider(label:"Saturation",value:$fixture.rgbColor.saturation)
        } else {
            HStack {
                Text("Color temperature").foregroundStyle(soft)
                Spacer()
                Text("\(Int(fixture.kelvin)) K").monospacedDigit()
            }
            Slider(value:$fixture.kelvin,in:2700...6500,step:100).controlSize(.small).accessibilityLabel("Color temperature")
        }
        HStack {
            Menu("Output · "+fixture.outputName) {
                Button("Relative"){
                    var f=fixture;f.loss=nil;f.reading=nil;fixture=f
                }
                if fixture.rgb==nil {
                    Button("FS-300B reference"){
                        var f=fixture;f.reading=nil;f.loss=1;fixture=f
                    }
                }
                Button("Enter lux readings…"){measuring=true}
            }
            Button{measuring=true}label:{Image(systemName:"ruler")}.help("Calibrate from two lux readings")
        }.sheet(isPresented:$measuring){ReadingSheet(fixture:$fixture)}
        if let loss=fixture.loss {
            HStack {
                Text("Modifier loss").foregroundStyle(soft)
                Spacer()
                Text(String(format:"%.1f stops",loss)).monospacedDigit()
            }
            Slider(value:Binding(get:{fixture.loss ?? 1},set:{fixture.loss=$0}),in:0...5,step:0.1)
                .controlSize(.small).accessibilityLabel("Modifier loss in stops")
            Text("Published bare fixture output. Start at zero for no modifier. One stop is a softbox estimate.").foregroundStyle(soft).font(.caption)
        } else if let reading=fixture.reading {
            Text(String(format:"Measured at %.0f%%. Falloff exponent %.2f. Choose Relative to change fixture type.",reading.dimmer,reading.exponent))
                .foregroundStyle(soft).font(.caption)
            if reading.temperature != fixture.kelvin || reading.diameter != fixture.diameter || reading.color != fixture.rgb {
                Text("Color or softbox changed since calibration. Recheck the readings.").font(.caption).foregroundStyle(butter)
            }
        }
    }
}

private struct ReadingSheet:View {
    @Environment(\.dismiss) private var dismiss
    @Binding var fixture:KeyLight
    @LocalState private var near:String
    @LocalState private var far:String
    @LocalState private var nearLux:String
    @LocalState private var farLux:String
    @LocalState private var power:String
    init(fixture:Binding<KeyLight>){
        _fixture=fixture
        let f=fixture.wrappedValue,r=f.reading
        _near=LocalState(initialValue:LengthInput.display(r?.nearFeet ?? 3))
        _far=LocalState(initialValue:LengthInput.display(r?.farFeet ?? 6))
        _nearLux=LocalState(initialValue:r.map{String($0.nearLux)} ?? "")
        _farLux=LocalState(initialValue:r.map{String($0.farLux)} ?? "")
        _power=LocalState(initialValue:String(r?.dimmer ?? max(1,f.power)))
    }
    var reading:LightReading? {
        func number(_ str:String)->Double? {
            let text=str.trimmingCharacters(in:.whitespacesAndNewlines)
            if let value=Double(text) {return value}
            return try? Double(text,format:.number,lenient:false)
        }
        guard let a=LengthInput.parse(near),let b=LengthInput.parse(far),
              let first=number(nearLux),let second=number(farLux),let dim=number(power) else {return nil}
        let r=LightReading(nearFeet:a,farFeet:b,nearLux:first,farLux:second,dimmer:dim,temperature:fixture.kelvin,diameter:fixture.diameter,color:fixture.rgb)
        return r.valid ? r:nil
    }
    var body:some View {
        VStack(alignment:.leading,spacing:15){
            Label("Calibrate fixture",systemImage:"ruler").font(.title2.bold())
            Text("Measure on the beam axis from the light face. Use the same modifier, color and dimmer for both readings. Subtract ambient lux first.").foregroundStyle(soft).fixedSize(horizontal:false,vertical:true)
            HStack{
                Text("Dimmer at measurement")
                Spacer()
                TextField("1–100",text:$power).frame(width:76)
                Text("%")
            }
            Grid(alignment:.leading,horizontalSpacing:14,verticalSpacing:8){
                GridRow{Text("");LabelCap("Distance");LabelCap("Lux")}
                GridRow{Text("Near");TextField("3′",text:$near);TextField("Near lx",text:$nearLux)}
                GridRow{Text("Far");TextField("6′",text:$far);TextField("Far lx",text:$farLux)}
            }
            if let r=reading {
                Text(String(format:"Falloff exponent %.2f   ·   %.1f stops per doubling",r.exponent,r.exponent)).foregroundStyle(mint)
            } else {
                Text("Use increasing distances and decreasing positive lux. Enter a distance like 3′ 6″.").foregroundStyle(butter).font(.callout)
            }
            HStack{
                Spacer()
                Button("Cancel"){dismiss()}.keyboardShortcut(.cancelAction)
                Button("Apply readings"){
                    guard let reading else {return}
                    var f=fixture;f.loss=nil;f.reading=reading;fixture=f
                    dismiss()
                }.keyboardShortcut(.defaultAction).disabled(reading==nil)
            }
        }.textFieldStyle(.roundedBorder).padding(22).frame(width:410).background(panel)
    }
}
