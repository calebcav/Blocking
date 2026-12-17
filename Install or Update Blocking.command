#!/bin/bash
set -eu
cd "$(dirname "$0")"
echo "Building Blocking for this Mac…"
./build.sh release
swiftc -module-cache-path "$PWD/.build/modules" Sources/{Releases,Restart}.swift Tools/{Installer,InstallMain}.swift -o .build/InstallBlocking
exec .build/InstallBlocking
