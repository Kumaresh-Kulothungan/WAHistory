#!/bin/zsh
set -eu
root="$HOME/Library/Application Support/WA History"
info="$root/status.json"
agent="gui/$UID/local.wahistory.reader"
query_archive() { sqlite3 -readonly -cmd '.timeout 1500' "$root/history.sqlite" "$1"; }
field() { plutil -extract "$1" raw -o - "$info" 2>/dev/null; }
ready() {
  [[ -f "$info" ]] && launchctl print "$agent" >/dev/null 2>&1 && [[ "$(field state)" == Running ]] || return 1
  local last=$(field checked)
  (( EPOCHSECONDS - ${last%%.*} < 130 ))
}
zmodload zsh/datetime
if ! ready; then
  echo "Reader not ready. Check WA History → gear for status. If needed, check WA History Reader permissions in System Settings."
  exit 1
fi
start=$EPOCHSECONDS
before=$(query_archive 'SELECT coalesce(max(id),0) FROM entries')
echo "Have someone send a new, distinctive WhatsApp test message now. Leave the notification visible."
echo "Keep WhatsApp and the active chat in the background. Waiting up to 5 minutes…"
while (( EPOCHSECONDS < start + 300 )); do
  last=$(field lastMatch || echo 0)
  if [[ "$last" =~ '^[0-9]+([.][0-9]+)?$' ]] && (( last >= start - 3 )); then
    id=$(query_archive "SELECT id FROM entries WHERE id>$before AND abs(received-$last)<0.0001 AND length(sealed)>=93 ORDER BY id DESC LIMIT 1;")
    if [[ -n "$id" ]]; then
      stamp=$last
      break
    fi
  fi
  sleep 1
done
if [[ -z "${id:-}" ]]; then
  echo 'Could not confirm a new message preview. Check macOS previews and the reader status.'
  exit 1
fi
echo "A preview delivered at $(date -r "${stamp%%.*}" +%T) is in the archive."
echo "Check WA History to make sure it is your test notification. Dismiss only that notification in Notification Centre."
echo "Waiting up to 3 minutes for removal…"
end=$(( EPOCHSECONDS + 180 ))
while (( EPOCHSECONDS < end )); do
  sleep 2
  ready || continue
  last=$(field lastMatch || echo 0)
  [[ "$last" =~ '^[0-9]+([.][0-9]+)?$' ]] || continue
  if (( last > stamp + 0.0001 )); then
    echo 'Another notification arrived. Repeat the check when the account is quiet.'
    exit 1
  fi
  if (( last < stamp - 0.0001 )) && [[ "$(field current)" == "$(field decoded)" ]]; then
    if [[ "$(query_archive "SELECT count(*) FROM entries WHERE id=$id AND abs(received-$stamp)<0.0001 AND length(sealed)>=93;")" == 1 ]]; then
      echo 'PASS. The notification is gone from the reader’s current results and its encrypted record remains. Unlock WA History and verify the text.'
      exit 0
    fi
  fi
done
echo 'Removal not confirmed. macOS may keep dismissed notifications in its database.'
exit 1
