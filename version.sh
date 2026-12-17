#!/bin/bash
# Only release packages carry a stamped Info.plist. Never edit the template.
set -euo pipefail
cd "$(dirname "$0")"
mode=${1:-current}
case "$mode" in
    current) test "$#" -le 1 ;;
    next) test "$#" -le 2 ;;
    stamp) test "$#" -eq 2 ;;
    *) echo "Usage: ./version.sh [next [pushed-tag] | stamp output-plist]" >&2; exit 2 ;;
esac

if [ ! -e .git ] || [ "$(git rev-parse --is-shallow-repository)" != false ]; then
    if [ "$mode" = next ]; then
        echo "Release calculation needs a full clone with tags." >&2
        exit 1
    fi
    # A source snapshot or shallow checkout can still build the app.
    if [ "$mode" = stamp ]; then cp Info.plist "$2"; fi
    plutil -extract CFBundleShortVersionString raw Info.plist
    exit
fi

# When validating a pushed tag, calculate what was due immediately before it.
exclude=""
if [ "$mode" = next ] && [ "$#" -eq 2 ]; then
    exclude=$2
    tagged=$(git rev-parse --verify "refs/tags/$exclude^{commit}")
    test "$tagged" = "$(git rev-parse HEAD)" || exit 1
fi

# The original untagged install was 0.1. Ignore prereleases and other branches.
base=0.1.0
range=HEAD
component='(0|[1-9][0-9]*)'
tags=$(git tag --list --merged HEAD --sort=-version:refname 'v*')
while IFS= read -r tag; do
    if [[ "$tag" != "$exclude" && "$tag" =~ ^v$component\.$component\.$component$ ]]; then
        base=${tag#v}
        range="refs/tags/$tag..HEAD"
        break
    fi
done <<< "$tags"

# Mark only the first line of each message. A quoted "feat:" in a body
# does not count, but a breaking change footer on any commit does.
bump=$(git log --no-notes --no-show-signature --format='%x01%B' "$range" |
    LC_ALL=C awk '
        /^\001/ {
            header=tolower(substr($0,2))
            if (header ~ /^[a-z0-9_-]+(\([^()]+\))?!:[ \t]+[^ \t]/) level=3
            if (level<2 && header ~ /^feat(\([^()]+\))?:[ \t]+[^ \t]/) level=2
            if (level<1 && header ~ /^(fix|perf|revert)(\([^()]+\))?:[ \t]+[^ \t]/) level=1
        }
        /^BREAKING[ -]CHANGE:[ \t]+[^ \t]/ { level=3 }
        END {print level+0}
    ')
IFS=. read -r major minor patch <<< "$base"
case "$bump" in
    3) major=$((major+1)); minor=0; patch=0 ;;
    2) minor=$((minor+1)); patch=0 ;;
    1) patch=$((patch+1)) ;;
    0) if [ "$mode" = next ]; then exit 0; fi ;;
esac
version="$major.$minor.$patch"
if [ "$mode" = stamp ]; then
    build=$(git rev-list --count HEAD)
    cp Info.plist "$2"
    plutil -replace CFBundleShortVersionString -string "$version" "$2"
    plutil -replace CFBundleVersion -string "$build" "$2"
fi
echo "$version"
