import SwiftUI
import AppKit
import Security

private let apps=home.appendingPathComponent("Applications")
private let readerName="WA History Reader.app"
private let viewerName="WA History.app"
private let label="local.wahistory.reader"
private let domain="gui/\(getuid())"
private let grant=support.appendingPathComponent("db2.bookmark")
private let helpers=Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers")
private let components=[(viewerName,"local.wahistory.viewer"),(readerName,label)]
private let fm=FileManager.default

private func launchctl(_ args:String...)throws ->Bool {
    let p=Process()
    p.executableURL=URL(fileURLWithPath:"/bin/launchctl")
    p.arguments=args
    p.standardOutput=FileHandle.nullDevice
    p.standardError=FileHandle.nullDevice
    try p.run()
    p.waitUntilExit()
    return p.terminationStatus==0
}
private func validate(_ url:URL,_ id:String)throws {
    guard url.resolvingSymlinksInPath().standardizedFileURL.path == url.standardizedFileURL.path,
          Bundle(url:url)?.bundleIdentifier==id else {throw Failure("An app with the same name already exists. No apps were replaced.")}
}
private func checkSignature(_ url:URL)throws {
    var code:SecStaticCode?
    guard SecStaticCodeCreateWithPath(url as CFURL,[],&code)==errSecSuccess,let code,
          SecStaticCodeCheckValidity(code,SecCSFlags(rawValue:kSecCSCheckAllArchitectures),nil)==errSecSuccess else {
        throw Failure("This copy failed its integrity check. Download a fresh copy from the project.")
    }
}
private func install()throws {
    guard getuid() != 0 else {throw Failure("Open the installer as your regular Mac user.")}
    try checkSignature(Bundle.main.bundleURL)
    for directory in [apps,support,jobURL.deletingLastPathComponent()] {
        try fm.createDirectory(at:directory,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        guard directory.resolvingSymlinksInPath().standardizedFileURL.path==directory.standardizedFileURL.path else {throw Failure("Use local folders for installation.")}
    }
    let stage=apps.appendingPathComponent(".wahistory-"+UUID().uuidString)
    try fm.createDirectory(at:stage,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
    var keep=false
    defer {if !keep {try? fm.removeItem(at:stage)}}
    for (name,id) in components {
        let dest=apps.appendingPathComponent(name)
        if exists(dest) {try validate(dest,id)}
        let next=stage.appendingPathComponent(name)
        try fm.copyItem(at:helpers.appendingPathComponent(name),to:next)
        try validate(next,id)
        try checkSignature(next)
    }
    let executable=apps.appendingPathComponent(readerName+"/Contents/MacOS/WA History Reader").path
    let plist:[String:Any]=["Label":label,"ProgramArguments":[executable],"KeepAlive":true,"RunAtLoad":true,
        "ThrottleInterval":10,"ProcessType":"Interactive","LimitLoadToSessionType":"Aqua"]
    let bytes=try PropertyListSerialization.data(fromPropertyList:plist,format:.xml,options:0)
    let login = !exists(disabledJob)
    let destJob=login ? jobURL:disabledJob
    let old=exists(destJob) ? try Data(contentsOf:destJob):nil
    if let old {
        guard let parsed=try PropertyListSerialization.propertyList(from:old,format:nil) as? [String:Any],
              parsed["Label"] as? String == label,parsed["ProgramArguments"] as? [String] == [executable] else {
            throw Failure("A conflicting login item exists. Installation stopped.")
        }
    }
    let web=stage.appendingPathComponent("WebApps.txt")
    try prepareDevice(webFile:web.path)
    try Data(contentsOf:web).write(to:support.appendingPathComponent("WebApps.txt"),options:.atomic)
    for flag in ["welcome-shown","welcomed"] {try setFlag(support.appendingPathComponent(flag),true)}
    let loaded=try launchctl("print",domain+"/"+label)
    if loaded {
        guard try launchctl("bootout",domain+"/"+label) else {throw Failure("Couldn’t stop the previous reader. Please try again.")}
    }
    var replaced=[URL](),saved=[(URL,URL)]()
    do {
        for (name,id) in components {
            let dest=apps.appendingPathComponent(name)
            for app in NSRunningApplication.runningApplications(withBundleIdentifier:id) where app.bundleURL?.path==dest.path {
                if !app.isTerminated {_=app.terminate()}
                for _ in 0..<30 where !app.isTerminated {Thread.sleep(forTimeInterval:0.05)}
                guard app.isTerminated else {throw Failure("Close WA History before updating.")}
            }
            if exists(dest) {
                let previous=stage.appendingPathComponent("previous-"+name)
                try fm.moveItem(at:dest,to:previous)
                saved.append((previous,dest))
            }
            try fm.moveItem(at:stage.appendingPathComponent(name),to:dest)
            replaced.append(dest)
        }
        try bytes.write(to:destJob,options:.atomic)
        if login {
            guard try launchctl("bootstrap",domain,jobURL.path) else {throw Failure("Couldn’t start the login item. Check Login Items in System Settings.")}
        }
    } catch {
        do {
            for dest in replaced {try fm.removeItem(at:dest)}
            for (from,to) in saved {try fm.moveItem(at:from,to:to)}
            if let old {try old.write(to:destJob,options:.atomic)} else if exists(destJob) {try fm.removeItem(at:destJob)}
            if loaded,login {_=try launchctl("bootstrap",domain,jobURL.path)}
        } catch {keep=true;throw Failure("Recovery files are in "+stage.path)}
        throw error
    }
}

struct Setup:View {
    @State private var busy=false
    @State private var issue=""
    private let existing=exists(grant)
    func run(){
        busy=true
        issue=""
        Task {
            do {
                try await Task.detached {try install()}.value
                if exists(disabledJob) {
                    let quiet=NSWorkspace.OpenConfiguration()
                    quiet.activates=false
                    _=try await NSWorkspace.shared.openApplication(at:apps.appendingPathComponent(readerName),configuration:quiet)
                }
                _=try await NSWorkspace.shared.openApplication(at:apps.appendingPathComponent(viewerName),configuration:.init())
                if !exists(grant) {
                    let config=NSWorkspace.OpenConfiguration()
                    config.createsNewApplicationInstance=true
                    config.arguments=["--authorize-folder"]
                    _=try await NSWorkspace.shared.openApplication(at:apps.appendingPathComponent(readerName),configuration:config)
                }
                NSApp.terminate(nil)
            } catch {
                issue=(error as? Failure)?.description ?? error.localizedDescription
                busy=false
            }
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:19) {
            HStack {
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:78,height:78)
                VStack(alignment:.leading,spacing:4) {
                    Text("WA History").font(.largeTitle.bold())
                    Text("Your WhatsApp previews, saved on this Mac.").foregroundStyle(.secondary)
                }
            }
            Label("The reader starts at login and keeps previews for 30 days by default. You can change both settings. Hidden or short-lived alerts may be missed.",systemImage:"clock.arrow.circlepath")
            Label("Names and text are encrypted. Unlock with Touch ID or your Mac password. Timestamps remain visible. No cloud sync or tracking. Optional GitHub update checks are off by default.",systemImage:"lock.shield")
            Label(existing ? "Your archive, preferences and saved folder approval stay in place. Check the reader status after the update." : "Choose Allow and remember for the db2 folder. This gives read-only access to the shared notification store. Only WhatsApp previews are saved. Leave Full Disk Access off.",systemImage:"folder")
            Label("Open source. Review or change the code any time. Use only with your own accounts.",systemImage:"chevron.left.forwardslash.chevron.right")
            Divider()
            HStack {
                Button("View source"){NSWorkspace.shared.open(helpers.appendingPathComponent(viewerName+"/Contents/Resources/Source"))}
                Spacer()
                if busy {ProgressView().controlSize(.small)}
                Button(existing ? "Update WA History":"Install & choose folder…",action:run).keyboardShortcut(.defaultAction).disabled(busy)
            }.controlSize(.large)
        }.lineSpacing(2).fixedSize(horizontal:false,vertical:true).padding(28).frame(width:495)
            .alert("Setup needs attention",isPresented:Binding(get:{!issue.isEmpty},set:{if !$0 {issue=""}})){Button("OK"){}} message:{Text(issue)}
    }
}
final class SetupDelegate:NSObject,NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {true}
}
@main struct SetupApp:App {
    init(){umask(0o077)}
    @NSApplicationDelegateAdaptor(SetupDelegate.self) var delegate
    var body:some Scene {Window("Install WA History",id:"setup"){Setup()}.windowResizability(.contentSize)}
}
