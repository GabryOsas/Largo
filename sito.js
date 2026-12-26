// Le parole delle lastre, che si allargano e si stringono quanto lo spazio che hanno, e il mazzo da provare: gli stessi gesti dell'app.
const CAP = 0.675, PASSI = [50, 60, 70, 80, 90, 100, 110, 120, 130, 140, 150], peso = (w) => (w < 100 ? 740 + (w - 50) * 3.2 : 900), tavole = {};
const metro = document.createElement("span"); metro.style.cssText = "position:absolute;visibility:hidden;white-space:pre;font:900 200px Anybody;top:0;left:0"; metro.setAttribute("aria-hidden", "true");
const tavola = (t) => (tavole[t] ??= PASSI.map((w) => { metro.style.fontVariationSettings = `"wdth" ${w},"wght" ${peso(w)}`; metro.textContent = t; return metro.getBoundingClientRect().width / 200 / CAP - 0.1; }));

/** Riempie la larghezza con la parola: prima cambia la forma delle lettere, poi si tende appena. */
function riempi(el, larga) {
  const t = el.textContent.toUpperCase(); if (!t || larga < 8) return;
  const alta = el.offsetHeight, T = tavola(t), n = larga / alta; let w = 50, k = 1;
  if (n <= T[0]) k = n / T[0]; else if (n >= T[10]) { w = 150; k = Math.min(n / T[10], 1.06); }
  else { const j = T.findIndex((_, i) => n <= T[i + 1]); w = PASSI[j] + (10 * (n - T[j])) / (T[j + 1] - T[j]); }
  el.style.fontVariationSettings = `"wdth" ${w.toFixed(1)},"wght" ${peso(w).toFixed(0)}`; el.style.transform = `scaleX(${k.toFixed(4)}) translateX(-.04em)`;
}
const dentro = (el) => { const s = getComputedStyle(el.parentElement); return el.parentElement.clientWidth - parseFloat(s.paddingLeft) - parseFloat(s.paddingRight); };

const prova = document.querySelector("#prova"), t = JSON.parse(prova.dataset.t), it = document.documentElement.lang === "it", $ = (s) => document.querySelector(s);
const mazzo = $(".mazzo"), carte = [...mazzo.children].map((el) => ({ el, x: 0, vx: 0 })), via = $("#via"), tieni = $("#tieni"), ancora = $("#ancora"), indietro = $("#indietro"), invito = $(".invito"), fine = $(".fine");
const fermo = matchMedia("(prefers-reduced-motion: reduce)"), META = 0.62;
// La fila: quanto l'ha spostata il dito, quanto manca alla foto appena entrata, da che parte sta quella accanto quando si torna indietro.
const mano = { x: 0, v: 0 }, arrivo = { x: 0, v: 0 };
let accanto = 0, fatte = [], dito = null, quota = META, vq = 0, spinta = 0, gira = false, prima = 0, misure = null;

const misura = () => { const s = getComputedStyle(via), d = getComputedStyle(tieni); misure = { tutta: via.parentElement.clientWidth, via: parseFloat(s.paddingLeft) + parseFloat(s.paddingRight), tieni: parseFloat(d.paddingLeft) + parseFloat(d.paddingRight) }; };
/** Il confine fra le due lastre segue il dito. */
function confine() {
  const a = misure.tutta * quota; via.style.width = a + "px"; tieni.style.width = misure.tutta - a + "px";
  riempi(via.firstElementChild, a - misure.via); riempi(tieni.firstElementChild, misure.tutta - a - misure.tieni);
}
function molla(o, meta, dt, forza = 230, freno = 29, x = "x", v = "v") { o[v] += ((meta - o[x]) * forza - o[v] * freno) * dt; o[x] += o[v] * dt; if (Math.abs(meta - o[x]) > 0.3 || Math.abs(o[v]) > 4) return true; o[x] = meta; o[v] = 0; return false; }
const salto = () => prova.clientWidth;
/** Una foto per volta: quella da decidere, quelle che stanno uscendo e, mentre la fila si muove, quella accanto. */
function disegna() {
  const n = fatte.length, L = salto(); if (carte[n]) carte[n].x = arrivo.x + mano.x;
  const vicina = mano.x ? -Math.sign(mano.x) * L : accanto;
  carte.forEach((c, i) => {
    if (i === n + 1) c.x = (carte[n]?.x ?? 0) + vicina;
    const si = i === n || ((i < n || (i === n + 1 && vicina)) && Math.abs(c.x) < L);
    c.el.style.visibility = si ? "visible" : "hidden"; c.el.style.transform = `translateX(${c.x.toFixed(1)}px)`;
  });
}
function passo(ora) {
  const dt = Math.min(0.032, (ora - prima) / 1000 || 0.016); prima = ora; let vivo = false; const n = fatte.length, L = salto();
  for (let k = 0; k < 2; k++) {
    for (let i = 0; i < n; i++) vivo = molla(carte[i], fatte[i] ? -L : L, dt / 2, 230, 29, "x", "vx") || vivo;
    if (molla(arrivo, 0, dt / 2)) vivo = true; else accanto = 0;
    if (dito) mano.x = dito.dx; else vivo = molla(mano, 0, dt / 2, 280, 31) || vivo;
    const x = mano.x / L, meta = Math.max(0.24, Math.min(0.8, META + spinta - x * 0.55)), o = { q: quota, v: vq };
    o.v += ((meta - o.q) * 300 - o.v * 30) * (dt / 2); o.q += o.v * (dt / 2); quota = o.q; vq = o.v; if (Math.abs(meta - quota) > 0.0008 || Math.abs(vq) > 0.01) vivo = true;
  }
  disegna(); if (!via.hidden) confine();
  gira = vivo || !!dito; if (gira) requestAnimationFrame(passo);
}
function muovi() {
  if (fermo.matches && !dito) { const L = salto(); carte.forEach((c, i) => { c.x = i < fatte.length ? L : 0; c.vx = 0; }); arrivo.x = arrivo.v = mano.x = mano.v = accanto = 0; quota = META; disegna(); confine(); return; }
  if (!gira) { gira = true; prima = performance.now(); requestAnimationFrame(passo); }
}
function scrivi() {
  const n = fatte.length, v = fatte.filter(Boolean).length, finita = n === carte.length;
  carte.forEach((c, i) => c.el.setAttribute("aria-hidden", i !== n));
  $("#conto").textContent = finita ? "" : t.di.replace("{n}", n + 1).replace("{t}", carte.length);
  $("#scelte").textContent = !v ? t.nessuna : v === 1 ? t.una : t.tante.replace("{n}", v);
  indietro.disabled = !n; invito.style.opacity = n ? 0 : 1; via.hidden = tieni.hidden = finita; ancora.hidden = !finita; fine.hidden = !finita;
  if (finita) {
    const kb = carte.reduce((s, c, i) => s + (fatte[i] ? +c.el.dataset.kb : 0), 0) / 1000, cifra = fine.querySelector("strong");
    cifra.textContent = kb.toLocaleString(it ? "it-IT" : "en-US", { minimumFractionDigits: 1, maximumFractionDigits: 1 }) + " MB"; fine.querySelector("p").textContent = v ? t.fine : t.fineNiente;
    riempi(cifra, fine.clientWidth); riempi(ancora.firstElementChild, dentro(ancora.firstElementChild));
  }
}
function decidi(elimina, v = 0) {
  const c = carte[fatte.length]; if (!c) return;
  const d = elimina ? -1 : 1, L = salto(), x = arrivo.x + mano.x; let da = x - d * L;
  // Con un tasto la prossima non si vedeva ancora: parte sempre da fuori.
  if (mano.x * d <= 0) da = d < 0 ? Math.max(da, L) : Math.min(da, -L);
  c.x = x; c.vx = arrivo.v = d * Math.min(4000, Math.max(0, v * d)); arrivo.x = da; mano.x = mano.v = accanto = 0;
  fatte.push(elimina); spinta = elimina ? 0.16 : -0.24; setTimeout(() => { spinta = 0; muovi(); }, 170); scrivi(); muovi();
}
via.onclick = () => decidi(true);
tieni.onclick = () => decidi(false);
indietro.onclick = () => { if (!fatte.length) return; const via2 = fatte.pop(), c = carte[fatte.length], L = salto(); arrivo.x = Math.abs(c.x) < L ? c.x : via2 ? -L : L; arrivo.v = mano.x = mano.v = 0; accanto = via2 ? L : -L; scrivi(); if (!via.hidden) misura(); muovi(); };
ancora.onclick = () => { fatte = []; arrivo.x = arrivo.v = mano.x = mano.v = accanto = 0; carte.forEach((c) => { c.x = c.vx = 0; }); scrivi(); misura(); muovi(); via.focus({ preventScroll: true }); };

mazzo.addEventListener("pointerdown", (e) => { if (e.button || fatte.length === carte.length) return; dito = { id: e.pointerId, x: e.clientX - mano.x, dx: mano.x, v: 0, t: e.timeStamp }; mazzo.setPointerCapture(e.pointerId); muovi(); });
mazzo.addEventListener("pointermove", (e) => {
  if (!dito || e.pointerId !== dito.id) return;
  const dx = e.clientX - dito.x, dt = Math.max(1, e.timeStamp - dito.t); dito.v = dito.v * 0.6 + ((dx - dito.dx) / dt) * 400; dito.dx = dx; dito.t = e.timeStamp;
});
const lascia = (e, annullato) => {
  if (!dito || e.pointerId !== dito.id) return;
  const { dx, v } = dito, l = mazzo.clientWidth; mano.x = dx; dito = null;
  if (!annullato && (Math.abs(dx) > l * 0.26 || Math.abs(v) > 700) && dx * (v || dx) >= 0) decidi(dx < 0, v); else { mano.v = v * 0.4; muovi(); }
};
mazzo.addEventListener("pointerup", (e) => lascia(e, false));
mazzo.addEventListener("pointercancel", (e) => lascia(e, true));

function tutto() { misura(); document.querySelectorAll("[data-riempi]").forEach((el) => { if (el.offsetHeight && !el.closest("#via, #tieni")) riempi(el, el.closest(".fine") ? fine.clientWidth : dentro(el)); }); if (!via.hidden) confine(); disegna(); }
// La foto accanto dev'essere pronta prima di entrare.
carte.forEach((c) => c.el.querySelector("img")?.decode().catch(() => {}));
await document.fonts.load("900 20px Anybody"); document.body.append(metro); scrivi(); tutto(); let largo = innerWidth; addEventListener("resize", () => { if (innerWidth !== largo) { largo = innerWidth; tutto(); } });
