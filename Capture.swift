import Foundation
import CryptoKit
import SQLite3

typealias Dict = [String:Any]
func clean(_ value:Any?) -> String {
    (value as? String ?? "").replacingOccurrences(of:"\0",with:"").trimmingCharacters(in:.whitespacesAndNewlines)
}
func unpack(_ value:Any?) -> Dict {
    if let d=value as? Dict {return d}
    if let b=value as? Data, let d=try? PropertyListSerialization.propertyList(from:b,format:nil) as? Dict {return d}
    return [:]
}
#if FIXTURE
let webApp="com.apple.safari.webapp.fixture"
let webApps:Set<String>=[webApp]
#else
let webApps:Set<String> = {
    #if PORTABLE
    let path=support.appendingPathComponent("WebApps.txt")
    #else
    guard let path=Bundle.main.url(forResource:"WebApps",withExtension:"txt") else{return []}
    #endif
    guard let contents=try? String(contentsOf:path,encoding:.utf8) else{return []}
    let prefix="com.apple.safari.webapp."
    return Set(contents.split(separator:"\n").map{String($0).lowercased()}.filter{
        $0.hasPrefix(prefix) && UUID(uuidString:String($0.dropFirst(prefix.count))) != nil
    })
}()
#endif
func isWebURL(_ s:String) -> Bool {
    let v=s.lowercased()
    if ["web.whatsapp.com","https_web.whatsapp.com_0","https_web.whatsapp.com_443"].contains(v) {return true}
    guard let u=URLComponents(string:v) else {return false}
    return u.scheme=="https" && u.host=="web.whatsapp.com" && (u.port==nil || u.port==443)
}
func source(_ identifier:String) -> String? {
    let id=identifier.lowercased()
    if webApps.contains(id) || isWebURL(id) {return "Safari"}
    if id.hasPrefix("com.apple.safari.") || id.hasPrefix("com.apple.webkit.") {
        if id.range(of:#"(^|[.:/_-])web\.whatsapp\.com($|[:/_-])"#, options:.regularExpression) != nil { return "Safari" }
    }
    for (key,name) in [("net.whatsapp.whatsappsmb","Business"),("net.whatsapp.whatsapp","WhatsApp")] {
        if id==key || id==key+".serviceextension" {return name}
        if id.hasPrefix("com.apple.") && id.contains(key) && id.range(of:"[.:/_-]"+key.replacingOccurrences(of:".",with:"\\.")+"($|[.:/_-])",options:.regularExpression) != nil {
            return name+" · iPhone"
        }
    }
    return nil
}
func candidate(_ id:String)->Bool {
    let v=id.lowercased()
    return v.contains("whatsapp") || v.hasPrefix("com.apple.safari") || v.hasPrefix("com.apple.webkit") ||
    (v.hasPrefix("com.apple.") && ["mirror","continuity","iphone","relay","usernotification","remoteapp"].contains(where:v.contains))
}
// Only trust source metadata. A message mentioning WhatsApp is never sufficient.
func resolveChannel(_ id:String,_ data:Dict,_ request:Dict)->String? {
    if let direct=source(id){return direct}
    let v=id.lowercased()
    let safari=v.hasPrefix("com.apple.safari") || v.hasPrefix("com.apple.webkit")
    guard candidate(id) && v.hasPrefix("com.apple.") else {return nil}
    let info=unpack(request["info"])
    for dict in [data,request,info,unpack(info["WebKitNotificationData"])] {
        if safari {
            for key in ["origin","securityOrigin","WebOrigin","WebKitOrigin","WebKitNotificationOrigin","websitePushID","registrationURL","serviceWorkerRegistrationURL","sourceURL"] {
                if isWebURL(clean(dict[key])) {return "Safari"}
            }
        } else {
            for key in ["app","bundleIdentifier","sourceBundleIdentifier","appIdentifier","sectionID","sectionIdentifier","bundleID","sourceAppIdentifier"] {
                if let s=source(clean(dict[key])),s=="WhatsApp" || s=="Business" {return s+" · iPhone"}
            }
        }
    }
    return nil
}
func first(_ d:Dict,_ keys:[String])->String {
    for k in keys {let v=clean(d[k]);if !v.isEmpty {return v}}
    return ""
}
struct Item {
    let key:String, time:Double, channel:String, sender:String, body:String
    let notification:String?
    init?(_ id:String,_ row:String,_ time:Double,_ data:Dict,_ req:Dict) {
        guard let c=resolveChannel(id,data,req) else {return nil}
        let title=first(req,["titl","title","summary"])
        let sub=first(req,["subt","subtitle"])
        let text=first(req,["body","message","text"])
        guard !title.isEmpty || !sub.isEmpty || !text.isEmpty else {return nil}
        channel=c
        sender=[title,sub != title ? sub:""].filter{!$0.isEmpty}.joined(separator:" · ")
        body=text
        self.time=time
        // Match an explicit deletion notice to the original only when macOS reused its UUID.
        notification=(row.count==32 && row.allSatisfy{$0.isHexDigit} && Set(row).count>1) ? id+"|"+row : nil
        let material=[id,row,sender,body].joined(separator:"\u{0}")
        key=Data(SHA256.hash(data:Data(material.utf8))).base64EncodedString()
    }
    func store(_ db:DB,writer:Writer)throws {
        if try db.int("SELECT 1 FROM seen WHERE key=?",[key])==1 {return}
        try db.run("INSERT INTO seen VALUES(?,?)",[key,time])
        let payload=Payload(sender:sender,body:body,channel:channel,notification:notification)
        if writer.duplicate(payload,at:time){return}
        try db.run("INSERT INTO entries(received,sealed) VALUES(?,?)",[time,try writer.seal(payload,at:time)])
    }
}

func collect(_ path:String,into archive:DB,cutoff:Double,health:inout Health, writer:Writer)throws {
    let db=try DB(path,readOnly:true)
    for table in ["app","record"] {
        var fields=[String]()
        try db.run("PRAGMA table_info(\(table))"){fields.append(string($0,1))}
        health.schema[table]=fields
    }
    let app=health.schema["app"]!, rec=health.schema["record"]!
    guard let ident=["identifier","bundleid","bundle_id"].first(where:app.contains),
          app.contains("app_id"),rec.contains("app_id"),rec.contains("data"),
          let date=["delivered_date","presented_date","date"].first(where:rec.contains)
    else {throw Failure("Unsupported Notification Centre schema")}
    var ids=[Int:String]()
    try db.run("SELECT app_id,\(ident) FROM app") {s in
        let id=string(s,1)
        if candidate(id) { ids[Int(sqlite3_column_int64(s,0))]=id }
    }
    health.sources=Array(Set(ids.values.compactMap(source))).sorted()
    if ids.isEmpty {return}
    let uuid=rec.contains("uuid") ? "hex(uuid)" : "''"
    let rid=rec.contains("rec_id") ? "rec_id" : "rowid"
    let query="SELECT app_id,\(rid),\(uuid),\(date),data FROM record WHERE app_id IN ("+ids.keys.map{String($0)}.joined(separator:",")+")"
    var items=[Item]()
    try db.run(query){ s in
        guard let id=ids[Int(sqlite3_column_int64(s,0))] else {return}
        let data=unpack(blob(s,4))
        let req=unpack(data["req"] ?? data["request"] ?? data["content"] ?? data)
        guard resolveChannel(id,data,req) != nil else {return}
        health.current += 1
        let allowed=["titl","title","subt","subtitle","body","message","text","info","req","request","content","app","date"]
        health.fields=Array(Set(health.fields+allowed.filter{data[$0] != nil || req[$0] != nil})).sorted()
        var time=sqlite3_column_double(s,3)
        if time>1e12 {time/=1000}
        if time<1.4e9 {time+=Date.timeIntervalBetween1970AndReferenceDate}
        guard time>=cutoff,time<=Date().timeIntervalSince1970+300 else {return}
        let uuid=string(s,2)
        let identity=uuid.isEmpty ? "\(string(s,1))@\(time)" : uuid
        if let item=Item(id,identity,time,data,req) {
            items.append(item)
            health.decoded+=1
            health.lastMatch=max(time,health.lastMatch ?? 0)
        }
    }
    if !items.isEmpty {try archive.transaction { for item in items {try item.store(archive,writer:writer)} }}
}
