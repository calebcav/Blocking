#!/bin/bash
set -eu
cd "$(dirname "$0")"
# Runtime compilation works with the Metal framework shipped on macOS.
awk '/^#include "Forms.hpp"/ {while ((getline line < "Sources/Forms.hpp")>0) print line;next} {print}' Sources/Kernel.hpp Sources/Room.metal
