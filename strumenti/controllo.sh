#!/usr/bin/env bash
# Gira su macOS: controlla tutto il codice in circa un minuto, senza compilare l'app. Arriva fino al SIL: i soli tipi non vedono, per esempio, una proprietà rimasta senza valore.
set -uo pipefail
cd "$(dirname "$0")/.."; M=$(mktemp -d)
SDK=$(xcrun --sdk iphonesimulator --show-sdk-path); echo "$SDK"
C="xcrun swiftc -sdk $SDK -target arm64-apple-ios27.0-simulator -swift-version 5 -parse-as-library"
$C -module-name Nucleo -emit-module -emit-module-path "$M/Nucleo.swiftmodule" nucleo/Sources/Nucleo/*.swift || exit 1
esito=0
$C -module-name Largo -emit-sil -o /dev/null -I "$M" $(find app/Largo app/Comune -name '*.swift') >"$M/app.txt" 2>&1 & a=$!
$C -module-name LargoWidget -application-extension -emit-sil -o /dev/null $(find app/Widget app/Comune -name '*.swift') >"$M/widget.txt" 2>&1 & w=$!
wait $a || esito=1; wait $w || esito=1
grep -hE "(error|warning):" "$M"/*.txt | sed "s#$PWD/##" | sort -u | grep -v DeprecatedDeclaration | head -150
grep -h -A4 "error:" "$M"/*.txt | grep -vE "^--$" | sed "s#$PWD/##" | awk '!x[$0]++' | head -260 >controllo.txt
exit $esito
