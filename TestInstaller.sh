#!/bin/zsh
# Run after release.sh. Redirect every install path and replace launchctl.
set -eu
cd "${0:A:h}"
umask 077
d=$(mktemp -d "$HOME/Library/Caches/WAHistoryInstall.XXXXXXXX")
trap 'rm -rf "$d"' EXIT
ditto -x -k dist/WAHistory-macOS.zip "$d"
codesign --verify --strict --deep "$d/Install WA History.app"
sed 's|^let home = .*|let home = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)|' Store.swift > "$d/Store.swift"
python3 - "$d" <<'PY'
import sys, pathlib
root=pathlib.Path(sys.argv[1])
assert 'URL(fileURLWithPath:CommandLine.arguments[1]' in (root/'Store.swift').read_text()
s=pathlib.Path('Installer.swift').read_text().split('struct Setup:View')[0]
s=s.replace('Bundle.main.bundleURL','home.appendingPathComponent("Install WA History.app")')
s=s[:s.index('    let p=Process()')]+'''    return args[0]=="bootstrap" && !simulateFailure
}
private var simulateFailure=false
'''+s[s.index('private func validate'):]
assert '/bin/launchctl' not in s and 'Process()' not in s
s+='''
@main enum Test {
    static func main()throws {
        guard home.lastPathComponent.hasPrefix("WAHistoryInstall."),!exists(apps) else {exit(1)}
        try install()
        let key=try Data(contentsOf:wrappedKeyURL)
        precondition(exists(jobURL) && !exists(grant) && exists(apps.appendingPathComponent(readerName)))
        try Data("test".utf8).write(to:grant)
        try setFlag(pausedFlag,true)
        try install()
        let same=try Data(contentsOf:wrappedKeyURL)
        precondition(key==same && exists(grant) && exists(pausedFlag))
        let tag=apps.appendingPathComponent(viewerName+"/test-marker")
        try Data().write(to:tag)
        simulateFailure=true
        do {try install();fatalError("bootstrap failure was ignored")} catch is Failure {}
        precondition(exists(tag) && exists(jobURL))
        simulateFailure=false
        try fm.moveItem(at:jobURL,to:disabledJob)
        try install()
        precondition(exists(disabledJob) && !exists(jobURL) && !exists(tag))
        print("PASS isolated install, update, key and grant preservation, rollback and disabled login")
    }
}
'''
(root/'Test.swift').write_text(s)
PY
swiftc -target "$(uname -m)-apple-macosx14.0" -D INSTALLER -D PORTABLE "$d/Store.swift" Vault.swift Provision.swift "$d/Test.swift" -o "$d/test"
"$d/test" "$d"
