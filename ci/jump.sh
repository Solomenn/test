#!/bin/bash
# 测试：点标题展开、收起时，标题的位置一点都不能变。结果写进 shots/jump.txt
#   五个"点击标题展开"的盒子像用户桌面上那样上下排着，"文档"放在屏幕底部附近
set -x
cd "$(dirname "$0")/.."
S=$PWD/shots; B=build; D=~/Desktop; DUMP=$S/dump.json
shot() { screencapture -x "$S/$1.png"; }
say() { echo "$*" | tee -a "$S/jump.txt"; }
# title 盒子名 → 标题左上角的 x、y（以屏幕左上角为原点）；标题在盒子底部时（朝上展开）按底部算
title() { python3 -c "
import json
for b in json.load(open('$DUMP')):
    if b['name']=='$1': print(round(b['x'],1), round(b['y']+(b['h']-32 if b.get('up') else 0),1))"; }
info() { python3 -c "
import json
for b in json.load(open('$DUMP')):
    if b['name']=='$1': print('folded', b['folded'], 'size', round(b['w']), 'x', round(b['h']), 'inScreen', b['inScreen'])"; }
mkdir -p $D
for f in 甲 乙 丙; do mkdir -p $D/$f; echo x > $D/$f.txt; cp /System/Library/CoreServices/DefaultDesktop.heic $D/$f.heic 2>/dev/null || echo x > $D/$f.png; echo x > $D/$f.zip; done
python3 - <<P
import json
# top：标题顶边离屏幕顶边多远；x、y、w、h 按程序的写法存（y 从屏幕底边往上算）
def b(i,n,top,x,w,h): return dict(id=i,name=n,kind=i,x=x,y=768-top-h,w=w,h=h,collapsed=True,clickFold=True)
s=dict(boxes=[b("image","图片",60,664,340,210), b("other","其他",110,664,340,240), b("recent","最近使用",160,664,340,210),
  b("folder","文件夹",210,664,340,560), b("document","文档",600,604,400,300)], assign={}, inode={})
open("/tmp/saved.hex","w").write(json.dumps(s,ensure_ascii=False).encode().hex())
P
defaults write com.solomenn.desktopboxes saved -data "$(cat /tmp/saved.hex)"
defaults write com.solomenn.desktopboxes dumpPath "$DUMP"
open /Applications/DesktopBoxes.app; sleep 7; shot j0-start
# 每个盒子：点标题（按着时鼠标滑动几点）→ 展开；在同一个地方再点一下 → 收起。三次标题位置要完全一样
for spec in "图片 0 0" "图片 -5 2" "其他 4 -4" "最近使用 -6 1" "文件夹 3 5" "文档 0 0" "文档 -5 3"; do
  set -- $spec; P0=$(title $1); read X Y <<< "$P0"; X=$(python3 -c "print(int($X+170))"); Y=$(python3 -c "print(int($Y+16))")
  $B/Mouse jclick $X $Y $2 $3; sleep 1; P1=$(title $1); I1=$(info $1); shot "j-$1-$2-open"
  $B/Mouse jclick $X $Y $2 $3; sleep 1; P2=$(title $1); I2=$(info $1)
  [ "$P0" = "$P1" ] && [ "$P0" = "$P2" ] && [[ "$I1" == "folded False"*"inScreen True" ]] && [[ "$I2" == "folded True"* ]] && R=通过 || R=失败
  say "$R 点 ${1}（滑动 $2,${3}）：标题 $P0 → 展开后 ${P1}（${I1}）→ 收起后 ${P2}（${I2}）"
done
# 连着快点五下（展开、收起的动画还没放完就点下一次）→ 位置不变
P0=$(title 最近使用); read X Y <<< "$P0"; X=$(python3 -c "print(int($X+170))"); Y=$(python3 -c "print(int($Y+16))")
for i in 1 2 3 4 5; do $B/Mouse jclick $X $Y 4 2; done; sleep 1.2; $B/Mouse click 300 400; sleep 1.2
P1=$(title 最近使用); [ "$P0" = "$P1" ] && R=通过 || R=失败; say "$R 快速连点 最近使用：$P0 → $P1"
# 展开着往左拖 120 点 → 只挪 120，收起后标题就在拖到的地方，展开的大小不变
for n in 最近使用 文档; do
  P0=$(title $n); read X Y <<< "$P0"; X=$(python3 -c "print(int($X+170))"); Y=$(python3 -c "print(int($Y+16))")
  $B/Mouse click $X $Y; sleep 1; I0=$(info $n)
  $B/Mouse down $X $Y; for i in 1 2 3 4 5 6; do $B/Mouse move $((X-i*20)) $Y; done; $B/Mouse up $((X-120)) $Y; sleep 1; P1=$(title $n)
  $B/Mouse click 300 400; sleep 1; P2=$(title $n)
  $B/Mouse click $((X-120)) $Y; sleep 1; P3=$(title $n); I3=$(info $n); shot "j-$n-dragged"; $B/Mouse click 300 400; sleep 1
  [ "$P1" = "$P2" ] && [ "$P1" = "$P3" ] && [ "$I0" = "$I3" ] && [ "$P0" != "$P1" ] && R=通过 || R=失败
  say "$R 展开着拖 ${n}：$P0 → ${P1}，收起 ${P2}，再展开 ${P3}（$I0 → ${I3}）"
done
osascript -e 'quit app id "com.solomenn.desktopboxes"'; sleep 2
cp ~/Library/Logs/DiagnosticReports/DesktopBoxes* $S/ 2>/dev/null
true
