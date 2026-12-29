#!/bin/bash
# 拿到机器后不结束：仓库有新提交就跑一遍 ci/run.sh，把结果推到 accountycat-deepseek-shots；
#   有 ci/publish 这个文件 → 发布到 Releases；有 ci/stop 这个文件 → 结束；最多开 100 分钟
END=$(( $(date +%s) + 6000 )); LAST=""
while [ $(date +%s) -lt $END ]; do
  git pull -q --ff-only
  if [ -f ci/publish ] && [ -f build/AccountyCat.zip ] && [ ! -f /tmp/published ]; then
    gh release create accountycat-deepseek build/AccountyCat.zip --target accountycat-deepseek --latest=false --title "AccountyCat（可用 DeepSeek key）" --notes "基于 strjonas/AccountyCat 1.0.5（MIT 许可），加了直接调用 DeepSeek 的功能。只支持 Apple 芯片、macOS 26 或更新。" \
      || gh release upload accountycat-deepseek build/AccountyCat.zip --clobber
    touch /tmp/published
  fi
  [ -f ci/stop ] && exit 0
  NOW=$(git rev-parse HEAD:AC HEAD:ACShared HEAD:ACTests HEAD:ci HEAD:install.sh | shasum)
  if [ "$NOW" != "$LAST" ] && [ ! -f ci/publish ]; then
    LAST=$NOW
    bash ci/run.sh > /tmp/run.txt 2>&1; tail -40 /tmp/run.txt > shots/run.txt
    git rev-parse HEAD > shots/sha.txt
    ( cd shots; rm -rf .git; git init -q -b s; git add -A
      git -c user.name=Solomenn -c user.email=Solomenn@users.noreply.github.com commit -qm "shots"
      git push -qf "https://x-access-token:$GH_TOKEN@github.com/$GITHUB_REPOSITORY" s:accountycat-deepseek-shots; rm -rf .git )
  fi
  sleep 5
done
