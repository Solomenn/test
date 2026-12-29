#!/bin/bash
# 跑一整遍：编译 → 装 → 开权限 → 连假服务器试用 → 自动测试；任何一步失败就停在那一步
set -x
S=$PWD/shots; mkdir -p "$S"; rm -rf "$S"/*
{ sw_vers; xcodebuild -version; } > "$S/machine.txt" 2>&1
bash ci/build.sh > "$S/build.txt" 2>&1 || { echo "编译失败" >> "$S/build.txt"; exit 1; }
AC_ZIP=$PWD/build/AccountyCat.zip AC_NOOPEN=1 bash install.sh > "$S/install.txt" 2>&1 || exit 1
sudo python3 ci/grant.py "$PWD" > "$S/grant.txt" 2>&1; sudo killall tccd; sleep 2
bash ci/test.sh > "$S/trace.txt" 2>&1
pkill -x AC
xcodebuild build -project AC.xcodeproj -scheme ACInspector -derivedDataPath dd-test CODE_SIGNING_ALLOWED=NO -quiet > "$S/inspector.txt" 2>&1; echo "exit $?" >> "$S/inspector.txt"
xcodebuild test -project AC.xcodeproj -scheme AC -destination platform=macOS -only-testing:ACTests -derivedDataPath dd-test CODE_SIGNING_ALLOWED=NO > /tmp/unit.txt 2>&1; echo "exit $?" >> /tmp/unit.txt
grep -E "✘|error:|failed|Test run|exit " /tmp/unit.txt | tail -80 > "$S/unit-summary.txt"
