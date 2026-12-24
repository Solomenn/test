#!/bin/bash
# 每隔 5 秒看一次仓库：$TEST 变了 → 跑一遍并推送 shots；有 $STOP → 结束；最多开 75 分钟
TEST=${TEST:-ci/test.sh}; STOP=${STOP:-ci/stop}; SHOTS=${SHOTS:-cardinal-build-shots}
END=$(( $(date +%s) + 4500 )); LAST=""
while [ $(date +%s) -lt $END ]; do
  git pull -q --ff-only 2>/dev/null
  [ -f "$STOP" ] && exit 0
  NOW=$(shasum "$TEST" | cut -c1-40)
  if [ "$NOW" != "$LAST" ]; then
    LAST=$NOW; find shots -type f ! -name build.txt ! -name machine.txt -delete
    bash "$TEST" > shots/trace.txt 2>&1 & P=$!
    ( sleep 1200; kill $P ) 2>/dev/null & W=$!
    wait $P; kill $W 2>/dev/null
    git rev-parse HEAD > shots/sha.txt
    ( cd shots; rm -rf .git; git init -q -b s; git add -A
      git -c user.name=Solomenn -c user.email=Solomenn@users.noreply.github.com commit -qm "shots"
      git push -qf "https://x-access-token:$GH_TOKEN@github.com/$GITHUB_REPOSITORY" "s:$SHOTS"; rm -rf .git )
  fi
  sleep 5
done
