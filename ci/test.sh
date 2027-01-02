#!/bin/bash
# 测试，每一步截图，结果写进 shots/result.txt：
# 测试机的账户本来运行什么都不用密码，所以先加一条规则，让它和普通 Mac 一样：运行 pmset 要密码
# 1. 没有免密码规则时，左键点图标 → 弹出密码框；按 Esc 取消 → 设置不变
# 2. 运行 install.sh → 左键点图标 → 不弹密码框，变成合盖不睡；再点一次 → 恢复
# 3. 免密码规则只放行那两条命令，pmset 的别的用法仍然要密码
# 4. 右键点图标 → 出现菜单，设置不变
# 5. 退出程序 → 设置不变
set -x
cd "$(dirname "$0")/.."
S=shots; B=build
shot() { screencapture -x "$S/$1.png"; }
say() { echo "$*" | tee -a $S/result.txt; }
state() { pmset -g | awk '/SleepDisabled/{v=$2} END{print v+0}'; }
check() { [ "$2" = "$3" ] && say "$1：$2 对" || say "$1：$2（应为 $3）不对"; }
free() { sudo -n /usr/bin/pmset "$@" >/dev/null 2>&1 && echo 不用密码 || echo 要密码; }

# 后读到的规则优先，所以把测试机自己的规则文件改名排到最前
for f in $(sudo ls /etc/sudoers.d); do sudo mv "/etc/sudoers.d/$f" "/etc/sudoers.d/00-$f"; done
echo "$(id -un) ALL=(ALL) PASSWD: /usr/bin/pmset" | sudo tee /etc/sudoers.d/01-pmset >/dev/null
sudo chmod 0440 /etc/sudoers.d/01-pmset
check "0. 安装前运行那条命令" "$(free -a disablesleep 0)" 要密码

open $B/LidAwake.app; sleep 4
read X Y < <($B/IconPos $(pgrep -x LidAwake))
$B/Mouse click $X $Y; sleep 4; shot 01-password
$B/Mouse key 53 0 0; sleep 3; shot 02-cancelled
check "1. 取消密码框后的设置" "$(state)" 0

LID_ZIP=$S/LidAwake.zip bash install.sh; sleep 4
P=$(pgrep -x LidAwake); ps -o command= -p $P
read X Y < <($B/IconPos $P)
$B/Mouse click $X $Y; sleep 2; shot 03-sun
check "2a. 安装后左键点一次的设置" "$(state)" 1
$B/Mouse click $X $Y; sleep 2; shot 04-moon
check "2b. 再点一次的设置" "$(state)" 0
check "3. pmset 的别的用法" "$(free -a displaysleep 10)" 要密码

$B/Mouse click $X $Y; sleep 2
LID_ZIP=$S/LidAwake.zip bash install.sh; sleep 4; shot 05-updated
P=$(pgrep -x LidAwake)
$B/Mouse rclick $X $Y; sleep 2; shot 06-menu
$B/Mouse key 53 0 0; sleep 1
check "4. 更新、右键后的设置" "$(state)" 1
kill $P; sleep 1
check "5. 退出后的设置" "$(state)" 1
sudo -n /usr/bin/pmset -a disablesleep 0
