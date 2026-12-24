"""Libreria di prova per il simulatore: foto vere (Picsum, licenza Unsplash) con date e luoghi, scatti simili,
copie, foto venute male, screenshot e video. Le date dipendono da oggi, così "In questo giorno" ha sempre qualcosa."""
import datetime as dt, json, pathlib, random, shutil, subprocess, urllib.request
from concurrent.futures import ThreadPoolExecutor
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont

casa = pathlib.Path("campioni"); casa.mkdir(exist_ok=True)
oggi = dt.date.today(); caso = random.Random(7)
luoghi = [(41.8902, 12.4922), (45.4642, 9.1900), (48.8584, 2.2945), (41.4036, 2.1744), (40.8518, 14.2681), None]
elenco = [x["id"] for x in json.load(urllib.request.urlopen(urllib.request.Request("https://picsum.photos/v2/list?page=2&limit=90", headers={"User-Agent": "Mozilla/5.0"}), timeout=60))]


def prendi(i, w, h, extra=""):
    r = urllib.request.Request(f"https://picsum.photos/id/{i}/{w}/{h}{extra}", headers={"User-Agent": "Mozilla/5.0"})
    for _ in range(4):
        try:
            p = casa / f".{i}-{w}{extra.strip('?')}.jpg"
            with urllib.request.urlopen(r, timeout=40) as a: p.write_bytes(a.read())
            return Image.open(p).convert("RGB")
        except Exception as e: errore = e
    raise errore


scatti = []  # (nome, immagine, quando, luogo, commento)
def scatto(nome, im, quando, luogo=None, commento=None, q=93): scatti.append((nome, im, quando, luogo, commento, q))

def ora(g, h=None): return dt.datetime(g.year, g.month, g.day, h if h is not None else caso.randint(9, 21), caso.randint(0, 59), caso.randint(0, 59))

with ThreadPoolExecutor(12) as ex:
    misure = [((1600, 1200) if k % 5 in (1, 3) else (1200, 1600)) for k in range(len(elenco))]
    foto = list(ex.map(lambda x: prendi(x[0], *x[1]), zip(elenco, misure)))
    grigia = prendi(elenco[4], 1200, 1600, "?grayscale")

n = 0
# In questo giorno, tre anni diversi.
for anni, quante in ((1, 3), (2, 2), (4, 2)):
    try: g = oggi.replace(year=oggi.year - anni)
    except ValueError: g = oggi.replace(year=oggi.year - anni, day=28)
    for _ in range(quante): scatto(f"giorno{n}", foto[n], ora(g), luoghi[n % 6]); n += 1
# Mesi sparsi, con quantità diverse. L'ultimo mese intero basta per un film.
for mesi, quante in ((1, 16), (2, 5), (4, 9), (5, 14), (7, 4), (9, 7), (14, 8), (17, 3), (26, 6)):
    a, m = divmod(oggi.year * 12 + oggi.month - 1 - mesi, 12)
    for _ in range(quante):
        scatto(f"mese{n}", foto[n % len(foto)], ora(dt.date(a, m + 1, caso.randint(1, 28))), luoghi[(n // 3) % 6]); n += 1
# Scatti simili: stessa scena, piccoli spostamenti, uno mosso.
ieri = oggi - dt.timedelta(days=6)
for s in range(3):
    b = foto[-1 - s]; w, h = b.size; t = ora(ieri - dt.timedelta(days=s * 4), 15)
    for k in range(4 + s):
        d = 14 * k
        im = b.crop((d, d // 2, w - 90 + d, h - 90 + d // 2)).resize((w, h), Image.LANCZOS)
        im = ImageEnhance.Brightness(im).enhance(1 + 0.03 * k)
        if k == 1: im = im.filter(ImageFilter.GaussianBlur(7))
        scatto(f"simile{s}-{k}", im, t + dt.timedelta(seconds=2 * k), luoghi[s])
# Venute male.
scatto("sfocata", foto[10].filter(ImageFilter.GaussianBlur(26)), ora(ieri), luoghi[0])
scatto("buia", ImageEnhance.Brightness(foto[11]).enhance(0.02), ora(ieri), luoghi[0])
scatto("bianconero", grigia, ora(oggi - dt.timedelta(days=9)))
scatto("IMG-20260912-WA0007", foto[12].resize((1200, 900)), ora(oggi - dt.timedelta(days=12)), q=70)
# Screenshot finti ma leggibili: codici, biglietti, spedizioni, sconti, conversazioni. Nessun marchio e nessun dato vero.
def carattere(grande, forte=False):
    for f in (("Inter-Bold", "Inter-SemiBold") if forte else ("Inter-Regular",)):
        for c in pathlib.Path("/usr/share/fonts").rglob(f + "*.*tf"): return ImageFont.truetype(str(c), grande)
    mac = pathlib.Path("/System/Library/Fonts/Supplemental/Arial%s.ttf" % (" Bold" if forte else ""))
    return ImageFont.truetype(str(mac) if mac.exists() else "/usr/share/fonts/truetype/dejavu/DejaVuSans%s.ttf" % ("-Bold" if forte else ""), grande)

mesi_it = "gennaio febbraio marzo aprile maggio giugno luglio agosto settembre ottobre novembre dicembre".split()
def data_it(g): return f"{g.day} {mesi_it[g.month - 1]} {g.year}"

def schermata(titolo, righe, fondo="#ffffff", scheda="#f2f2f7", testo="#111111", bolle=False):
    im = Image.new("RGB", (1206, 2622), fondo); d = ImageDraw.Draw(im)
    d.text((90, 70), "9:41", font=carattere(50, True), fill=testo)
    d.text((70, 210), titolo, font=carattere(92, True), fill=testo)
    y = 400
    for k, r in enumerate(righe):
        grande = r.startswith("#"); t = r.lstrip("#"); c = carattere(76 if grande else 48, grande)
        parole, linee = t.split(), [""]
        for w in parole:
            if d.textlength((linee[-1] + " " + w).strip(), font=c) > (720 if bolle else 980): linee.append(w)
            else: linee[-1] = (linee[-1] + " " + w).strip()
        h = len(linee) * (c.size + 20) + 60
        x = 416 if bolle and k % 2 else 60
        d.rounded_rectangle((x, y, x + (730 if bolle else 1086), y + h), 44, fill="#0a84ff" if bolle and k % 2 else scheda)
        for n, l in enumerate(linee): d.text((x + 44, y + 28 + n * (c.size + 20)), l, font=c, fill="#ffffff" if bolle and k % 2 else testo)
        y += h + 28
    return im

schermate = [
    ("codice", 7, schermata("Messaggi", ["Il tuo codice di verifica è 482913. Non condividerlo con nessuno.", "Scade tra 10 minuti."])),
    ("treno", 40, schermata("Biglietto", ["#Milano Centrale - Roma Termini", f"Partenza {data_it(oggi - dt.timedelta(days=31))}, ore 08:10", "Treno 9623, carrozza 5, posto 12A", "Codice prenotazione K7TQ2M"], "#0b3d2e", "#145a43", "#ffffff")),
    ("pacco", 22, schermata("Spedizione", ["#In consegna", "Il tuo pacco arriverà oggi entro le 18:00", "Numero di tracciamento 1Z999AA10123"], "#fff7e6", "#ffe8bd")),
    ("sconto", 60, schermata("Solo per te", ["#Sconto del 20%", f"Valido fino al {data_it(oggi - dt.timedelta(days=23))}", "Usa il codice AUTUNNO20 alla cassa"], "#3a0ca3", "#5a2fd0", "#ffffff")),
    ("chat", 12, schermata("Marta", ["Ci vediamo alle otto davanti al cinema?", "Va bene, porto io i biglietti", "Perfetto, a dopo", "Arrivo cinque minuti in ritardo"], bolle=True)),
    ("concerto", 3, schermata("Il tuo ingresso", ["#Concerto d'inverno", f"{data_it(oggi + dt.timedelta(days=53))}, ore 21:00", "Settore B, fila 4, posto 18"], "#101014", "#26262c", "#ffffff")),
    ("ricetta", 2, schermata("Tiramisù", ["500 g di mascarpone", "6 uova fresche", "300 g di savoiardi", "Caffè amaro e cacao", "Lascia in frigorifero per quattro ore"], "#f2f2f7", "#ffffff"))]
for nome, giorni, im in schermate: scatto("schermata-" + nome, im, ora(oggi - dt.timedelta(days=giorni)), None, "Screenshot")

for nome, im, quando, luogo, commento, q in scatti:
    p = casa / (nome + (".png" if commento else ".jpg")); im.save(p, **({} if commento else {"quality": q}))
    s = quando.strftime("%Y:%m:%d %H:%M:%S")
    c = ["exiftool", "-q", "-overwrite_original", f"-DateTimeOriginal={s}", f"-CreateDate={s}", f"-ModifyDate={s}", "-OffsetTimeOriginal=+01:00", "-Make=Apple", "-Model=iPhone 17 Pro", "-FNumber=1.8", "-ISO=80", "-ExposureTime=1/240", "-FocalLengthIn35mmFormat=24"]
    if commento: c.append(f"-UserComment={commento}")
    if luogo: c += [f"-GPSLatitude={abs(luogo[0])}", f"-GPSLatitudeRef={'N' if luogo[0] > 0 else 'S'}", f"-GPSLongitude={abs(luogo[1])}", f"-GPSLongitudeRef={'E' if luogo[1] > 0 else 'W'}"]
    subprocess.run(c + [str(p)], check=True)
# Copie identiche, byte per byte.
shutil.copy(casa / "mese9.jpg", casa / "mese9 copia.jpg"); shutil.copy(casa / "mese20.jpg", casa / "mese20 copia.jpg"); shutil.copy(casa / "mese20.jpg", casa / "mese20 copia 2.jpg")

# Contatti inventati: Marta due volte con lo stesso numero, due omonimi senza recapiti in comune, una scheda senza nome che tocca due persone diverse.
def scheda(nome, cognome, tel=(), mail=()):
    return "BEGIN:VCARD\nVERSION:3.0\n" + f"N:{cognome};{nome};;;\nFN:{(nome + ' ' + cognome).strip() or 'Sconosciuto'}\n" + "".join(f"TEL;TYPE=CELL:{t}\n" for t in tel) + "".join(f"EMAIL:{m}\n" for m in mail) + "END:VCARD\n"
(casa / "contatti.vcf").write_text(scheda("Marta", "Prova", ["+39 333 000 1111"], ["marta@example.com"]) + scheda("Marta", "Prova", ["3330001111"], ["marta.lavoro@example.com"]) + scheda("Luca", "Finto", ["3330002222"])
    + scheda("Luca", "Finto", ["3330003333"]) + scheda("Anna", "Esempio", ["3330004444"]) + scheda("Paolo", "Campione", ["3330005555"]), encoding="utf8")

# Video: una foto che si muove lentamente. Uno pesante, per provare la compressione. Un fotogramma completo al secondo, come i video dell'iPhone: con uno ogni otto l'anteprima deve prima decodificare tutto quello che viene prima.
def video(nome, k, secondi, quando, w, h, bit, luogo):
    im = foto[k]; im.save(casa / ".v.jpg", quality=95)
    z = f"scale={w * 2}:{h * 2}:force_original_aspect_ratio=increase,crop={w * 2}:{h * 2},zoompan=z='1+0.0012*on':d={secondi * 30}:x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':s={w}x{h}:fps=30"
    if bit > 20: z += ",noise=alls=14:allf=t"
    meta = ["-metadata", "creation_time=" + (quando - dt.timedelta(hours=1)).strftime("%Y-%m-%dT%H:%M:%SZ")]
    if luogo: meta += ["-metadata", f"location={luogo[0]:+.4f}{luogo[1]:+.4f}/"]
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(casa / ".v.jpg"), "-f", "lavfi", "-i", "sine=frequency=330:sample_rate=44100", "-filter_complex", f"[0]{z},format=yuv420p[v];[1]volume=0.05[a]", "-map", "[v]", "-map", "[a]", "-t", str(secondi),
                    "-c:v", "libx264", "-preset", "veryfast", "-g", "30", "-b:v", f"{bit}M", "-minrate", f"{bit}M", "-maxrate", f"{bit}M", "-bufsize", f"{bit}M", "-x264-params", "nal-hrd=cbr", "-c:a", "aac", *meta, "-movflags", "+faststart", str(casa / f"{nome}.mp4")], check=True)

scorso = (oggi.replace(day=1) - dt.timedelta(days=1)).replace(day=14)
lavori = [("video1", 30, 12, ora(oggi - dt.timedelta(days=8)), 1080, 1920, 45, luoghi[1]), ("video2", 32, 6, ora(scorso), 1080, 1920, 10, luoghi[2]), ("video3", 33, 5, ora(scorso), 1920, 1080, 10, luoghi[3])]
for l in lavori: video(*l)
for p in casa.glob(".*"): p.unlink()
print(len(list(casa.iterdir())), "file,", sum(p.stat().st_size for p in casa.iterdir()) // 1_000_000, "MB")
