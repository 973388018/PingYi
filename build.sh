#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
config="${1:-release}"
if [[ "$config" == release && "$(sysctl -n machdep.cpu.brand_string)" == "Apple M6"* ]]; then
    echo "Building for Apple M6"
    swift build -c "$config" -Xswiftc -target-cpu -Xswiftc apple-m6
else
    swift build -c "$config"
fi
bin="$(swift build -c "$config" --show-bin-path)"
app="$PWD/dist/屏译.app"
if [[ "$config" == debug ]]; then app="$PWD/.build/屏译.app"; fi
mkdir -p "$app/Contents/"{MacOS,Resources}
cp Resources/Info.plist "$app/Contents/Info.plist"
cp "$bin/PingYi" "$app/Contents/MacOS/PingYi"
if [[ ! -e Resources/AppIcon.icns || Tools/Icon.swift -nt Resources/AppIcon.icns ]]; then
    swift Tools/Icon.swift
    iconutil -c icns .build/AppIcon.iconset -o Resources/AppIcon.icns
fi
cp Resources/AppIcon.icns "$app/Contents/Resources/"
codesign --force --sign - --identifier com.haojun.pingyi "$app"
codesign --verify --strict "$app"
if [[ "$config" == release ]]; then
    ditto -c -k --sequesterRsrc --keepParent "$app" "$PWD/dist/屏译.zip"
fi
echo "$app"
