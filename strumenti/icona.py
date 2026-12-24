"""Icona di Largo: il nome su due righe larghe uguali. Le due lettere di sotto si prendono lo stesso spazio delle tre di sopra: è quello che fa l'app.
Produce le tre versioni di iOS: chiara, scura e a tinta. `python strumenti/icona.py prova cartella` disegna le varianti da confrontare."""
import json, pathlib, sys
from PIL import Image, ImageDraw, ImageFont

N, K = 1024, 4
S = N * K
CARTA, INCHIOSTRO, VIA = (0xA9, 0xC6, 0xDE), (0x10, 0x12, 0x14), (0xD3, 0x23, 0x1B)
base = pathlib.Path(__file__).resolve().parent.parent
TTF = base / "app/Comune/Anybody.ttf"


def lettera(testo, w, larga, alta, colore):
    """Una parola tracciata con il carattere dell'app, portata esattamente alla misura data."""
    f = ImageFont.truetype(str(TTF), 2400); f.set_variation_by_axes([w, 740 + (w - 50) * 3.2 if w < 100 else 900])
    b = f.getbbox(testo); m = Image.new("L", (b[2] - b[0], b[3] - b[1]), 0)
    ImageDraw.Draw(m).text((-b[0], -b[1]), testo, font=f, fill=255)
    m = m.resize((round(larga * S), round(alta * S)), Image.LANCZOS)
    return Image.new("RGBA", m.size, colore + (255,)), m


def disegna(fondo, inchiostro, accanto, forma="esce"):
    im = Image.new("RGB", (S, S), fondo); d = ImageDraw.Draw(im)
    def metti(testo, w, x, y, l, a, c=inchiostro):
        p, m = lettera(testo, w, l, a, c); im.paste(p, (round(x * S), round(y * S)), m)
    if forma == "esce": metti("L", 150, 0.13, 0.2, 1.0, 0.6)
    elif forma == "spinge":
        metti("L", 150, 0.13, 0.2, 0.66, 0.6); d.rectangle((round(0.85 * S), round(0.2 * S), S, round(0.8 * S)), fill=accanto)
    elif forma == "piena": metti("L", 150, 0.13, 0.2, 0.74, 0.6)
    elif forma == "due": metti("LAR", 110, 0.105, 0.125, 0.79, 0.35); metti("GO", 150, 0.105, 0.525, 0.79, 0.35)
    return im.resize((N, N), Image.LANCZOS)


if len(sys.argv) > 2 and sys.argv[1] == "prova":
    forme = ["esce", "spinge", "piena", "due"]; f = Image.new("RGB", (len(forme) * 300, 640), (235, 235, 235))
    for i, x in enumerate(forme):
        for j, (a, b) in enumerate([(CARTA, INCHIOSTRO), (INCHIOSTRO, CARTA)]):
            o = disegna(a, b, VIA, x); m = Image.new("L", (N, N), 0); ImageDraw.Draw(m).rounded_rectangle((0, 0, N, N), 230, fill=255)
            for lato, dx in ((180, 20), (60, 220)): f.paste(o.resize((lato, lato), Image.LANCZOS), (i * 300 + dx, 30 + j * 310), m.resize((lato, lato), Image.LANCZOS))
    f.save(pathlib.Path(sys.argv[2]) / "icone.png"); sys.exit()

FORMA = "due"
icona = base / "app/Largo/Assets.xcassets/AppIcon.appiconset"
disegna(CARTA, INCHIOSTRO, VIA, FORMA).save(icona / "icona.png"); disegna(INCHIOSTRO, CARTA, VIA, FORMA).save(icona / "scura.png")
disegna((0, 0, 0), (235, 235, 235), (120, 120, 120), FORMA).save(icona / "tinta.png")
im = lambda f, a=None: {"filename": f, "idiom": "universal", "platform": "ios", "size": "1024x1024", **({"appearances": [{"appearance": "luminosity", "value": a}]} if a else {})}
(icona / "Contents.json").write_text(json.dumps({"images": [im("icona.png"), im("scura.png", "dark"), im("tinta.png", "tinted")], "info": {"author": "xcode", "version": 1}}, indent=1))
