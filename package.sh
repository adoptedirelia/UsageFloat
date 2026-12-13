#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
./build.sh
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)
name="UsageFloat-${version}-macOS-$(uname -m).zip"
mkdir -p dist
testdir=$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/usagefloat-check.XXXXXXXX")
trap '/bin/rm -rf "$testdir"' EXIT
/usr/bin/ditto -c -k --keepParent --norsrc --noextattr --noqtn "用量速览.app" "$testdir/$name"
/usr/bin/ditto -x -k "$testdir/$name" "$testdir/unpacked"
/usr/bin/codesign --verify --strict --verbose=2 "$testdir/unpacked/用量速览.app"
test -x "$testdir/unpacked/用量速览.app/Contents/MacOS/UsageFloat"
/bin/cp "$testdir/$name" dist/
cd dist
/usr/bin/shasum -a 256 "$name" | /usr/bin/tee "$name.sha256"
