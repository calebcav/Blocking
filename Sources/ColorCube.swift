import Foundation

// Input and output are display-referred RGB. Keep a compact copy in the
// project so saved shots never need access to the original .cube file.
struct ColorCube:Codable,Equatable,Sendable {
    let name:String
    let size:Int
    private let low:SIMD3<Float>,high:SIMD3<Float>
    private let samples:Data // RGB triplets, little-endian Float32, red varies fastest.
    var amount=1.0
    var enabled=true
    static let maxBytes=16_000_000

    var valid:Bool {
        guard (2...65).contains(size),samples.count==12*size*size*size,(0...1).contains(amount) else {return false}
        for i in 0..<3 {
            guard low[i].isFinite,high[i].isFinite,high[i]>low[i],(high[i]-low[i]).isFinite else {return false}
        }
        return true
    }
    static func read(_ url:URL)throws->Self {
        guard let bytes=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize,bytes<=maxBytes else {
            throw CocoaError(.fileReadTooLarge)
        }
        let data=try Data(contentsOf:url)
        guard data.count<=maxBytes,let text=String(data:data,encoding:.utf8) else {throw CocoaError(.fileReadCorruptFile)}
        return try parse(text,name:url.deletingPathExtension().lastPathComponent)
    }
    static func parse(_ source:String,name:String)throws->Self {
        let invalid=CocoaError(.fileReadCorruptFile)
        var n=0,values=Data()
        var minimum:SIMD3<Float>?,maximum:SIMD3<Float>?
        func triple(_ words:ArraySlice<Substring>)throws->SIMD3<Float> {
            guard words.count==3 else {throw invalid}
            let v=words.compactMap{Float($0)}
            guard v.count==3,v.allSatisfy(\.isFinite) else {throw invalid}
            return SIMD3(v[0],v[1],v[2])
        }
        for line in source.drop(while:{$0=="\u{feff}"}).split(whereSeparator:\.isNewline) {
            let words=line.prefix(while:{$0 != "#"}).split(whereSeparator:\.isWhitespace)
            guard let field=words.first else {continue}
            switch field {
            case "TITLE":guard values.isEmpty else {throw invalid}
            case "LUT_3D_SIZE":
                guard n==0,words.count==2,let size=Int(words[1]),(2...65).contains(size) else {throw invalid}
                n=size
                values.reserveCapacity(12*n*n*n)
            case "DOMAIN_MIN":
                guard values.isEmpty,minimum==nil else {throw invalid}
                minimum=try triple(words.dropFirst())
            case "DOMAIN_MAX":
                guard values.isEmpty,maximum==nil else {throw invalid}
                maximum=try triple(words.dropFirst())
            case "LUT_3D_INPUT_RANGE":
                guard values.isEmpty,minimum==nil,maximum==nil,words.count==3,
                      let lo=Float(words[1]),let hi=Float(words[2]) else {throw invalid}
                minimum=SIMD3(repeating:lo);maximum=SIMD3(repeating:hi)
            default:
                guard n>0,values.count<12*n*n*n else {throw invalid}
                let rgb=try triple(words[...])
                for i in 0..<3 {
                    var bits=rgb[i].bitPattern.littleEndian
                    withUnsafeBytes(of:&bits){values.append(contentsOf:$0)}
                }
            }
        }
        let cube=Self(name:name,size:n,low:minimum ?? .zero,high:maximum ?? SIMD3(repeating:1),samples:values)
        guard cube.valid else {throw invalid}
        return cube
    }

    func apply(to bytes:inout [UInt8],stop:StillStop?=nil) {
        guard enabled,amount>0,valid else {return}
        let mix=Float(amount),n=size
        // Each input channel has only 256 possible positions in the cube.
        func axis(_ channel:Int)->[(Int,Float)] {
            let a=Double(low[channel]),b=Double(high[channel])
            return (0...255).map { index in
                let t=bound((Double(index)/255-a)/(b-a),0,1)*Double(n-1)
                let base=min(n-2,Int(t))
                return (base,Float(t-Double(base)))
            }
        }
        let red=axis(0),green=axis(1),blue=axis(2)
        samples.withUnsafeBytes { (data:UnsafeRawBufferPointer) in
            func value(_ i:Int)->Float {
                let bits=data.loadUnaligned(fromByteOffset:4*i,as:UInt32.self)
                return Float(bitPattern:UInt32(littleEndian:bits))
            }
            func color(_ i:Int)->SIMD3<Float> {SIMD3(value(i*3),value(i*3+1),value(i*3+2))}
            func blend(_ x:SIMD3<Float>,_ y:SIMD3<Float>,_ t:Float)->SIMD3<Float> {x*(1-t)+y*t}
            for i in stride(from:0,to:bytes.count,by:4) {
                if i%16384==0 && stop?.cancelled==true {return}
                let (r,x)=red[Int(bytes[i])],(g,y)=green[Int(bytes[i+1])],(b,z)=blue[Int(bytes[i+2])]
                let base=r+n*(g+n*b)
                func plane(_ j:Int)->SIMD3<Float> {
                    let top=blend(color(j),color(j+1),x)
                    let bottom=blend(color(j+n),color(j+n+1),x)
                    return blend(top,bottom,y)
                }
                let result=blend(plane(base),plane(base+n*n),z)
                for c in 0..<3 {
                    let output=Float(bytes[i+c])*(1-mix)+result[c]*255*mix
                    if output.isFinite {bytes[i+c]=UInt8(min(255,max(0,output.rounded())))}
                }
            }
        }
    }
}
