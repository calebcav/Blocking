#!/bin/bash
set -eu
cd "$(dirname "$0")"
project="$PWD"
folder="$project/.build/gpu-review"
mkdir -p "$folder"
sources=(Sources/{Model,Furnishing,WallContact,ShootPlan,TakeLog,Camera,MotionTracks,Cinema,ColorCube,Lighting,Render,Scan,RoomView,Builder,MetalRoom,RoomMotion}.swift Benchmarks/Review.swift)
for file in "${sources[@]}" Sources/{Trace.cpp,Bridge.h,Kernel.hpp,Cinema.hpp,Forms.hpp} "$0"; do
    if [[ ! -x "$folder/Review" || "$file" -nt "$folder/Review" ]]; then
        echo "Building the 3D renderer comparison…"
        clang++ -std=c++20 -O3 -ffast-math -c Sources/Trace.cpp -o "$folder/Trace.o"
        swiftc -O -module-cache-path "$PWD/.build/modules" -import-objc-header Sources/Bridge.h \
            "${sources[@]}" "$folder/Trace.o" -lc++ -o "$folder/Review"
        break
    fi
done
# Metal may search beside the executable for includes. Keep local headers
# and old diagnostic files out of both the executable and working directory.
run=$(mktemp -d "${TMPDIR:-/tmp}/BlockingReview.XXXXXXXX")
trap 'rm -rf "$run"' EXIT
cp "$folder/Review" "$run/Review"
./shader.sh > "$run/Room.metal"
echo "Testing the example apartment and a larger set…"
(cd "$run" && ./Review "$project")
