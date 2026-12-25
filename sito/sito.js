// L'unica cosa che si muove nel sito: il mazzo di prova in apertura, con gli stessi gesti dell'app.
const prova = document.querySelector("#prova"), t = JSON.parse(prova.dataset.t), it = document.documentElement.lang === "it";
const trova = (s) => prova.querySelector(s), foto = [...prova.querySelectorAll(".mazzo li")], mazzo = trova(".mazzo"), indietro = trova("#indietro"), scelte = trova("#scelte");
const fermo = matchMedia("(prefers-reduced-motion: reduce)"), invito = scelte.textContent;
let fatte = [];

const peso = () => (foto.reduce((s, f, i) => s + (fatte[i] ? +f.dataset.kb : 0), 0) / 1000).toLocaleString(it ? "it-IT" : "en-US", { minimumFractionDigits: 1, maximumFractionDigits: 1 }) + " MB";
function mostra() {
  const n = fatte.length, via = fatte.filter(Boolean).length, finita = n === foto.length;
  foto.forEach((f, i) => { f.classList.toggle("ora", i === n); f.classList.toggle("poi", i === n + 1); f.setAttribute("aria-hidden", i !== n); });
  trova("#conto").textContent = finita ? t.fatto : t.di.replace("{n}", n + 1).replace("{t}", foto.length);
  scelte.hidden = finita;
  scelte.textContent = !n ? invito : !via ? t.nessuna : via === 1 ? t.una : t.tante.replace("{n}", via);
  scelte.classList.toggle("si", via > 0);
  indietro.disabled = !n;
  prova.classList.toggle("finita", finita);
  trova(".fine").hidden = !finita;
  if (finita) { trova(".fine strong").textContent = via ? t.fine.replace("{p}", peso()) : t.fineNiente; }
}
function sposta(f, x) {
  const q = Math.min(1, Math.abs(x) / 80);
  f.style.transform = x ? `translateX(${x}px)` : "";
  f.querySelector(".segno.via").style.opacity = x < 0 ? q : 0; f.querySelector(".segno.tieni").style.opacity = x > 0 ? q : 0;
}
function decidi(via) {
  const f = foto[fatte.length]; if (!f) return;
  fatte.push(via);
  if (!fermo.matches) {
    f.classList.add("esce"); f.offsetWidth; sposta(f, (via ? -1.1 : 1.1) * mazzo.clientWidth);
    setTimeout(() => { f.classList.remove("esce"); sposta(f, 0); mostra(); }, 300);
    if (fatte.length < foto.length) mostra();
  } else mostra();
}
trova("#via").onclick = () => decidi(true);
trova("#tieni").onclick = () => decidi(false);
indietro.onclick = () => { fatte.pop(); mostra(); };
trova("#ancora").onclick = () => { fatte = []; mostra(); trova("#via").focus({ preventScroll: true }); };

let da = null;
mazzo.addEventListener("pointerdown", (e) => { const f = foto[fatte.length]; if (!f || e.button) return; da = { x: e.clientX, f }; f.classList.remove("torna"); });
addEventListener("pointermove", (e) => { if (da) sposta(da.f, e.clientX - da.x); });
const lascia = (e, annullato) => {
  if (!da) return;
  const { f, x } = da, d = e.clientX - x; da = null;
  if (!annullato && Math.abs(d) > mazzo.clientWidth * 0.28) return decidi(d < 0);
  f.classList.add("torna"); sposta(f, 0); setTimeout(() => f.classList.remove("torna"), 320);
};
addEventListener("pointerup", (e) => lascia(e, false));
addEventListener("pointercancel", (e) => lascia(e, true));
mostra();
