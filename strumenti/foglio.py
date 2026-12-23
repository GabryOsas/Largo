"""Scarica le schermate di una prova e le mette in un foglio solo: python strumenti/foglio.py <id> <cartella> [colonne] [filtro]"""
import json, pathlib, shutil, subprocess, sys
sys.stdout.reconfigure(encoding="utf-8", errors="replace")
from PIL import Image, ImageDraw
ident, casa = sys.argv[1], pathlib.Path(sys.argv[2]); col = int(sys.argv[3]) if len(sys.argv) > 3 else 5; filtro = sys.argv[4].split(",") if len(sys.argv) > 4 else [""]
d = casa / ident
if not d.exists(): subprocess.run(["gh", "run", "download", ident, "-p", "schermate*", "-D", str(d)], check=True)
r = []
# Ogni gruppo di prove ha la sua cartella: si riuniscono qui.
for c in [d, *(x for x in d.iterdir() if x.is_dir())]:
    if (c / "manifest.json").exists():
        for t in json.loads((c / "manifest.json").read_text(encoding="utf8")):
            for a in t["attachments"]:
                f = c / a["exportedFileName"]
                if f.exists() and f.suffix == ".png": shutil.move(f, d / (a["suggestedHumanReadableName"].split("_")[0] + ".png"))
    if (c / "prove.txt").exists(): r += (c / "prove.txt").read_text(encoding="utf8").splitlines()
    for x in c.glob("*.ips"):
        if c != d: shutil.move(x, d / x.name)
si = [x for x in r if "' passed (" in x]; no = [x for x in r if "' failed (" in x]
print(f"PROVE: {len(si)} passate, {len(no)} fallite"); print("\n".join(x[:500] for x in r if "' failed (" in x or "error:" in x or "Crash" in x))
f = [p for p in sorted(d.glob("*.png")) if any(p.stem.startswith(x) for x in filtro)]
print([p.stem for p in f], [p.name for p in d.glob("*.ips")])
if f:
    w = 400; im = [Image.open(p).convert("RGB") for p in f]; h = round(w * im[0].height / im[0].width)
    s = Image.new("RGB", (col * (w + 12), -(-len(f) // col) * (h + 34)), "#777"); q = ImageDraw.Draw(s)
    for k, (p, i) in enumerate(zip(f, im)):
        x, y = k % col * (w + 12), k // col * (h + 34); s.paste(i.resize((w, h), Image.LANCZOS), (x, y + 26)); q.text((x + 6, y + 6), p.stem, fill="white")
    s.save(casa / "foglio.png")
