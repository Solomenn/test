#!/bin/bash
# 编译 CloseToQuit.app（Apple 芯片和 Intel 芯片的 Mac 都能运行），再编译两个测试工具
set -euo pipefail
cd "$(dirname "$0")/.."
rm -rf build && mkdir -p build

for ARCH in arm64 x86_64; do
  swiftc -O -parse-as-library -target "$ARCH-apple-macos13" Sources/CloseToQuit.swift -o "build/arch-$ARCH"
done

APP=build/CloseToQuit.app
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create -output "$APP/Contents/MacOS/CloseToQuit" build/arch-arm64 build/arch-x86_64
cp Info.plist "$APP/Contents/Info.plist"
cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"   # 图标
codesign --force --deep -s - --identifier com.solomenn.closetoquit "$APP"

swiftc -O -parse-as-library ci/TestWin.swift -o build/TestWin
swiftc -O -parse-as-library ci/Mouse.swift -o build/Mouse
