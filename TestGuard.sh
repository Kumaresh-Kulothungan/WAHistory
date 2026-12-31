#!/bin/zsh
set -eu
cd "${0:A:h}"
d=$(mktemp -d "$HOME/Library/Caches/WAGuardTest.XXXXXXXX")
trap 'rm -rf "$d"' EXIT
swiftc -target "$(uname -m)-apple-macosx14.0" Store.swift Guard.swift TestGuard.swift -o "$d/check"
touch "$d/db" "$d/unrelated"
"$d/check" "$d/db" "$d/unrelated" reader
"$d/check" "$d/db" "$d/unrelated" viewer
