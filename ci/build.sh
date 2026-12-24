#!/bin/bash
# 编译 Cardinal.app（Apple 芯片）：用 Cardinal 作者 2026-12-10 的源码，再加上 ci/cardinal.patch 里的改动（动画、操作逻辑）
set -euxo pipefail
# macOS 27 会拒绝加载被 strip 过的编译插件，所以编译插件不做 strip
export CARGO_PROFILE_RELEASE_BUILD_OVERRIDE_DEBUG=1 CARGO_PROFILE_RELEASE_BUILD_OVERRIDE_STRIP=none
rm -rf src-cardinal
COMMIT=b3ab9da5c4ed1495b6e068db5df193e1294b9df2
git clone -q https://github.com/cardisoft/cardinal src-cardinal
cd src-cardinal; git checkout -q $COMMIT
git apply ../ci/cardinal.patch
rustup toolchain install nightly-2025-12-11 --profile minimal
cd cardinal; npm ci; npm run tauri build -- --bundles app
rm -rf ../../build; mkdir ../../build
cp -R src-tauri/target/release/bundle/macos/Cardinal.app ../../build/
cd ../../build; codesign --verify --deep --strict -vv Cardinal.app; file Cardinal.app/Contents/MacOS/cardinal
ditto -c -k --keepParent Cardinal.app Cardinal.zip
