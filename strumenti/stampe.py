"""Stampe di Largo: fotografie fatte con Nano Banana 3, ridotte a un inchiostro solo con un retino a 45 gradi.
Non possono essere scambiate per foto della libreria, e prendono il colore delle lettere. Per lo scuro il retino è rovesciato."""
import json, pathlib
import numpy as np
from PIL import Image, ImageOps

qui = pathlib.Path(__file__).resolve().parent
casa = qui.parent / "app/Largo/Assets.xcassets"
PASSO = 6.0  # pixel fra un punto e l'altro: 2 punti sullo schermo

for nome, taglia in {"posta": (786, 524), "faldoni": (786, 524), "cavi": (786, 524), "rubriche": (786, 524), "valigie": (1206, 804)}.items():
    a = np.asarray(ImageOps.autocontrast(Image.open(qui / f"stampe/{nome}.jpg").convert("L").resize(taglia, Image.LANCZOS), cutoff=2), float) / 255
    a = np.clip((a - .08) / .84, 0, 1) ** .8
    y, x = np.mgrid[0:a.shape[0], 0:a.shape[1]]; r = np.sqrt(.5) / PASSO
    soglia = (np.cos(2 * np.pi * (x + y) * r) + np.cos(2 * np.pi * (y - x) * r)) / 4 + .5
    inchiostro = np.clip((soglia - a) * 6 + .5, 0, 1)
    d = casa / f"{nome.capitalize()}.imageset"; d.mkdir(exist_ok=True)
    for file, v in {"chiaro.png": inchiostro, "scuro.png": 1 - inchiostro}.items():
        # Sedici toni bastano ai bordi dei punti e il file pesa la metà.
        alfa = (np.round(v * 15) * 17).astype(np.uint8)
        Image.merge("LA", (Image.new("L", taglia, 0), Image.fromarray(alfa))).save(d / file, optimize=True)
    im = lambda f, s=False: {"filename": f, "idiom": "universal", "scale": "3x", **({"appearances": [{"appearance": "luminosity", "value": "dark"}]} if s else {})}
    (d / "Contents.json").write_text(json.dumps({"images": [im("chiaro.png"), im("scuro.png", True)], "info": {"author": "xcode", "version": 1}, "properties": {"template-rendering-intent": "template"}}, indent=1))
    print(nome, [round((d / f).stat().st_size / 1024) for f in ("chiaro.png", "scuro.png")], "KB")
