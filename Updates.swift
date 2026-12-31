// Compiled separately. This helper has no archive code, file entitlements or shared container.
import AppKit
import Foundation

struct Version:Comparable,CustomStringConvertible {
    let parts:[Int]
    init?(_ text:String) {
        let tokens=text.split(separator:".",omittingEmptySubsequences:false)
        guard tokens.count==3 else{return nil}
        let values=tokens.compactMap { Int($0) }
        guard values.count==3,values.allSatisfy({(0...999999).contains($0)}),
              values.map(String.init).joined(separator:".")==text else{return nil}
        parts=values
    }
    static func <(a:Self,b:Self)->Bool {a.parts.lexicographicallyPrecedes(b.parts)}
    var description:String {parts.map(String.init).joined(separator:".")}
    var page:URL {URL(string:Feed.base+"/tag/v"+description)!}
}

final class Feed:NSObject,XMLParserDelegate {
    static let base="https://github.com/Kumaresh-Kulothungan/WAHistory/releases"
    static let url=URL(string:base+".atom")!
    static let limit=1024*1024
    private var depth=0,entry=false,valid=false
    private var newest:Version?
    func parser(_ parser:XMLParser,didStartElement name:String,namespaceURI:String?,qualifiedName:String?,attributes:[String:String]) {
        depth+=1
        if depth==1 {valid=name=="feed"}
        if depth==2 {entry=name=="entry"}
        if depth==3,entry,name=="link",let href=attributes["href"] {
            let prefix=Self.base+"/tag/v"
            if href.hasPrefix(prefix),let v=Version(String(href.dropFirst(prefix.count))),newest.map({v>$0}) ?? true {
                newest=v
            }
        }
    }
    func parser(_ parser:XMLParser,didEndElement name:String,namespaceURI:String?,qualifiedName:String?){depth-=1}
    static func latest(_ data:Data)throws ->Version? {
        guard data.count<=limit,let xml=String(data:data,encoding:.utf8),!xml.contains("<!DOCTYPE"),!xml.contains("<!ENTITY") else {throw URLError(.cannotParseResponse)}
        let delegate=Feed(),parser=XMLParser(data:data)
        parser.shouldResolveExternalEntities=false
        parser.externalEntityResolvingPolicy = .never
        parser.delegate=delegate
        guard parser.parse(), delegate.valid else {throw URLError(.cannotParseResponse)}
        return delegate.newest
    }
}

private final class FixedOrigin:NSObject,URLSessionTaskDelegate {
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping (URLRequest?)->Void){completionHandler(nil)}
}
func publishedVersion()async throws ->Version? {
    let config=URLSessionConfiguration.ephemeral
    config.urlCache=nil
    config.httpCookieStorage=nil
    config.httpShouldSetCookies=false
    config.urlCredentialStorage=nil
    config.timeoutIntervalForRequest=12
    config.timeoutIntervalForResource=25
    let session=URLSession(configuration:config,delegate:FixedOrigin(),delegateQueue:nil)
    defer {session.invalidateAndCancel()}
    var request=URLRequest(url:Feed.url,cachePolicy:.reloadIgnoringLocalCacheData)
    request.setValue("WAHistory-UpdateCheck",forHTTPHeaderField:"User-Agent")
    let (bytes,response)=try await session.bytes(for:request)
    guard let http=response as? HTTPURLResponse,http.statusCode==200,http.url==Feed.url,
          http.expectedContentLength<=Int64(Feed.limit) else {throw URLError(.badServerResponse)}
    var data=Data()
    for try await byte in bytes {
        guard data.count<Feed.limit else {throw URLError(.dataLengthExceedsMaximum)}
        data.append(byte)
    }
    return try Feed.latest(data)
}

#if !TEST_UPDATES
@MainActor final class Checker:NSObject,NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification:Notification) {
        Task {
            defer { NSApp.terminate(nil) }
            let manual=CommandLine.arguments.contains("--manual")
            guard manual || CommandLine.arguments.contains("--scheduled"),
                  let text=Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
                  let current=Version(text) else {return}
            let prefs=UserDefaults.standard
            let alert=NSAlert()
            var update:Version?
            do {
                if let next=try await publishedVersion(),next>current {
                    if !manual && prefs.string(forKey:"skipped")==next.description {return}
                    update=next
                    alert.messageText="WA History \(next) is available"
                    alert.informativeText="You have \(current). Review the release on GitHub and choose whether to install it. Your local history and settings stay in place."
                    alert.addButton(withTitle:"View Update")
                    alert.addButton(withTitle:"Remind Me Later")
                    alert.addButton(withTitle:"Skip This Version")
                } else {
                    guard manual else {return}
                    alert.messageText="You’re up to date"
                    alert.informativeText="No newer release was found for WA History \(current)."
                }
            } catch {
                guard manual else{return}
                alert.messageText="Couldn’t check for updates"
                alert.informativeText="GitHub’s release feed is unavailable. Try again later. Your archive still works offline."
            }
            NSApp.activate(ignoringOtherApps:true)
            let action=alert.runModal()
            if let next=update {
                if action == .alertFirstButtonReturn {_=NSWorkspace.shared.open(next.page)}
                if action == .alertThirdButtonReturn {prefs.set(next.description,forKey:"skipped")}
            }
        }
    }
}
@main enum UpdateApp {
    static func main(){
        let app=NSApplication.shared,delegate=Checker()
        app.setActivationPolicy(.accessory)
        app.delegate=delegate
        withExtendedLifetime(delegate){app.run()}
    }
}
#endif
