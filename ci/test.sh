#!/bin/bash
# 测试，每一步截图，结果写进 shots/result.txt：
# 1. 左键点图标 → 弹出密码框；按 Esc 取消 → 睡眠设置不变
# 2. 让测试机不再问密码，左键点图标 → 变成合盖不睡；再点一次 → 恢复正常睡眠
# 3. 在终端里用 pmset 改设置 → 图标跟着换
# 4. 右键点图标 → 出现菜单，设置不变
# 5. 退出程序 → 设置不变
set -x
cd "$(dirname "$0")/.."
S=shots; B=build
shot() { screencapture -x "$S/$1.png"; }
say() { echo "$*" | tee -a $S/result.txt; }
state() { pmset -g | awk '/SleepDisabled/{v=$2} END{print v+0}'; }
check() { [ "$2" = "$3" ] && say "$1：$2 对" || say "$1：$2（应为 $3）不对"; }

say "开始时 SleepDisabled = $(state)"
open $B/LidAwake.app; sleep 4
P=$(pgrep -x LidAwake)
read X Y < <($B/IconPos $P); say "图标位置 $X $Y"
shot 01-moon

$B/Mouse click $X $Y; sleep 4; shot 02-password
$B/Mouse key 53 0 0; sleep 3; shot 03-cancelled
check "1. 取消密码框后的设置" "$(state)" 0

sudo security authorizationdb write system.privilege.admin allow   # 只在测试机上：不再问密码
$B/Mouse click $X $Y; sleep 4; shot 04-sun
check "2a. 左键点一次后的设置" "$(state)" 1
$B/Mouse click $X $Y; sleep 4; shot 05-moon
check "2b. 再点一次后的设置" "$(state)" 0

sudo pmset -a disablesleep 1; sleep 4; shot 06-terminal-on
$B/Mouse rclick $X $Y; sleep 2; shot 07-menu
$B/Mouse key 53 0 0; sleep 1
check "4. 右键后的设置" "$(state)" 1
osascript -e 'quit app id "com.solomenn.lidawake"' || true
sleep 1; kill $P 2>/dev/null; sleep 1
check "5. 退出后的设置" "$(state)" 1
sudo pmset -a disablesleep 0
