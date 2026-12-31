#!/bin/zsh
set -eu
cd "${0:A:h}"
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
if ! xcode-select -p >/dev/null 2>&1; then
  echo 'Apple Command Line Tools are required. Run xcode-select --install, then reopen this installer.'
  exit 1
fi
echo 'Installing WA History for your account. No administrator password is needed.'
echo 'This builds two native apps locally and registers a login item. No permissions are granted by the installer.'
./build.sh
open "$HOME/Applications/WA History.app"
