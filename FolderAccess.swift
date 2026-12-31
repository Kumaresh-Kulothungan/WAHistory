import Foundation
import Darwin

/// One app-scoped, read-only grant for the exact directory selected in NSOpenPanel.
/// Never follow a bookmark to a moved directory or fall back to a broader location.
final class FolderAccess {
    let folder:URL
    let file:URL
    private var active:URL?
    private var selected=false
    var hasAccess:Bool {active != nil || selected}
    private(set) var state="No saved grant"
    init(folder:URL,file:URL){self.folder=folder;self.file=file}
    deinit {active?.stopAccessingSecurityScopedResource()}
    private func exact(_ url:URL)->Bool {
        url.isFileURL && url.standardizedFileURL.path==folder.standardizedFileURL.path
    }
    private func save(_ url:URL)throws {
        let data=try url.bookmarkData(options:[.withSecurityScope,.securityScopeAllowOnlyReadAccess],
                                      includingResourceValuesForKeys:nil,relativeTo:nil)
        let tmp=file.deletingLastPathComponent().appendingPathComponent(".access-"+UUID().uuidString)
        defer {unlink(tmp.path)}
        try data.write(to:tmp,options:.withoutOverwriting)
        guard chmod(tmp.path,0o600)==0,rename(tmp.path,file.path)==0 else {throw Failure("Could not save grant")}
    }
    @discardableResult
    func accept(_ url:URL)->Bool {
        guard exact(url) else {state="Wrong folder";return false}
        selected=true
        let scope=url.startAccessingSecurityScopedResource()
        active?.stopAccessingSecurityScopedResource()
        active=scope ? url:nil
        do {
            try save(url)
            state="Saved"
            return true
        } catch {
            state="Session only (\((error as NSError).code))"
            return false
        }
    }
    @discardableResult
    func restore()->Bool {
        if active != nil {return true}
        guard FileManager.default.fileExists(atPath:file.path) else{return false}
        do {
            let fd=open(file.path,O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
            guard fd>=0 else {throw Failure("Cannot open saved grant")}
            let handle=FileHandle(fileDescriptor:fd,closeOnDealloc:true)
            defer {try? handle.close()}
            var info=stat()
            guard fstat(fd,&info)==0,info.st_uid==getuid(),(info.st_mode & S_IFMT)==S_IFREG,
                info.st_mode & 0o077==0,info.st_size>0,info.st_size<=1024*1024,
                let bytes=try handle.read(upToCount:Int(info.st_size)) else {throw Failure("Invalid grant")}
            var stale=false
            let url=try URL(resolvingBookmarkData:bytes,options:[.withSecurityScope,.withoutUI,.withoutMounting],
                            relativeTo:nil,bookmarkDataIsStale:&stale)
            guard exact(url),url.startAccessingSecurityScopedResource() else {throw Failure("Folder grant unavailable")}
            active=url
            state="Restored"
            if stale {
                do {try save(url);state="Renewed"}
                catch {state="Restored, renewal needed"}
            }
            return true
        } catch {
            state="Saved grant unavailable (\((error as NSError).code))"
            return false
        }
    }
}
