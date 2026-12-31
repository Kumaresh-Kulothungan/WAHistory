#!/bin/zsh
set -eu
cd "${0:A:h}"
d=$(mktemp -d)
setdir="$d/Icon.iconset"
mkdir "$setdir"
for n in 16 32 128 256 512; do
  sips -z $n $n AppIcon.png --out "$setdir/icon_${n}x${n}.png" >/dev/null
  sips -z $((2*n)) $((2*n)) AppIcon.png --out "$setdir/icon_${n}x${n}@2x.png" >/dev/null
done
iconutil --convert icns "$setdir" -o AppIcon.icns
