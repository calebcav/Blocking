#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p .build/benchmark
./shader.sh > .build/Room.metal
clang++ -std=c++20 -O3 -ffast-math -c Sources/Trace.cpp -o .build/benchmark/Trace.o
for name in Reference Compare Motion; do
    swiftc -O -module-cache-path "$PWD/.build/modules" -import-objc-header Sources/Bridge.h Sources/{Model,Furnishing,WallContact,ShootPlan,TakeLog,Camera,MotionTracks,Cinema,ColorCube,Lighting,Render,Scan,RoomView,Builder,MetalRoom,RoomMotion}.swift "Benchmarks/$name.swift" .build/benchmark/Trace.o -lc++ -o ".build/benchmark/$name"
done
.build/benchmark/Reference .build/benchmark
.build/benchmark/Compare
.build/benchmark/Motion
