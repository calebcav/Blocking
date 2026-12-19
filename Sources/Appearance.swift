import AppKit
import SwiftUI

enum StudioAppearance:String,CaseIterable {
    case system="System", light="Light", dark="Dark"

    // One app-wide override keeps inactive windows in sync with Settings.
    // Clearing it lets macOS resume managing the appearance immediately.
    @MainActor func apply() {
        let app=NSApplication.shared
        switch self {
        case .system:app.appearance=nil
        case .light:app.appearance=NSAppearance(named:.aqua)
        case .dark:app.appearance=NSAppearance(named:.darkAqua)
        }
    }
}

struct AppearancePicker:View {
    @Binding var appearance:StudioAppearance
    var selection:Binding<StudioAppearance> {
        Binding(get:{appearance},set:{choice in
            appearance=choice
            choice.apply()
        })
    }
    var body:some View {
        Picker("Appearance",selection:selection) {
            ForEach(StudioAppearance.allCases,id:\.self){option in
                Text(option.rawValue).tag(option)
            }
        }
    }
}

extension Color {
    init(hex:Int) {self.init(red:Double(hex>>16)/255,green:Double((hex>>8)&255)/255,blue:Double(hex&255)/255)}

    // Resolve against the drawing window, including SwiftUI canvases and the AppKit monitor.
    init(light:Int,dark:Color) {
        let day=NSColor(Color(hex:light)),night=NSColor(dark)
        self.init(nsColor:NSColor(name:nil){appearance in
            appearance.bestMatch(from:[.aqua,.darkAqua]) == .darkAqua ? night:day
        })
    }
}

// The logo, selected controls and badges over camera footage retain their colors.
let midnight=Color(hex:0x171923)
let gold=Color(hex:0xFFCF70)
let devAqua=Color(red:0.41,green:0.84,blue:0.85)
let focusGreen=Color(red:0.52,green:0.90,blue:0.65)
let focusOrange=Color(red:1,green:0.71,blue:0.35)

let ink=Color(light:0xF1F3F8,dark:midnight)
let panel=Color(light:0xFFFFFF,dark:Color(hex:0x222430))
let shelfColor=Color(light:0xFFFFFF,dark:Color(hex:0x242631))
let raised=Color(light:0xE6E9F1,dark:Color(hex:0x313440))
let studioText=Color(light:0x202435,dark:.white)
let studioShadow=Color(light:0x788196,dark:.black)
let soft=Color(light:0x535B70,dark:Color(hex:0xB6B9CC))
let hairline=Color(light:0x101537,dark:.white).opacity(0.085)
let butter=Color(light:0x845000,dark:gold)
let aqua=Color(light:0x006973,dark:devAqua)
let mint=Color(light:0x126642,dark:focusGreen)
let amber=Color(light:0x964611,dark:focusOrange)
let coral=Color(light:0xB2314B,dark:Color(hex:0xFF998F))
let canvasBackground=Color(light:0xE1E5EF,dark:Color(red:0.087,green:0.097,blue:0.11))
