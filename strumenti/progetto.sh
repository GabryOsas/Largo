#!/usr/bin/env bash
# Gira su macOS: scarica le musiche dalla release, prende XcodeGen già compilato e crea il progetto.
set -euo pipefail
cd "$(dirname "$0")/.."; mkdir -p app/Largo/Risorse; T=$(mktemp -d)
gh release download risorse --dir "$T" --pattern musiche.zip --repo "${GITHUB_REPOSITORY:-GabryOsas/Largo}" & a=$!
curl -sL --retry 3 -o "$T/xg.zip" https://github.com/yonaskolb/XcodeGen/releases/download/2.49.1/xcodegen.zip & b=$!
wait $a; wait $b
unzip -qo "$T/musiche.zip" -d app/Largo/Risorse
unzip -qo "$T/xg.zip" -d "$T/xg"
cd app && "$T"/xg/xcodegen/bin/xcodegen generate --quiet && ls Largo/Risorse
