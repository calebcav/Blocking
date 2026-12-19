#!/bin/bash
set -eu
cd "$(dirname "$0")"
./Tests/Version.sh
mkdir -p .build
clang++ -std=c++20 -O3 -ffast-math -c Sources/Trace.cpp -o .build/Trace.o
clang++ -std=c++20 -O3 -ffast-math -c Tests/Upload.cpp -o .build/Upload.o
swiftc -O -module-cache-path "$PWD/.build/modules" -import-objc-header Tests/Upload.h Sources/{Appearance,Model,Furnishing,WallContact,RoomOutline,ShootPlan,TakeLog,PlanMovie,PlanPDF,Restart,Releases,Camera,MotionTracks,Cinema,ColorCube,Lighting,Render,Scan,RoomView,Builder,MetalRoom,RoomMotion}.swift Tools/Installer.swift Tests/{AppearanceChecks,main}.swift .build/Trace.o .build/Upload.o -lc++ -o .build/tests
.build/tests
