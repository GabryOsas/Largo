import { traccia, estremi, larga } from "./lettere.js";

const en = document.documentElement.lang === "en";
const fermo = matchMedia("(prefers-reduced-motion: reduce)");
await document.fonts.load('900 100px Anybody', "LARGO");

// Le parole ferme hanno tutte la stessa forma, come nell'app: cambia solo quella che stai scegliendo o spingendo.
function posa(e) {
  const alta = e.clientHeight, forma = e.closest(".attiva") ? 130 : +e.dataset.forma, base = e.closest(".comandi");
  if (!forma) return traccia(e, e.clientWidth, alta);
  const casa = getComputedStyle(e.parentElement), posto = e.closest(".riga") ? parseFloat(casa.gridTemplateColumns) : e.parentElement.clientWidth - parseFloat(casa.paddingLeft) - parseFloat(casa.paddingRight);
  // Una lastra che si allarga porta con sé la sua parola.
  const spinta = base ? e.parentElement.clientWidth / (base.clientWidth / 2) : 1;
  const w = Math.min(posto, larga(e.textContent.trim().toUpperCase(), forma) * alta * spinta);
  e.style.width = w + "px"; traccia(e, w, alta);
}
const parole = [...document.querySelectorAll(".parola:not(.largo *)")];
const occhio = new ResizeObserver((voci) => { for (const { target } of voci) for (const e of parole) if (e === target || e.parentElement === target) posa(e); });
for (const e of parole) { posa(e); occhio.observe(e.dataset.forma ? e.parentElement : e); }

// Le righe di "Trova": quella scelta mostra la sua schermata.
const righe = [...document.querySelectorAll(".righe li")];
function scegli(li) { for (const r of righe) { const si = r === li; r.classList.toggle("attiva", si); r.querySelector("button").setAttribute("aria-expanded", si); posa(r.querySelector(".parola")); } }
for (const li of righe) {
  const b = li.querySelector("button");
  b.addEventListener("click", () => scegli(li));
  b.addEventListener("pointerenter", (e) => { if (e.pointerType === "mouse" && innerWidth > 820) scegli(li); });
}

const scena = document.querySelector(".scena");
if (scena) apertura(scena);

/** Il gesto dell'app: una foto esce, la parola prende il suo posto. Quelle che tieni restano. */
function apertura(scena) {
  const [lar, go] = scena.querySelectorAll(".parola"), pila = scena.querySelector(".pila"), largo = scena.querySelector(".largo");
  const stato = document.querySelector("#stato"), annulla = document.querySelector("#annulla"), prova = document.querySelectorAll(".comandi .prova"), dopo = document.querySelectorAll(".comandi .dopo");
  let foto = [], piena = 0, alta = 0, varco = 0, totale = 0, moto = 0;
  const scelte = [];

  function misura() {
    foto = [...pila.children].filter((f) => getComputedStyle(f).display !== "none");
    totale = scena.clientWidth - parseFloat(getComputedStyle(scena).marginLeft);
    const stretta = estremi("LAR")[0] * 1.03;
    alta = Math.min(scena.clientHeight / 2.1, (totale * 0.44) / stretta); varco = alta * 0.1;
    piena = (totale - alta * stretta - varco) / foto.length;
    scena.style.setProperty("--varco", varco + "px"); scena.style.setProperty("--stacco", varco + "px"); scena.style.setProperty("--piena", piena + "px");
    pila.style.height = alta * 2 + varco + "px";
    for (const f of foto) f.x = f.meta = scelte.some((s) => s.f === f && s.via) ? 0 : piena;
    disegna();
  }
  function disegna() {
    let resto = 0;
    for (const f of foto) { const l = Math.max(0, f.x); f.style.width = l + "px"; resto += l; }
    // Oltre un certo punto le lettere non si allargano più: quello che avanza è spazio libero.
    const w = Math.min(totale - varco - resto, alta * estremi("GO")[1] * 1.14);
    for (const p of [lar, go]) { p.style.width = w + "px"; p.style.height = alta + "px"; traccia(p, w, alta); }
  }
  function muovi() {
    if (fermo.matches) { for (const f of foto) f.x = f.meta; disegna(); return; }
    cancelAnimationFrame(moto);
    let prima = performance.now();
    const passo = (ora) => {
      let dt = Math.min(0.032, (ora - prima) / 1000), vivo = false; prima = ora;
      for (const f of foto) {
        // Una molla breve, che si può interrompere in ogni momento.
        f.v = (f.v ?? 0) + (210 * (f.meta - f.x) - 25 * (f.v ?? 0)) * dt; f.x += f.v * dt;
        if (Math.abs(f.v) > 2 || Math.abs(f.meta - f.x) > 0.4) vivo = true; else { f.x = f.meta; f.v = 0; }
      }
      disegna(); if (vivo) moto = requestAnimationFrame(passo);
    };
    moto = requestAnimationFrame(passo);
  }
  const peso = (n) => (n >= 1000 ? (n / 1000).toLocaleString(en ? "en-US" : "it-IT", { maximumFractionDigits: 1 }) + " MB" : n + " KB");
  function racconta() {
    const ora = foto.find((f) => !scelte.some((s) => s.f === f)), via = scelte.filter((s) => s.via), libero = via.reduce((t, s) => t + +s.f.dataset.kb, 0);
    for (const f of foto) f.classList.toggle("ora", f === ora);
    for (const b of prova) b.hidden = !ora; for (const b of dopo) b.hidden = !!ora;
    annulla.disabled = !scelte.length;
    const n = foto.indexOf(ora) + 1, tolto = peso(libero);
    const [forte, testo] = ora ? [en ? `Photo ${n} of ${foto.length}.` : `Foto ${n} di ${foto.length}.`, `${ora.dataset.dice} ${peso(+ora.dataset.kb)}.`]
      : via.length ? (en ? [`You freed ${tolto}.`, "Now for the real photos."] : [`Hai liberato ${tolto}.`, "Adesso tocca alle foto vere."])
      : (en ? ["You kept them all.", "Largo does not insist: you decide."] : ["Le hai tenute tutte.", "Largo non insiste: decidi tu."]);
    stato.replaceChildren(Object.assign(document.createElement("strong"), { textContent: forte }), " " + testo);
  }
  function decidi(via) { const f = foto.find((x) => !scelte.some((s) => s.f === x)); if (!f) return; scelte.push({ f, via }); f.meta = via ? 0 : piena; racconta(); muovi(); }

  document.querySelector("#elimina").addEventListener("click", () => decidi(true));
  document.querySelector("#tieni").addEventListener("click", () => decidi(false));
  annulla.addEventListener("click", () => { const u = scelte.pop(); if (u) u.f.meta = piena; racconta(); muovi(); });
  document.querySelector("#rifai").addEventListener("click", () => { scelte.length = 0; for (const f of foto) f.meta = piena; racconta(); muovi(); document.querySelector("#elimina").focus({ preventScroll: true }); });

  let larga = 0;
  new ResizeObserver(() => { if (scena.clientWidth !== larga) { larga = scena.clientWidth; scelte.splice(0, scelte.length, ...scelte.filter((s) => getComputedStyle(s.f).display !== "none")); misura(); racconta(); } }).observe(scena);
  addEventListener("resize", () => { if (innerWidth > 820) misura(); });
  misura(); racconta();
  // Si entra con le foto che stringono la parola fino al suo posto.
  if (!fermo.matches) { for (const f of foto) f.x = piena * 0.35; disegna(); muovi(); }
}
