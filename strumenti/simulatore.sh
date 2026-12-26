#!/usr/bin/env bash
# Gira su macOS: riempie la libreria del simulatore, prova l'app toccandola come farebbe una persona e salva le schermate.
set -euo pipefail
cd "$(dirname "$0")/.."; mkdir -p schermate; SECONDS=0
# Il Mac di GitHub indicizza per Spotlight ogni file del simulatore mentre le prove girano: qui non serve e ruba il processore.
sudo mdutil -a -i off >/dev/null 2>&1 || true
UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, re, sys
d = json.load(sys.stdin)["devices"]
v = lambda r: [int(n) for n in re.findall(r"\d+", r.split("iOS")[-1])] if "iOS" in r else [-1]
tutti = [(x["name"] == "iPhone 17 Pro", v(r), x["udid"]) for r in d for x in d[r] if "iOS" in r and re.fullmatch(r"iPhone \d+ Pro", x["name"])]
print(max(tutti)[2])')
xcrun simctl list devices available | grep "$UDID"
# Il simulatore parla italiano, come il telefono su cui andrà l'app: si imposta prima di accenderlo.
P=~/Library/Developer/CoreSimulator/Devices/$UDID/data/Library/Preferences; mkdir -p "$P"
defaults write "$P/.GlobalPreferences.plist" AppleLanguages -array it-IT; defaults write "$P/.GlobalPreferences.plist" AppleLocale -string it_IT
mkdir -p prodotti && tar -xzf prodotti.tgz -C prodotti
xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b >/dev/null; echo "acceso dopo $SECONDS s"
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
# Fra le foto di serie del simulatore c'è una HEIC che su queste macchine blocca per minuti il servizio di Foto: si parte da una libreria vuota.
M=~/Library/Developer/CoreSimulator/Devices/$UDID/data/Media
riempi() { find campioni -type f ! -name '*.vcf' -print0 | xargs -0 -n 25 xcrun simctl addmedia "$UDID"; }
# Foto si riaccende da solo e a volte scrive mentre si cancella: allora si riprova, almeno due volte e al massimo otto.
vuota=no
for i in 1 2 3 4 5 6 7 8; do pkill -9 -f "CoreSimulator/.*/assetsd" || true; if rm -rf "$M/DCIM" "$M/PhotoData" 2>/dev/null; then vuota=si; [ $i -lt 2 ] || break; else vuota=no; sleep 1; fi; done
[ $vuota = si ] || { echo "la libreria del simulatore non si svuota"; exit 1; }
riempi || { echo "Foto non risponde: riaccendo"; xcrun simctl shutdown "$UDID"; rm -rf "$M/DCIM" "$M/PhotoData"; xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b >/dev/null; riempi; }
# I contatti una volta sola: se Foto va riaccesa, importarli di nuovo li raddoppia e le prove contano schede in più.
xcrun simctl addmedia "$UDID" campioni/contatti.vcf
# Foto prepara le miniature appena accesa: finché non ha finito non risponde, e su queste macchine a volte si ferma: allora la si fa ripartire.
tutte=$(find "$M/DCIM" -type f | wc -l | tr -d ' ')
fine=$((SECONDS + 330)); [ $fine -lt 960 ] || fine=960
for giro in 1 2 3; do
  uguali=0; prima=-1
  while [ $uguali -lt 5 ] && [ $SECONDS -lt $fine ]; do sleep 2; ora=$(find "$M/PhotoData/Thumbnails" -iname '*.jpg' 2>/dev/null | wc -l | tr -d ' '); if [ "$ora" = "$prima" ]; then uguali=$((uguali + 1)); else uguali=0; fi; prima=$ora; done
  echo "miniature: $prima di $tutte dopo $SECONDS s"
  [ "$prima" -ge "$tutte" ] && break
  pkill -9 -f "CoreSimulator/.*/assetsd" || true
done
A=prodotti/Debug-iphonesimulator/Largo.app; test -d "$A"
xcrun simctl install "$UDID" "$A"
xcrun simctl privacy "$UDID" grant photos com.gabryosas.largo; xcrun simctl privacy "$UDID" grant contacts com.gabryosas.largo
echo "simulatore pronto dopo $SECONDS s"
SOLO=(); if [ "$1" != tutte ]; then for t in $1; do SOLO+=("-only-testing:ProveUI/Prove/$t"); done; fi
esito=0
# Le animazioni si giudicano in movimento: con testFilm si registra lo schermo.
film=; case " $1 " in *" testFilm "*) xcrun simctl io "$UDID" recordVideo --codec h264 --force schermate/film.mp4 >/dev/null 2>&1 & film=$!;; esac
# Se qualcosa si blocca si ferma tutto in tempo per salvare comunque le schermate.
(xcodebuild test-without-building -xctestrun "$(ls "$PWD"/prodotti/*.xctestrun | head -1)" -destination "id=$UDID" -resultBundlePath prove.xcresult -test-timeouts-enabled YES -default-test-execution-time-allowance 480 -maximum-test-execution-time-allowance 840 ${SOLO[@]+"${SOLO[@]}"} 2>&1 | grep --line-buffered -E "Test Case|Tempo: |SCELTA|ACCESSO|error:|Executed|Crash|Restarting" | tee schermate/prove.txt || true) & x=$!
(sleep $((${LIMITE:-2220} - SECONDS)); pkill -INT xcodebuild) & g=$!
# Se l'interfaccia dell'app resta ferma più di 6 secondi si salva cosa sta facendo: al massimo 5 volte.
rm -f /tmp/largo-battito
(n=0; while [ $n -lt 5 ]; do sleep 2; p=$(pgrep -x Largo | head -1) || continue; [ -f /tmp/largo-battito ] || continue
  [ $(($(date +%s) - $(stat -f %m /tmp/largo-battito))) -gt 6 ] || continue
  n=$((n + 1)); sample "$p" 2 -file "schermate/blocco-$n.txt" >/dev/null 2>&1; echo "interfaccia ferma: blocco-$n" >> schermate/blocchi.txt; date >> schermate/blocchi.txt; rm -f /tmp/largo-battito; done) & b=$!
# Chi sta usando il processore, ogni 20 secondi: serve a distinguere un'app lenta da un Mac occupato.
(while :; do echo "== $(date +%T) $(uptime | sed 's/.*averages*: //')"; ps -Aceo pcpu,comm -r | sed -n 2,7p; sleep 20; done > schermate/carico.txt 2>/dev/null) & c=$!
wait $x || true; kill $g $b $c 2>/dev/null || true
[ -z "$film" ] || { kill -INT $film; wait $film || true; }
# Basta una prova fallita o mancante: "with 0 failures" compare anche dopo un riavvio e non dimostra niente.
if grep -qE "failed \(|error:|Restarting" schermate/prove.txt || ! grep -q "passed (" schermate/prove.txt; then esito=1; fi
echo "prove finite dopo $SECONDS s"
for f in schermate/blocco-*.txt; do [ -f "$f" ] || continue; echo "== $f: il filo dell'interfaccia"; grep -A 45 "com.apple.main-thread" "$f" | cut -c1-190 | head -46 || true; done
xcrun xcresulttool export attachments --path prove.xcresult --output-path schermate >/dev/null || true
cp ~/Library/Logs/DiagnosticReports/Largo*.ips schermate/ 2>/dev/null || true
# Di un arresto anomalo si dicono subito il motivo e le prime righe del filo che si è fermato.
for f in schermate/Largo*.ips; do [ -f "$f" ] || continue; echo "== $f"; python3 - "$f" <<'PY' || true
import json, sys
d = json.loads(open(sys.argv[1]).read().split("\n", 1)[1]); im = d["usedImages"]
print(d.get("exception"), d.get("termination"), d.get("asi"))
for t in d["threads"]:
    if t.get("triggered"):
        for x in t["frames"][:25]: print("  ", im[x["imageIndex"]].get("name"), x.get("symbol"), x.get("sourceFile"), x.get("sourceLine"))
PY
done
(cd schermate && ls | wc -l)
exit $esito
