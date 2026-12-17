#!/bin/bash
# Make and smoke-test the exact source package used for production updates.
set -eu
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
app locally with Apple's Command Line Tools. Quit Blocking when prompted.
If you need the tools, run xcode-select --install in Terminal first.

Your workspace stays on this Mac. Blocking Dev is a separate app.
For manual installation run ./build.sh release and copy Blocking.app
to Applications in Finder.

https://github.com/calebcav/Blocking/releases/tag/v$version
EOF
# Archive before building, so no binary, compiler cache or local settings ship.
(cd "$stage" && zip -q -X -r "$name.zip" "$name")
unzip -q "$stage/$name.zip" -d "$stage/unpacked"
installTest="$PWD/Tests/Release.swift"
(
    cd "$stage/unpacked/$name"
    test -x 'Install or Update Blocking.command'
    bash -n 'Install or Update Blocking.command'
    ./build.sh release
    swiftc -module-cache-path "$PWD/.build/modules" Sources/{Releases,Restart}.swift Tools/{Installer,InstallMain}.swift -o .build/InstallBlocking
    info=Blocking.app/Contents/Info.plist
    test "$(plutil -extract CFBundleIdentifier raw "$info")" = local.caleb.Blocking
    test "$(plutil -extract CFBundleShortVersionString raw "$info")" = "$version"
    test "$(plutil -extract CFBundleVersion raw "$info")" = "$build"
    if plutil -extract BlockingLocalBuild raw "$info" >/dev/null 2>&1; then exit 1; fi
    codesign --verify --strict Blocking.app
    swiftc -module-cache-path "$PWD/.build/modules" Sources/{Releases,Restart}.swift Tools/Installer.swift "$installTest" -o .build/VerifyInstall
    .build/VerifyInstall
)
mv "$stage/$name.zip" ".build/releases/$name.zip"
(cd .build/releases && shasum -a 256 "$name.zip" > "$name.zip.sha256" && shasum -a 256 -c "$name.zip.sha256")
