import SwiftUI
@main struct Demo:App {
    @State private var edit=false
    @State private var style=ChatStyle()
    func example(_ id:Int,_ name:String,_ text:String,_ seconds:Double,_ token:String?=nil,_ source:String="WhatsApp")->Preview{
        Preview(id,Date().timeIntervalSince1970-seconds,Payload(sender:name,body:text,channel:source,notification:token))
    }
    var body:some Scene{
        Window("WA History • Sample conversations",id:"sample"){
            ChatBrowser(rows:[
                example(8,"Mira Patel","See you there!",120),
                example(7,"Mira Patel","This message was deleted",360,"a"),
                example(6,"Mira Patel","We can meet at the south gate at 4.",400,"a"),
                example(5,"Mira Patel","Are we still on for a walk this afternoon?",580),
                example(4,"Noah Chen","The print samples are ready.",1000,nil,"Business"),
                example(3,"Book club","Sunday works for me.",3600,nil,"Safari"),
                example(2,"Leila Brown","Thank you!",5600),
                example(1,"Mira Patel","I’ll bring the picnic blanket.",89000)
            ],status:"Sample data",days:30,healthy:true,lock:{},settings:{edit=true}).environment(\.chatStyle,style).tint(style.accent).sheet(isPresented:$edit){VStack{AppearancePane(draft:$style);Button("Done"){edit=false}}.frame(width:525,height:540).padding()}
        }.defaultSize(width:935,height:650)
    }
}
