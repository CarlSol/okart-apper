// Spiller av prøveløypa, slik /ruter på nettsiden spiller av et ekte løp: med en gang, og uten nett. Løpet og sporet hentes fra appen.
//   /ruter?prove=1#lop=<id>   løpet som nettopp er over. Uten id: det siste
//   /ruter?k=12&l=3#lop=<id>  det samme for en innlogget løper. Bare når prøvene i emulator ber om det
import { be, lagre } from '/bro/prove/kall.js';
const $ = id => document.getElementById(id);
const KART = new URLSearchParams(location.search).get('k');
const FART = 10; // ganger så fort som løpet
let punkter = [], lengde = 0, naa = 0, gaar = false, pakke = null, prikk = null, hale = null;

const klokke = ms => { const s = Math.floor(ms / 1000); return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`; };
function form(slag, felt, tekst) {
  const q = document.createElementNS('http://www.w3.org/2000/svg', slag);
  for (const [navn, verdi] of Object.entries(felt)) q.setAttribute(navn, verdi);
  if (tekst) q.textContent = tekst;
  return q;
}

// ---------- mellom kartet og jorda ----------
// Meter på arket for et sted på jorda. Formelen står i ../../plass/les-meg.md
const ark = ([, , a, b, c, d, e, f, g, h, i, j], o, n) => [(a + b * o + c * n + d * o * n + e * o * o) / 10, (f + g * o + h * n + i * o * n + j * o * o) / 10];
const fraGrader = (lon, lat) => ark(pakke.g, (lon * 1e7 - pakke.g[0]) / 1e4, (lat * 1e7 - pakke.g[1]) / 1e4);
/** Den andre veien: gjett, se hvor mye det bommer, og rett. */
function tilGrader(x, y) {
  const { g } = pakke, nevner = (g[3] * g[9] - g[4] * g[8]) / 10;
  let o = 0, n = 0;
  for (let runde = 0; runde < 4; runde++) {
    const [u, v] = ark(g, o, n);
    o += ((x - u) * g[9] - (y - v) * g[4]) / nevner;
    n += ((y - v) * g[3] - (x - u) * g[8]) / nevner;
  }
  return [(g[0] + o * 1e4) / 1e7, (g[1] + n * 1e4) / 1e7];
}

// ---------- avspillingen ----------
function tegn() {
  const post = pakke.p.map(([slag, , x, y]) => [slag, x / 10, y / 10]), X = [...post.map(q => q[1]), ...punkter.map(q => q[1])], Y = [...post.map(q => q[2]), ...punkter.map(q => q[2])];
  const x0 = Math.min(...X), y0 = Math.min(...Y), bredde = Math.max(...X) - x0, hoyde = Math.max(...Y) - y0, enhet = Math.max(bredde, hoyde) / 200, kant = 18 * enhet;
  $('rute').setAttribute('viewBox', `${x0 - kant} ${y0 - kant} ${bredde + 2 * kant} ${hoyde + 2 * kant}`);
  const strek = { 'stroke-width': 1.5 * enhet }, deler = [form('polyline', { points: post.map(q => q.slice(1).join()).join(' '), ...strek })];
  post.forEach(([slag, x, y], nr) => {
    if (slag === 0) deler.push(form('path', { d: `M${x - 7 * enhet},${y + 5 * enhet}h${14 * enhet}l${-7 * enhet},${-13 * enhet}Z`, ...strek }));
    else deler.push(form('circle', { cx: x, cy: y, r: (slag === 2 ? 6 : 9) * enhet, ...strek }), ...(slag === 1 ? [form('text', { x: x + 11 * enhet, y: y - 6 * enhet, 'font-size': 12 * enhet }, `${nr}`)] : []));
  });
  hale = form('polyline', { class: 'spor', 'stroke-width': 3 * enhet });
  prikk = form('circle', { r: 5 * enhet, class: 'meg', 'stroke-width': enhet });
  $('rute').replaceChildren(...deler, hale, prikk);
}
function vis() {
  let nr = punkter.findIndex(q => q[0] - punkter[0][0] > naa);
  if (nr < 0) nr = punkter.length;
  const [tid, x, y] = punkter[Math.max(0, nr - 1)], til = punkter[nr], del = til ? (naa + punkter[0][0] - tid) / (til[0] - tid) : 0, her = til ? [x + (til[1] - x) * del, y + (til[2] - y) * del] : [x, y];
  hale.setAttribute('points', [...punkter.slice(0, Math.max(1, nr)).map(q => [q[1], q[2]]), her].map(q => q.join()).join(' '));
  prikk.setAttribute('cx', her[0]);
  prikk.setAttribute('cy', her[1]);
  $('tid').textContent = `${klokke(naa)} av ${klokke(lengde)}`;
  $('dra').value = Math.round(naa / 1000);
}
function spill(paa) {
  if (paa && naa >= lengde) naa = 0;
  gaar = paa;
  $('spill').textContent = paa ? 'Stopp' : 'Spill av';
  document.title = paa ? 'spiller' : naa >= lengde ? 'ferdig' : 'stoppet';
  let sist = performance.now();
  const steg = tid => {
    if (!gaar) return;
    naa = Math.min(lengde, naa + Math.min(250, Math.max(0, tid - sist)) * FART);
    sist = tid;
    vis();
    if (naa >= lengde) spill(false); else requestAnimationFrame(steg);
  };
  if (paa) requestAnimationFrame(steg);
}
/** Viser et nytt spor, og spiller det av med en gang. */
function ta(nye, om) {
  gaar = false;
  if (nye.length < 2) { $('om').textContent = 'Løpet har ikke noe spor å spille av.'; document.title = 'tomt'; return; }
  punkter = nye;
  lengde = punkter.at(-1)[0] - punkter[0][0];
  naa = 0;
  $('om').textContent = om;
  $('dra').max = Math.round(lengde / 1000);
  $('spill').disabled = $('lagre').disabled = false;
  document.documentElement.dataset.punkter = punkter.length;
  tegn();
  setTimeout(() => spill(true));
}

// ---------- filene ----------
const gpx = () => `<?xml version="1.0" encoding="UTF-8"?>\n<gpx version="1.1" creator="O-map maker" xmlns="http://www.topografix.com/GPX/1/1"><trk><name>Prøveløype</name><trkseg>${punkter.map(([tid, x, y]) => { const [lon, lat] = tilGrader(x, y); return `<trkpt lat="${lat.toFixed(7)}" lon="${lon.toFixed(7)}"><time>${new Date(tid).toISOString()}</time></trkpt>`; }).join('')}</trkseg></trk></gpx>\n`;
async function aapne(filer) {
  for (const fil of filer) {
    const tekst = await fil.text(), nye = [...tekst.matchAll(/<trkpt lat="([^"]+)" lon="([^"]+)"><time>([^<]+)</g)].map(([, lat, lon, tid]) => [Date.parse(tid), ...fraGrader(+lon, +lat)]);
    if (nye.length > 1) ta(nye, `Fra filen ${fil.name}`);
    else $('om').textContent = `Fikk filen ${fil.name}, ${fil.size} byte. Prøvesiden kan bare spille av GPX.`; // nettsiden leser de andre
  }
  $('velger').value = '';
}

$('spill').onclick = () => spill(!gaar);
$('dra').oninput = () => { spill(false); naa = Math.min(lengde, $('dra').value * 1000); vis(); };
$('fil').onclick = () => $('velger').click();
$('velger').onchange = hendelse => aapne([...hendelse.target.files]);
$('lagre').onclick = () => be('fil.lagre', { navn: `Prøveløype ${new Date(punkter[0][0]).toISOString().slice(0, 10)}.gpx`, type: 'application/gpx+xml', data: gpx() }).catch(feil => { $('om').textContent = `Appen sa «${feil.message}».`; });
lagre();

await be('app.hei');
const alle = (await be('lop.alle', { hvem: KART ? '1-7' : 'prove' })).filter(l => l.side?.g && (!KART || l.side.kart === +KART)), id = /^#lop=(.+)$/.exec(location.hash)?.[1], lop = id ? alle.find(l => l.id === id) : alle.sort((a, b) => b.tilstand.start - a.tilstand.start)[0];
if (!lop) { $('om').textContent = 'Fant ikke løpet.'; document.title = 'tomt'; } else {
  pakke = lop.side;
  const hele = [];
  for (let del; (del = await be('lop.spor', { id: lop.id, fra: hele.length })).length;) hele.push(...del);
  ta(hele, new Date(lop.tilstand.start).toLocaleString('nb-NO', { day: 'numeric', month: 'long', hour: '2-digit', minute: '2-digit' }));
}
