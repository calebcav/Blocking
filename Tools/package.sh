#!/bin/bash
# Build the DMG from the same source ZIP used for production updates.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(./version.sh)
name="Blocking-$version-macOS"
mkdir -p .build/releases
stage=$(mktemp -d "$PWD/.build/package-test.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
root="$stage/$name"
mkdir -p "$root"/{Sources,Resources,Examples,Tools}
test "$(./version.sh stamp "$root/Info.plist")" = "$version"
build=$(plutil -extract CFBundleVersion raw "$root/Info.plist")
cp build.sh shader.sh 'Install or Update Blocking.command' "$root/"
cp Sources/*.{swift,cpp,h,hpp,metal} "$root/Sources/"
cp Resources/Blocking.icns "$root/Resources/"
cp Examples/*.json "$root/Examples/"
cp Tools/{Installer,InstallMain}.swift "$root/Tools/"
cat > "$root/Read Me.txt" <<EOF
Blocking $version for Apple Silicon Macs

Double-click Install or Update Blocking.command. It builds the production
app locally with Apple's Command Line Tools. Drag Blocking onto Applications
in the installer or use the button. Quit Blocking when prompted.
If you need the tools, run xcode-select --install in Terminal first.

Your workspace stays on this Mac. Blocking Dev is a separate app.
For future updates, choose Blocking > Check for Updates in the app.
For a prebuilt app, download $name.dmg from the release below.
Open it, drag Blocking to Applications, then eject the disk image.

https://github.com/calebcav/Blocking/releases/tag/v$version
EOF
# Archive before building, so no binary, compiler cache or local settings ship.
(cd "$stage" && zip -q -X -r "$name.zip" "$name")
digest=$(shasum -a 256 "$stage/$name.zip" | cut -d' ' -f1)
unzip -q "$stage/$name.zip" -d "$stage/unpacked"
installTest="$PWD/Tests/Release.swift"
mkdir "$stage/dmg"
(
    cd "$stage/unpacked/$name"
    test -x 'Install or Update Blocking.command'
    bash -n 'Install or Update Blocking.command'
    mkdir -p .build
    swiftc -module-cache-path "$PWD/.build/modules" Sources/{Releases,Restart}.swift Tools/{Installer,InstallMain}.swift -o .build/InstallBlocking
    # Build once through the in-app updater, then exercise both install paths.
    swiftc -module-cache-path "$PWD/.build/modules" Sources/{Releases,Restart,UpdatePackage}.swift Tools/Installer.swift "$installTest" -o .build/VerifyInstall
    BLOCKING_BUILD_TARGET=arm64-apple-macosx26.0 .build/VerifyInstall "$stage/$name.zip" "$digest" "$version" "$build" "$stage/dmg/Blocking.app"
)

# Write Finder's layout on the volume, leaving the tested bundle untouched.
codesign --verify --strict "$stage/dmg/Blocking.app"
binary="$stage/dmg/Blocking.app/Contents/MacOS/Blocking"
lipo "$binary" -verify_arch arm64
test "$(otool -l "$binary" | awk '$1=="minos" {print $2}')" = 26.0
swift -module-cache-path "$stage/modules" Tools/DiskImage.swift "$stage/dmg"
/usr/bin/python3 -m pip install --disable-pip-version-check --quiet --only-binary=:all: \
    --require-hashes --target "$stage/packages" -r Tools/dmg-requirements.txt
(
    cd "$stage/dmg"
    PYTHONPATH="$stage/packages" /usr/bin/python3 -s -m dmgbuild -s layout.json Blocking "$stage/$name.dmg"
)
hdiutil verify -quiet "$stage/$name.dmg"

for asset in "$name.dmg" "$name.zip"; do
    (cd "$stage" && shasum -a 256 "$asset" > "$asset.sha256" && shasum -a 256 -c "$asset.sha256")
    mv "$stage/$asset" "$stage/$asset.sha256" .build/releases/
done
