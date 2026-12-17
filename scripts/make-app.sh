#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."

fail() { printf '%s\n' "$1" >&2; exit 1; }

xcode_dev=/Applications/Xcode.app/Contents/Developer
[[ -d $xcode_dev ]] || fail "找不到 Xcode：$xcode_dev"
export DEVELOPER_DIR="$xcode_dev"

[[ -f Info.plist ]] || fail '缺少 Info.plist'
[[ -f Resources/AppIcon.icns ]] || fail '缺少 Resources/AppIcon.icns'

# debug 产物启动时崩在 SwiftUI 视图状态拷贝（swift_retain 越界，EXC_BAD_ACCESS），release 正常——
# 打包固定用 release（check.sh 的测试仍走 debug）。
swift build -c release >/dev/null

bin_dir=$(swift build -c release --show-bin-path)
app=.build/拾色.app

rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$bin_dir/ColorValue" "$app/Contents/MacOS/ColorValue"
cp Info.plist "$app/Contents/Info.plist"
mkdir -p "$app/Contents/Resources"
cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
printf 'APPL????' >"$app/Contents/PkgInfo"

identity='ColorValue Dev'
security find-identity -v -p codesigning | grep -q "$identity" \
    || fail "缺少签名身份：${identity}（先跑 bash scripts/setup-signing.sh）"

codesign --force --sign "$identity" "$app" >/dev/null 2>&1 || fail 'codesign 签名失败'

codesign --verify --deep "$app" || fail '签名校验失败'
codesign -dv "$app" 2>&1 | grep -q 'adhoc' && fail '仍是 ad-hoc 签名，权限会随重编译失效'

printf '已生成 %s\n' "$app"
