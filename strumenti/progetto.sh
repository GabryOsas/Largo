#!/usr/bin/env bash
# Gira su macOS: prende XcodeGen già compilato e crea il progetto.
set -euo pipefail
cd "$(dirname "$0")/.."; T=$(mktemp -d)
curl -sL --retry 3 -o "$T/xg.zip" https://github.com/yonaskolb/XcodeGen/releases/download/2.49.1/xcodegen.zip
# Se il programma scaricato non è esattamente quello verificato, ci si ferma qui.
echo "85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b  $T/xg.zip" | shasum -a 256 -c - >/dev/null
unzip -qo "$T/xg.zip" -d "$T/xg"
cd app && "$T"/xg/xcodegen/bin/xcodegen generate --quiet
