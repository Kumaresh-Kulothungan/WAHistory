#!/bin/zsh
# Sourced by the two build scripts. No access to application support or group containers.
build_updates() {
    local dest="$1/Contents/Helpers/WA History Updates.app" temp="$2" signer="$3" arch
    shift 3
    local -a bins opts
    mkdir -p "$dest/Contents/MacOS"
    cat > "$dest/Contents/Info.plist" <<'PL'
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>WA History Updates</string>
<key>CFBundleIdentifier</key><string>local.wahistory.updates</string>
<key>CFBundleName</key><string>WA History Updates</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>2.1.0</string>
<key>CFBundleVersion</key><string>4</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PL
    for arch in "$@"; do
        swiftc -parse-as-library -target "$arch-apple-macosx14.0" -O -file-prefix-map "$PWD"=. Updates.swift -o "$temp/updates-$arch"
        bins+=("$temp/updates-$arch")
    done
    lipo -create "${bins[@]}" -output "$dest/Contents/MacOS/WA History Updates"
    opts=(--force --sign "$signer" --options runtime --entitlements Updates.entitlements)
    if [[ "$signer" != '-' ]]; then opts+=(--timestamp); fi
    codesign "${opts[@]}" "$dest"
    codesign --verify --strict "$dest"
}
