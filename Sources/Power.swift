import AppKit
import Combine
import IOKit.ps

@MainActor
final class MacPowerMonitor:ObservableObject {
    @Published var policy:RenderPolicy
    private var source:CFRunLoopSource?
    private var fallback:Timer?

    // Read the source supplying power. A full battery on a connected
    // adapter can report that it isn't charging.
    static func batteryPower()->Bool? {
        guard let info=IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type=IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else {return nil}
        switch type as String {
        case kIOPMBatteryPowerKey,kIOPMUPSPowerKey:return true
        case kIOPMACPowerKey:return false
        default:return nil
        }
    }
    init(){
        policy=RenderPolicy(onBattery:Self.batteryPower() ?? false)
        source=IOPSNotificationCreateRunLoopSource({ pointer in
            guard let pointer else {return}
            MainActor.assumeIsolated {
                Unmanaged<MacPowerMonitor>.fromOpaque(pointer).takeUnretainedValue().refresh()
            }
        },Unmanaged.passUnretained(self).toOpaque())?.takeRetainedValue()
        if let source {
            CFRunLoopAddSource(CFRunLoopGetMain(),source,.commonModes)
        } else {
            // Some environments can read the source but cannot subscribe.
            let timer=Timer(timeInterval:30,repeats:true){[weak self] _ in
                MainActor.assumeIsolated {self?.refresh()}
            }
            timer.tolerance=5
            RunLoop.main.add(timer,forMode:.common)
            fallback=timer
        }
    }
    func refresh(){
        if let next=Self.batteryPower(),next != policy.onBattery {policy.update(onBattery:next)}
    }
    deinit {
        if let source {CFRunLoopSourceInvalidate(source)}
        fallback?.invalidate()
    }
}
