import Foundation
import SQLite3

let home = FileManager.default.homeDirectoryForCurrentUser
let support = home.appendingPathComponent("Library/Application Support/WA History", isDirectory:true)
let dbPath = support.appendingPathComponent("history.sqlite").path
let statusURL = support.appendingPathComponent("status.json")
let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
struct Failure: Error, CustomStringConvertible {
    let description:String
    init(_ message:String) { description=message }
}
func string(_ s:OpaquePointer,_ i:Int32) -> String {
    guard let c=sqlite3_column_text(s,i) else {return ""}
    return String(cString:c)
}
func blob(_ s:OpaquePointer,_ i:Int32) -> Data {
    guard let b=sqlite3_column_blob(s,i) else {return Data()}
    return Data(bytes:b,count:Int(sqlite3_column_bytes(s,i)))
}
final class DB {
    private var p:OpaquePointer?
    init(_ path:String, readOnly:Bool=false) throws {
        let flags = readOnly ? SQLITE_OPEN_READONLY : (SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE)
        guard sqlite3_open_v2(path,&p,flags | SQLITE_OPEN_NOFOLLOW,nil)==SQLITE_OK else {
            let code=sqlite3_errcode(p)
            sqlite3_close(p); p=nil
            throw Failure("Open failed (SQLite \(code))")
        }
        sqlite3_busy_timeout(p,readOnly ? 150 : 1500)
        try run("PRAGMA trusted_schema=OFF")
        try run("PRAGMA temp_store=MEMORY")
        if readOnly {
            guard sqlite3_db_readonly(p,"main")==1 else {throw Failure("Expected read-only database")}
            try run("PRAGMA query_only=ON")
        }
    }
    deinit { sqlite3_close(p) }
    func run(_ sql:String,_ params:[Any]=[],_ row:(OpaquePointer)throws->Void={_ in}) throws {
        var q:OpaquePointer?
        guard sqlite3_prepare_v2(p,sql,-1,&q,nil)==SQLITE_OK,let s=q else {throw Failure("Prepare failed (SQLite \(sqlite3_errcode(p)))")}
        defer {sqlite3_finalize(s)}
        for (n,x) in params.enumerated() {
            let k=Int32(n+1)
            let result:Int32
            switch x {
            case let v as Int: result=sqlite3_bind_int64(s,k,Int64(v))
            case let v as Double: result=sqlite3_bind_double(s,k,v)
            case let v as Data: result=v.withUnsafeBytes { sqlite3_bind_blob(s,k,$0.baseAddress,Int32($0.count),transient) }
            case let v as String: result=sqlite3_bind_text(s,k,v,-1,transient)
            default: throw Failure("Unknown SQL value")
            }
            guard result==SQLITE_OK else { throw Failure("Binding failed") }
        }
        while true {
            switch sqlite3_step(s) {
            case SQLITE_ROW: try row(s)
            case SQLITE_DONE: return
            default: throw Failure("Read or write failed (SQLite \(sqlite3_errcode(p)))")
            }
        }
    }
    func int(_ sql:String,_ params:[Any]=[]) throws ->Int {
        var n=0
        try run(sql,params){ n=Int(sqlite3_column_int64($0,0)) }
        return n
    }
    func days() throws ->Int {try int("SELECT days FROM policy WHERE id=1")}
    func transaction(_ work:()throws->Void) throws {
        try run("BEGIN IMMEDIATE")
        do {try work();try run("COMMIT")}
        catch {try? run("ROLLBACK");throw error}
    }
    func setup() throws {
        try run("PRAGMA secure_delete=ON")
        try run("CREATE TABLE IF NOT EXISTS policy(id INTEGER PRIMARY KEY CHECK(id=1),days INTEGER NOT NULL CHECK(days BETWEEN 1 AND 3650))")
        try run("INSERT OR IGNORE INTO policy VALUES(1,30)")
        if try int("SELECT count(*) FROM pragma_table_info('entries') WHERE name='preview'")>0 {
            guard try int("SELECT count(*) FROM entries")==0 else {throw Failure("Legacy records require migration")}
            try run("DROP TABLE entries")
        }
        try run("CREATE TABLE IF NOT EXISTS entries(id INTEGER PRIMARY KEY,received REAL NOT NULL,sealed BLOB NOT NULL CHECK(length(sealed)>=93))")
        try run("CREATE INDEX IF NOT EXISTS newest ON entries(received DESC)")
        try run("CREATE TABLE IF NOT EXISTS seen(key TEXT PRIMARY KEY, received REAL NOT NULL) WITHOUT ROWID")
        try run("CREATE INDEX IF NOT EXISTS expiry ON seen(received)")
    }
    func prune(_ cutoff: Double) throws {
        try run("DELETE FROM entries WHERE received < ?",[cutoff])
        try run("DELETE FROM seen WHERE received < ?",[cutoff])
    }
}
struct Health: Codable {
    var state="Starting"
    var checked=Date().timeIntervalSince1970
    var schema=[String:[String]]()
    var sources=[String]()
    var current=0
    var decoded=0
    var watching=false
    var pid=ProcessInfo.processInfo.processIdentifier
    var lastMatch:Double?
    var fields=[String]()
    var folderAccess:String?
}

let menuFlag=support.appendingPathComponent("show-menu")
let pausedFlag=support.appendingPathComponent("paused")
let jobURL=home.appendingPathComponent("Library/LaunchAgents/local.wahistory.reader.plist")
let disabledJob=support.appendingPathComponent("disabled-login.plist")
func exists(_ url:URL)->Bool {FileManager.default.fileExists(atPath:url.path)}
func setFlag(_ url:URL,_ value:Bool)throws {
    if exists(url)==value {return}
    if value {try Data().write(to:url,options:.withoutOverwriting)}
    else {try FileManager.default.removeItem(at:url)}
}
