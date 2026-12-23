#!/usr/bin/env bash
# Gira su macOS: prende XcodeGen già compilato e crea il progetto.
set -euo pipefail
cd "$(dirname "$0")/.."; T=$(mktemp -d)
curl -sL --retry 3 -o "$T/xg.zip" https://github.com/yonaskolb/XcodeGen/releases/download/2.49.1/xcodegen.zip
unzip -qo "$T/xg.zip" -d "$T/xg"
cd app && "$T"/xg/xcodegen/bin/xcodegen generate --quiet
