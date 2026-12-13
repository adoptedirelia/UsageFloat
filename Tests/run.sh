#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
build=$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/usagefloat-tests.XXXXXXXX")
trap '/bin/rm -rf "$build"' EXIT

xcrun swiftc -swift-version 5 -module-cache-path "$build/modules" \
    Sources/Meter.swift Sources/AppLanguage.swift Sources/ProviderCopy.swift Sources/LocalCLI.swift \
    Sources/ClaudeTerminal.swift Sources/ClaudeProvider.swift Sources/CodexProvider.swift \
    Sources/AgyProvider.swift Sources/Board.swift Tests/ProviderTests.swift -o "$build/ProviderTests"
"$build/ProviderTests"
