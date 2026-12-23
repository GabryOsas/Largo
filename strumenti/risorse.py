"""Prepara su Linux le musiche dell'app. I file finiti vanno in una release del progetto.

Musiche: Komiku, pubblico dominio (CC0 1.0), da archive.org."""
import hashlib, json, pathlib, shutil, subprocess, urllib.parse, urllib.request

uscita = pathlib.Path("risorse"); uscita.mkdir(exist_ok=True)
lavoro = pathlib.Path("lavoro"); lavoro.mkdir(exist_ok=True)


def scarica(url, nome, md5=None):
    p = lavoro / nome; p.parent.mkdir(parents=True, exist_ok=True)
    r = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(r, timeout=120) as da, open(p, "wb") as a: shutil.copyfileobj(da, a)
    b = p.read_bytes()
    print(nome, len(b), hashlib.sha256(b).hexdigest()[:16], flush=True)
    if md5: assert hashlib.md5(b).hexdigest() == md5, "file diverso da quello scelto: " + nome
    return p


def musiche():
    p = "Komiku-Poupis_incredible_adventures"
    scelte = [("Cliff Road Chill", "komiku-cliff-road-chill", "Komiku - Cliff Road Chill.mp3", "cc3ca70efc69e4655400d91892f01b10"),
              ("The Beach", p, "Komiku_-_47_-_The_Beach.mp3", "2add994c581f21ecc05b1f24baad4155"),
              ("Sunset on the Beach", p, "Komiku_-_55_-_Sunset_on_the_beach.mp3", "d2d8e4c45640603ab450efe702570a86"),
              ("Love Planet", p, "Komiku_-_32_-_Love_Planet.mp3", "30c7778557ef4200108c48391a8e3cda"),
              ("Quiet Saturday", p, "Komiku_-_57_-_Quiet_Saturday.mp3", "296ae5ef6b0b8f5943822e393d0bf61d")]
    elenco = []
    for i, (nome, raccolta, file, md5) in enumerate(scelte):
        meta = json.load(urllib.request.urlopen("https://archive.org/metadata/" + raccolta + "/metadata", timeout=60))["result"]
        assert "publicdomain/zero" in meta["licenseurl"], "licenza cambiata: " + raccolta
        da = scarica("https://archive.org/download/" + raccolta + "/" + urllib.parse.quote(file), f"m{i}.mp3", md5)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(da), "-vn", "-map_metadata", "-1", "-af", "silenceremove=start_periods=1:start_threshold=-50dB,loudnorm=I=-15:TP=-1.5", "-ar", "44100", "-c:a", "aac", "-b:a", "160k", str(uscita / f"musica{i + 1}.m4a")], check=True)
        elenco.append({"nome": nome, "autore": "Komiku", "file": f"musica{i + 1}.m4a"})
    (uscita / "musiche.json").write_text(json.dumps(elenco, ensure_ascii=False, indent=1), encoding="utf8")


musiche()
