#!/usr/bin/env bash
# Legge una pagina della documentazione Apple: strumenti/doc.sh Vision/FaceObservation ...
D="${TMPDIR:-/tmp}/doc-apple"; mkdir -p "$D"
for p in "$@"; do f="$D/$(echo "$p" | tr '/():,' '_____').md"; [ -s "$f" ] || curl -sL -m 20 "https://developer.apple.com/tutorials/data/documentation/$p.md" -o "$f" & done; wait
for p in "$@"; do f="$D/$(echo "$p" | tr '/():,' '_____').md"
  echo "### $p  $(grep -m1 -oE 'iOS: [0-9.]+' "$f")"; head -1 "$f" | grep -q '<!--' || { echo "  (non trovata)"; continue; }
  sed -e '1,/^-->/d' "$f" | sed -E 's/\]\([^)]*\)+/]/g; s/<doc:[^>]*\/([^>]*)>/\1/g' | grep -vE '^\s*$|^Copyright|^---|Conforms|^\[`(Copyable|Equatable|Escapable|Hashable|Sendable|SendableMetatype|CustomStringConvertible|CustomDebugStringConvertible|CVarArg|NSObjectProtocol)`' | cut -c1-${LARGO_COL:-210} | head -${RIGHE:-22}; done
