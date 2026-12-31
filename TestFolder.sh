#!/bin/zsh
set -eu
cd "${0:A:h}"
umask 077
d=$(mktemp -d "$HOME/Library/Caches/WAHistoryScope.XXXXXXXX")
trap 'rm -rf "$d"' EXIT
app="$d/ScopeTest.app"
mkdir -p "$app/Contents/MacOS" "$d/selected"
cat > "$app/Contents/Info.plist" <<'PL'
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>local.wahistory.ScopeTest</string><key>CFBundleName</key><string>ScopeTest</string><key>CFBundleExecutable</key><string>ScopeTest</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>
PL
sed "s|Library/Application Support/WA History|Library/Caches/${d:t}/Archive|" Store.swift > "$d/Store.swift"
mkdir "$d/Archive"
swiftc -target "$(uname -m)-apple-macosx14.0" "$d/Store.swift" Guard.swift FolderAccess.swift TestFolder.swift -o "$app/Contents/MacOS/ScopeTest"
codesign --sign - --force --options runtime --entitlements Reader.entitlements "$app"
for mode in create restore confined invalid; do "$app/Contents/MacOS/ScopeTest" "$d" "$mode"; done
