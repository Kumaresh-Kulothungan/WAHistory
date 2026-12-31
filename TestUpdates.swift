import Foundation
@main enum UpdateTests {
    static func main()throws {
        func feed(_ urls:[String])->Data{
            Data(("<feed>"+urls.map{"<entry><link href=\""+$0+"\"/></entry>"}.joined()+"</feed>").utf8)
        }
        let root=Feed.base+"/tag/v"
        let list=try Feed.latest(feed([root+"2.9.9",root+"2.10.0",root+"1.0.0","https://example.org/tag/v99.0.0",root+"8.0.0?bad",root+"9.0.0/../a"]))
        precondition(list?.page.absoluteString==root+"2.10.0")
        let empty=try Feed.latest(feed([]))
        precondition(empty==nil)
        for x in ["-1.0.0","1.02.0","9.9","3.0.0-beta","2.1.0/","2.1.0?test","3.0.0#test"] {precondition(Version(x)==nil)}
        for b in [Data("<html/>".utf8),Data("<feed>".utf8),Data(repeating:0,count:Feed.limit+1),Data("<!DOCTYPE feed><feed/>".utf8)] {
            do {_=try Feed.latest(b);fatalError("Accepted invalid input")}catch{}
        }
        print("PASS update detection, numeric ordering, fixed origin and malformed input")
    }
}
