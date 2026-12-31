#!/bin/zsh
set -eu
cd "${0:A:h}"
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
source ./UpdatesBuild.sh
umask 022
./package.sh
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
outer="$stage/Install WA History.app"
helpers="$outer/Contents/Helpers"
mkdir -p "$helpers"
identity=${DEVELOPER_ID:--}
make_component() {
    local name=$1 id=$2 parent=$3 ui=false
    shift 3
    local dir="$parent/$name.app" arch
    local bin="$dir/Contents/MacOS/$name" res="$dir/Contents/Resources"
    mkdir -p "$dir/Contents/MacOS" "$res"
    local -a opts
    opts=(--options runtime --sign "$identity" --force)
    if [[ "$identity" != '-' ]]; then opts+=(--timestamp); fi
    if [[ "$id" == reader ]]; then
        ui=true
        opts+=(--entitlements Reader.entitlements)
    elif [[ "$id" == viewer ]]; then
        build_updates "$dir" "$stage" "$identity" arm64 x86_64
        mkdir "$res/Source"
        while IFS= read -r f; do
            [[ -f "$f" && ! -L "$f" && "$f" != */* ]] || exit 1
            cp -X "$f" "$res/Source/"
        done < Files.txt
        cp -X topography.svg autumn.svg i-like-food.svg "$res/"
    fi
    cp -X AppIcon.icns "$res/"
    cat > "$dir/Contents/Info.plist" <<PL
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>$name</string>
<key>CFBundleIdentifier</key><string>local.wahistory.$id</string>
<key>CFBundleName</key><string>$name</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>4</string>
<key>CFBundleShortVersionString</key><string>2.1.0</string>
<key>CFBundleIconFile</key><string>AppIcon.icns</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><$ui/>
</dict></plist>
PL
    echo "Building $name"
    for arch in arm64 x86_64; do
        swiftc -target "$arch-apple-macosx14.0" -module-name "WA_$id" -file-prefix-map "$PWD"=. -O -whole-module-optimization -D PORTABLE Store.swift Vault.swift "$@" -o "$stage/$id-$arch"
    done
    lipo -create "$stage/$id-arm64" "$stage/$id-x86_64" -output "$bin"
    strip -x "$bin"
    codesign "${opts[@]}" "$dir"
    codesign --verify --deep --strict "$dir"
}
make_component 'WA History Reader' reader "$helpers" -D READER Guard.swift Capture.swift FolderAccess.swift Reader.swift
make_component 'WA History' viewer "$helpers" Guard.swift Welcome.swift Glass.swift Threads.swift ChatViews.swift Appearance.swift Session.swift Viewer.swift
make_component 'Install WA History' installer "$stage" -D INSTALLER Provision.swift Installer.swift
out=dist/WAHistory-macOS.zip
ditto -c -k --keepParent --norsrc --noextattr "$outer" "$stage/test.zip"
ditto -x -k "$stage/test.zip" "$stage/check"
codesign --verify --deep --strict "$stage/check/Install WA History.app"
python3 CheckRelease.py dist/WAHistory-source.zip "$stage/test.zip"
mv "$stage/test.zip" "$out"
(cd dist && shasum -a 256 WAHistory-macOS.zip > WAHistory-macOS.zip.sha256)
echo "Created $out. Check Gatekeeper and notarization before public distribution."
