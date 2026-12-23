"""Le schermate dell'app in pochi fogli, da far vedere. Uso: python strumenti/anteprima.py <cartella>… (la prima che ha una schermata vince)
Scrive in schermate/."""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

FOGLI = {
    "1 Foto": [("01-casa", "Foto"), ("02-casa-mesi", "Mesi"), ("10-mazzo", "Si scorre"), ("22-verso-elimina", "A sinistra elimini"), ("24-gruppo", "Scatti simili"), ("11-informazioni", "Informazioni"), ("12-riepilogo", "Prima di eliminare"), ("17-fatto", "Fatto")],
    "2 Spazio": [("31-spazio", "Spazio"), ("33-spazio-3", "Spazio, più in basso"), ("34-copie", "Copie identiche"), ("35-simili", "Scatti simili"), ("36-screenshot-scelti", "Screenshot"), ("37-difettose", "Venute male"), ("90-obiettivo", "Quanto liberare"), ("92-obiettivo-avanza", "Verso il traguardo")],
    "3 Video e altri dati": [("42-video-griglia", "Video pesanti"), ("43-comprimi", "Comprimi"), ("44-compresso", "Compresso"), ("74-taglia", "Taglia"), ("49-file-conferma", "File doppi"), ("45-contatti", "Contatti doppi"), ("40-guida", "Le altre app"), ("04-impostazioni", "Impostazioni")],
    "4 Ricordi": [("50-ricordi", "Ricordi"), ("61-film", "Il film del mese"), ("53-luogo", "Mappa"), ("54-anno", "Il tuo anno"), ("54-anno-1", ""), ("54-anno-2", ""), ("54-anno-4", ""), ("54-anno-6", "Le tue nove")],
    "5 Cerca e tema scuro": [("94-cerca", "Cerca"), ("95-cerca-testo", "Trova il testo nelle foto"), ("97-cerca-video", "Trova per peso"), ("94-argomento", "Un argomento"), ("82-casa-scura", "Foto, scuro"), ("83-spazio-scuro", "Spazio, scuro"), ("85-ricordi-scuro", "Ricordi, scuro"), ("80-casa-grande", "Testo ingrandito")],
}
W, H, G, M = 460, 1000, 44, 70
carattere = ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", 26)
fuori = Path(__file__).resolve().parent.parent / "schermate"; fuori.mkdir(exist_ok=True)
for nome, voci in FOGLI.items():
    trovate = [(p, t) for n, t in voci if (p := next((Path(d) / f"{n}.png" for d in sys.argv[1:] if (Path(d) / f"{n}.png").exists()), None))]
    mancano = [n for n, _ in voci if not any(p.stem == n for p, _ in trovate)]
    righe = (len(trovate) + 3) // 4
    f = Image.new("RGB", (M * 2 + W * 4 + G * 3, M * 2 + righe * (H + 62) + (righe - 1) * 40), (214, 214, 219)); d = ImageDraw.Draw(f)
    for i, (p, t) in enumerate(trovate):
        x, y = M + (i % 4) * (W + G), M + (i // 4) * (H + 62 + 40)
        im = Image.open(p).convert("RGB").resize((W, H), Image.LANCZOS)
        m = Image.new("L", (W * 3, H * 3), 0); ImageDraw.Draw(m).rounded_rectangle((0, 0, W * 3 - 1, H * 3 - 1), 150, fill=255)
        f.paste(im, (x, y), m.resize((W, H), Image.LANCZOS))
        d.text((x + W / 2, y + H + 34), t, font=carattere, fill=(60, 60, 67), anchor="mm")
    f.save(fuori / f"{nome}.png", optimize=True); print(nome, f.size, "mancano:", mancano)
