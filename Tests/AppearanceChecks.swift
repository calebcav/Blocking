import AppKit
import SwiftUI

@MainActor func checkAppearance() {
    let app=NSApplication.shared
    let original=app.appearance
    defer {app.appearance=original}
    app.appearance=nil
    let system=app.effectiveAppearance.bestMatch(from:[.aqua,.darkAqua])
    var choice=StudioAppearance.system
    let picker=AppearancePicker(appearance:Binding(get:{choice},set:{choice=$0}))
    for mode in [StudioAppearance.dark,.light] {
        picker.selection.wrappedValue=mode
        check(app.appearance?.name == (mode == .dark ? .darkAqua:.aqua),"apply \(mode) from the picker")
        picker.selection.wrappedValue = .system
        check(choice == .system && app.appearance==nil,"one selection clears the \(mode) override")
        check(app.effectiveAppearance.bestMatch(from:[.aqua,.darkAqua])==system,"resume the macOS appearance")
    }

    for scheme in [ColorScheme.light,.dark] {
        var environment=EnvironmentValues()
        environment.colorScheme=scheme
        func luminance(_ color:Color)->Float {
            let c=color.resolve(in:environment)
            return 0.2126*c.linearRed + 0.7152*c.linearGreen + 0.0722*c.linearBlue
        }
        func contrast(_ a:Color,_ b:Color)->Float {
            let x=luminance(a),y=luminance(b)
            return (max(x,y)+0.05)/(min(x,y)+0.05)
        }
        let light=scheme == .light
        for surface in [ink,panel,shelfColor,raised,canvasBackground] {
            check(light ? luminance(surface)>0.7:luminance(surface)<0.05,"\(scheme) workspace surface")
            for text in [studioText,soft,butter,mint,aqua,amber,coral] {
                check(contrast(text,surface)>=4.5,"\(scheme) contrast for \(text) on \(surface)")
            }
        }
        check(contrast(midnight,gold)>=4.5 && contrast(midnight,devAqua)>=4.5,"\(scheme) selection and DEV badge")
    }
}
