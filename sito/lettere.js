// Il carattere di Largo nel browser: una parola ha l'altezza della riga e la larghezza dello spazio che le si lascia.
// Per ogni lettera, a cinque larghezze (50, 75, 100, 125, 150): avanzamento, bordo sinistro e bordo destro, in millesimi del corpo.
const LETTERE = {"A":[[318,6,7],[558,16,16],[787,27,26],[991,38,36],[1195,50,48]],"B":[[312,8,9],[530,22,27],[734,38,44],[916,54,62],[1097,70,81]],"C":[[312,8,8],[526,13,20],[727,16,30],[906,21,42],[1084,26,55]],"D":[[310,8,8],[525,22,18],[728,38,25],[906,54,34],[1085,70,44]],"E":[[214,8,8],[414,20,24],[606,33,40],[784,46,56],[962,60,73]],"F":[[213,8,8],[394,19,22],[564,28,34],[720,38,48],[877,49,61]],"G":[[314,8,9],[540,16,31],[753,23,52],[944,32,75],[1134,40,98]],"H":[[312,8,10],[536,22,31],[750,38,52],[939,54,75],[1128,70,98]],"I":[[158,8,10],[254,34,38],[350,59,64],[432,86,92],[513,112,121]],"J":[[311,8,10],[524,17,30],[728,25,48],[908,34,69],[1087,44,90]],"K":[[322,8,6],[517,22,8],[704,38,8],[864,54,10],[1025,70,12]],"L":[[216,8,7],[389,22,20],[553,38,31],[703,54,44],[853,70,56]],"M":[[507,8,8],[766,22,30],[1006,38,52],[1207,54,74],[1408,70,97]],"N":[[402,8,10],[642,22,31],[869,38,52],[1064,54,75],[1258,70,98]],"O":[[310,8,8],[538,16,17],[749,23,24],[940,32,34],[1130,40,43]],"P":[[312,8,8],[513,22,18],[702,38,25],[868,54,34],[1033,70,44]],"Q":[[314,8,11],[538,16,18],[749,23,24],[940,32,34],[1130,40,43]],"R":[[315,8,3],[525,22,15],[724,38,25],[899,54,38],[1074,70,50]],"S":[[315,8,8],[532,18,24],[737,27,38],[918,38,54],[1100,48,70]],"T":[[261,6,7],[480,20,21],[690,34,35],[880,49,50],[1069,63,64]],"U":[[314,9,9],[541,23,26],[754,36,42],[946,51,61],[1137,66,79]],"V":[[324,6,6],[543,15,16],[751,23,26],[934,32,36],[1116,41,46]],"W":[[516,7,6],[821,12,14],[1110,16,22],[1360,22,30],[1610,27,39]],"X":[[340,4,4],[552,3,4],[753,1,1],[928,0,0],[1102,0,0]],"Y":[[332,3,2],[558,4,3],[770,2,0],[957,2,-1],[1143,2,-2]],"Z":[[217,8,10],[425,18,26],[626,28,42],[812,39,59],[998,50,77]],"0":[[312,8,7],[495,17,22],[672,26,37],[822,36,54],[971,46,70]],"1":[[274,8,8],[456,18,18],[634,28,26],[788,38,35],[941,44,45]],"2":[[310,8,9],[502,20,23],[688,34,38],[846,48,52],[1005,62,68]],"3":[[306,8,8],[499,19,20],[684,30,32],[842,42,44],[1001,53,57]],"4":[[336,8,9],[512,14,18],[678,21,25],[816,28,34],[955,36,44]],"5":[[306,8,8],[495,16,23],[678,26,38],[834,36,54],[989,45,70]],"6":[[306,8,8],[498,16,23],[684,24,38],[844,34,54],[1003,43,70]],"7":[[271,8,6],[444,10,9],[612,10,10],[758,12,13],[903,13,15]],"8":[[306,8,9],[494,20,21],[675,32,34],[830,46,48],[984,59,63]],"9":[[306,8,8],[498,20,19],[687,34,30],[848,49,42],[1009,63,54]]," ":[[91,0,0],[178,0,0],[262,0,0],[344,0,0],[425,0,0]]};
const PASSI = [50, 75, 100, 125, 150], MAIUSCOLA = 0.675, GIU = -0.1025;
const peso = (w) => (w < 100 ? 740 + (w - 50) * 3.2 : 900);

/** Larghezza dell'inchiostro, in altezze di maiuscola, e bordo sinistro, a uno dei cinque passi. */
function misura(testo, k) {
  let somma = 0;
  for (const c of testo) somma += LETTERE[c][k][0];
  const sinistra = LETTERE[testo[0]][k][1], destra = LETTERE[testo.at(-1)][k][2];
  return { larga: (somma - sinistra - destra) / 1000 / MAIUSCOLA, sinistra: sinistra / 1000 };
}
/** Quanto è larga la parola, in altezze di maiuscola, al minimo e al massimo. */
export const estremi = (testo) => [misura(testo, 0).larga, misura(testo, 4).larga];

/** Quanto è larga la parola, in altezze di maiuscola, in una forma fra 50 e 150. */
export function larga(testo, forma) {
  const k = Math.min(3, Math.floor((forma - 50) / 25)), q = (forma - PASSI[k]) / 25, a = misura(testo, k).larga;
  return a + (misura(testo, k + 1).larga - a) * q;
}

/** Riempie esattamente la larghezza data. Oltre il disegno più largo si tende un poco. */
export function traccia(el, larghezza, altezza) {
  const dentro = el.firstElementChild, testo = dentro.textContent.toUpperCase(), n = larghezza / altezza;
  if (!(n > 0)) return;
  const m = PASSI.map((_, k) => misura(testo, k));
  let k = PASSI.findIndex((_, i) => i > 0 && n <= m[i].larga);
  if (k < 0) k = 4;
  const q = Math.min(1, Math.max(0, (n - m[k - 1].larga) / (m[k].larga - m[k - 1].larga)));
  const w = PASSI[k - 1] + 25 * q, larga = m[k - 1].larga + (m[k].larga - m[k - 1].larga) * q, sinistra = m[k - 1].sinistra + (m[k].sinistra - m[k - 1].sinistra) * q;
  const corpo = altezza / MAIUSCOLA, tira = Math.min(n / larga, 1.14);
  dentro.style.fontSize = corpo + "px";
  dentro.style.fontVariationSettings = `"wdth" ${w.toFixed(1)}, "wght" ${peso(w).toFixed(0)}`;
  dentro.style.transform = `scaleX(${tira.toFixed(4)}) translate(${(-sinistra * corpo).toFixed(2)}px, ${(GIU * corpo).toFixed(2)}px)`;
}
