// Prøver sporet, veien tilbake og sperrene i source/ uten Garmins program.
// node --test garmin/prov/fotspor.test.mjs
import test from 'node:test'; import assert from 'node:assert/strict'; import fs from 'node:fs'; import { fileURLToPath } from 'node:url'; import { last } from './monkeyc.mjs'; import { taaler } from './grense.mjs';
const sti = f => fileURLToPath(new URL(f, import.meta.url)), REGLER = JSON.parse(fs.readFileSync(sti('../../felles/fasit/regler.json'), 'utf8')), M = last(['Postlop.mc', 'Pakke.mc', 'Fotspor.mc', 'Utsnitt.mc', 'Tider.mc'].map(f => sti(`../source/${f}`))), T = M.tall;
const LOYPE = { rekke: 1, p: [[0, 0, 0, 0], [1, 31, 3000, 0], [1, 32, 3000, 3000], [1, 33, 6000, 3000], [2, 0, 6000, 6000]] }; // desimeter
const pakke = (mer = {}, loype = LOYPE) => M.inn({ v: 1, id: 'prove', u: 1, navn: 'Prøve', rekke: loype.rekke, g: [-300000000, 450000000, 5000, 788, 0, 0.01, 0, 5000, 0, -1111, 0, 0.002], p: loype.p, r: REGLER, ...mer });
/** GPS-en bommer litt, og feilen drar seg sakte, som på ordentlig. */
function gps(frø, m) { let s = frø; const R = () => { s = Math.imul(s ^ s >>> 15, 2246822519) + 0x6D2B79F5 | 0; return ((s ^ s >>> 14) >>> 0) / 2 ** 32; }, N = () => Math.sqrt(-2 * Math.log(1 - R())) * Math.cos(2 * Math.PI * R()); let ex = 0, ey = 0; return (x, y) => { ex = ex * .95 + N() * m * .22; ey = ey * .95 + N() * m * .22; return [x + ex, y + ey]; }; }
/** Et sted hvert sekund langs hjørnene, i fart meter i sekundet. */
function gaa(punkter, fart = 2) { const ut = []; for (let i = 1; i < punkter.length; i++) { const [a, b] = [punkter[i - 1], punkter[i]], d = Math.hypot(b[0] - a[0], b[1] - a[1]); for (let m = 0; m < d; m += fart) ut.push([a[0] + (b[0] - a[0]) * m / d, a[1] + (b[1] - a[1]) * m / d]); } return [...ut, punkter.at(-1)]; }
/** En løper med klokke: gå(vei) går, og husker det klokka svarer. */
function løper({ frø = 7, feil = 4, loype = LOYPE } = {}) {
  const S = M.ny('Fotspor', M.ny('Pakke', pakke({}, loype))), bom = gps(frø, feil); let sek = 0, mest = 0; const f = v => M.F(v), hent = n => M.hent(S, n), igjen = () => M.kall(S, 'igjen');
  const ta = (hva, [x, y], ...v) => { M.steg(); const svar = M.kall(S, hva, f(x), f(y), ...v, ++sek * 1000); mest = Math.max(mest, M.steg()); return svar; };
  return { S, hent, igjen, mest: () => mest, vent: s => { sek += s; }, løp: vei => { for (const p of vei) ta('gaatt', bom(...p)); }, følg: vei => vei.map(p => ({ p, sek: sek + 1, svar: ta('folg', bom(...p), f(feil > 6 ? 18 : 8)), igjen: hent('maal') < 0 ? 0 : igjen() })), steder: () => M.kall(S, 'steder'), vis: s => M.kall(S, 'vis', M.liste('Number', s)), tatt: i => M.kall(S, 'tatt', i), sikte: m => M.kall(S, 'sikte', f(m)), rad: () => Array.from({ length: hent('antall') }, (_, k) => [M.kall(S, 'px', k), M.kall(S, 'py', k)]) };
}
const hvaSkjedde = r => r.map(q => q.svar).filter(v => v !== T.VEI_OK), avstand = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);
const BORT = [[0, 0], [300, 0], [300, 60], [220, 160], [180, 300], [60, 380], [-40, 300]]; // tar post 1, og går seg så bort

test('løperen finner tilbake den samme veien, uten falske varsler', () => {
  for (let frø = 1; frø <= 15; frø++) for (const feil of [2, 5, 8]) {
    const L = løper({ frø, feil }); L.løp(gaa(BORT.slice(0, 2), 3)); L.tatt(1); L.løp(gaa(BORT.slice(1), 3));
    const post = L.steder().find(q => q[0] === 1); L.vis(post); const start = L.igjen(); assert.ok(start > 440 && start < 700, `${start} meter`);
    const r = L.følg([...gaa(BORT.slice(1).reverse(), 1.5), ...Array(20).fill([300, 0])]), skjedd = hvaSkjedde(r); assert.deepEqual(skjedd, [T.VEI_FRAMME], `frø ${frø}, feil ${feil}: ${skjedd}`); assert.ok(avstand(r.find(q => q.svar === T.VEI_FRAMME).p, [300, 0]) < 32); assert.equal(L.hent('maal'), -1);
  }
});
test('går løperen feil vei, sier klokka fra innen 70 meter, og en gang til når hun har snudd', () => {
  for (let frø = 1; frø <= 15; frø++) for (const feil of [2, 5, 8]) {
    const L = løper({ frø, feil }); L.løp(gaa(BORT, 3)); L.vis([T.MOT_START, 0, 0]);
    const fram = L.følg(gaa([[-40, 300], [-90, 220], [-140, 200]], 1.5)), i = fram.findIndex(q => q.svar === T.VEI_FEIL); assert.ok(i >= 0, `frø ${frø}, feil ${feil}`); const gått = i * 1.5; assert.ok(gått >= 9 && gått < 70, `${gått} meter`);
    const tilbake = L.følg(gaa([[-140, 200], [-90, 220], [-40, 300], [60, 380], [180, 300]], 1.5)); assert.equal(hvaSkjedde(tilbake)[0], T.VEI_SNUDD); assert.equal(hvaSkjedde(tilbake).length, 1, `${hvaSkjedde(tilbake)}`); assert.equal(L.hent('feilVei'), false);
  }
});
test('klokka tar aldri en snarvei mellom to deler av sporet som ligger tett, for der kan det være et stup', () => {
  const HÅRNÅL = [[0, 0], [200, 0], [260, 60], [260, 74], [200, 14], [0, 14]], L = løper({ feil: 1 }); L.løp(gaa(HÅRNÅL, 3)); L.vis([T.MOT_START, 0, 0]); // øverst på stupet, rundt enden, og tilbake rett under: 14 meter fra der hun gikk
  assert.ok(L.hent('maal') === 0); const m = L.igjen(); assert.ok(m > 500, `${m} meter, og ikke 14`);
  for (const q of L.følg(gaa([...HÅRNÅL].reverse(), 1.5).slice(0, 60))) assert.equal(q.svar, T.VEI_OK); const mer = L.igjen(); assert.ok(mer < m - 70 && mer > m - 110, `${mer}`);
});
test('en blindvei kan løperen velge å hoppe over, men klokka gjør det aldri selv', () => {
  const L = løper({ feil: 2 }), vei = gaa([[0, 0], [200, 0], [200, 200], [200, 0], [320, -60]], 3); L.løp(vei); L.vis([T.MOT_START, 0, 0]); const m = L.igjen(); assert.ok(m > 680, `${m}`); assert.equal(L.hent('runde'), 0);
  L.følg(gaa([[320, -60], [204, -2]], 1.5)); const r = L.hent('runde'); assert.ok(r > 330 && r < 430, `${r}`); const før = L.igjen(); assert.ok(før > 540); // klokka viser fortsatt inn i blindveien
  M.kall(L.S, 'hopp'); assert.ok(Math.abs(før - L.igjen() - r) < 30); assert.equal(L.hent('runde'), 0); assert.ok(L.igjen() < 230); assert.deepEqual(hvaSkjedde(L.følg(gaa([[200, 0], [0, 0]], 1.5))), [T.VEI_FRAMME]);
  const N = løper({ feil: 2 }); N.løp(vei); N.vis([T.MOT_START, 0, 0]); N.følg(gaa([[320, -60], [200, 0], [200, 60]], 1.5)); assert.ok(N.hent('runde') > 200 && N.hent('runde') < 330); assert.equal(N.hent('feilVei'), false); // hun kan også snu lenger inne
  const H = løper({ feil: 1 }); H.løp(gaa([[0, 0], [200, 0], [260, 60], [260, 74], [200, 14], [0, 14]], 3)); H.vis([T.MOT_START, 0, 0]); for (const q of gaa([[0, 14], [150, 14]], 1.5)) { H.følg([q]); assert.equal(H.hent('runde'), 0); } // 14 meter fra hverandre er ikke det samme stedet
});
test('løperen kan selv gå inn på sporet lenger framme, og veien går videre derfra', () => {
  const L = løper({ feil: 2 }); L.løp(gaa([[0, 0], [300, 0], [300, 200], [0, 200]], 3)); L.vis([T.MOT_START, 0, 0]); assert.ok(L.igjen() > 780); L.følg(gaa([[0, 200], [100, 100], [150, 3]], 1.5)); L.følg(gaa([[150, 3], [130, 0]], 1.5)); const m = L.igjen(); assert.ok(m < 170, `${m} meter`); assert.equal(L.hent('feilVei'), false);
});
test('resten av veien er alltid steder løperen har vært', () => {
  const L = løper({ feil: 3 }), vei = gaa(BORT, 3); L.løp(vei); L.vis([T.MOT_START, 0, 0]); const alt = [...vei, ...gaa([[-40, 300], [-100, 300], [-100, 200]], 1.5), ...gaa([[-100, 200], [-100, 300], [-40, 300], [60, 380]], 1.5)]; L.følg(alt.slice(vei.length));
  for (const p of L.rad()) assert.ok(alt.some(q => avstand(p, q) < 14), `${p}`); for (const m of [10, 25, 80]) assert.ok(alt.some(q => avstand(L.sikte(m), q) < 14));
});
test('har GPS-en vært borte, sier klokka at den ikke vet veien der', () => {
  const L = løper({ feil: 2 }); L.løp(gaa([[0, 0], [200, 0]], 3)); L.vent(120); L.løp(gaa([[350, 100], [450, 100]], 3)); L.vis([T.MOT_START, 0, 0]); assert.equal(L.hent('gjetter'), false);
  L.følg(gaa([[450, 100], [352, 100]], 1.5)); assert.equal(L.hent('gjetter'), false); L.følg(gaa([[352, 100], [310, 72]], 1.5)); assert.equal(L.hent('gjetter'), true); const [x, y] = L.sikte(25); assert.ok(avstand([x, y], [200, 0]) < 15); // hun må selv finne en trygg vei over
  const rundt = L.følg(gaa([[310, 72], [310, 30], [200, 30], [195, 0]], 1.5)); assert.deepEqual(hvaSkjedde(rundt), []); assert.equal(L.hent('gjetter'), false); assert.deepEqual(hvaSkjedde(L.følg(gaa([[195, 0], [0, 0]], 1.5))), [T.VEI_FRAMME]);
});
test('er løperen et annet sted når GPS-en kommer igjen, begynner veien der sporet er nærmest', () => {
  const L = løper({ feil: 1 }); L.løp(gaa([[0, 0], [300, 0], [300, 300]], 3)); L.vis([T.MOT_START, 0, 0]); L.vent(600); L.følg([[150, 60], [150, 60]]); assert.equal(L.hent('gjetter'), true); assert.ok(L.igjen() < 220 && L.igjen() > 190, `${L.igjen()}`); assert.ok(avstand(L.sikte(25), [150, 0]) < 12);
});
test('steder å gå tilbake til: siste post, løypa og starten, med det nærmeste først', () => {
  const L = løper({ feil: 0 }); assert.deepEqual(L.steder(), []); L.løp([[0, 0]]); assert.deepEqual(L.steder().map(q => q[0]), [T.MOT_START]); L.løp(gaa([[0, 0], [300, 0]], 3)); L.tatt(1); assert.deepEqual(L.steder().map(q => q[0]), [T.MOT_START]); // hun er ved posten
  L.løp(gaa([[300, 0], [300, 100]], 3)); assert.deepEqual(L.steder().map(q => q[0]), [1, T.MOT_START]); // og her er hun på streken til post 2
  L.løp(gaa([[300, 100], [200, 180]], 3)); const s = L.steder(); assert.deepEqual(s.map(q => q[0]), [T.MOT_LOYPA, 1, T.MOT_START]); assert.equal(L.hent('loypa')[0], 2); assert.ok(L.hent('lengde') - s[0][2] < 125);
  L.vis(s[0]); assert.deepEqual(hvaSkjedde(L.følg(gaa([[200, 180], [300, 100]], 1.5))), [T.VEI_FRAMME]);
  L.vis([T.MOT_START, 0, 0]); L.følg(gaa([[300, 100], [300, 0], [200, 0]], 1.5)); L.S && M.kall(L.S, 'slutt'); assert.deepEqual(L.steder().map(q => q[0]), [T.MOT_START]); // hun har gått forbi post 1 på veien tilbake
  const P = løper({ feil: 0, loype: { ...LOYPE, rekke: 0 } }); P.løp(gaa([[0, 0], [150, 0]], 3)); assert.equal(P.hent('loypa')[0], 0); P.løp(gaa([[150, 0], [300, 0], [300, 60]], 3)); assert.equal(P.hent('loypa')[0], 1); // postplukk har ingen strek, bare poster
});
test('ett vilt punkt og en løper som står stille, gjør ingen skade', () => {
  const L = løper({ feil: 1 }); L.løp(gaa([[0, 0], [100, 0]], 3)); const n = L.hent('antall'); L.løp([[100, 400], [100, 0], [100, 0]]); assert.equal(L.hent('antall'), n); for (let frø = 1; frø < 20; frø++) { const S = løper({ frø, feil: 6 }); S.løp(gaa(BORT, 3)); S.vis([T.MOT_START, 0, 0]); assert.deepEqual(hvaSkjedde(S.følg(Array(300).fill([-40, 300]))), [], `frø ${frø}`); }
});
test('sporet får plass i mange timer, og klokka rekker alle utregningene', () => {
  const L = løper({ feil: 3 }), sving = n => Array.from({ length: n }, (_, i) => [i % 2 ? 260 : 0, i * 3]); L.løp(gaa(sving(170), 3.4)); const n = L.hent('antall'), før = L.hent('lengde'); assert.ok(n > 3000 && n < 4096, `${n}`); assert.ok(før > 42_000, `${før}`); // over fire mil, og tre og en halv time
  L.løp(gaa([[260, 507], ...sving(230).slice(170)], 3.4)); const m = L.hent('antall'), alt = L.hent('lengde'); assert.ok(m > 2000 && m < 3500, `${m}`); assert.ok(L.hent('deler').length <= 16); assert.ok(alt > 57_000 && alt < 62_000, `${alt}`); // seks mil: annethvert sted er tatt bort
  L.vis([T.MOT_START, 0, 0]); L.vent(400); L.følg([[130, 250]]); assert.ok(M.kall(L.S, 'leter'), 'klokka regner'); const mot = M.kall(L.S, 'sikte', M.F(25)); assert.ok(L.rad().some(q => avstand(q, mot) < .1), 'pila peker mot et sted i sporet'); L.følg(Array(80).fill([131, 250])); assert.ok(!M.kall(L.S, 'leter')); assert.ok(avstand(L.rad().at(-1), [130, 250]) < 30); const igjen = L.igjen(); assert.ok(igjen > alt * .33 && igjen < alt * .4, `${igjen} av ${alt}`); console.log(`  én måling tar høyst ${L.mest()} steg`); taaler(L.mest(), 'en måling med langt spor');
});
const slange = n => Array.from({ length: n }, (_, i) => { const rad = Math.floor(i / 60), k = i % 60; return [(rad % 2 ? 59 - k : k) * 11, rad * 14]; }); // fram og tilbake i et felt, ett sted for hvert steg
test('etter et langt løp regner klokka litt om gangen, og finner det nærmeste stedet i sporet', () => {
  for (const n of [450, 900, 1800, 3500]) { const L = løper({ feil: 0 }), vei = slange(n); for (const p of vei) { L.vent(5); L.løp([p]); } L.vis([T.MOT_START, 0, 0]); L.vent(400); const her = [303, 201], alle = L.rad(); let mens = 0;
    for (let i = 0; i < 90 && (!i || M.kall(L.S, 'leter')); i++) { const [q] = L.følg([her]); assert.equal(q.svar, T.VEI_OK); if (!M.kall(L.S, 'leter')) break; mens++; const mot = M.kall(L.S, 'sikte', M.F(25)); assert.ok(alle.some(a => avstand(a, mot) < .1)); assert.ok(Math.abs(M.kall(L.S, 'tilSporet') - avstand(mot, her)) < .1); }
    assert.ok(!M.kall(L.S, 'leter')); assert.ok(mens >= (n - 60) / 60 - 1, `${mens} målinger`); const best = Math.min(...alle.map(a => avstand(a, her))); assert.ok(Math.abs(avstand(L.rad().at(-1), her) - best) < .1); taaler(L.mest(), `${n} steder, og GPS-en var borte`); }
});
test('etter et langt løp kan løperen gå sin egen vei, og klokka finner sporet igjen', () => {
  for (const n of [450, 900, 1800, 3500]) { const L = løper({ feil: 0 }), vei = slange(n); for (const p of vei) { L.vent(5); L.løp([p]); } L.vis([T.MOT_START, 0, 0]); const y = vei.at(-1)[1]; let k = 0; for (; k < 700 && L.hent('maal') >= 0; k++) { L.vent(3); L.følg([[330 + k * 7 % 40 - 20, Math.max(2, y - 30 - k * 3)]]); } assert.ok(L.hent('antall') < 80, `${L.hent('antall')} steder igjen av ${n}`); taaler(L.mest(), `${n} steder, og egen vei`); }
});
test('veien går videre når appen har stoppet', () => {
  const L = løper({ feil: 2 }); L.løp(gaa(BORT, 3)); L.vis([T.MOT_START, 0, 0]); L.følg(gaa([[-40, 300], [60, 380]], 1.5)); const N = M.ny('Fotspor', M.ny('Pakke', pakke())), kopi = q => M.inn(JSON.parse(JSON.stringify(q)));
  const t = kopi(M.kall(L.S, 'tilstand')); for (const i of [1, 7, 9, 10]) t.a[i] = M.F(M.kall(L.S, 'tilstand')[i]); t.a[8] = M.liste('Float', M.kall(L.S, 'tilstand')[8].map(v => M.F(v))); t.a[2] = M.liste('Number', []); t.a[3] = M.liste('Number', M.kall(L.S, 'tilstand')[3]); const d = M.liste('Array', L.hent('deler').map(q => M.liste('Number', q))); M.kall(N, 'fortsett', t, d); assert.ok(Math.abs(M.kall(N, 'igjen') - L.igjen()) < 1); assert.equal(M.hent(N, 'maal'), 0);
  let sist = 0; for (const [x, y] of gaa([[60, 380], [180, 300], [220, 160], [300, 60], [300, 0], [0, 0]], 1.5)) sist = Math.max(sist, M.kall(N, 'folg', M.F(x), M.F(y), M.F(8), 1000 * (1 + (N.n = (N.n || 0) + 1)))); assert.equal(sist, T.VEI_FRAMME);
});

// ---------- «Se på kartet» og sperrene ----------
test('løypeleggeren kan slå av hjelp, og eldre pakker uten feltene er som før', () => {
  const lov = mer => { const p = M.ny('Pakke', pakke(mer)); return [M.hent(p, 'seKart'), M.hent(p, 'seMeg')]; };
  assert.deepEqual(lov({}), [true, true]); assert.deepEqual(lov({ se: 0 }), [false, true]); assert.deepEqual(lov({ her: 0 }), [true, false]); assert.deepEqual(lov({ se: 0, her: 0 }), [false, false]); assert.deepEqual(lov({ se: 1, her: 1 }), [true, true]);
  for (const rart of [null, '0', false, 'nei', [0]]) assert.deepEqual(lov({ se: rart, her: rart }), [true, true]); // bare tallet 0 slår av
  for (const mer of [{ se: 0 }, { her: 0 }, { se: 0, her: 0 }, { se: 'x' }]) assert.equal(M.kall('Pakke', 'sjekk', pakke(mer)), T.PAKKE_OK);
});
test('zoom og flytting går opp og ned igjen, og kartet kommer aldri langt utenfor løypa', () => {
  const d = pakke({ rute: 160, b: [{ p: 20, kol: 1, rad: 1, l: [1] }, { p: 75, kol: 3, rad: 3, l: Array(9).fill(1) }] }), h = (v, n) => M.hent(v, n), hele = V(M.kall('Visning', 'hele', d, 454));
  for (const vis of ['strekk', 'posten']) { let v = M.kall('Visning', vis, d, 2, 454); const start = h(v, 'skala'); v = M.kall('Visning', 'zoom', d, v, true); assert.ok(Math.abs(h(v, 'skala') / start - 1.5) < .001); for (let i = 0; i < 9; i++) v = M.kall('Visning', 'zoom', d, v, true); assert.equal(h(v, 'skala'), 3); assert.equal(h(v, 'bilde'), 1); for (let i = 0; i < 12; i++) v = M.kall('Visning', 'zoom', d, v, false); assert.ok(Math.abs(h(v, 'skala') - hele.skala) < .001); }
  let v = M.kall('Visning', 'strekk', d, 2, 454); const [x, y, w] = ['x', 'y', 'vinkel'].map(n => h(v, n)); const opp = M.kall('Visning', 'flytt', d, v, 0, -100), p = M.kall(opp, 'punkt', M.F(x), M.F(y)); assert.ok(Math.abs(p[0] - 227) < .01 && Math.abs(p[1] - 327) < .01); assert.equal(h(opp, 'vinkel'), w); // det som var midt på, er 100 punkter lenger ned
  v = opp; for (let i = 0; i < 60; i++) v = M.kall('Visning', 'flytt', d, v, 159, 159); const sist = M.kall('Visning', 'flytt', d, v, 159, 159); assert.equal(M.kall(sist, 'likt', v), true); assert.ok(h(v, 'x') >= -1000 && h(v, 'x') <= 7000 && h(v, 'y') >= -1000 && h(v, 'y') <= 7000);
  for (const [sx, sy] of [[0, 0], [50, -80], [-200, 13]]) { const s = M.kall(opp, 'sted', sx, sy), q = M.kall(opp, 'punkt', M.F(s[0]), M.F(s[1])); assert.ok(Math.hypot(q[0] - 227 - sx, q[1] - 227 - sy) < .02); }
});
test('på veien tilbake står løperen litt under midten, med veien videre rett opp', () => {
  const d = pakke({ rute: 160, b: [] }); for (const a of [0, 1, 2.5, -2]) { const v = M.kall('Visning', 'veien', d, M.F(3000), M.F(2000), M.F(a), 454), p = M.kall(v, 'punkt', M.F(3000), M.F(2000)), f = M.kall(v, 'punkt', M.F(3000 + 500 * Math.sin(a)), M.F(2000 - 500 * Math.cos(a))); assert.ok(Math.abs(p[0] - 227) < .1 && Math.abs(p[1] - 454 * .62) < .1, `${p}`); assert.ok(Math.abs(f[0] - 227) < .1 && f[1] < p[1] - 60); }
});
function V(v) { return { skala: M.hent(v, 'skala') }; }

// ---------- tidene under løpet ----------
const TIDER = ['tider', 'tider-knekk'].flatMap(f => JSON.parse(fs.readFileSync(sti(`../../felles/tider/${f}.json`), 'utf8')));
for (const e of TIDER) test(`tidene: ${e.navn}`, () => {
  const p = M.ny('Pakke', pakke({ ...(e.k && { k: e.k }), ...(e.kl && { kl: e.kl }) }, e)), L = M.ny('Postlop', p), t = (n, ...v) => M.kall('Tider', n, ...v), { svar } = e; M.kall(L, 'begynn', 0);
  for (const [i, ms, hopp] of [...e.tatt, ...(e.hoppet || []).map(q => [...q, true])].sort((a, b) => a[1] - b[1])) if (hopp) M.kall(L, 'hoppOver', i, ms); else M.kall(L, 'knapp', i, ms, null);
  assert.equal(t('strekktid', L, e.naa), svar.strekktid); assert.equal(t('perPost', p, L), svar.perPost); assert.equal(t('igjen', p, L), svar.igjen); const omtrent = (a, b, m) => assert.ok(Math.abs(a - b) <= m, `${a} skulle vært ${b}`);
  omtrent(t('luftIgjen', p, L), svar.luftIgjen, .1); omtrent(t('antatt', p, L, e.naa), svar.antatt, 200); const s = M.kall('Tider', 'strekk', p, L); M.steg(); omtrent(t('forsinket', M.liste('Array', s.map(q => M.liste('Numeric', [q[0], q[1], M.F(q[2])])))), svar.forsinket, 200);
});
test('60 poster tar ikke for lang tid å regne på', () => { const p = M.ny('Pakke', pakke({}, { rekke: 1, p: [[0, 0, 0, 0], ...Array.from({ length: 60 }, (_, i) => [1, 31 + i, (i % 10) * 900, 500 + i * 300]), [2, 0, 0, 0]] })), L = M.ny('Postlop', p); M.kall(L, 'begynn', 0); for (let i = 1; i < 60; i++) M.kall(L, 'knapp', i, i * 61_000, null); M.steg(); M.kall('Tider', 'antatt', p, L, 60 * 61_000); const a = M.steg(); assert.ok(a < 15_000, `${a}`); const s = M.kall('Tider', 'strekk', p, L); assert.equal(s.length, 59); taaler(M.steg(), 'tid for hvert strekk'); });
test('rundløype som ender nær start: klokka viser både sporet hele veien rundt og luftlinja', () => {
  const RUNDT = [[0, 0], [200, 0], [200, 160], [40, 160], [0, 50]], L = løper({ feil: 2 }); L.løp(gaa(RUNDT, 3)); L.vis([T.MOT_START, 0, 0]);
  const igjen = L.igjen(), luft = M.kall(L.S, 'luftlinje'); assert.ok(igjen > 580 && igjen < 700, `${igjen} m i sporet`); assert.ok(luft > 40 && luft < 60, `${luft} m luftlinje`);
  const r = L.følg(gaa([[0, 50], [0, 0]], 1.5)); assert.ok(hvaSkjedde(r).at(-1) === T.VEI_FRAMME || M.kall(L.S, 'luftlinje') < 15); // går hun den korte stien selv, er hun framme når hun er der
});
test('finn start eller mål: bare luftlinje, og sporet går videre som før', () => {
  const L = løper({ feil: 2 }); L.løp(gaa(BORT, 3)); const før = L.hent('antall'); M.kall(L.S, 'finn', T.MOT_START); assert.equal(M.kall(L.S, 'viser'), true); assert.equal(L.hent('maal'), -1); assert.deepEqual(L.sikte(25), [0, 0]); const [x0, y0, x1, y1] = M.kall(L.S, 'boks'); assert.ok(x0 < -350 && x1 === 0 && y0 === 0 && y1 > 2900);
  assert.equal(M.kall(L.S, 'tilstand').at(-1), 1); const r = L.følg(gaa([[-40, 300], [0, 0]], 2)); assert.deepEqual(hvaSkjedde(r), [T.VEI_FRAMME]); assert.ok(avstand(r.find(q => q.svar === T.VEI_FRAMME).p, [0, 0]) < 22); assert.ok(L.hent('antall') > før); assert.equal(M.kall(L.S, 'viser'), false);
  M.kall(L.S, 'finn', 4); assert.deepEqual(M.kall(L.S, 'dit'), [600, 600]); L.vis([T.MOT_START, 0, 0]); assert.equal(L.hent('rett'), false);
});
test('pulssonen: nummeret og hvor langt inne i den, og ingenting når klokka ikke har soner', () => {
  const S = M.liste('Number', [106, 127, 148, 169, 190, 211]), sone = v => M.kall('Tider', 'sone', v, S); assert.equal(M.kall('Tider', 'sone', 150, null), null);
  for (const [slag, nr, del] of [[60, 0, 0], [106, 0, 0], [127, 0, 1], [128, 1, .05], [162, 2, .67], [175, 3, .29], [211, 4, 1], [230, 4, 1]]) { const [n, d] = sone(slag); assert.equal(n, nr, `${slag}`); assert.ok(Math.abs(d - del) < .02, `${slag}: ${d}`); }
});
