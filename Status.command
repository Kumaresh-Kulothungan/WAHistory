#!/bin/zsh
set -eu
label=local.wahistory.reader
root="$HOME/Library/Application Support/WA History"
if ! launchctl print "gui/$UID/$label" >/dev/null 2>&1; then
  echo 'WA History Reader is not loaded.'
  exit 1
fi
info="$root/status.json"
get_field() { plutil -extract "$1" raw -o - "$info"; }
echo 'WA History Reader'
echo "  LaunchAgent    $(launchctl print gui/$UID/$label | awk '/state = /{print $3;exit}')"
state=$(get_field state)
echo "  Capture        $state"
echo "  Folder access  $(get_field folderAccess 2>/dev/null || echo pending)"
epoch=$(get_field checked)
echo "  Last check     $(date -r "${epoch%%.*}" '+%F %T')"
echo "  File monitor   $(get_field watching)"
echo "  Current WA     $(get_field current)"
echo "  Decoded        $(get_field decoded)"
sqlite3 -readonly "$root/history.sqlite" "select '  Retention      '||days||' days' from policy; select '  Archived       '||count(*) from entries; PRAGMA quick_check;"
if [[ "$state" == *"SQLite 23"* || "$state" == *"access needed"* ]]; then
  echo 'Access denied. See README.md for reader permissions. Leave viewer Full Disk Access off.'
  echo 'The reader will check again automatically.'
elif [[ "$state" == Running ]]; then
  plutil -extract schema json -o - "$info"
  echo
fi
