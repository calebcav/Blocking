import Foundation

// Production versions are three decimal components. GitHub tags add a "v".
// Only the original installed build used a two-component version.
struct AppVersion:Comparable,CustomStringConvertible,Sendable {
    private let major:Int,minor:Int,patch:Int
    init?(_ source:String) {
        let fields=source.split(separator:".",omittingEmptySubsequences:false)
        guard fields.count==3,let a=Int(fields[0]),let b=Int(fields[1]),let c=Int(fields[2]),
              min(a,b,c)>=0,source=="\(a).\(b).\(c)" else {return nil}
        major=a;minor=b;patch=c
    }
    static func installed(_ value:String)->Self? {Self(value=="0.1" ? "0.1.0":value)}
    static func <(a:Self,b:Self)->Bool {(a.major,a.minor,a.patch)<(b.major,b.minor,b.patch)}
    var description:String {"\(major).\(minor).\(patch)"}
    var tag:String {"v"+description}
    var archive:String {"Blocking-\(description)-macOS.zip"}
}

enum ProductionRelease:Equatable,Sendable {
    case unavailable
    case current
    case newer(AppVersion,sha256:String?)

    static let releases=URL(string:"https://github.com/calebcav/Blocking/releases")!
    static let latest=URL(string:"https://api.github.com/repos/calebcav/Blocking/releases/latest")!

    // Neither the download nor browser navigation uses an asset-supplied URL.
    static func page(_ version:AppVersion)->URL {
        releases.appendingPathComponent("tag").appendingPathComponent(version.tag)
    }
    static func download(_ version:AppVersion)->URL {
        releases.appendingPathComponent("download").appendingPathComponent(version.tag).appendingPathComponent(version.archive)
    }

    private struct Release:Decodable {
        struct Asset:Decodable {let name:String,state:String,digest:String?}
        let tag_name:String,draft:Bool,prerelease:Bool
        let assets:[Asset]
    }
    enum Failure:LocalizedError {
        case invalid,rateLimited,http(Int)
        var errorDescription:String? {
            switch self {
            case .invalid:return "The release version could not be verified. Check the releases page on GitHub."
            case .rateLimited:return "GitHub limited this request. Try again later or open the releases page."
            case .http(let code):return "GitHub returned HTTP \(code). Try again later."
            }
        }
    }
    static func result(data:Data,status:Int,installed:AppVersion)throws->Self {
        switch status {
        case 404:return .unavailable
        case 403,429:throw Failure.rateLimited
        case 200:break
        default:throw Failure.http(status)
        }
        guard let release=try? JSONDecoder().decode(Release.self,from:data) else {throw Failure.invalid}
        guard !release.draft,!release.prerelease else {return .unavailable}
        guard release.tag_name.first=="v",let version=AppVersion(String(release.tag_name.dropFirst())) else {
            throw Failure.invalid
        }
        guard version>installed else {return .current}
        // Pin the download to the digest GitHub returned for this exact asset
        // when the user was offered the update. Older releases can lack it.
        let asset=release.assets.first{$0.name==version.archive && $0.state=="uploaded"}
        guard let digest=asset?.digest,digest.hasPrefix("sha256:") else {return .newer(version,sha256:nil)}
        let hex=digest.dropFirst(7)
        guard hex.utf8.count==64,hex.utf8.allSatisfy({(48...57).contains($0) || (97...102).contains($0)}) else {
            return .newer(version,sha256:nil)
        }
        return .newer(version,sha256:String(hex))
    }

    static func check(installed:AppVersion) async throws ->Self {
        let session=URLSession(configuration:.ephemeral)
        defer {session.finishTasksAndInvalidate()}
        var request=URLRequest(url:latest,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:15)
        request.setValue("application/vnd.github+json",forHTTPHeaderField:"Accept")
        request.setValue("Blocking-macOS",forHTTPHeaderField:"User-Agent")
        let (data,response)=try await session.data(for:request)
        guard let http=response as? HTTPURLResponse,http.url==latest else {throw Failure.invalid}
        return try result(data:data,status:http.statusCode,installed:installed)
    }
}
