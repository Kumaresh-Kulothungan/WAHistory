#!/bin/zsh
set -eu
echo 'This stops WA History, removes both apps and permanently deletes all archived previews.'
echo 'WhatsApp, Safari and Notification Centre will be left untouched.'
read -r 'answer?Type DELETE to continue: '
[[ "$answer" == DELETE ]] || { echo 'Cancelled.'; exit 0; }
label=local.wahistory.reader
if launchctl print "gui/$UID/$label" >/dev/null 2>&1; then
  launchctl bootout "gui/$UID/$label"
fi
viewer="$HOME/Applications/WA History.app"
reader="$HOME/Applications/WA History Reader.app"
for app in "$viewer" "$reader"; do
  if [[ -e "$app" ]]; then
    id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")
    [[ "$id" == local.wahistory.viewer || "$id" == local.wahistory.reader ]] || exit 1
  fi
done
pkill -u "$UID" -f "^$viewer/Contents/MacOS/WA History( |$)" 2>/dev/null || true
pkill -u "$UID" -f "^$reader/Contents/MacOS/WA History Reader( |$)" 2>/dev/null || true
/usr/bin/tccutil reset SystemPolicyAllFiles "$label" 2>/dev/null || echo 'Remove WA History Reader from Full Disk Access if still listed.'
rm -f "$HOME/Library/LaunchAgents/$label.plist"
rm -rf "$viewer" "$reader" "$HOME/Library/Application Support/WA History"
for id in local.wahistory.viewer local.wahistory.reader local.wahistory.updates; do
  defaults delete "$id" 2>/dev/null || true
  rm -rf "$HOME/Library/Caches/$id" "$HOME/Library/Saved Application State/$id.savedState"
done
container="$HOME/Library/Containers/local.wahistory.updates"
if [[ -d "$container" && ! -L "$container" ]]; then
  rm -r "$container" || echo 'Remove the WA History Updates container in Finder if you want to clear its preferences.'
fi
echo 'WA History has been removed. The project source folder contains no message data and can be discarded.'
