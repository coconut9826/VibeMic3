#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
out="${1:-$PWD/build}"
mkdir -p "$out"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/VibeMic3.XXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
app="$tmp/Vibe Mic 3.app"
dst="$app/Contents"
mkdir -p "$dst/MacOS" "$dst/Resources" "$tmp/AppIcon.iconset"
cp Info.plist "$dst/"
cp LICENSE "$dst/Resources/"
for n in 16 32 128 256 512; do
 sips -z "$n" "$n" Icon.png --out "$tmp/AppIcon.iconset/icon_${n}x${n}.png" >/dev/null

 sips -z "$((2*n))" "$((2*n))" Icon.png --out "$tmp/AppIcon.iconset/icon_${n}x${n}@2x.png" >/dev/null

done
/usr/bin/python3 - "$tmp/AppIcon.iconset" "$dst/Resources/AppIcon.icns" <<'PYICON'
from pathlib import Path
import sys,struct
def chunk(tag,b):return tag.encode()+struct.pack(">I",len(b)+8)+b
data=b""
for n,tag,retina in [(16,"icp4","ic11"),(32,"icp5","ic12"),(128,"ic07","ic13"),(256,"ic08","ic14"),(512,"ic09","ic10")]:
    for scale,key in [("",tag),("@2x",retina)]:
        data+=chunk(key,(Path(sys.argv[1])/f"icon_{n}x{n}{scale}.png").read_bytes())
Path(sys.argv[2]).write_bytes(chunk("icns",data))
PYICON
xcrun swiftc -swift-version 5 -target arm64-apple-macosx14.0 -module-cache-path "${SWIFT_MODULECACHE_PATH:-$tmp/cache}" -O *.swift -o "$dst/MacOS/VibeMic3"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
"$dst/MacOS/VibeMic3" --test
ditto --noextattr --norsrc "$app" "$out/Vibe Mic 3.app"
sleep 0.5
xattr -d com.apple.FinderInfo "$out/Vibe Mic 3.app" 2>/dev/null || true
codesign --verify "$out/Vibe Mic 3.app"
echo "$out/Vibe Mic 3.app"
