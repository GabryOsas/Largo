#!/usr/bin/env bash
# Gira su macOS: riempie la libreria del simulatore, prova l'app toccandola come farebbe una persona e salva le schermate.
set -euo pipefail
cd "$(dirname "$0")/.."; mkdir -p schermate; SECONDS=0
UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, re, sys
d = json.load(sys.stdin)["devices"]
v = lambda r: [int(n) for n in re.findall(r"\d+", r.split("iOS")[-1])] if "iOS" in r else [-1]
print(next(x["udid"] for r in sorted(d, key=v, reverse=True) for x in d[r] if re.fullmatch(r"iPhone \d+ Pro", x["name"])))')
xcrun simctl list devices available | grep "$UDID"
# Il simulatore parla italiano, come il telefono su cui andrà l'app: si imposta prima di accenderlo.
P=~/Library/Developer/CoreSimulator/Devices/$UDID/data/Library/Preferences; mkdir -p "$P"
defaults write "$P/.GlobalPreferences.plist" AppleLanguages -array it-IT; defaults write "$P/.GlobalPreferences.plist" AppleLocale -string it_IT
(xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b >/dev/null; echo "acceso dopo $SECONDS s"
 xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
 find campioni -type f -print0 | xargs -0 -n 25 xcrun simctl addmedia "$UDID"
 echo "simulatore pronto dopo $SECONDS s") & s=$!
cd app
xcodebuild build-for-testing -project Largo.xcodeproj -scheme Largo -configuration Debug -destination "id=$UDID" -derivedDataPath build-sim CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO SWIFT_OPTIMIZATION_LEVEL=-O -quiet 2>&1 | grep -E "error:|warning: .*(mlpackage|Risorse)" || true
echo "compilato dopo $SECONDS s"; wait $s
A=build-sim/Build/Products/Debug-iphonesimulator/Largo.app; test -d "$A"
xcrun simctl install "$UDID" "$A"
xcrun simctl privacy "$UDID" grant photos com.gabryosas.largo; xcrun simctl privacy "$UDID" grant contacts com.gabryosas.largo
SOLO=(); if [ "$1" != tutte ]; then for t in $1; do SOLO+=("-only-testing:ProveUI/Prove/$t"); done; fi
esito=0
# Se qualcosa si blocca si ferma tutto in tempo per salvare comunque le schermate.
(TEST_RUNNER_TEMI="$PWD/../strumenti/temi.json" xcodebuild test-without-building -project Largo.xcodeproj -scheme Largo -destination "id=$UDID" -derivedDataPath build-sim -resultBundlePath prove.xcresult -test-timeouts-enabled YES -default-test-execution-time-allowance 240 -maximum-test-execution-time-allowance 300 ${SOLO[@]+"${SOLO[@]}"} 2>&1 | grep --line-buffered -E "Test Case|SCELTA|error:|Executed|Crash|Restarting" | tee ../schermate/prove.txt || true) & x=$!
(sleep $((1320 - SECONDS)); pkill -INT xcodebuild) & g=$!
wait $x || true; kill $g 2>/dev/null || true
# Basta una prova fallita o mancante: "with 0 failures" compare anche dopo un riavvio e non dimostra niente.
if grep -qE "failed \(|error:|Restarting" ../schermate/prove.txt || ! grep -q "passed (" ../schermate/prove.txt; then esito=1; fi
echo "prove finite dopo $SECONDS s"
xcrun xcresulttool export attachments --path prove.xcresult --output-path ../schermate >/dev/null || true
cp ~/Library/Logs/DiagnosticReports/Largo*.ips ../schermate/ 2>/dev/null || true
(cd ../schermate && ls | wc -l)
exit $esito
