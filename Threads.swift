import Foundation
import SQLite3

struct Preview:Identifiable {
    let id:Int, time:Date, channel:String, sender:String, body:String, token:String?
    var linked=false
    var notice:Bool {
        let normalized=body.trimmingCharacters(in:CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn:".!\u{200e}\u{200f}"))).lowercased()
        return ["this message was deleted","this message has been deleted","you deleted this message","this message was deleted by the sender","இந்தச் செய்தி நீக்கப்பட்டது","இந்த செய்தி நீக்கப்பட்டது","यह मैसेज डिलीट कर दिया गया था"].contains(normalized)
    }
    var key:String {channel+"\0"+(sender.isEmpty ? "#\(id)" : sender)}
    var label:String {sender.isEmpty ? "Unknown sender" : sender}
    init(_ id:Int,_ time:Double,_ p:Payload){
        self.id=id;self.time=Date(timeIntervalSince1970:time)
        channel=p.channel;sender=p.sender;body=p.body;token=p.notification
    }
    init(_ s:OpaquePointer,_ decryptor:Decryptor)throws {
        let t=sqlite3_column_double(s,1)
        self.init(Int(sqlite3_column_int64(s,0)),t,try decryptor.open(blob(s,2),at:t))
    }
}
struct Chat:Identifiable {
    let id:String
    let name:String
    let channel:String
    let messages:[Preview]
    var last:Preview{messages[messages.count-1]}
    var hasNotice:Bool{messages.contains{$0.linked || $0.notice}}
    var initials:String {
        let words=name.split(whereSeparator:{$0.isWhitespace || $0=="·"})
        return words.prefix(2).compactMap{$0.first}.map{String($0).uppercased()}.joined()
    }
    static func groups(_ rows:[Preview],search:String="",channel:String="All sources",deletions:Bool=false)->[Chat] {
        let key=search.trimmingCharacters(in:.whitespacesAndNewlines)
        var groups=[String:[Preview]]()
        var keys=[String]()
        var marked=Set<String>()
        // Newest first. Only a subsequent, explicit notice with the same source,
        // notification UUID and displayed name can mark an earlier preview.
        for var p in rows {
            if channel != "All sources" && !p.channel.hasPrefix(channel) {continue}
            if let uuid=p.token {
                let link=p.key+"\0"+uuid
                if p.notice {marked.insert(link)}
                else if marked.remove(link) != nil {p.linked=true}
            }
            if deletions && !p.linked && !p.notice {continue}
            if !key.isEmpty && !p.label.localizedStandardContains(key) && !p.body.localizedStandardContains(key){continue}
            if groups[p.key]==nil {keys.append(p.key)}
            groups[p.key,default:[]].append(p)
        }
        return keys.compactMap {id in
            guard let msgs=groups[id],let first=msgs.first else {return nil}
            return Chat(id:id,name:first.label,channel:first.channel,messages:msgs.reversed())
        }
    }
}
