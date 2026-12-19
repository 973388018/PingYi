#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
config="${1:-release}"
out="$PWD/dist"
minimum=14.0
case "$config" in
    universal)
        out="$out/Universal"
        bin="$PWD/.build/universal"
        mkdir -p "$bin"
        for arch in arm64 x86_64; do
            echo "Building for macOS 14+ ($arch)"
            xcrun swiftc -swift-version 5 -Osize -whole-module-optimization -parse-as-library \
                -module-name PingYi -target "$arch-apple-macosx14.0" -sdk "$(xcrun --show-sdk-path)" \
                Sources/PingYi/*.swift -o "$bin/PingYi-$arch"
        done
        xcrun lipo -create "$bin/PingYi-arm64" "$bin/PingYi-x86_64" -output "$bin/PingYi"
        ;;
    debug|release)
        if [[ "$config" == release && "$(sysctl -n machdep.cpu.brand_string)" == "Apple M6"* ]]; then
            echo "Building for Apple M6"
            minimum=26.0
            swift build -c "$config" -Xswiftc -target-cpu -Xswiftc apple-m6
        else
            swift build -c "$config"
        fi
        bin="$(swift build -c "$config" --show-bin-path)"
        if [[ "$config" == debug ]]; then out="$PWD/.build"; fi
        ;;
    *) echo "Usage: ./build.sh [release|debug|universal]" >&2; exit 2 ;;
esac
app="$out/屏译.app"
mkdir -p "$app/Contents/"{MacOS,Resources}
cp Resources/Info.plist "$app/Contents/Info.plist"
plutil -replace LSMinimumSystemVersion -string "$minimum" "$app/Contents/Info.plist"
cp "$bin/PingYi" "$app/Contents/MacOS/PingYi"
if [[ ! -e Resources/AppIcon.icns || Tools/Icon.swift -nt Resources/AppIcon.icns ]]; then
    swift Tools/Icon.swift
    iconutil -c icns .build/AppIcon.iconset -o Resources/AppIcon.icns
fi
cp Resources/AppIcon.icns "$app/Contents/Resources/"
if [[ "$config" != debug ]]; then xcrun strip -x -S "$app/Contents/MacOS/PingYi"; fi
codesign --force --sign - --identifier com.haojun.pingyi "$app"
codesign --verify --strict --all-architectures "$app"
if [[ "$config" != debug ]]; then
    ditto -c -k --norsrc --noextattr --keepParent "$app" "$out/屏译.zip"
fi
echo "$app"
