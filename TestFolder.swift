import Foundation
@main enum TestFolder {
    static func main()throws{
        umask(0o077)
        let dir=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true).resolvingSymlinksInPath()
        let file=support.appendingPathComponent("test.bookmark")
        let url=dir.appendingPathComponent("selected",isDirectory:true)
        let g=FolderAccess(folder:url,file:file)
        switch CommandLine.arguments[2] {
        case "create":
            confine(source:url.appendingPathComponent("db").path)
            precondition(!g.accept(dir))
            guard g.accept(url) else {print(g.state);exit(1)}
        case "confined","restore":
            if CommandLine.arguments[2]=="confined" {confine(source:url.appendingPathComponent("db").path)}
            precondition(g.restore() && g.state=="Restored")
            precondition(!FolderAccess(folder:dir,file:file).restore())
        case "invalid":
            try Data("invalid".utf8).write(to:file)
            precondition(!g.restore())
        default: exit(1)
        }
        print("PASS folder",CommandLine.arguments[2])
    }
}
