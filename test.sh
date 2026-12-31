#!/bin/zsh
set -eu
cd "${0:A:h}"
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
swiftc -D FIXTURE -target "$(uname -m)-apple-macosx14.0" Store.swift Vault.swift Threads.swift Capture.swift Tests.swift -o "$d/suite"
"$d/suite"
swiftc -D TEST_UPDATES -target "$(uname -m)-apple-macosx14.0" Updates.swift TestUpdates.swift -o "$d/updates"
"$d/updates"
