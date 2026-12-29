#!/bin/bash
export GIT_CONFIG_NOSYSTEM=1   # 不让 git 去问钥匙串，否则会弹窗卡住
# 每 20 秒把现场（截图、进程、已有记录）推到 accountycat-deepseek-beat，试用卡住时也能看到停在哪
for n in $(seq 1 60); do
  D=/tmp/beat; rm -rf $D; mkdir $D; cp shots/*.txt shots/*.jsonl shots/*.png $D/ 2>/dev/null
  ( screencapture -x $D/now.png & P=$!; sleep 4; kill $P ) 2>/dev/null
  ps -axo pid,ppid,etime,stat,rss,command | grep -v "\[" | cut -c1-200 > $D/ps.txt; vm_stat > $D/vm.txt; date -u > $D/time.txt
  ( cd $D; git init -q -b s; git add -A; git -c user.name=Solomenn -c user.email=Solomenn@users.noreply.github.com commit -qm beat
    perl -e 'alarm 15; exec @ARGV' git push -qf "https://x-access-token:$GH_TOKEN@github.com/$GITHUB_REPOSITORY" s:accountycat-deepseek-beat )
  sleep 16
done
