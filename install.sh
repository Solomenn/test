#!/bin/bash
# 在这台 Mac 上安装或更新 LidAwake：下载最新版 → 写免密码规则（只在第一次） → 换掉「应用程序」里的旧版 → 打开
# 用法：curl -fsSL https://raw.githubusercontent.com/Solomenn/test/lid-awake/install.sh | bash
#   测试用的环境变量：LID_ZIP=本地 zip（不下载，用这个）
set -euo pipefail
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
RULE=/etc/sudoers.d/lidawake

# 1. 拿到新版本
if [ -n "${LID_ZIP:-}" ]; then cp "$LID_ZIP" "$TMP/LidAwake.zip"
else curl -fsSL -o "$TMP/LidAwake.zip" https://raw.githubusercontent.com/Solomenn/test/lid-awake-shots/LidAwake.zip; fi
ditto -x -k "$TMP/LidAwake.zip" "$TMP"

# 2. 免密码规则在不在？
#   在 → 跳过，不问密码
#   不在 → 写一条：当前账户运行下面这两条完整的命令时不用密码，别的命令不受影响
if [ ! -e "$RULE" ]; then
  echo "#$(id -u) ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1" > "$TMP/rule"
  /usr/sbin/visudo -cf "$TMP/rule" >/dev/null   # 规则写错时在这里停下，不会放进系统
  echo "请输入开机密码（只有这一次；输入时不显示字符）"
  sudo /usr/bin/install -o root -g wheel -m 0440 "$TMP/rule" "$RULE"
fi

# 3. 退出旧的，换成新的，打开
pkill -x LidAwake 2>/dev/null || true
sleep 1
rm -rf /Applications/LidAwake.app
mv "$TMP/LidAwake.app" /Applications/LidAwake.app
open /Applications/LidAwake.app
echo "装好了：/Applications/LidAwake.app"
