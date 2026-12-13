#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
target="用量速览.app/Contents"
cache="${TMPDIR:-/tmp}/UsageFloatModuleCache"
mkdir -p "$target/MacOS" "$target/Resources" .build
if [[ ! -f Resources/UsageFloat.icns || Tools/Icon.swift -nt Resources/UsageFloat.icns ]]; then
  /usr/bin/swift -module-cache-path "$cache" Tools/Icon.swift .build/UsageFloat.iconset
  /usr/bin/iconutil -c icns .build/UsageFloat.iconset -o Resources/UsageFloat.icns
fi
/usr/bin/plutil -lint Resources/Info.plist
/usr/bin/swiftc -target "$(uname -m)-apple-macos13.0" -swift-version 5 -O -whole-module-optimization \
  -module-cache-path "$cache" Sources/*.swift -o .build/UsageFloat
/usr/bin/install -m 755 .build/UsageFloat "$target/MacOS/UsageFloat"
/bin/cp Resources/UsageFloat.icns "$target/Resources/"
/bin/cp Resources/Info.plist "$target/"
/bin/cp docs/SETUP.md docs/SETUP.zh-CN.md "$target/Resources/"
for folder in Resources/*.lproj; do
  /usr/bin/plutil -lint "$folder/InfoPlist.strings"
  mkdir -p "$target/Resources/${folder:t}"
  /bin/cp "$folder/InfoPlist.strings" "$target/Resources/${folder:t}/"
done
/usr/bin/codesign --force --sign - "用量速览.app"
/usr/bin/codesign --verify --strict --verbose=2 "用量速览.app"
