import Foundation
import Dispatch
import Darwin
import CryptoKit
#if !FIXTURE
import AppKit
#endif

let sourcePath=home.appendingPathComponent("Library/Group Containers/group.com.apple.usernoted/db2/db").path
final class Reader {
    let writer:Writer
    init(writer:Writer){self.writer=writer}
    var monitors=[String:DispatchSourceFileSystemObject]()
    var pending=false, retry=false
    var signalMonitor:DispatchSourceSignal?
    var previous:Health?
    #if !FIXTURE
    let grant=FolderAccess(folder:URL(fileURLWithPath:sourcePath).deletingLastPathComponent(),
                           file:support.appendingPathComponent("db2.bookmark"))
    #endif
    var lastPrune=0.0, lastDays=0
    lazy var timer=DispatchSource.makeTimerSource(queue:.main)
    func monitor(_ path:String) {
        guard monitors[path]==nil else {return}
        let fd=open(path,O_EVTONLY | O_CLOEXEC)
        guard fd >= 0 else {return}
        let src=DispatchSource.makeFileSystemObjectSource(fileDescriptor:fd,eventMask:[.write,.extend,.delete,.rename,.revoke],queue:.main)
        src.setEventHandler { [weak self,weak src] in
            guard let self=self,let src=src else {return}
            if !src.data.intersection([.delete,.rename,.revoke]).isEmpty {
                self.monitors.removeValue(forKey:path)?.cancel()
            }
            self.schedule()
        }
        src.setCancelHandler{close(fd)}
        monitors[path]=src
        src.resume()
    }
    func schedule(){
        if pending {return}
        pending=true
        DispatchQueue.main.asyncAfter(deadline:.now()+0.045) {
            self.pending=false
            self.scan()
        }
    }
    func scan(){
        autoreleasepool {
            var h=Health()
            #if !FIXTURE
            if !exists(pausedFlag),previous?.state != "Running",exists(grant.file) { grant.restore() }
            h.folderAccess=grant.state
            #endif
            do {
                let a=try DB(dbPath)
                try a.run("PRAGMA secure_delete=ON")
                if lastDays==0 {try a.setup()}
                let days=try a.days()
                let cutoff=h.checked-Double(days)*86400
                if days != lastDays || h.checked-lastPrune>=300 {
                    try a.transaction {try a.prune(cutoff)}
                    lastPrune=h.checked; lastDays=days
                }
                #if !FIXTURE
                if !FileManager.default.fileExists(atPath:support.appendingPathComponent("welcomed").path) {
                    h.state="Waiting for setup"
                } else if !grant.hasAccess {
                    // Never probe a protected file at login without a restored grant.
                    h.state="Notification Centre access needed"
                } else {
                    h.state="Ready"
                }
                #else
                h.state="Ready"
                #endif
                if exists(pausedFlag){h.state="Paused"}
                if h.state=="Ready" {
                do {
                    for path in [sourcePath+"-wal",sourcePath,(sourcePath as NSString).deletingLastPathComponent] { monitor(path) }
                    h.watching=monitors[sourcePath] != nil && monitors[sourcePath+"-wal"] != nil
                    try collect(sourcePath,into:a,cutoff:cutoff,health:&h,writer:writer)
                    h.state="Running"
                } catch {
                    h.state=access(sourcePath,R_OK)==0 ? "Notification Centre • \(error)" : "Notification Centre access needed"
                }
                }
            } catch { h.state="Archive • \(error)" }
            if h.state != "Running" && previous?.state != h.state && !retry {
                retry=true
                DispatchQueue.main.asyncAfter(deadline:.now()+2){self.retry=false;self.scan()}
            }
            if let old=previous, h.checked-old.checked<55, h.state==old.state,h.folderAccess==old.folderAccess,
               h.current==old.current,h.decoded==old.decoded,h.lastMatch==old.lastMatch,
               h.watching==old.watching,h.sources==old.sources,h.fields==old.fields { return }
            do {
                let tmp=support.appendingPathComponent(".status-"+UUID().uuidString)
                try JSONEncoder().encode(h).write(to:tmp,options:.withoutOverwriting)
                if rename(tmp.path,statusURL.path) != 0 {unlink(tmp.path);throw Failure("Status unavailable")}
                previous=h
            } catch {
                #if FIXTURE
                fputs("status failure \(error) • \(h.state)\n",stderr)
                #endif
            }
        }
    }
    func start(){
        scan()
        timer.schedule(deadline:.now()+15,repeating:30,leeway:.seconds(3))
        timer.setEventHandler{self.scan()}
        timer.resume()
        signal(SIGUSR1,SIG_IGN)
        let wake=DispatchSource.makeSignalSource(signal:SIGUSR1,queue:.main)
        wake.setEventHandler{self.scan()}
        wake.resume()
        signalMonitor=wake
        #if FIXTURE
        dispatchMain()
        #endif
    }
}
#if !FIXTURE
final class AccessDelegate:NSObject,NSApplicationDelegate {
    let reader:Reader
    init(_ writer:Writer) {reader=Reader(writer:writer)}
    var started=false
    var choosing=false
    let setupOnly=CommandLine.arguments.contains("--authorize-folder")
    var icon:NSStatusItem?
    var preferenceListener:Any?
    @objc func openViewer(){
        NSWorkspace.shared.openApplication(at:home.appendingPathComponent("Applications/WA History.app"),configuration:.init())
    }
    @objc func hideMenu(){
        try? setFlag(menuFlag,false)
        updateMenu()
    }
    func updateMenu(){
        if exists(menuFlag) && icon==nil {
            let bar=NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
            bar.button?.image=NSImage(systemSymbolName:"clock.arrow.circlepath",accessibilityDescription:"WA History")
            let menu=NSMenu()
            for (title,action) in [("Open WA History",#selector(openViewer)),("Check notification access…",#selector(chooseFolder)),("Hide menu bar icon",#selector(hideMenu))] {
                let item=NSMenuItem(title:title,action:action,keyEquivalent:"")
                item.target=self
                menu.addItem(item)
            }
            bar.menu=menu
            icon=bar
        }
        if !exists(menuFlag),let item=icon {
            NSStatusBar.system.removeStatusItem(item)
            icon=nil
        }
    }
    @objc func chooseFolder(){
        guard started && !choosing else {return}
        choosing=true
        let folder=URL(fileURLWithPath:sourcePath).deletingLastPathComponent()
        let panel=NSOpenPanel()
        panel.title="WA History Reader"
        panel.message="Choose Notification Centre’s db2 folder once. Save a read-only bookmark on this Mac so capture can resume automatically at login."
        panel.prompt="Allow and remember"
        panel.canChooseDirectories=true
        panel.canChooseFiles=false
        panel.canCreateDirectories=false
        panel.allowsMultipleSelection=false
        panel.directoryURL=folder
        NSApp.activate(ignoringOtherApps:true)
        panel.begin { [weak self] response in
            guard let self=self else{return}
            self.choosing=false
            if response == .OK, let url=panel.url {
                if !self.reader.grant.accept(url) {
                    let alert=NSAlert()
                    alert.messageText="Couldn’t remember this folder"
                    alert.informativeText=self.reader.grant.state == "Wrong folder" ? "Choose the db2 folder shown by WA History. No access was saved." : "macOS could not save read-only access. Open WA History and choose the folder again when ready. Leave Full Disk Access off."
                    alert.runModal()
                }
                if !self.setupOnly {self.reader.schedule()}
                else {
                    DistributedNotificationCenter.default().postNotificationName(Notification.Name("local.wahistory.prefs"),object:nil,userInfo:nil,deliverImmediately:true)
                }
            }
            if self.setupOnly {NSApp.terminate(nil)}
        }
    }
    func requestAccess() {
        if started {reader.schedule();return}
        guard FileManager.default.fileExists(atPath:support.appendingPathComponent("welcomed").path) else {
            var h=Health()
            h.state="Waiting for setup"
            try? JSONEncoder().encode(h).write(to:statusURL,options:.atomic)
            DispatchQueue.main.asyncAfter(deadline:.now()+3){self.requestAccess()}
            return
        }
        started=true
        // A grant may be unavailable while the login keychain is starting.
        // Restore it silently before any source access, then confine all monitoring.
        if !exists(pausedFlag) {reader.grant.restore()}
        confine(source:sourcePath)
        reader.start()
        updateMenu()
        preferenceListener=DistributedNotificationCenter.default().addObserver(forName:Notification.Name("local.wahistory.prefs"),object:nil,queue:.main){ [weak self] _ in
            self?.updateMenu()
            self?.reader.schedule()
        }
    }
    func applicationDidFinishLaunching(_ notification:Notification) {
        if setupOnly {
            started=true
            confine(source:sourcePath)
            DispatchQueue.main.async {self.chooseFolder()}
        } else {
            DispatchQueue.main.async {self.requestAccess()}
        }
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {
        if !started {requestAccess()}
        if started && !reader.grant.hasAccess {chooseFolder()}
        return true
    }
}
#endif
@main enum Main {
    static func main() throws {
        umask(0o077)
        signal(SIGUSR1,SIG_IGN)
        try FileManager.default.createDirectory(at:support,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        var dir=support
        var values=URLResourceValues()
        values.isExcludedFromBackup=true
        try? dir.setResourceValues(values)
        #if FIXTURE
        let writer=try Writer(to:P256.KeyAgreement.PrivateKey().publicKey)
        confine(source:sourcePath)
        Reader(writer:writer).start()
        #else
        _=webApps.count
        let writer=try Writer(to:recipient())
        if CommandLine.arguments.contains("--verify-folder") {
            let probe=Reader(writer:writer)
            guard probe.grant.restore() else {print(probe.grant.state);exit(1)}
            confine(source:sourcePath)
            do {
                let db=try DB(sourcePath,readOnly:true)
                guard try db.int("SELECT count(*) FROM sqlite_master WHERE type='table' AND name IN ('app','record')")==2 else {exit(2)}
                print("Restored read-only bookmark and confirmed Notification Centre schema.")
                return
            } catch {print("Read-only probe failed:",error);exit(3)}
        }
        let app=NSApplication.shared
        let delegate=AccessDelegate(writer)
        app.setActivationPolicy(.accessory)
        app.delegate=delegate
        withExtendedLifetime(delegate){app.run()}
        #endif
    }
}
