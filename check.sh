#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"

fail() { printf '%s\n' "$1" >&2; exit 1; }

# 私有仓台账校验：公开镜像导出时两文件被移除（审计 04），任一存在才要求齐全。
if [[ -e AGENTS.md || -e tasks.md ]]; then
  [[ -f AGENTS.md ]] || fail '缺少 AGENTS.md'
  lines=$(awk 'END { print NR }' AGENTS.md)
  (( lines <= 40 )) || fail "AGENTS.md 有 ${lines} 行，最多 40 行"
  [[ -f tasks.md ]] || fail '缺少 tasks.md'
fi

xcode_dev=/Applications/Xcode.app/Contents/Developer
[[ -d $xcode_dev ]] || fail "找不到 Xcode：$xcode_dev"
export DEVELOPER_DIR="$xcode_dev"

swift build --build-tests
swift test --quiet
bash ./scripts/make-app.sh
