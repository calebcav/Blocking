import AppKit

// Finder positions icons by their centers in points, measured from the top left.
let width=552, height=296, iconSize=128
let appX=width/4, folderX=width-appX, iconY=height/2
let directory=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
let settings:[String:Any]=[
    "title":"Blocking",
    "format":"UDZO",
    "filesystem":"HFS+",
    "icon":"Blocking.app/Contents/Resources/Blocking.icns",
    "icon-size":iconSize,
    "background":"Install.png",
    "window":["position":["x":200,"y":160],"size":["width":width,"height":height]],
    "contents":[
        ["type":"file","path":"Blocking.app","x":appX,"y":iconY],
        ["type":"link","path":"/Applications","x":folderX,"y":iconY]
    ]
]
try JSONSerialization.data(withJSONObject:settings).write(to:directory.appendingPathComponent("layout.json"))

// dmgbuild combines both resolutions into one hidden TIFF. Only the instruction
// and arrow are artwork. Finder draws both draggable icons and their labels.
func drawBackground(_ rect:NSRect) {
    let ink=NSColor(srgbRed:0.09,green:0.10,blue:0.14,alpha:1)
    let gradient=NSGradient(colors:[
        NSColor(srgbRed:1,green:0.95,blue:0.84,alpha:1),
        NSColor(srgbRed:0.985,green:0.982,blue:0.97,alpha:1),
        NSColor(srgbRed:0.89,green:0.95,blue:1,alpha:1)
    ])!
    gradient.draw(in:rect,angle:0)

    let title=NSAttributedString(string:"Drag Blocking to Applications",attributes:[
        .font:NSFont.systemFont(ofSize:21,weight:.semibold),.foregroundColor:ink
    ])
    title.draw(at:NSPoint(x:round(rect.midX-title.size().width/2),y:rect.height-60))

    let x=rect.midX, y=rect.height-CGFloat(iconY)
    let arrow=NSBezierPath()
    arrow.lineWidth=5
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    arrow.move(to:NSPoint(x:x-27,y:y))
    arrow.line(to:NSPoint(x:x+26,y:y))
    arrow.move(to:NSPoint(x:x+10,y:y+16))
    arrow.line(to:NSPoint(x:x+27,y:y))
    arrow.line(to:NSPoint(x:x+10,y:y-16))
    ink.withAlphaComponent(0.72).setStroke()
    arrow.stroke()
}

for scale in [1,2] {
    let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:width*scale,pixelsHigh:height*scale,
        bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,
        bytesPerRow:0,bitsPerPixel:0)!
    bitmap.size=NSSize(width:width,height:height)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:bitmap)
    drawBackground(NSRect(origin:.zero,size:bitmap.size))
    NSGraphicsContext.restoreGraphicsState()
    let file=scale==1 ? "Install.png":"Install@2x.png"
    try bitmap.representation(using:.png,properties:[:])!.write(to:directory.appendingPathComponent(file))
}
