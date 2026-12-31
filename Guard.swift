import Foundation
// macOS's legacy process confinement API. Abort if the profile cannot be installed.
@_silgen_name("sandbox_init") private func restrictProcess(_ profile:UnsafePointer<CChar>,_ flags:UInt64,_ err:UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int32
func confine(source:String?=nil) {
    var profile="""
    (version 1)
    (allow default)
    (deny network*)
    (deny process-exec)
    (deny process-fork)
    """
    if let path=source {
        let root=support.path
        let dir=(path as NSString).deletingLastPathComponent
        let bundle=Bundle.main.bundleURL
        let ownCode=bundle.pathExtension=="app" ? bundle.path : (Bundle.main.executableURL?.path ?? "/dev/null")
        for s in [path,root,ownCode] {
            guard !s.contains("\""), !s.contains("\\"), !s.contains("\n") else {exit(78)}
        }
        profile += """

        (deny file-read-data)
        (deny file-write*)
        (allow file-read-data (subpath "\(ownCode)") (subpath "/System") (subpath "/usr") (subpath "/Library/Apple") (subpath "/dev") (subpath "\(root)") (literal "\(dir)") (literal "\(path)") (literal "\(path)-wal") (literal "\(path)-shm"))
        (allow file-write* (subpath "\(root)") (literal "/dev/null"))
        (deny file-read-data file-write* (literal "\(root)/archive.se") (literal "\(root)/archive.pub"))
        """
    }
    let rc=profile.withCString {restrictProcess($0,0,nil)}
    if rc != 0 {exit(78)}
}
