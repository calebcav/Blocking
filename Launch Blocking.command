#!/bin/bash
set -eu
cd "$(dirname "$0")"
# Repackage a checkout that still has the old, auto-reloading single app.
if [ ! -x Blocking.app/Contents/MacOS/Blocking ] ||
   plutil -extract BlockingLocalBuild raw Blocking.app/Contents/Info.plist >/dev/null 2>&1; then
    ./build.sh release
fi
exec open "$PWD/Blocking.app"
