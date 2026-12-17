#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p .build
stage=$(mktemp -d "$PWD/.build/release.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/Blocking.app"
mkdir -p "$app/Contents/"{MacOS,Resources}
clang++ -std=c++20 -O3 -ffast-math -c Sources/Trace.cpp -o "$stage/Trace.o"
swiftc -O -module-cache-path "$PWD/.build/modules" -import-objc-header Sources/Bridge.h Sources/*.swift "$stage/Trace.o" -lc++ -o "$app/Contents/MacOS/Blocking"
cp Info.plist "$app/Contents/"
cp Resources/Blocking.icns "$app/Contents/Resources/"
cp Examples/Studio-loft.json Examples/Apartment.json Examples/Practical-lights.json Examples/Focus.json Examples/Exposure.json Examples/Camera-moves.json Examples/Cinematography.json Examples/Lighting-lab.json Examples/Cinematic.json Examples/Shoot-plan.json "$app/Contents/Resources/"
bash shader.sh > "$app/Contents/Resources/Room.metal"
plutil -insert BlockingLocalBuild -string "$(uuidgen)" "$app/Contents/Info.plist"
codesign -f -s - "$app"
codesign --verify --strict "$app"
# Publish the completed bundle atomically. The running app sees only signed builds.
if [ -d Blocking.app ]; then
    cat > "$stage/swap.c" <<'C'
#include <stdio.h>
int main(int argc, char **argv) {
    if (argc != 3 || renamex_np(argv[1],argv[2],RENAME_SWAP)) {
        perror("Publishing Blocking");
        return 1;
    }
    return 0;
}
C
    clang "$stage/swap.c" -o "$stage/swap"
    "$stage/swap" "$app" "$PWD/Blocking.app"
else
    mv "$app" "$PWD/Blocking.app"
fi
codesign --verify --strict Blocking.app
