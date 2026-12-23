"""Raffiche vere per scegliere le soglie: fotogrammi di video liberi di Wikimedia Commons a pochi secondi l'uno dall'altro.
Gira solo sui computer di GitHub. python strumenti/scene.py <cartella>"""
import json, pathlib, subprocess, sys, time, urllib.error, urllib.parse, urllib.request
casa = pathlib.Path(sys.argv[1]); casa.mkdir(exist_ok=True); UA = {"User-Agent": "misura-foto/1.0"}
categorie = ["Videos of people walking", "Videos of cats", "Videos of dogs", "Videos of children", "Videos of beaches", "Videos of musicians"]


def apri(u):
    """Una richiesta alla volta. Se il server chiede di aspettare si aspetta quanto dice lui, e se è troppo si rinuncia."""
    for _ in range(3):
        try:
            time.sleep(3)
            with urllib.request.urlopen(urllib.request.Request(u, headers=UA), timeout=90) as a: return a.read()
        except urllib.error.HTTPError as e:
            attesa = int(e.headers.get("Retry-After") or 30)
            if e.code != 429 or attesa > 90: raise
            time.sleep(attesa + 1)
    raise RuntimeError("il server chiede ancora di aspettare")


def elenco(c):
    p = dict(action="query", format="json", generator="categorymembers", gcmtitle="Category:" + c, gcmtype="file", gcmlimit=50, prop="videoinfo", viprop="size|url|extmetadata", viextmetadatafilter="LicenseShortName")
    try: r = json.loads(apri("https://commons.wikimedia.org/w/api.php?" + urllib.parse.urlencode(p)))
    except Exception as e: print(c, "saltata:", e); return []
    v = [(x["title"], x["videoinfo"][0]) for x in r.get("query", {}).get("pages", {}).values() if x.get("videoinfo")]
    return sorted((t, i["url"], i["duration"], i.get("extmetadata", {}).get("LicenseShortName", {}).get("value", "")) for t, i in v if 10 <= (i.get("duration") or 0) <= 120 and i["size"] < 40e6 and min(i["width"], i["height"]) >= 480)[:4]


def fotogrammi(x):
    k, (t, url, durata, licenza) = x; f = casa / f".{k}"
    try:
        f.write_bytes(apri(url))
        # Dal primo terzo, lontano da titoli e dissolvenze.
        for s in (0, 1, 2, 4, 8, 60):
            if durata * 0.3 + s < durata - 1: subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", f"{durata * 0.3 + s:.2f}", "-i", str(f), "-frames:v", "1", "-vf", "scale='min(1280,iw)':-2", "-q:v", "3", str(casa / f"scena{k:02d}-{s}.jpg")], check=True, timeout=60)
        return f"scena{k:02d}", t, licenza, round(durata)
    except Exception as e: return f"scena{k:02d}", "SALTATA", str(e)[:120], 0
    finally: f.unlink(missing_ok=True)


tutti = {}
for c in categorie:
    for x in elenco(c): tutti[x[0]] = x
esito = [fotogrammi(x) for x in enumerate(tutti.values())]
(casa / "fonti.txt").write_text("\n".join(map(str, esito)), encoding="utf8"); print("\n".join(map(str, esito)))
# Un foglio per controllare a occhio che ogni riga sia davvero la stessa scena.
subprocess.run(["python3", "-c", """
import sys, pathlib; from PIL import Image
c = pathlib.Path(sys.argv[1]); s = sorted({p.stem.split('-')[0] for p in c.glob('scena*.jpg')}); f = Image.new('RGB', (6 * 200, max(1, len(s)) * 150))
for r, n in enumerate(s):
    for k, t in enumerate((0, 1, 2, 4, 8, 60)):
        p = c / f'{n}-{t}.jpg'
        if p.exists(): i = Image.open(p).convert('RGB'); i.thumbnail((198, 148)); f.paste(i, (k * 200, r * 150))
f.save(c / 'foglio.png')
""", str(casa)], check=True)
