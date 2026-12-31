import SwiftUI
import AppKit
import SQLite3

struct ViewHistory:View {
    let decryptor:Decryptor
    let lock:()->Void
    @State private var rows=[Preview]()
    @State private var health:Health?
    @State private var issue=""
    @State private var days=30
    @State private var proposed=30
    @State private var settings=false
    @State private var showMenu=false
    @State private var paused=false
    @State private var login=true
    @State private var seconds=60
    @State private var settingsError=""
    @State private var style=ChatStyle.load()
    @State private var draft=ChatStyle()
    @State private var appearance=false
    @State private var showUpdates=false
    func showSettings(){
        draft=style
        proposed=days
        showMenu=exists(menuFlag)
        paused=exists(pausedFlag)
        login=exists(jobURL)
        seconds=lockInterval()
        settingsError=""
        settings=true
    }
    @State private var confirm=false
    @State private var version:Date?
    @State private var stale=false
    @Environment(\.scenePhase) private var phase
    private let timer=Timer.publish(every:3,on:.main,in:.common).autoconnect()
    private var needsAccess:Bool {
        health?.state.contains("SQLite 23")==true || health?.state.contains("access needed")==true
    }
    private var status:String {
        if !issue.isEmpty {return issue}
        if stale {return "Reader offline"}
        if needsAccess {return "Notification Centre access needed"}
        if health?.state=="Running" {return health?.watching==true ? "Listening" : "Checking periodically"}
        return health?.state ?? "Checking reader…"
    }
    func load(_ force:Bool=false){
        health=(try? Data(contentsOf:statusURL)).flatMap{try? JSONDecoder().decode(Health.self,from:$0)}
        stale=health.map{ Date().timeIntervalSince1970-$0.checked>130 || kill($0.pid,0) != 0 } ?? true
        do {
            let date=try FileManager.default.attributesOfItem(atPath:dbPath)[.modificationDate] as? Date
            guard force || version != date || !issue.isEmpty else {return}
            let db=try DB(dbPath,readOnly:true)
            days=try db.days()
            var result=[Preview]()
            try db.run("SELECT id,received,sealed FROM entries WHERE received>=? ORDER BY received DESC,id DESC",[Date().timeIntervalSince1970-Double(days)*86400]){ result.append(try Preview($0,decryptor)) }
            rows=result
            version=date
            issue=""
        } catch {rows=[];issue="Archive could not be decrypted"}
    }
    func save(){
        do {
            if appearance && proposed==days && login==exists(jobURL) && showMenu==exists(menuFlag) && paused==exists(pausedFlag) && seconds==lockInterval() {
                draft.save()
                style=draft
                settings=false
                return
            }
            if login != exists(jobURL) {
                try FileManager.default.moveItem(at:login ? disabledJob:jobURL,to:login ? jobURL:disabledJob)
            }
            try setFlag(menuFlag,showMenu)
            try setFlag(pausedFlag,paused)
            UserDefaults.standard.set(seconds,forKey:"lockInterval")
            DistributedNotificationCenter.default().postNotificationName(Notification.Name("local.wahistory.prefs"),object:nil,userInfo:nil,deliverImmediately:true)
            let db=try DB(dbPath)
            try db.run("PRAGMA secure_delete=ON")
            try db.transaction {
                try db.run("UPDATE policy SET days=? WHERE id=1",[proposed])
                try db.prune(Date().timeIntervalSince1970-Double(proposed)*86400)
            }
            draft.save()
            style=draft
            settings=false

            load(true)
        } catch {settingsError="Some settings could not be saved. Reopen settings and check."}
    }
    var body:some View {
        ChatBrowser(rows:rows,status:status,days:days,healthy:health?.state=="Running" && !stale && issue.isEmpty,lock:lock,settings:showSettings)
        .environment(\.chatStyle,style).tint(style.accent)
        .onAppear{load(true)}
        .onReceive(timer){_ in if phase == .active {load()}}
        .onChange(of:phase){_,p in if p == .active {load(true)}}
        .sheet(isPresented:$settings){
            VStack(spacing:14){
                Picker("Settings",selection:$appearance){
                    Text("General").tag(false)
                    Text("Appearance").tag(true)
                }.pickerStyle(.segmented).labelsHidden().frame(width:290)
                if appearance {AppearancePane(draft:$draft)} else {
                Form {
                    Section("Reader") {
                        LabeledContent("Status",value:status)
                        if let h=health {
                            if let access=h.folderAccess {LabeledContent("Folder access",value:access)}
                            LabeledContent("Last check",value:Date(timeIntervalSince1970:h.checked).formatted(date:.abbreviated,time:.standard))
                            if h.state=="Running" {
                                LabeledContent("Decoded in Notification Centre",value:"\(h.decoded) of \(h.current)")
                            }
                        }
                        if needsAccess { Button("Choose folder…",action:requestFolder) } else if stale { Button("Start reader",action:openReader) }
                        Toggle("Start reader at login",isOn:$login)
                        Toggle("Show menu bar icon",isOn:$showMenu)
                        Toggle("Pause capture",isOn:$paused)
                        Text("The reader works with the icon hidden. Login changes take effect next session. Resuming can import previews still in Notification Centre.").font(.caption).foregroundStyle(.secondary)
                    }
                    Section("Privacy") {
                        Picker("Lock after inactivity",selection:$seconds) {
                            Text("30 seconds").tag(30)
                            Text("1 minute").tag(60)
                            Text("2 minutes").tag(120)
                            Text("5 minutes").tag(300)
                        }
                        LabeledContent("Keep previews for") {
                            TextField("Days",value:$proposed,format:.number.grouping(.never)).frame(width:62)
                            Stepper("days",value:$proposed,in:1...3650)
                        }
                        Text("History also locks when you leave the app. You can keep previews for 1–3650 days.").font(.caption).foregroundStyle(.secondary)
                    }
                }.formStyle(.grouped)
                }
                if !settingsError.isEmpty {Text(settingsError).foregroundStyle(.red)}
                HStack {
                    Button("View source",action:showSource)
                    Button("Refresh"){load(true)}
                    Button("Updates…"){showUpdates=true}.sheet(isPresented:$showUpdates){UpdatesPane()}
                    Spacer()
                    Button("Cancel"){settings=false}.keyboardShortcut(.cancelAction)
                    Button("Save"){if proposed<days {confirm=true} else {save()}}.disabled(!(1...3650).contains(proposed)).keyboardShortcut(.defaultAction)
                }.padding(.horizontal,20)
            }.padding(.vertical,20).frame(width:525,height:600).tint(draft.accent).alert("Remove previews older than \(proposed) days?",isPresented:$confirm) {
                Button("Remove and save",role:.destructive){save()}
                Button("Cancel",role:.cancel){}
            } message:{Text("This permanently deletes older previews from this archive.")}
        }
    }
}
final class AppDelegate:NSObject,NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {true}
}
@main struct HistoryApp:App {
    init(){umask(0o077);confine()}
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    var body:some Scene {
        Window("WA History",id:"main"){Gate()}.defaultSize(width:935,height:650)
        .commands {CommandGroup(after:.appInfo){Button("Check for Updates on GitHub…"){UpdateControls.check(manual:true)}}}
    }
}
