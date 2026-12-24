#!/usr/bin/env bash
# Sul PC: legge tutti i file dell'app senza le librerie di Apple. Trova parentesi e scritture sbagliate in pochi secondi, prima di occupare un Mac.
cd "$(dirname "$0")/.." && T="/d/Swift/Toolchains/6.4.4+Asserts/usr/bin"
PATH="$T:/d/Swift/Runtimes/6.4.4/usr/bin:$PATH" "$T/swiftc.exe" -frontend -parse -swift-version 5 $(find app -name '*.swift') 2>&1 | grep -E "error:|warning:" | head -40
# Il compilatore, fuori dalla modalità a modulo intero, rifiuta "var a: X?, b: Y": la prima facoltativa e un'altra no. Il controllo sui Mac usa il modulo intero e non lo vede.
LC_ALL=C.UTF-8 grep -rnP '(let|var) \w+: [^={},]*\?, *\w+: (?![^,;={}]*\?)' --include=*.swift app nucleo/Sources && echo "^ da dividere in dichiarazioni separate"
exit 0
