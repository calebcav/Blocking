#!/bin/bash
# Run against a private history so no user's branches or tags are changed.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
root=$(mktemp -d "$PWD/.build/versions.XXXXXXXX")
trap 'rm -rf "$root"' EXIT
cp version.sh Info.plist "$root"
cd "$root"
git init -q -b main
git config user.name "Release Test"
git config user.email "release-test@example.invalid"
git config commit.gpgSign false
git config tag.gpgSign false
git config core.hooksPath /dev/null

commit() { git commit -q --allow-empty -m "$1"; }
expect() {
    local wanted=$1 actual
    shift
    actual=$(./version.sh "$@")
    if [ "$actual" != "$wanted" ]; then
        echo "Expected '$wanted' for ./version.sh $*, got '$actual'" >&2
        exit 1
    fi
}

commit "feat: add production updates"
expect 0.2.0 next
git tag -a v0.2.0 -m "First release"
expect 0.2.0
expect "" next
expect 0.2.0 next v0.2.0
commit $'docs: describe commit messages\n\nfeat: example only'
commit "chore: tidy build scripts"
commit "test: cover versions"
commit "Merge branch 'example'"
expect 0.2.0
expect "" next
commit "fix(menu): restore updates"
commit "fix: restore the icon"
expect 0.2.1 next
git tag v0.2.1
commit "perf: reduce render time"
expect 0.2.2 next
commit "feat(camera): add focus tracking"
commit "revert: remove an option"
expect 0.3.0 next
git tag v0.3.0
commit "revert: restore a preference"
expect 0.3.1 next
commit "refactor(project)!: remove legacy format"
commit "feat: add a preset"
expect 1.0.0 next
git tag v1.0.0
commit $'fix: migrate saved shots\n\nBREAKING CHANGE: older projects need conversion'
expect 2.0.0 next
git tag v2.0.0
commit $'build: update toolchain\n\nBREAKING-CHANGE: raise minimum macOS version'
expect 3.0.0 next
git tag v3.0.0
commit "feat!: change the project format"
expect 4.0.0 next

git checkout -qb other
commit "feat: unrelated release"
git tag v99.0.0
git checkout -q main
git tag v4.9.0
commit "feat: support another lens"
git tag v4.10.0
git tag v5.0.0-beta.1
git tag v7.01.0
git tag preview
commit "fix: handle older lenses"
expect 4.10.1 next
git tag v4.10.1
expect 4.10.1 next v4.10.1
expect "" next
cp Info.plist original.plist
expect 4.10.1 stamp stamped.plist
test "$(plutil -extract CFBundleShortVersionString raw stamped.plist)" = 4.10.1
test "$(plutil -extract CFBundleVersion raw stamped.plist)" = "$(git rev-list --count HEAD)"
cmp Info.plist original.plist
echo "Conventional Commit release tests passed"
