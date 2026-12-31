import SwiftUI

struct Avatar:View {
    @Environment(\.chatStyle) private var style
    let chat:Chat
    var size:CGFloat=39
    var body:some View {
        let colors:[Color]=[style.accent,.indigo,.orange,.purple,.mint,.teal,.pink,style.accent]
        let color=colors[chat.name.unicodeScalars.reduce(0){($0+Int($1.value))%colors.count}]
        Text(verbatim:chat.initials).font(.system(size:size*0.36,weight:.semibold,design:.rounded))
            .foregroundStyle(color).frame(width:size,height:size).background(color.opacity(0.15),in:Circle())
    }
}

struct ChatRow:View {
    @Environment(\.chatStyle) private var style
    let chat:Chat
    let selected:Bool
    var body:some View {
        HStack(spacing:10) {
            Avatar(chat:chat)
            VStack(alignment:.leading,spacing:5) {
                HStack {
                    Text(verbatim:chat.name).font(.headline).lineLimit(1)
                    Spacer(minLength:2)
                    Text(chat.last.time,format:Calendar.current.isDateInToday(chat.last.time) ? .dateTime.hour().minute() : .dateTime.month(.abbreviated).day()).font(.caption2).foregroundStyle(.secondary)
                }
                HStack(spacing:4) {
                    if chat.hasNotice {Image(systemName:"exclamationmark.circle.fill").foregroundStyle(.orange).help("Contains a deletion notice")}
                    Text(verbatim:chat.last.body.isEmpty ? "No preview" : chat.last.body).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    Spacer(minLength:0)
                }
                Text(chat.channel).font(.caption2).foregroundStyle(.secondary)
            }
        }.padding(10).background(selected ? style.accent.opacity(0.17) : .clear,in:RoundedRectangle(cornerRadius:12)).contentShape(Rectangle())
    }
}

struct MessageBubble:View {
    @Environment(\.chatStyle) private var style
    let message:Preview
    var body:some View {
        let warn=message.linked || message.notice
        HStack {
            VStack(alignment:.leading,spacing:6) {
                if warn {
                    Label(message.linked ? "Deleted · original preview" : "Deletion notice",systemImage:"exclamationmark.circle.fill")
                        .font(.caption.bold()).foregroundStyle(.orange)
                        .help("Based on notification text. WhatsApp chat status is unavailable.")
                }
                Text(verbatim:message.body.isEmpty ? "No message text supplied" : message.body)
                    .font(.system(size:style.size)).foregroundStyle(style.ink).lineSpacing(2).fixedSize(horizontal:false,vertical:true)
                Text(message.time,format:.dateTime.hour().minute().second()).foregroundStyle(.secondary).font(.caption2.monospacedDigit())
            }.padding(12)
             .background {BubbleSurface(warning:warn)}
            Spacer(minLength:30)
        }
    }
}

struct Conversation:View {
    let chat:Chat
    var body:some View {
        VStack(spacing:0){
            HStack {
                Avatar(chat:chat,size:36)
                VStack(alignment:.leading,spacing:3) {
                    Text(verbatim:chat.name).font(.title3.bold()).lineLimit(1)
                    Text("\(chat.channel)  ·  \(chat.messages.count) \(chat.messages.count==1 ? "preview" : "previews")").font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
            }.padding(.horizontal,16).frame(height:58).chrome(radius:22).padding(.horizontal,14).padding(.top,12)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:8) {
                        ForEach(chat.messages.indices,id:\.self) { i in
                            let p=chat.messages[i]
                            if i==0 || !Calendar.current.isDate(p.time,inSameDayAs:chat.messages[i-1].time) {
                                Text(p.time.formatted(date:.abbreviated,time:.omitted)).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                                    .frame(maxWidth:.infinity).padding(.vertical,8)
                            }
                            MessageBubble(message:p).id(p.id)
                        }
                    }.padding(.horizontal,20).padding(.bottom,18)
                }.defaultScrollAnchor(.bottom)
                 .onChange(of:chat.last.id){_,id in proxy.scrollTo(id,anchor:.bottom)}
            }.background {Wallpaper()}
        }
    }
}

struct ChatBrowser:View {
    let rows:[Preview]
    let status:String
    let days:Int
    let healthy:Bool
    let lock:()->Void
    let settings:()->Void
    @State private var search=""
    @State private var filter="All sources"
    @State private var deleted=false
    @State private var choice:String?
    var body:some View {
        let chats=Chat.groups(rows,search:search,channel:filter,deletions:deleted)
        let current=chats.first{$0.id==choice} ?? chats.first
        HStack(spacing:0){
            VStack(spacing:10){
                HStack{
                    Text("Chats").font(.title.bold())
                    Spacer()
                    HStack(spacing:15){
                    Button(action:lock){Image(systemName:"lock.fill")}.help("Lock history").keyboardShortcut("l")
                    Button(action:settings){Image(systemName:"gearshape")}.help("Settings and appearance").keyboardShortcut(",")
                    }.padding(.horizontal,13).frame(height:32).chrome(radius:18)
                }.buttonStyle(.borderless).font(.title3).padding(.top,16)
                HStack {
                    Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search chats and messages",text:$search).textFieldStyle(.plain).disableAutocorrection(true)
                    if !search.isEmpty {Button{search=""} label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain)}
                }.padding(.horizontal,12).frame(height:34).chrome(radius:17)
                HStack(spacing:6){
                    Picker("Source",selection:$filter) {
                        ForEach(["All sources","WhatsApp","Business","Safari"],id:\.self){Text($0)}
                    }.labelsHidden()
                    Toggle(isOn:$deleted){Label("Deleted",systemImage:"trash")}.toggleStyle(.button).tint(.orange)
                        .help("Only deletion notices and linked original previews")
                }.controlSize(.small)
                ScrollView{
                    LazyVStack(spacing:2){
                        ForEach(chats){chat in
                            Button {choice=chat.id} label:{ChatRow(chat:chat,selected:current?.id==chat.id)}.buttonStyle(.plain)
                        }
                    }
                }
                Divider()
                HStack(spacing:6) {
                    Circle().fill(healthy ? Color.green : .orange).frame(width:7,height:7)
                    Text(status).lineLimit(2)
                    Spacer()
                    Text("\(days)d").help("Retention")
                }.font(.caption).foregroundStyle(.secondary).padding(.bottom,12)
            }.padding(.horizontal,12).frame(width:290).background(Backdrop(material:.sidebar)).clipShape(RoundedRectangle(cornerRadius:22,style:.continuous)).overlay(RoundedRectangle(cornerRadius:22).stroke(.white.opacity(0.15))).padding(.leading,9).padding(.vertical,9)
            if let chat=current {
                Conversation(chat:chat).id(chat.id)
            } else {
                ContentUnavailableView {
                    Label(rows.isEmpty ? "No previews yet" : "No matches",systemImage:rows.isEmpty ? "bubble.left.and.bubble.right" : "magnifyingglass")
                } description:{
                    Text(rows.isEmpty ? (healthy ? "New notifications will appear here." : status) : "Try another search or change the filters.")
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            }
        }.frame(minWidth:720,minHeight:450).archiveBackground()
    }
}
