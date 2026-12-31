import SwiftUI
import AppKit
func requestFolder() {
    let config=NSWorkspace.OpenConfiguration()
    config.createsNewApplicationInstance=true
    config.arguments=["--authorize-folder"]
    NSWorkspace.shared.openApplication(at:home.appendingPathComponent("Applications/WA History Reader.app"),configuration:config)
}
func openReader(){
    NSWorkspace.shared.openApplication(at:home.appendingPathComponent("Applications/WA History Reader.app"),configuration:.init())
}
func lockInterval()->Int {
    let n=UserDefaults.standard.integer(forKey:"lockInterval")
    return [30,60,120,300].contains(n) ? n:60
}

func showSource(){
    if let folder=Bundle.main.resourceURL?.appendingPathComponent("Source"){
        NSWorkspace.shared.open(folder)
    }
}
struct Welcome:View {
    let action:()->Void
    let label:String
    func row(_ symbol:String,_ title:String,_ detail:String)->some View {
        HStack(alignment:.top,spacing:14){
            Image(systemName:symbol).font(.title3.weight(.medium)).foregroundStyle(ChatStyle().accent).frame(width:28,height:24)
            VStack(alignment:.leading,spacing:3){
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true).lineSpacing(1)
            }
            Spacer(minLength:0)
        }
    }
    var body:some View {
        ScrollView {
            VStack(spacing:17){
                HStack(spacing:12){
                    Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:74,height:74)
                    VStack(alignment:.leading,spacing:4){
                        Text("Welcome to WA History").font(.title.bold())
                        Text("A private archive of WhatsApp previews.").foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                row("macbook","Your history stays on this Mac","No sign-in, cloud sync, ads or analytics. The reader runs at login and keeps previews for 30 days by default. You can change that any time.")
                row("lock.shield","You control access","Names and message text are encrypted. Unlock with Touch ID or your Mac password. Times stay visible for expiry. History locks when you switch apps or after a minute of inactivity by default.")
                row("folder","One folder for the reader","We’ll open Notification Centre’s db2 folder for you. Click Allow and remember to save read-only access. The folder holds alerts from multiple apps. Only WhatsApp previews are saved. No Full Disk Access is needed.")
                row("eye.slash","Some messages can be missed","Hidden previews, muted chats or messages removed too quickly may leave no text. A saved preview can outlast a deletion. Highlights depend on a matching deletion notice.")
                row("chevron.left.forwardslash.chevron.right","Open source","Read the code offline any time. Copy the Source folder to edit, build or share your own version. Use the archive only for accounts you control.")
                Divider()
                HStack{
                    Button("View source code",action:showSource)
                    Spacer()
                    Button(label,action:action).buttonStyle(.borderedProminent).tint(ChatStyle().accent).keyboardShortcut(.defaultAction)
                }.controlSize(.large)
            }.padding(26).frame(maxWidth:610).chrome(radius:28).padding(20).frame(maxWidth:.infinity)
        }.archiveBackground()
    }
}

struct Coverage:View {
    let status:String
    let done:()->Void
    func settings(_ id:String) {
        if let url=URL(string:"x-apple.systempreferences:"+id){NSWorkspace.shared.open(url)}
    }
    var body:some View{
        ScrollView {
            VStack(alignment:.leading,spacing:17) {
                Text("Reduce missed previews").font(.title.bold())
                Label(status,systemImage:"waveform.path.ecg").font(.headline)
                Group {
                    Text("1. Check reader access").bold()
                    Text("If blocked, open the reader and choose Allow and remember for the db2 folder only. The reader saves a read-only bookmark for future logins. Keep Full Disk Access off for both apps.")
                    Text("2. Allow each source").bold()
                    Text("In Notifications, allow WhatsApp, WhatsApp Web and web.whatsapp.com in Notification Centre. For Business, check Allow notifications from iPhone and WA Business. In Safari, allow web.whatsapp.com in Settings → Websites → Notifications.")
                    Text("3. Make previews available").bold()
                    Text("Turn on Show Preview in WhatsApp and unmute important chats. When Unlocked is safer on a work Mac. Always may show messages to anyone near the locked screen.")
                    Text("4. Review Focus and power").bold()
                    Text("Allow important apps in the Focus modes you use. Consider allowing notifications when the display sleeps. A sleeping or offline Mac can still miss alerts. Keep accounts linked and the reader enabled in Login Items.")
                }.fixedSize(horizontal:false,vertical:true)
                Text("No setting guarantees every message. Test with the chat in the background and confirm the preview appears here.").font(.callout).foregroundStyle(.secondary)
                HStack{
                    Button("Open reader",action:openReader)
                    Button("Notifications"){settings("com.apple.Notifications-Settings.extension")}
                    Button("Focus"){settings("com.apple.Focus-Settings.extension")}
                    Button("View source code",action:showSource)
                    Spacer()
                    Button("Done",action:done).keyboardShortcut(.defaultAction)
                }
            }.padding(26).frame(maxWidth:625,alignment:.leading).chrome(radius:26).padding(20).frame(maxWidth:.infinity)
        }.archiveBackground()
    }
}
