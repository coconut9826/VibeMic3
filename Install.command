#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ "$(uname -m)" == arm64 && "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ]] || {
  echo '需要 Apple Silicon 和 macOS 14 或更高版本，请使用原生终端。'; exit 1;
}
if ! xcode-select -p >/dev/null 2>&1 || ! xcrun --find swiftc >/dev/null 2>&1; then
  echo '请先运行 xcode-select --install，安装完成后重试。'; exit 1
fi
dir="${1:-$HOME/Applications}"
mkdir -p "$dir"
dir="$(cd "$dir" && pwd -P)"
target="$dir/Vibe Mic 3.app"
check_target() {
  if [[ -e "$target" || -L "$target" ]]; then
    echo "已有同名项目，已停止安装。请先退出应用并移走 $target"; exit 1
  fi
}
check_target
stage=$(mktemp -d "$dir/.vibemic3.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
/bin/bash ./build.sh "$stage"
check_target
mv -n "$stage/Vibe Mic 3.app" "$target"
[[ ! -e "$stage/Vibe Mic 3.app" ]]
echo "安装完成，请打开 $target"
