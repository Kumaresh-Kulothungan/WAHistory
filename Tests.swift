import Foundation
import SQLite3
import CryptoKit
@main enum Test {
    static func main() throws {
        let dir=home.appendingPathComponent("Library/Caches").appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:dir)}
        let path=dir.appendingPathComponent("notifications").path
        let f=try DB(path)
        try f.run("PRAGMA journal_mode=WAL")
        try f.run("CREATE TABLE app(app_id INTEGER, identifier TEXT)")
        try f.run("CREATE TABLE record(rec_id INTEGER PRIMARY KEY, app_id INTEGER, uuid BLOB, delivered_date REAL, data BLOB)")
        let a=try DB(dir.appendingPathComponent("history").path)
        try a.setup()
        let priv=P256.KeyAgreement.PrivateKey()
        let writer=try Writer(to:priv.publicKey)
        let decryptor=Decryptor{try priv.sharedSecretFromKeyAgreement(with:$0)}
        func contents()throws->[Payload]{
            var payloads=[Payload]()
            try a.run("SELECT received,sealed FROM entries"){s in
                payloads.append(try decryptor.open(blob(s,1),at:sqlite3_column_double(s,0)))
            }
            return payloads
        }
        let now=Date().timeIntervalSince1970
        var h=Health()
        func check(_ b:@autoclosure ()throws->Bool,_ name:String)throws{
            guard try b() else {throw Failure(name)}
            print("PASS",name)
        }
        func add(_ id:String,_ msg:String,_ age:Double=0,_ origin:String="")throws{
            let req:Dict=["titl":"Example sender","body":msg,"info":["origin":origin]]
            let data=try PropertyListSerialization.data(fromPropertyList:["req":req],format:.binary,options:0)
            let hex=data.map{String(format:"%02x",$0)}.joined()
            let key=try f.int("SELECT COUNT(*) FROM app")+1
            try f.run("INSERT INTO app VALUES(?,?)",[key,id])
            try f.run("INSERT INTO record VALUES(?,?,randomblob(16),?,x'\(hex)')",[key,key,now-age-Date.timeIntervalBetween1970AndReferenceDate])
        }
        func scan()throws {
            h=Health()
            let cutoff=now-Double(try a.days())*86400
            try a.prune(cutoff)
            try collect(path,into:a,cutoff:cutoff,health:&h,writer:writer)
        }
        try check(a.days()==30,"30 day default")
        try add("net.whatsapp.WhatsApp","Hello 👋")
        try add("net.whatsapp.WhatsAppSMB","Business")
        try add("com.apple.mirror.net.whatsapp.WhatsAppSMB","iOS")
        try add(webApp,"App")
        try add("com.apple.Safari","Web",0,"https://web.whatsapp.com")
        try add("com.apple.Safari.WebPush.https_web.whatsapp.com_0","Website")
        try add("com.apple.Safari","Hello 👋",1,"https://web.whatsapp.com")
        try add("com.apple.Safari","web.whatsapp.com",0,"https://web.whatsapp.com.example.org")
        try add("com.apple.mail","WhatsApp",0,"https://web.whatsapp.com")
        try add("net.whatsapp.WhatsApp","Old",31*86400)
        try add("net.whatsapp.WhatsApp","Recent",2*86400)
        try scan();try scan()
        try check(a.int("SELECT count(*) FROM entries")==7,"source selection, deduplication, expiry and repeat scan")
        try check(contents().filter{$0.channel=="Safari"}.count==3,"Safari Web App, website and origin")
        try check(contents().filter{$0.channel.hasPrefix("Business")}.count==2,"Business and mirrored fixture")
        func msg(_ n:Int,_ sender:String,_ body:String,_ token:String)->Preview {
            Preview(n,now+Double(n),Payload(sender:sender,body:body,channel:"WhatsApp",notification:token))
        }
        let sampleRows=[msg(5,"Zoe","This message was deleted","id1"),msg(4,"Zoe","Different","id2"),msg(3,"Zoe","Original","id1"),msg(2,"Pat","Text","id1"),msg(1,"Zoe","Old","id1")]
        let chats=Chat.groups(sampleRows)
        try check(chats.count==2 && chats.first?.messages.map{$0.id}==[1,3,4,5],"chat grouping and order")
        try check(Chat.groups(sampleRows,deletions:true).flatMap{$0.messages}.map{$0.id}==[3,5],"only same-UUID original linked to notice")
        try check(Chat.groups(sampleRows,search:"Original").first?.last.linked==true,"linked preview searchable")
        try check(Chat.groups(Array(sampleRows.dropFirst()),deletions:true).isEmpty,"no deletion inferred from absence")
        let ro=try DB(path,readOnly:true)
        try check(ro.int("PRAGMA query_only")==1,"read-only connection")
        try f.run("DELETE FROM record")
        try scan()
        try check(h.current==0,"fixture Notification Centre emptied")
        try check(contents().filter{$0.sender=="Example sender" && $0.body=="Hello 👋"}.count==1,"authenticated decryption after dismissal")
        var sample=Data()
        try a.run("SELECT sealed FROM entries WHERE abs(received-?)<0.01 LIMIT 1",[now]){sample=blob($0,0)}
        try check(!sample.isEmpty && (try? decryptor.open(sample,at:now+10))==nil,"rejects timestamp changes")
        sample[sample.count-1] ^= 1
        try check((try? decryptor.open(sample,at:now))==nil,"rejects corrupted ciphertext")
        let bytes=try Data(contentsOf:dir.appendingPathComponent("history"))
        try check(bytes.range(of:Data("Example sender".utf8))==nil && bytes.range(of:Data("Hello 👋".utf8))==nil,"no readable sender or body in archive")
        try a.run("UPDATE policy SET days=1")
        try scan()
        try check(a.int("SELECT count(*) FROM entries")==6,"shorter retention applied")
        try check(a.int("SELECT count(*) FROM seen")==7,"expired fingerprints removed")
    }
}
