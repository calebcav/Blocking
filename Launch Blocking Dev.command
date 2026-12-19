#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="$PWD/Blocking Dev.app"
binary="$app/Contents/MacOS/Blocking Dev"
if [ ! -x "$binary" ] ||
   [ "$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" != "$(./version.sh)" ] ||
   [ -n "$(find Sources Resources Examples Info.plist build.sh shader.sh version.sh Tools/Installer.swift -type f -newer "$binary" -print -quit)" ]; then
    ./build.sh dev
fi
exec open "$app"
