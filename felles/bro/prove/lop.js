// Et lite løp til å prøve appen med, uten innlogging og uten et kart. Åpnes bare i prøveutgaven av appene (se ../bro.md).
// Siden gjør det samme som nettsiden: den husker ingenting om løpet, og spør appen hver gang den vises.
//   /vis?prove=1        tre poster rundt der du står
//   /vis?prove=1&hav=1  løypa til havs i bro.json, til emulator og simulator. Den hører til ../../spor/lop.json
const $ = id => document.getElementById(id);
const kanal = window.okartApp ?? window.webkit?.messageHandlers?.okartApp;
const HAV = new URLSearchParams(location.search).has('hav');

// ---------- meldingene ----------
const venter = new Map(), lyttere = {};
let nummer = Date.now() % 1e9;
function taImot(tekst) {
  const melding = JSON.parse(tekst);
  if ('id' in melding) { venter.get(melding.id)?.(melding); venter.delete(melding.id); } else lyttere[melding.hva]?.(melding.data);
}
if (window.okartApp) window.okartApp.onmessage = hendelse => taImot(hendelse.data);
else window.okartHendelse = taImot;

/** Ber appen om noe. Gir svaret, eller feiler med ordet appen sa. */
function be(hva, data = {}) {
  return new Promise((ja, nei) => {
    const id = ++nummer, frist = hva.endsWith('.be') ? 600_000 : 6000;
    venter.set(id, svar => (svar.ok ? ja(svar.data) : nei(new Error(svar.feil))));
    setTimeout(() => nei(new Error('stille')), frist);
    kanal.postMessage(JSON.stringify({ v: 1, id, hva, data }));
  });
}

// ---------- løypa ----------
const KANT = 2000, METER = 111_320; // desimeter fra kanten til start, og meter per breddegrad
const POSTER = [[0, 0], [30, 70], [95, 25], [45, -60]]; // meter øst og nord for start

/** En løype rundt stedet. Så kort at jorda kan regnes som flat. */
function lagLoype(eksempel, { lon, lat }) {
  const bredde = METER * Math.cos(lat * Math.PI / 180) / 100, sted = ([ost, nord]) => [KANT + ost * 10, KANT - nord * 10]; // desimeter per tusendels grad
  const p = POSTER.map((q, nr) => [nr ? 1 : 0, nr ? 30 + nr : 0, ...sted(q), '', '']);
  return {
    ...eksempel, navn: 'Prøveløype', kart: 'Uten kart', km: 0.35, s: [4000, 4000], p: [...p, [2, 0, ...sted([0, 0]), '', '']],
    g: [Math.round(lon * 1e7), Math.round(lat * 1e7), KANT, bredde, 0, 0, 0, KANT, 0, -METER / 100, 0, 0], om: ['Laget med O-map maker av Sondre Strømberg.'],
  };
}

// ---------- skissen ----------
function form(slag, felt, tekst) {
  const q = document.createElementNS('http://www.w3.org/2000/svg', slag);
  for (const [navn, verdi] of Object.entries(felt)) q.setAttribute(navn, verdi);
  if (tekst) q.textContent = tekst;
  return q;
}
let meg = null;
function tegn(l) {
  const [, , x0, y0] = l.side.p[0], sted = ([, , x, y]) => [(x - x0) / 10, (y - y0) / 10], maal = l.side.p.length - 1; // meter fra start
  const deler = [form('path', { d: 'M-7,5L7,5L0,-8Z' }), form('circle', { r: 6 })];
  l.side.p.forEach((q, i) => {
    if (i === 0 || i === maal) return;
    const [x, y] = sted(q), tatt = i in l.tilstand.tatt;
    deler.push(form('circle', { cx: x, cy: y, r: 9, class: tatt ? 'tatt' : '' }), form('text', { x: x + 12, y: y - 6 }, `${i}${tatt ? ' ✓' : ''}`));
  });
  if (meg) deler.push(form('circle', { cx: Math.max(-96, Math.min(116, meg[0])), cy: Math.max(-106, Math.min(106, meg[1])), r: 5, class: 'meg' }));
  $('skisse').replaceChildren(...deler);
}

// ---------- løpet ----------
const klokke = ms => { const s = Math.max(0, Math.floor(ms / 1000)); return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`; };
const GPS = { god: '', grov: 'Posisjonen er unøyaktig.', borte: 'Posisjonen er borte. Det piper ikke ved postene.' };
let lop = null, her = null, eksempel = null;

function vis(del) { for (const id of ['for', 'under', 'etter']) $(id).hidden = id !== del; }

/** Viser løpet slik appen sier det er. */
function ta(l) {
  if (!l) { lop = null; vis('for'); return; }
  lop = { ...lop, ...l };
  const { tatt, slutt, start } = lop.tilstand, maal = lop.side.p.length - 1;
  document.title = slutt ? 'slutt' : lop.gaar ? 'går' : 'stoppet';
  if (slutt) {
    vis('etter');
    $('svar').textContent = maal in tatt ? `I mål på ${klokke(slutt - start)}` : `Avsluttet etter ${klokke(slutt - start)}`;
    $('tider').replaceChildren(...Object.entries(tatt).map(([i, q]) => { const li = document.createElement('li'); li.textContent = `${+i === maal ? 'Mål' : `Post ${i}`}: ${klokke(q.tid - start)}${q.hvordan === 'gps' ? '' : ' (med knappen)'}`; return li; }));
    return;
  }
  vis('under');
  let neste = 1;
  while (neste in tatt) neste++;
  $('neste').textContent = neste === maal ? 'Alle postene er tatt. Gå til mål.' : `Neste: post ${neste}`;
  $('her').textContent = neste === maal ? 'Jeg er i mål' : 'Jeg er ved posten';
  $('her').onclick = () => gjor('lop.knapp', { i: neste });
  $('om').textContent = lop.gps ? GPS[lop.gps.slag] : '';
  tegn(lop);
}
const gjor = (hva, data) => be(hva, { id: lop.id, ...data }).then(ta, feil => { $('om').textContent = `Appen sa «${feil.message}».`; });

/** Spør appen. Har telefonen stoppet den, følger den løperen igjen. */
async function spor() {
  if (document.hidden || !lop) return;
  ta(await be('lop.tilstand', { id: lop.id }));
  if (lop && !lop.gaar && !lop.tilstand.slutt) await gjor('lop.videre');
}

async function begynn() {
  $('start').disabled = true;
  const pakke = HAV ? eksempel.pakke : lagLoype(eksempel.pakke, her), side = { prove: 1, p: pakke.p, g: pakke.g };
  try { ta({ side, ...await be('lop.start', { id: crypto.randomUUID(), hvem: 'prove', pakke, side, sti: `/vis?prove=1${HAV ? '&hav=1' : ''}` }) }); } catch (feil) { $('sted').textContent = `Appen kunne ikke starte løpet: «${feil.message}».`; }
  $('start').disabled = false;
}

async function lov() {
  const svar = await be('posisjon.be');
  if (svar !== 'ja') { $('sted').textContent = svar === 'omtrentlig' ? 'Velg nøyaktig posisjon. Trykk en gang til.' : svar === 'av' ? 'Slå på posisjonen på telefonen, og trykk en gang til.' : 'Appen får ikke vite hvor du er. Åpne innstillingene for appen, og tillat posisjon.'; return; }
  $('lov').hidden = true;
  $('start').hidden = false;
  $('sted').textContent = 'Finner posisjonen …';
  await be('posisjon.start');
  await be('varsler.be');
}

lyttere['posisjon.ny'] = sted => {
  her = sted;
  $('sted').textContent = `Posisjonen er klar, ± ${Math.round(sted.feil)} m.`;
  $('start').disabled = sted.feil > 25;
  if (!lop) return;
  const [lon0, lat0, , lonX, , , , , , latY] = lop.side.g;
  if (HAV) return; // der er g regnet på en annen måte, og ingen ser på skissen
  meg = [(sted.lon * 1e7 - lon0) / 1e4 * lonX / 10, (sted.lat * 1e7 - lat0) / 1e4 * latY / 10];
};
lyttere['lop.hendelse'] = lyttere['lop.gps'] = spor;

$('lov').onclick = lov;
$('start').onclick = begynn;
$('lyd').onclick = () => be('lyd.prov', { hva: 'post' }).then(({ hort }) => { $('lyd').textContent = hort ? 'Hørte du to pip?' : 'Lyden er av'; });
// Som hjelpeknappen på kartet: varslene er stille så lenge den holdes (se ../../trygg/les-meg.md)
window.stille = ms => be('trygg.stille', { ms });
$('hold').onpointerdown = () => stille(12100);
$('hold').onpointerup = $('hold').onpointercancel = () => stille(0);
$('hold').oncontextmenu = hendelse => hendelse.preventDefault();
$('slutt').onclick = () => gjor('lop.avslutt');
$('igjen').onclick = () => { lop = null; meg = null; vis('for'); };
setInterval(() => { if (lop && !lop.tilstand.slutt) $('tid').textContent = klokke(Date.now() - lop.tilstand.start); }, 250);
setInterval(spor, 3000);
document.addEventListener('visibilitychange', spor);
navigator.serviceWorker?.register('/bro/prove/sw.js', { scope: '/vis?prove' }).catch(() => {});

eksempel = (await (await fetch('/bro/bro.json')).json()).kall.find(kall => kall.hva === 'lop.start').send.data;
const { kan } = await be('app.hei');
document.documentElement.dataset.klar = Object.keys(kan).length;
if ((await be('lop.klar')).posisjon === 'ja') await lov();
const sist = await be('lop.tilstand');
if (sist?.side?.prove) { ta(sist); await spor(); }
