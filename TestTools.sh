#!/bin/zsh
# Exercise the scripts in a throwaway environment with simulated launchctl and notification status.
set -eu
cd "${0:A:h}"
export HOME=$(mktemp -d)
trap 'rm -rf "$HOME"' EXIT
root="$HOME/Library/Application Support/WA History"
mkdir -p "$root" "$HOME/bin" "$HOME/Applications" "$HOME/Library/LaunchAgents"
for tool in defaults pkill launchctl; do
  printf '#!/bin/zsh\nexit 0\n' > "$HOME/bin/$tool"
  chmod +x "$HOME/bin/$tool"
done
export PATH="$HOME/bin:$PATH"
[[ "$(command -v launchctl)" == "$HOME/bin/launchctl" && "$(command -v pkill)" == "$HOME/bin/pkill" && "$(command -v defaults)" == "$HOME/bin/defaults" ]] || exit 1
zmodload zsh/datetime
sqlite3 "$root/history.sqlite" 'CREATE TABLE entries(id integer primary key,received real,sealed blob);'
function mock_status() {
    printf '{"checked":%s,"state":"Running","current":%s,"decoded":%s,"lastMatch":%s}\n' "$EPOCHSECONDS" "$1" "$1" "$2" > "$root/write.json"
    mv "$root/write.json" "$root/status.json"
}
mock_status 0 0
(
  sleep 2
  stamp="$EPOCHSECONDS.12"
  sqlite3 "$root/history.sqlite" "INSERT INTO entries VALUES(1,$stamp,zeroblob(128));"
  mock_status 1 "$stamp"
  sleep 3
  mock_status 0 0
) &
./Verify.command
sed 's@^/usr/bin/tccutil @true @' Uninstall.command > "$HOME/test.zsh"
touch "$HOME/Library/LaunchAgents/local.wahistory.reader.plist"
echo DELETE | zsh "$HOME/test.zsh"
[[ ! -e "$root" && ! -e "$HOME/Library/LaunchAgents/local.wahistory.reader.plist" ]]
echo 'PASS. Mock uninstall removed only the test installation.'
