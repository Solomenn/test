#!/bin/bash
# 编译 AC.app（只给 Apple 芯片），打包成 build/AccountyCat.zip
set -euo pipefail
cd "$(dirname "$0")/.."
rm -rf build && mkdir -p build
xcodebuild -version
xc() { xcodebuild build -project AC.xcodeproj -scheme AC -configuration Release \
  -destination "generic/platform=macOS" -derivedDataPath dd ARCHS=arm64 \
  CODE_SIGNING_ALLOWED=NO MARKETING_VERSION=1.0.5 -quiet; }
xc || { sleep 5; xc; }   # Xcode 的编译服务偶尔自己崩溃，崩了就再编译一次
cp -R dd/Build/Products/Release/AC.app build/
codesign --force --deep -s - --identifier dev.accountycat.AC build/AC.app
( cd build && ditto -c -k --keepParent AC.app AccountyCat.zip )
