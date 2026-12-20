#!/bin/bash
set -eu
cd "$(dirname "$0")"

# Everyday rebuilds only replace the development bundle. The downloadable
# launcher explicitly requests the production app for installation.
if [ "$#" -gt 1 ]; then echo "Usage: ./build.sh [dev|release]" >&2; exit 2; fi
case "${1-dev}" in
    dev) name="Blocking Dev"; icon=BlockingDev ;;
    release|production) name=Blocking; icon=Blocking ;;
    *) echo "Usage: ./build.sh [dev|release]" >&2; exit 2 ;;
esac
target="$PWD/$name.app"
mkdir -p .build
stage=$(mktemp -d "$PWD/.build/package.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/$name.app"
plist="$app/Contents/Info.plist"
mkdir -p "$app/Contents/"{MacOS,Resources}
if [ -x ./version.sh ]; then
    ./version.sh stamp "$plist" >/dev/null
else
    # A release ZIP already carries the version from its source commit.
    cp Info.plist "$plist"
fi
if [ "$name" = "Blocking Dev" ]; then
    plutil -replace CFBundleIdentifier -string local.caleb.Blocking.dev "$plist"
    for key in CFBundleName CFBundleDisplayName CFBundleExecutable; do
        plutil -replace "$key" -string "$name" "$plist"
    done
    plutil -replace CFBundleIconFile -string "$icon.icns" "$plist"
    plutil -insert BlockingLocalBuild -string "$(uuidgen)" "$plist"
fi
# Pin both compilers for the downloadable DMG. Local builds use the host defaults.
set --
if [ -n "${BLOCKING_BUILD_TARGET:-}" ]; then set -- -target "$BLOCKING_BUILD_TARGET"; fi
clang++ "$@" -std=c++20 -O3 -ffast-math -c Sources/Trace.cpp -o "$stage/Trace.o"
swiftc "$@" -O -module-name Blocking -module-cache-path "$PWD/.build/modules" -import-objc-header Sources/Bridge.h Sources/*.swift Tools/Installer.swift "$stage/Trace.o" -lc++ -o "$app/Contents/MacOS/$name"
cp "Resources/$icon.icns" "$app/Contents/Resources/"
cp Examples/Studio-loft.json Examples/Apartment.json Examples/Practical-lights.json Examples/Focus.json Examples/Exposure.json Examples/Camera-moves.json Examples/Cinematography.json Examples/Lighting-lab.json Examples/Cinematic.json Examples/Shoot-plan.json "$app/Contents/Resources/"
bash shader.sh > "$app/Contents/Resources/Room.metal"
codesign -f -s - "$app"
codesign --verify --strict "$app"
# Publish the completed bundle atomically. The running app sees only signed builds.
if [ -d "$target" ]; then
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
    "$stage/swap" "$app" "$target"
else
    mv "$app" "$target"
fi
codesign --verify --strict "$target"
echo "Built $target"
