#!/bin/bash
# 测试，每一步截图，结果写进 shots/result.txt：
# 1. 不开 CloseToQuit，点 Alpha 窗口的 × → 只关窗口，Alpha 进程还在
# 2. 打开 CloseToQuit，点 Beta 窗口的 × → Beta 进程退出
# 3. 在 Gamma 窗口的 × 上按下，拖开再松开 → 窗口不关，Gamma 进程还在
set -x
cd "$(dirname "$0")/.."
S=shots
mkdir -p $S
B=build
shot() { screencapture -x "$S/$1.png"; }
say() { echo "$*" | tee -a $S/result.txt; }
alive() { kill -0 "$1" 2>/dev/null && echo 还在 || echo 已退出; }
# check 实际结果 应有结果：两者一样写"对"，不一样写"不对"
check() { [ "$1" = "$2" ] && echo 对 || echo 不对; }

$B/TestWin Alpha 200 300 & A=$!
sleep 3
shot 01-alpha
read X Y < /tmp/Alpha-close.txt
$B/Mouse click $X $Y
sleep 2
shot 02-alpha-clicked
R=$(alive $A); say "1. 没开 CloseToQuit，点 Alpha 的 ×：Alpha 进程${R}（应为 还在）$(check $R 还在)"
kill $A

open $B/CloseToQuit.app
sleep 4
$B/TestWin Beta 200 300 & BP=$!
sleep 3
shot 03-beta
read X Y < /tmp/Beta-close.txt
$B/Mouse click $X $Y
sleep 2
shot 04-beta-clicked
R=$(alive $BP); say "2. 开着 CloseToQuit，点 Beta 的 ×：Beta 进程${R}（应为 已退出）$(check $R 已退出)"

$B/TestWin Gamma 200 300 & G=$!
sleep 3
read X Y < /tmp/Gamma-close.txt
$B/Mouse down $X $Y
$B/Mouse move $((X + 150)) $((Y + 150))
$B/Mouse up $((X + 150)) $((Y + 150))
sleep 2
shot 05-gamma-dragged-away
R=$(alive $G); say "3. 在 Gamma 的 × 上按下、拖开再松开：Gamma 进程${R}（应为 还在）$(check $R 还在)"

$B/TestWin Delta 200 300 2 & D=$!
sleep 3
shot 06-delta-two-windows
read X Y < <(sed -n 2p /tmp/Delta-close.txt)
$B/Mouse click $X $Y
sleep 2
shot 07-delta-2-closed
R=$(alive $D); say "4a. Delta 开着 2 个窗口，点 Delta 2 的 ×：Delta 进程${R}（应为 还在）$(check $R 还在)"
read X Y < <(sed -n 1p /tmp/Delta-close.txt)
$B/Mouse click $X $Y
sleep 2
shot 08-delta-1-closed
R=$(alive $D); say "4b. 再点最后一个窗口 Delta 1 的 ×：Delta 进程${R}（应为 已退出）$(check $R 已退出)"
