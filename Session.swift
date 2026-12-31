import SwiftUI
import AppKit
import LocalAuthentication

@MainActor final class Session:ObservableObject {
    @Published private(set) var decryptor:Decryptor?
    @Published private(set) var busy=false
    @Published private(set) var warning=""
    private var context:LAContext?
    private var monitor:Any?
    private var lastInput=ProcessInfo.processInfo.systemUptime
    private var generation=UUID()
    private var lastUnlock=Date.distantPast
    func lock() {
        generation=UUID()
        context?.invalidate()
        context=nil
        busy=false
        decryptor=nil
        if let monitor {NSEvent.removeMonitor(monitor);self.monitor=nil}
    }
    func checkTimeout() {
        guard decryptor != nil else{return}
        if !NSApp.isActive || ProcessInfo.processInfo.systemUptime-lastInput>=Double(lockInterval()) || Date().timeIntervalSince(lastUnlock)>=900 {
            lock()
        }
    }
    func authenticate() {
        guard !busy && decryptor==nil else {return}
        let ctx=LAContext()
        ctx.localizedReason="Unlock your local WhatsApp notification history"
        ctx.touchIDAuthenticationAllowableReuseDuration=0
        warning=""
        let attempt=UUID()
        generation=attempt
        context=ctx
        busy=true
        Task {
            do {
                let ok=try await ctx.evaluatePolicy(.deviceOwnerAuthentication,localizedReason:ctx.localizedReason)
                guard ok,attempt==generation else{return}
                let opened=try await Task.detached { try unlock(ctx) }.value
                guard attempt==generation else {return}
                // An authentication sheet may still be closing.
                for _ in 0..<15 where !NSApp.isActive {
                    try await Task.sleep(nanoseconds:100_000_000)
                }
                guard attempt==generation else{return}
                guard NSApp.isActive else {lock();return}
                busy=false
                lastInput=ProcessInfo.processInfo.systemUptime
                lastUnlock=Date()
                monitor=NSEvent.addLocalMonitorForEvents(matching:[.keyDown,.leftMouseDown,.rightMouseDown,.scrollWheel]) { [weak self] event in
                    self?.checkTimeout()
                    self?.lastInput=ProcessInfo.processInfo.systemUptime
                    return event
                }
                decryptor=opened
            } catch {
                guard attempt==generation else{return}
                lock()
                warning="Couldn’t unlock. Authenticate again on this Mac."
            }
        }
    }
}

struct Gate:View {
    @StateObject private var session=Session()
    @State private var welcomed=FileManager.default.fileExists(atPath:support.appendingPathComponent("welcome-shown").path)
    @State private var info=false
    @State private var coverage=false
    @State private var updates=false
    @State private var nextUpdatePoll=Date.distantPast
    @State private var storageError=false
    func start() {
        do {
            try Data().write(to:support.appendingPathComponent("welcomed"),options:.atomic)
            try Data().write(to:support.appendingPathComponent("welcome-shown"),options:.atomic)
            welcomed=true
            check()
            if !exists(support.appendingPathComponent("db2.bookmark")) {requestFolder()}
        } catch { storageError=true }
    }
    @State private var status="Checking reader…"
    private let tick=Timer.publish(every:1,on:.main,in:.common).autoconnect()
    @State private var lastCheck=Date.distantPast
    private func check(){
        lastCheck=Date()
        guard let data=try? Data(contentsOf:statusURL),
              let h=try? JSONDecoder().decode(Health.self,from:data),
              Date().timeIntervalSince1970-h.checked<130, h.pid>1, kill(h.pid,0)==0 else {
            status="Reader offline · capture off";return
        }
        switch h.state {
        case "Running": status=h.watching ? "Listening" : "Checking periodically"
        case let state where state.contains("SQLite 23") || state.contains("access needed"): status="Capture off · reader needs permission"
        case "Paused": status="Capture paused"
        case "Waiting for setup": status="Waiting for setup"
        default: status="Capture off · reader unavailable"
        }
    }
    var body:some View {
        Group {
            if !welcomed {
                Welcome(action:start,label:"Choose folder…").alert("Unable to save setup",isPresented:$storageError){Button("OK"){}}
            } else if coverage {
                Coverage(status:status,done:{coverage=false})
            } else if info {
                Welcome(action:{info=false},label:"Done")
            } else if let key=session.decryptor {
                ViewHistory(decryptor:key,lock:session.lock)
            } else {
                VStack(spacing:18) {
                    Spacer()
                    VStack(spacing:16) {
                    Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:96,height:96)
                    VStack(spacing:6) {
                        Text("WhatsApp history").font(.title.bold())
                        Text("Unlock with Touch ID or your Mac password.").foregroundStyle(.secondary)
                    }
                    Button(session.busy ? "Authenticating…" : "Unlock history"){session.authenticate()}
                        .buttonStyle(.borderedProminent).tint(ChatStyle().accent).controlSize(.large).keyboardShortcut(.defaultAction).disabled(session.busy)
                    HStack(spacing:18){
                        Button("Privacy & source code"){info=true}
                        Button("Reduce missed previews"){coverage=true}
                        Button("Updates…"){updates=true}
                    }.buttonStyle(.link)
                    if status.contains("permission") {
                        Text("The reader needs the db2 folder. We’ll open it for you.").font(.callout)
                        Button("Choose folder…",action:requestFolder)
                    } else if status.contains("offline") {
                        Button("Start reader",action:openReader)
                    }
                    if !session.warning.isEmpty {Text(session.warning).font(.callout).foregroundStyle(.secondary)}
                    }.padding(.horizontal,42).padding(.vertical,30).chrome(radius:32)
                    Spacer()
                    Divider()
                    HStack {
                        Label(status,systemImage:"waveform.path.ecg")
                        Spacer()
                        Label("Encrypted on this Mac",systemImage:"lock.fill")
                    }.font(.callout).foregroundStyle(.secondary).padding(.horizontal,18).padding(.bottom,14)
                }
            }
        }
        .frame(minWidth:720,minHeight:450)
        .archiveBackground()
        .sheet(isPresented:$updates){UpdatesPane()}
        .onAppear {check()}
        .onReceive(tick){_ in
            session.checkTimeout()
            if Date().timeIntervalSince(lastCheck)>5 {check()}
            if welcomed && NSApp.isActive && Date()>=nextUpdatePoll {
                nextUpdatePoll=Date().addingTimeInterval(3600)
                UpdateControls.check(manual:false)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in nextUpdatePoll = .distantPast}
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.willResignActiveNotification)){_ in if session.decryptor != nil {session.lock()} }
        .onReceive(NotificationCenter.default.publisher(for:NSWindow.willMiniaturizeNotification)){_ in session.lock()}
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.willHideNotification)){_ in session.lock()}
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.willSleepNotification)){_ in session.lock()}
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.screensDidSleepNotification)){_ in session.lock()}
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.sessionDidResignActiveNotification)){_ in session.lock()}
        .onReceive(DistributedNotificationCenter.default().publisher(for:Notification.Name("com.apple.screenIsLocked"))){_ in session.lock()}
    }
}
