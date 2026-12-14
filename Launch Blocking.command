#!/bin/bash
set -eu
cd "$(dirname "$0")"
if [ ! -x Blocking.app/Contents/MacOS/Blocking ]; then ./build.sh; fi
exec "$PWD/Blocking.app/Contents/MacOS/Blocking"
