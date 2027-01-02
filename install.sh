#!/bin/bash
# 在这台 Mac 上安装或更新 LidAwake：下载最新版 → 退出旧的 → 换掉「应用程序」里的旧版 → 打开
# 用法：curl -fsSL https://raw.githubusercontent.com/Solomenn/test/lid-awake/install.sh | bash
set -euo pipefail
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
curl -fsSL -o "$TMP/LidAwake.zip" https://raw.githubusercontent.com/Solomenn/test/lid-awake-shots/LidAwake.zip
ditto -x -k "$TMP/LidAwake.zip" "$TMP"
pkill -x LidAwake 2>/dev/null || true
sleep 1
rm -rf /Applications/LidAwake.app
mv "$TMP/LidAwake.app" /Applications/LidAwake.app
open /Applications/LidAwake.app
echo "装好了：/Applications/LidAwake.app"
