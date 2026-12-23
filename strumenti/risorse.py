"""Prepara su Linux i due modelli e le musiche dell'app. I file finiti vanno in una release del progetto.

Dettaglio: Real-ESRGAN general x4v3 (BSD-3), metà versione normale e metà versione che toglie il rumore.
Colore: DDColor Tiny (Apache 2.0), convertito da Daisuke Majima, qui con i pesi a 8 bit.
Musiche: Komiku, pubblico dominio (CC0 1.0), da archive.org."""
import hashlib, json, pathlib, shutil, subprocess, sys, urllib.parse, urllib.request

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


def dettaglio():
    import coremltools as ct, torch
    from torch import nn
    from torch.nn import functional as F

    class Rete(nn.Module):
        def __init__(s, c=64, n=32, k=4):
            super().__init__()
            s.k = k
            s.body = nn.ModuleList([nn.Conv2d(3, c, 3, 1, 1), nn.PReLU(c)])
            for _ in range(n): s.body += [nn.Conv2d(c, c, 3, 1, 1), nn.PReLU(c)]
            s.body.append(nn.Conv2d(c, 3 * k * k, 3, 1, 1)); s.upsampler = nn.PixelShuffle(k)

        def forward(s, x):
            y = x
            for l in s.body: y = l(y)
            return s.upsampler(y) + F.interpolate(x, scale_factor=float(s.k), mode="nearest")

    base = "https://github.com/xinntao/Real-ESRGAN/releases/download/v0.2.5.0/"
    a, b = (torch.load(scarica(base + n, n), map_location="cpu", weights_only=True)["params"] for n in ("realesr-general-x4v3.pth", "realesr-general-wdn-x4v3.pth"))
    r = Rete(); r.load_state_dict({k: (a[k] + b[k]) / 2 for k in a}); r.eval()
    x = torch.rand(1, 3, 256, 256)
    with torch.no_grad(): y = r(x); assert y.shape == (1, 3, 1024, 1024)
    m = ct.convert(torch.jit.trace(r, x), inputs=[ct.TensorType("x", shape=x.shape)], outputs=[ct.TensorType("y")], minimum_deployment_target=ct.target.iOS17, compute_precision=ct.precision.FLOAT16)
    m.license = "BSD-3-Clause"; m.author = "Xintao Wang et al."; m.save(str(uscita / "Dettaglio.mlpackage"))


def colore():
    import coremltools as ct
    import coremltools.optimize.coreml as cto
    h = "https://huggingface.co/mlboydaisuke/DDColor-Tiny-CoreML/resolve/main/DDColor_Tiny.mlpackage/"
    for f in ("Manifest.json", "Data/com.apple.CoreML/model.mlmodel", "Data/com.apple.CoreML/weights/weight.bin"): scarica(h + f, "DDColor_Tiny.mlpackage/" + f)
    m = ct.models.MLModel(str(lavoro / "DDColor_Tiny.mlpackage"), skip_model_load=True)
    m = cto.linear_quantize_weights(m, cto.OptimizationConfig(global_config=cto.OpLinearQuantizerConfig(mode="linear_symmetric", weight_threshold=2048)))
    print(m.get_spec().description.input, m.get_spec().description.output)
    m.license = "Apache-2.0"; m.author = "Xiaoyang Kang et al."; m.save(str(uscita / "Colore.mlpackage"))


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


{"dettaglio": dettaglio, "colore": colore, "musiche": musiche}[sys.argv[1]]()
