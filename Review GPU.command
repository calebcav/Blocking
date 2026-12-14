#!/bin/bash
set -eu
cd "$(dirname "$0")"
folder="$PWD/.build/gpu-review"
mkdir -p "$folder"
sources=(Sources/{Model,Camera,Cinema,Lighting,Render,Scan,RoomView,Builder,MetalRoom,RoomMotion}.swift Benchmarks/Review.swift)
for file in "${sources[@]}" Sources/{Trace.cpp,Bridge.h,Kernel.hpp,Cinema.hpp,Forms.hpp} "$0"; do
    if [[ ! -x "$folder/Review" || "$file" -nt "$folder/Review" ]]; then
        echo "Building the 3D renderer comparison…"
        clang++ -std=c++20 -O3 -ffast-math -c Sources/Trace.cpp -o "$folder/Trace.o"
        swiftc -O -module-cache-path "$PWD/.build/modules" -import-objc-header Sources/Bridge.h \
            "${sources[@]}" "$folder/Trace.o" -lc++ -o "$folder/Review"
        break
    fi
done
./shader.sh > "$folder/Room.metal"
echo "Testing the example apartment and a larger set…"
"$folder/Review"
