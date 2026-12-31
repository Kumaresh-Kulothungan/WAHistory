import Foundation
import Darwin
@main enum GuardTest {
    static func main()throws {
        let target=CommandLine.arguments[1],other=CommandLine.arguments[2]
        let reader=CommandLine.arguments[3]=="reader"
        precondition(access(other,R_OK)==0 && access(target,W_OK)==0)
        confine(source:reader ? target:nil)
        // No host or external connection. Attempt to bind a listener to loopback only.
        var address=sockaddr_in()
        address.sin_family=sa_family_t(AF_INET)
        address.sin_len=UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_addr.s_addr=inet_addr("127.0.0.1")
        for incoming in [true,false] {
            let fd=socket(AF_INET,SOCK_STREAM,0)
            if fd<0 {precondition(errno==EPERM || errno==EACCES);continue}
            if !incoming {address.sin_port=UInt16(1).bigEndian}
            let rc=withUnsafePointer(to:&address){ptr in
                ptr.withMemoryRebound(to:sockaddr.self,capacity:1){
                    incoming ? Darwin.bind(fd,$0,socklen_t(MemoryLayout<sockaddr_in>.size)) : Darwin.connect(fd,$0,socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            let blocked=(rc != 0 && (errno==EPERM || errno==EACCES))
            close(fd)
            guard blocked else {print("Network test failed",incoming,rc,errno);exit(1)}
        }
        print("PASS",reader ? "reader" : "viewer","network restrictions")
        if reader {
            guard open(target,O_RDONLY)>=0,open(target,O_WRONLY)<0,open(other,O_RDONLY)<0,open(other,O_WRONLY)<0 else {print("File test failed");exit(1)}
            print("PASS restricted to source reads, denied source writes and unrelated test file")
        }
    }
}
