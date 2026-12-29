#!/bin/bash
# 装好软件 → 填一个假 DeepSeek key → 打开 Edge 看标题是 bilibili 的网页 → 看软件发了什么、有没有弹提醒
set -x
S=$PWD/shots; T=$(mktemp -d)
shot() { screencapture -x "$S/$1.png"; }
sudo pkill -f ci/mock.py; sudo sed -i '' '/api.deepseek.com/d' /etc/hosts; sudo dscacheutil -flushcache; sleep 1
# 真服务器认不认这个地址：不带有效 key 应该回 401
curl -s -o "$S/real-chat.txt" -w '%{http_code}\n' https://api.deepseek.com/chat/completions -H 'Authorization: Bearer sk-invalid' -H 'Content-Type: application/json' -d '{"model":"deepseek-flash","messages":[{"role":"user","content":"hi"}]}' >> "$S/real-chat.txt"
curl -s -w '\n%{http_code}\n' https://api.deepseek.com/user/balance -H 'Authorization: Bearer sk-invalid' > "$S/real-balance.txt"
# 假服务器
cat > $T/c.cnf <<CNF
[req]
distinguished_name=dn
x509_extensions=ext
prompt=no
[dn]
CN=api.deepseek.com
[ext]
subjectAltName=DNS:api.deepseek.com
extendedKeyUsage=serverAuth
basicConstraints=critical,CA:true
CNF
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 300 -keyout $T/k.pem -out $T/c.pem -config $T/c.cnf
sudo security authorizationdb write com.apple.trust-settings.admin allow
sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain $T/c.pem
echo "127.0.0.1 api.deepseek.com" | sudo tee -a /etc/hosts; sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder
sudo python3 ci/mock.py "$S/requests.jsonl" $T/c.pem $T/k.pem > "$S/mock.txt" 2>&1 &
sleep 2; curl -s https://api.deepseek.com/user/balance
# 先看第一次打开的引导页（还没有 key）
/Applications/AC.app/Contents/MacOS/AC > "$S/ac-first.txt" 2>&1 &
sleep 8
osa() { osascript -e "$1" & local P=$!; ( sleep 20; kill $P ) 2>/dev/null & wait $P; }
shot 0-first; pkill -x AC; sleep 1
# 新建一个知道密码的钥匙串放测试 key，并允许 AC 直接读，不弹窗
security create-keychain -p t test.kc; security unlock-keychain -p t test.kc; security set-keychain-settings test.kc
security list-keychains -d user -s test.kc $(security list-keychains -d user | xargs); security default-keychain -s test.kc
security add-generic-password -A -U -s dev.accountycat.credentials -a openrouter_api_key -w sk-test0123456789 test.kc
H=$(codesign -dvvv /Applications/AC.app 2>&1 | sed -n 's/^CDHash=//p')
security set-generic-password-partition-list -S "apple-tool:,apple:,cdhash:$H" -s dev.accountycat.credentials -a openrouter_api_key -k t test.kc
defaults write dev.accountycat.AC acOnboardingWizardCompleted -bool true
defaults write dev.accountycat.AC acOnboardingWizardEverCompleted -bool true
mkdir -p "$HOME/Library/Application Support/AC"
cat > "$HOME/Library/Application Support/AC/state.json" <<J
{"goalsText":"查 GRPO 的资料，不看 B 站视频","debugMode":true,"monitoringConfiguration":{"inferenceBackend":"open_router","cadenceMode":"sharp"}}
J
echo '<title>【搞笑】猫咪合集_哔哩哔哩_bilibili</title><h1>bilibili</h1>' > $T/b.html
"/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge" --no-first-run --no-default-browser-check "file://$T/b.html" > /dev/null 2>&1 &
sleep 8; shot 1-edge
/Applications/AC.app/Contents/MacOS/AC > "$S/ac-out.txt" 2>&1 &
sleep 8
osa() { osascript -e "$1" & local P=$!; ( sleep 20; kill $P ) 2>/dev/null & wait $P; }
osa 'tell application "Microsoft Edge" to activate'
for i in 1 2 3 4 5 6 7; do sleep 13; shot 2-watch-$i; done
osa 'tell application "System Events" to tell process "AC" to click menu bar item 1 of menu bar 2' || osa 'tell application "System Events" to tell process "AC" to click menu bar item 1 of menu bar 1'
sleep 3; shot 3-panel
osa 'tell application "System Events" to keystroke "," using command down'; sleep 3; shot 4-settings
osa 'tell application "System Events" to tell process "AC" to get {role, description, name} of entire contents of window 1' > "$S/ui.txt" 2>&1
ls -R "$HOME/Library/Application Support/AC" | head -60 > "$S/files.txt"
cp "$HOME/Library/Application Support/AC/state.json" "$S/state.txt"
find "$HOME/Library/Application Support/AC" -name "*.log" -exec tail -c 60000 {} \; > "$S/ac-log.txt"
{ pgrep -x AC; ls ~/Library/Logs/DiagnosticReports; } > "$S/alive.txt"
pkill -x "Microsoft Edge"; true
