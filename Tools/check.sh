#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
./build.sh debug
swiftc Tools/TestWindow.swift -o .build/PingYiFixture
.build/PingYiFixture &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
sleep 1
.build/屏译.app/Contents/MacOS/PingYi --check-ui --fixture "$pid" "$@"
