#!/bin/bash
# 在这台 Mac 上安装 Cardinal：下载 → 退出旧的 → 换成新的 → 打开
# 用法：curl -fsSL https://raw.githubusercontent.com/Solomenn/test/cardinal-build/install.sh | bash
#   测试用：CARDINAL_ZIP=本地 zip（不下载，用这个）
set -euo pipefail
URL="https://github.com/Solomenn/test/releases/download/cardinal-build/Cardinal.zip"
APP=/Applications/Cardinal.app
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
if [ -n "${CARDINAL_ZIP:-}" ]; then cp "$CARDINAL_ZIP" "$TMP/Cardinal.zip"; else curl -fsSL -o "$TMP/Cardinal.zip" "$URL"; fi
ditto -x -k "$TMP/Cardinal.zip" "$TMP/new"
xattr -cr "$TMP/new/Cardinal.app"
codesign --verify --deep --strict "$TMP/new/Cardinal.app"
osascript -e 'quit app "Cardinal"' 2>/dev/null || true
for i in 1 2 3 4 5 6 7 8 9 10; do pgrep -x cardinal >/dev/null || break; sleep 1; done
pkill -x cardinal 2>/dev/null || true
rm -rf "$APP"
mv "$TMP/new/Cardinal.app" "$APP"
# 新旧签名不同，旧的「完全磁盘访问权限」记录对不上新的，清掉后重新打开一次就行
tccutil reset SystemPolicyAllFiles com.cardinal.one >/dev/null || true
open "$APP"
echo "装好了：$APP"
