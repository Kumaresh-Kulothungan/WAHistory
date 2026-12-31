import Foundation
import CryptoKit
import LocalAuthentication
import Security

let wrappedKeyURL=support.appendingPathComponent("archive.se")
let keyFile=support.appendingPathComponent("archive.pub")

func recipient() throws -> P256.KeyAgreement.PublicKey {
    #if PORTABLE
    // Distribution builds cannot embed a recipient from the build Mac.
    // Authenticate the local recipient against a device-bound enclave key,
    // without performing a private-key operation or asking to unlock history.
    let ctx=LAContext()
    ctx.interactionNotAllowed=true
    let ref=try Data(contentsOf:wrappedKeyURL)
    let device=try SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation:ref,authenticationContext:ctx)
    let pinned=device.publicKey.x963Representation
    #else
    guard let url=Bundle.main.url(forResource:"recipient",withExtension:"pub") else {throw Failure("Missing recipient")}
    let pinned=try Data(contentsOf:url)
    #endif
    guard (try Data(contentsOf:keyFile))==pinned, FileManager.default.fileExists(atPath:wrappedKeyURL.path) else {throw Failure("Key files unavailable")}
    return try P256.KeyAgreement.PublicKey(x963Representation:pinned)
}

struct Payload:Codable, Equatable {
    let sender:String
    let body:String
    let channel:String
    var notification:String?=nil
}
private func keyFor(_ secret:SharedSecret, _ ephemeral:Data) -> SymmetricKey {
    secret.hkdfDerivedSymmetricKey(using:SHA256.self,salt:ephemeral,sharedInfo:Data("local.wahistory.v2.preview".utf8),outputByteCount:32)
}
private func context(_ time:Double)->Data {
    withUnsafeBytes(of:time.bitPattern.bigEndian){Data($0)}
}

final class Writer {
    private let ephemeral:Data
    private let key:SymmetricKey
    // Only ephemeral, keyed tags for duplicate deliveries. Never saved on disk.
    private var recent=[Data:(Double,String)]()
    init(to target:P256.KeyAgreement.PublicKey)throws{
        let priv=P256.KeyAgreement.PrivateKey()
        ephemeral=priv.publicKey.x963Representation
        key=keyFor(try priv.sharedSecretFromKeyAgreement(with:target),ephemeral)
    }
    func seal(_ payload:Payload,at time:Double)throws ->Data {
        let clear=try JSONEncoder().encode(payload)
        let box=try AES.GCM.seal(clear,using:key,authenticating:context(time))
        guard let bytes=box.combined else {throw Failure("Encryption error")}
        return ephemeral+bytes
    }
    func duplicate(_ payload:Payload,at time:Double)->Bool {
        guard !payload.channel.hasPrefix("Business"), !payload.body.isEmpty, !payload.sender.isEmpty else {return false}
        let tag=Data(HMAC<SHA256>.authenticationCode(for:Data((payload.sender+"\0"+payload.body).utf8),using:tagKey))
        if let (t,c)=recent[tag], c != payload.channel,abs(time-t)<=4 {return true}
        if recent.count>=256 {recent.removeAll(keepingCapacity:true)}
        recent[tag]=(time,payload.channel)
        return false
    }
    private let tagKey=SymmetricKey(size:.bits256)
}
#if !READER
final class Decryptor {
    private var cache=[Data:SymmetricKey]()
    private let agree:(P256.KeyAgreement.PublicKey)throws->SharedSecret
    init(_ agree:@escaping(P256.KeyAgreement.PublicKey)throws->SharedSecret){self.agree=agree}
    func open(_ data:Data,at time:Double)throws ->Payload {
        guard data.count>=93 else {throw Failure("Truncated preview")}
        let pub=Data(data.prefix(65))
        let key:SymmetricKey
        if let k=cache[pub] {key=k} else {
            let peer=try P256.KeyAgreement.PublicKey(x963Representation:pub)
            key=keyFor(try agree(peer),pub)
            cache[pub]=key
        }
        let box=try AES.GCM.SealedBox(combined:data.dropFirst(65))
        let clear=try AES.GCM.open(box,using:key,authenticating:context(time))
        return try JSONDecoder().decode(Payload.self,from:clear)
    }
}
func unlock(_ ctx:LAContext)throws->Decryptor {
    let reference=try Data(contentsOf:wrappedKeyURL)
    let key=try SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation:reference,authenticationContext:ctx)
    let target=try recipient()
    guard key.publicKey.x963Representation==target.x963Representation else {throw Failure("Wrong key")}
    let reader=Decryptor{try key.sharedSecretFromKeyAgreement(with:$0)}
    let challenge=Payload(sender:"",body:UUID().uuidString,channel:"test")
    let sealed=try Writer(to:target).seal(challenge,at:1)
    guard try reader.open(sealed,at:1)==challenge else {throw Failure("Key check failed")}
    return reader
}
#endif
