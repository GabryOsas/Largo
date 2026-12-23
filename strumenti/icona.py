"""Icona di Largo: disegno scelto con Nano Banana (un paesaggio tagliato in tre fasce, quella in mezzo che se ne va),
ricostruito qui con misure esatte, perché resti nitido a ogni dimensione. Produce le tre versioni di iOS e il marchio del benvenuto."""
import json, math, pathlib
from PIL import Image, ImageDraw

N, K = 1024, 4
S = N * K
M, G = 0.118, 0.034                  # margine e fessura
H = (1 - 2 * M - 2 * G) / 3          # altezza di una fascia


def verticale(alto, basso):
    g = Image.new("RGB", (1, 256))
    for y in range(256): g.putpixel((0, y), tuple(round(a + (b - a) * y / 255) for a, b in zip(alto, basso)))
    return g


def disegna(fondo, colori):
    im = Image.new("RGB", (S, S), fondo)
    def fascia(i, x0, x1, c):
        y = M + i * (H + G); r = (round(x0 * S), round(y * S), round(x1 * S), round((y + H) * S))
        im.paste(verticale(*c).resize((r[2] - r[0], r[3] - r[1])), r[:2]); return r
    r = fascia(0, M, 1 - M, colori["cielo"]); d = ImageDraw.Draw(im)
    cy, raggio, cx = (r[1] + r[3]) / 2, 0.074 * S, r[2] - 0.137 * S
    d.ellipse((cx - raggio, cy - raggio, cx + raggio, cy + raggio), fill=colori["sole"])
    fascia(1, 0, 0.565, colori["campo"])
    r = fascia(2, M, 1 - M, colori["prato"])
    w, h = r[2] - r[0], r[3] - r[1]
    onda = [(r[0] + w * t / 400, r[1] + h * (0.42 - 0.13 * math.sin(2 * math.pi * (t / 400 * 0.92 + 0.02)))) for t in range(401)]
    m = Image.new("L", (S, S), 0); ImageDraw.Draw(m).polygon(onda + [(r[2] - 1, r[3] - 1), (r[0], r[3] - 1)], fill=255)
    im.paste(Image.new("RGB", (S, S), colori["collina"]), (0, 0), m)
    return im.resize((N, N), Image.LANCZOS)


normale = dict(cielo=((44, 142, 233), (74, 166, 246)), sole=(255, 255, 255), campo=((255, 211, 61), (255, 205, 46)), prato=((52, 163, 75), (52, 163, 75)), collina=(78, 186, 98))
def grigio(l): return (l, l, l)
tinta = dict(cielo=(grigio(150), grigio(170)), sole=(255, 255, 255), campo=(grigio(235), grigio(228)), prato=(grigio(110), grigio(110)), collina=grigio(140))

casa = pathlib.Path(__file__).resolve().parent.parent / "app/Largo/Assets.xcassets"
icona = casa / "AppIcon.appiconset"; marchio = casa / "Marchio.imageset"; marchio.mkdir(exist_ok=True)
info = {"author": "xcode", "version": 1}
disegna((9, 9, 11), normale).save(icona / "icona.png"); disegna((0, 0, 0), tinta).save(icona / "tinta.png")
im = lambda f, a=None: {"filename": f, "idiom": "universal", "platform": "ios", "size": "1024x1024", **({"appearances": [{"appearance": "luminosity", "value": a}]} if a else {})}
(icona / "Contents.json").write_text(json.dumps({"images": [im("icona.png"), im("icona.png", "dark"), im("tinta.png", "tinted")], "info": info}, indent=1))
disegna((9, 9, 11), normale).resize((480, 480), Image.LANCZOS).save(marchio / "marchio.png")
(marchio / "Contents.json").write_text(json.dumps({"images": [{"filename": "marchio.png", "idiom": "universal", "scale": "3x"}], "info": info}, indent=1))
