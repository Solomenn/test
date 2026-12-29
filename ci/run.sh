#!/bin/bash
export GIT_CONFIG_NOSYSTEM=1   # 不让 git 去问钥匙串，否则会弹窗卡住
# 跑一整遍：编译 → 装 → 开权限 → 连假服务器试用 → 自动测试
#   每一步都有时间上限（秒），到时间就结束这一步；每做完一步就把结果推到 accountycat-deepseek-shots
S=$PWD/shots; mkdir -p "$S"; rm -rf "$S"/*
step() { # step 名字 上限 命令...
  local N=$1 T=$2; shift 2; local B=$(date +%s)
  perl -e 'setpgrp; $t=shift; $p=fork; if(!$p){setpgrp; exec @ARGV} $SIG{ALRM}=sub{kill -9,$p; exit 124}; alarm $t; waitpid $p,0; exit $?>>8' "$T" "$@" > "$S/$N.txt" 2>&1 < /dev/null
  local R=$?; echo "$N exit=$R $(( $(date +%s) - B ))s" >> "$S/steps.txt"; tail -c 200000 "$S/$N.txt" > /tmp/t && cp /tmp/t "$S/$N.txt"
  git rev-parse HEAD > "$S/sha.txt"
  ( cd "$S"; rm -rf .git; git init -q -b s; git add -A
    git -c user.name=Solomenn -c user.email=Solomenn@users.noreply.github.com commit -qm shots
    git push -qf "https://x-access-token:$GH_TOKEN@github.com/$GITHUB_REPOSITORY" s:accountycat-deepseek-shots; rm -rf .git )
  return $R
}
step machine 30 bash -c 'sw_vers; xcodebuild -version'
step build 1200 bash ci/build.sh || exit 1
step install 120 env AC_ZIP=$PWD/build/AccountyCat.zip AC_NOOPEN=1 bash install.sh || exit 1
step grant 60 bash -c 'sudo python3 ci/grant.py "$PWD"; sudo killall tccd; sleep 2'
bash ci/beat.sh > /dev/null 2>&1 & BEAT=$!
step trace 300 bash ci/test.sh
sudo pkill -f ci/mock.py; pkill -x AC; kill $BEAT; security default-keychain -s login.keychain
step unit 1200 bash -c 'xcodebuild test -project AC.xcodeproj -scheme AC -destination platform=macOS -only-testing:ACTests -derivedDataPath dd-test CODE_SIGNING_ALLOWED=NO 2>&1 | grep -E "✘|error:|failed|Test run|TEST " | tail -100'
step publish 120 bash -c 'gh release create accountycat-deepseek build/AccountyCat.zip --target accountycat-deepseek --latest=false --title "AccountyCat（可用 DeepSeek key）" --notes "基于 strjonas/AccountyCat 1.0.5（MIT 许可），加了直接调用 DeepSeek 的功能。只支持 Apple 芯片、macOS 26 或更新。" || gh release upload accountycat-deepseek build/AccountyCat.zip --clobber'
step inspector 900 xcodebuild build -project AC.xcodeproj -scheme ACInspector -derivedDataPath dd-test CODE_SIGNING_ALLOWED=NO -quiet
echo done >> "$S/steps.txt"; step finish 5 true
