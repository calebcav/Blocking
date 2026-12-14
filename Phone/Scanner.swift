import UIKit
import RoomPlan
import simd

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window:UIWindow?
    func application(_ application:UIApplication, didFinishLaunchingWithOptions options:[UIApplication.LaunchOptionsKey:Any]?) -> Bool {
        let w=UIWindow(frame:UIScreen.main.bounds)
        w.rootViewController=Scanner()
        w.makeKeyAndVisible()
        window=w
        return true
    }
}

struct Part: Encodable {
    var kind:String
    var x:Float,z:Float,width:Float,height:Float,depth:Float,yaw:Float
    init(_ name:String,_ matrix:simd_float4x4,_ size:SIMD3<Float>){
        kind=name
        x=matrix.columns.3.x;z=matrix.columns.3.z
        width=size.x;height=size.y;depth=size.z
        yaw=atan2(-matrix.columns.0.z,matrix.columns.0.x)
    }
}

final class Scanner:UIViewController, RoomCaptureViewDelegate {
    private var capture:RoomCaptureView?
    private let action=UIButton(configuration:.filled())
    private let message=UILabel()
    private let reset=UIButton(configuration:.gray())
    private var file:URL?
    private var running=false
    override func viewDidLoad(){
        super.viewDidLoad()
        view.backgroundColor = .black
        message.textColor = .white
        message.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        message.numberOfLines=0;message.textAlignment = .center
        let bar=UIStackView(arrangedSubviews:[reset,action])
        bar.spacing=14
        for v in [message,bar] {v.translatesAutoresizingMaskIntoConstraints=false;view.addSubview(v)}
        let safe=view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            bar.bottomAnchor.constraint(equalTo:safe.bottomAnchor,constant:-16),
            bar.centerXAnchor.constraint(equalTo:safe.centerXAnchor),
            message.topAnchor.constraint(equalTo:safe.topAnchor,constant:8),
            message.leadingAnchor.constraint(equalTo:safe.leadingAnchor,constant:12),
            message.trailingAnchor.constraint(equalTo:safe.trailingAnchor,constant:-12)])
        reset.setTitle("Rescan",for:.normal)
        reset.addTarget(self,action:#selector(start),for:.touchUpInside)
        action.addTarget(self,action:#selector(button),for:.touchUpInside)
        message.text="Scan a single room for Blocking."
        action.setTitle("Start scan",for:.normal); reset.isHidden=true
        if !RoomCaptureSession.isSupported {
            message.text="This device does not support RoomPlan.";action.isEnabled=false
        }
    }
    @objc private func start(){
        capture?.delegate=nil;capture?.removeFromSuperview();file=nil
        let room=RoomCaptureView(frame:view.bounds)
        room.autoresizingMask=[.flexibleWidth,.flexibleHeight]
        view.insertSubview(room,at:0);capture=room;room.delegate=self
        message.text="Include each wall and the furniture in one room."
        action.setTitle("Finish scan",for:.normal)
        action.isEnabled=true;reset.isHidden=true;running=true
        room.captureSession.run(configuration:RoomCaptureSession.Configuration())
    }
    @objc private func button(){
        if let file {
            let sheet=UIActivityViewController(activityItems:[file],applicationActivities:nil)
            sheet.popoverPresentationController?.sourceView=action
            present(sheet,animated:true)
        } else if running {
            running=false;action.isEnabled=false;message.text="Processing…"
            capture?.captureSession.stop()
        } else {start()}
    }
    private func fail(_ error:Error?){
        message.text=error?.localizedDescription ?? "Too few walls. Scan the room again."
        running=false;file=nil;action.isEnabled=true;action.setTitle("Retry",for:.normal)
    }
    nonisolated func captureView(shouldPresent roomDataForProcessing:CapturedRoomData,error:Error?) -> Bool {
        if let error {Task { @MainActor in self.fail(error) };return false}
        return true
    }
    nonisolated func captureView(didPresent processedResult:CapturedRoom,error:Error?){
        Task { @MainActor in
            guard error==nil,processedResult.walls.count>=2 else {fail(error);return}
            var parts=processedResult.walls.map{Part("Wall",$0.transform,$0.dimensions)}
            parts+=processedResult.windows.map{Part("Window",$0.transform,$0.dimensions)}
            for obj in processedResult.objects {
                let kind:String
                switch obj.category {
                case .sofa:kind="Sofa"
                case .chair:kind="Chair"
                case .bed:kind="Bed"
                case .table:kind="Table"
                case .storage:kind="Cabinet"
                default:continue
                }
                parts.append(Part(kind,obj.transform,obj.dimensions))
            }
            do {
                let url=FileManager.default.temporaryDirectory.appendingPathComponent("Blocking-\(UUID().uuidString.prefix(8)).json")
                try JSONEncoder().encode(["parts":parts]).write(to:url,options:.atomic)
                file=url;action.setTitle("Share room",for:.normal);action.isEnabled=true;reset.isHidden=false
                message.text="\(parts.count) objects and surfaces. AirDrop the JSON to your Mac."
            } catch {fail(error)}
        }
    }
}
