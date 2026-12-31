#!/bin/zsh
set -eu
cd "${0:A:h}"
umask 077
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
source ./UpdatesBuild.sh
[[ "$UID" != 0 ]] || { echo 'Run as the login user, without sudo.'; exit 1; }
[[ "$(xcrun --show-sdk-version | cut -d. -f1)" -ge 26 ]] || { echo 'Requires the macOS 26 SDK or later.'; exit 1; }
stagebase=$(mktemp -d)
swiftc -target "$(uname -m)-apple-macosx14.0" Store.swift Vault.swift Provision.swift -o "$stagebase/provision"
"$stagebase/provision" "$stagebase/WebApps.txt"
build_app() {
  local name=$1 id=$2 bg=$3
  shift 3
  local dir="$HOME/Applications/$name.app"
  local stage=$(mktemp -d)/"$name.app"
  mkdir -p "$stage/Contents/MacOS" "$HOME/Applications"
  mkdir -p "$stage/Contents/Resources"
  cp "$HOME/Library/Application Support/WA History/archive.pub" "$stage/Contents/Resources/recipient.pub"
  swiftc -target "$(uname -m)-apple-macosx14.0" -O -whole-module-optimization Guard.swift Vault.swift Store.swift "$@" -o "$stage/Contents/MacOS/$name"
  cat > "$stage/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>$name</string>
<key>CFBundleIdentifier</key><string>$id</string>
<key>CFBundleName</key><string>$name</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>4</string>
<key>CFBundleShortVersionString</key><string>2.1.0</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><$bg/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
EOF
  if [[ "$id" == local.wahistory.reader ]]; then
    cp "$stagebase/WebApps.txt" "$stage/Contents/Resources/WebApps.txt"
  fi
  if [[ "$id" == local.wahistory.viewer ]]; then
    build_updates "$stage" "$stagebase" - "$(uname -m)"
    unlink "$stagebase/updates-$(uname -m)"
    local src="$stage/Contents/Resources/Source"
    mkdir "$src"
    while IFS= read -r f; do
      [[ -f "$f" && ! -L "$f" && "$f" != */* ]] || exit 1
      cp "$f" "$src/"
    done < Files.txt
    cp topography.svg autumn.svg i-like-food.svg "$stage/Contents/Resources/"
  fi
  cp AppIcon.icns "$stage/Contents/Resources/AppIcon.icns"
  /usr/libexec/PlistBuddy -c 'Add :CFBundleIconFile string AppIcon.icns' "$stage/Contents/Info.plist"
  if [[ "$id" == local.wahistory.reader ]]; then
    codesign --force --sign - --options runtime --entitlements Reader.entitlements "$stage"
  else
    codesign --force --sign - --options runtime "$stage"
  fi
  codesign --verify --strict "$stage"
  if [[ -e "$dir" ]]; then
    [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$dir/Contents/Info.plist")" == "$id" ]] || exit 1
    if [[ "$id" == local.wahistory.viewer ]]; then
      pkill -u "$UID" -f "^$dir/Contents/MacOS/WA History( |$)" 2>/dev/null || true
    fi
    mv "$dir" "${stage:h}/old"

  fi
  if ! mv "$stage" "$dir"; then
    [[ ! -d "${stage:h}/old" ]] || mv "${stage:h}/old" "$dir"
    exit 1
  fi
  if [[ -d "${stage:h}/old" ]]; then
    /usr/bin/python3 -c 'import shutil,sys;shutil.rmtree(sys.argv[1])' "${stage:h}/old"
  fi
  rmdir "${stage:h}"
}
if [[ ${1:-both} != ui ]]; then
  build_app "WA History Reader" local.wahistory.reader true -D READER Capture.swift FolderAccess.swift Reader.swift
  mkdir -p "$HOME/Library/LaunchAgents"
  label=local.wahistory.reader
  agent="$HOME/Library/LaunchAgents/$label.plist"
  disabled="$HOME/Library/Application Support/WA History/disabled-login.plist"
  if [[ -f "$disabled" ]]; then agent="$disabled"; fi
  cat > "$agent" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>Label</key><string>$label</string>
<key>ProgramArguments</key><array><string>$HOME/Applications/WA History Reader.app/Contents/MacOS/WA History Reader</string></array>
<key>KeepAlive</key><true/>
<key>RunAtLoad</key><true/>
<key>ThrottleInterval</key><integer>10</integer>
<key>ProcessType</key><string>Interactive</string>
<key>LimitLoadToSessionType</key><string>Aqua</string>
</dict></plist>
EOF
  plutil -lint "$agent"
  launchctl bootout gui/$UID/$label 2>/dev/null || true
  if [[ "$agent" == "$disabled" ]]; then
    open -g "$HOME/Applications/WA History Reader.app"
  else
    launchctl bootstrap gui/$UID "$agent"
  fi
fi
if [[ ${1:-both} != reader ]]; then
  build_app "WA History" local.wahistory.viewer false Welcome.swift Appearance.swift Glass.swift Threads.swift ChatViews.swift Session.swift Viewer.swift
fi

unlink "$stagebase/WebApps.txt"
unlink "$stagebase/provision"
rmdir "$stagebase"
