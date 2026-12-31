import Foundation
import CryptoKit
import Security
import LocalAuthentication
#if !INSTALLER
@main enum Provision {
    static func main() throws {
        try prepareDevice(webFile:CommandLine.arguments.count==2 ? CommandLine.arguments[1]:nil)
    }
}
#endif
func prepareDevice(webFile:String?) throws {
        umask(0o077)
        if let webFile=webFile {
            var ids=Set<String>()
            for folder in [home.appendingPathComponent("Applications"),URL(fileURLWithPath:"/Applications")] {
                let apps=(try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil,options:.skipsHiddenFiles)) ?? []
                for app in apps where app.pathExtension=="app" {
                    guard let bundle=Bundle(url:app),let id=bundle.bundleIdentifier,
                          id.hasPrefix("com.apple.Safari.WebApp."),UUID(uuidString:String(id.dropFirst("com.apple.Safari.WebApp.".count))) != nil,
                          let manifest=bundle.object(forInfoDictionaryKey:"WKManifestURL") as? String,
                          let url=URL(string:manifest),url.host?.lowercased()=="web.whatsapp.com",url.scheme=="https" else {continue}
                    ids.insert(id)
                }
            }
            try ids.sorted().joined(separator:"\n").write(toFile:webFile,atomically:false,encoding:.utf8)
            print("WhatsApp Safari web apps found: \(ids.count)")
        }
        guard SecureEnclave.isAvailable else {throw Failure("This installation needs Secure Enclave")}
        let fm=FileManager.default
        try fm.createDirectory(at:support,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let ctx=LAContext()
        ctx.interactionNotAllowed=true
        if !fm.fileExists(atPath:wrappedKeyURL.path) {
            guard !fm.fileExists(atPath:keyFile.path) else {throw Failure("Key missing. Refusing to replace it.")}
            if fm.fileExists(atPath:dbPath) {
                guard try DB(dbPath,readOnly:true).int("SELECT count(*) FROM entries")==0 else {throw Failure("Archive contains data. Refusing to replace key.")}
            }
            guard let acl=SecAccessControlCreateWithFlags(nil,kSecAttrAccessibleWhenUnlockedThisDeviceOnly,[.privateKeyUsage,.userPresence],nil) else {throw Failure("No access control")}
            let key=try SecureEnclave.P256.KeyAgreement.PrivateKey(accessControl:acl)
            try key.dataRepresentation.write(to:wrappedKeyURL,options:.withoutOverwriting)
        }
        let key=try SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation:Data(contentsOf:wrappedKeyURL),authenticationContext:ctx)
        if !fm.fileExists(atPath:keyFile.path) {
            try key.publicKey.x963Representation.write(to:keyFile,options:.withoutOverwriting)
        }
        guard try Data(contentsOf:keyFile)==key.publicKey.x963Representation else {throw Failure("Key mismatch")}
        do {
            _=try key.sharedSecretFromKeyAgreement(with:P256.KeyAgreement.PrivateKey().publicKey)
            throw Failure("Unauthenticated key use was allowed")
        } catch let e as Failure {throw e}
        catch {print("Device key present. Unauthenticated key operation denied.")}
    }

