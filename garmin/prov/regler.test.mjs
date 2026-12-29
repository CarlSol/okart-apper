// Prøver reglene i source/ mot fasiten som alle appene deler, både med tallene klokka har (Float på 32 biter) og med de nettsiden har (64 biter).
// node --test garmin/prov/regler.test.mjs
import test from 'node:test'; import assert from 'node:assert/strict'; import fs from 'node:fs'; import { fileURLToPath } from 'node:url'; import { last } from './monkeyc.mjs'; import { PER_STEG_REGLER, taaler } from './grense.mjs';
const sti = f => fileURLToPath(new URL(f, import.meta.url)), FILER = ['Postlop.mc', 'Pakke.mc', 'Plass.mc'].map(f => sti(`../source/${f}`)), FASIT = JSON.parse(fs.readFileSync(sti('../../felles/fasit/fasit.json'), 'utf8')), REGLER = JSON.parse(fs.readFileSync(sti('../../felles/fasit/regler.json'), 'utf8'));
const HVA = { 1: 'post', 2: 'mål', 3: 'annen', 4: 'hull' }, STEG = 15_000; // så mange små utregninger kan én måling i et vanlig løp høyst ta
const pakke = (loype, r = REGLER) => ({ v: 1, id: 'prove', u: 1, navn: 'Prøve', rekke: loype.rekke, g: [-300000000, 450000000, 5000, 788, 0, 0.01, 0, 5000, 0, -1111, 0, 0.002], p: loype.p, r });
/** Et løp som er i gang. */
function begynn(M, loype, r) { const d = M.inn(pakke(loype, r)); assert.equal(M.kall('Pakke', 'sjekk', d), M.tall.PAKKE_OK); const L = M.ny('Postlop', M.ny('Pakke', d)); M.kall(L, 'begynn', 0); return L; }
const punkt = (M, x, y, feil) => [M.F(x / 10), M.F(y / 10), M.F(feil)];
/** Spiller av et løp fra fasiten, og svarer slik den gjør. */
function spill(M, { loype, r, punkter, trykk = [] }) {
  const L = begynn(M, loype, r), svar = [], igjen = [...trykk]; let mest = 0;
  for (const [ms, x, y, feil] of punkter) {
    while (igjen.length && igjen[0][0] <= ms) { const [tid, hva, i] = igjen.shift(); if (hva === 'hopp') M.kall(L, 'hoppOver', i, tid); else { const [h, k] = M.kall(L, 'knapp', i, tid, M.liste('Float', punkt(M, x, y, feil))); svar.push([tid, HVA[h], k]); } }
    M.steg(); for (const [h, i] of M.kall(L, 'maaling', ...punkt(M, x, y, feil), ms)) svar.push([ms, HVA[h], i]); mest = Math.max(mest, M.steg());
  } return { L, svar, mest };
}

for (const float of [32, 64]) {
  const M = last(FILER, { float });
  test(`alle løpene i fasiten gir samme svar, Float på ${float} biter`, () => { assert.ok(FASIT.lop.length >= 40); for (const l of FASIT.lop) { const { svar, mest } = spill(M, l); assert.deepEqual(svar, l.svar, l.navn); assert.ok(mest < STEG, `${l.navn}: ${mest} steg`); } });
  test(`løpene med knappetrykk gir samme svar, Float på ${float} biter`, () => { assert.ok(FASIT.medtrykk.length >= 6); for (const l of FASIT.medtrykk) assert.deepEqual(spill(M, l).svar, l.svar, l.navn); });
}
const M = last(FILER), LOYPE = { rekke: 1, p: [[0, 0, 3000, 4000], [1, 31, 3800, 4000], [1, 32, 3800, 3380], [1, 33, 4420, 3380], [2, 0, 4420, 4000]] }, OK = FASIT.lop.find(l => l.svar.length === l.loype.p.length - 1 && l.svar.at(-1)[1] === 'mål');

test('resultatet har én rad per post, med tid på strekket og fra start', () => {
  const { L, svar } = spill(M, OK); let forrige = 0; assert.deepEqual(M.kall(L, 'resultat'), svar.map(([ms, , i]) => { const r = [i, ms - forrige, ms]; forrige = ms; return r; })); assert.equal(M.hent(L, 'slutt'), svar.at(-1)[0]); assert.ok(M.hent(L, 'avstand').slice(1).every(m => m >= 0 && m <= 25));
  const A = begynn(M, LOYPE); M.kall(A, 'knapp', 1, 60_000, null); M.kall(A, 'hoppOver', 2, 90_000); M.kall(A, 'knapp', 3, 200_000, null); M.kall(A, 'avslutt', 230_000); assert.deepEqual(M.kall(A, 'resultat'), [[1, 60_000, 60_000], [2, -1, -1], [3, 140_000, 200_000]]); assert.deepEqual(M.hent(A, 'avstand'), [-1, -1, -1, -1, -1]); // målet er ikke med når løperen aldri kom dit
  const B = begynn(M, { ...LOYPE, rekke: 0 }); for (const [i, ms] of [[3, 50_000], [1, 80_000]]) M.kall(B, 'knapp', i, ms, null); assert.equal(M.kall(B, 'neste'), -1); assert.deepEqual(M.kall(B, 'resultat'), [[3, 50_000, 50_000], [1, 30_000, 80_000], [2, -1, -1]]); // postplukk: slik de ble tatt
});
test('løpet fortsetter der det var når appen har stoppet', () => {
  const [, andre] = OK.svar, del = OK.punkter.findIndex(p => p[0] > andre[0] + 3000), { L } = spill(M, { ...OK, punkter: OK.punkter.slice(0, del) }), lagret = M.inn(JSON.parse(JSON.stringify(M.kall(L, 'tilstand')))), N = M.ny('Postlop', M.ny('Pakke', M.inn(pakke(OK.loype)))); M.kall(N, 'fortsett', lagret);
  const svar = OK.punkter.slice(del).flatMap(([ms, x, y, f]) => M.kall(N, 'maaling', ...punkt(M, x, y, f), ms).map(([h, i]) => [ms, HVA[h], i])); assert.deepEqual(svar, OK.svar.slice(2)); assert.equal(M.kall(N, 'resultat').length, OK.svar.length);
});
test('regler som fasiten ikke merker om blir borte', () => {
  const løp = (loype, punkter, trykk) => spill(M, { loype, punkter, trykk }).svar.map(q => [q[1], q[2]]), står = (fra, til, x, y, dt = 1) => { const ut = []; for (let s = fra; s <= til; s += dt) ut.push([s * 1000, x, y, 5]); return ut; }, P = (...p) => ({ rekke: 1, p: [[0, 0, 1000, 4000], ...p.map(([x, y], i) => [1, 31 + i, x, y])] });
  assert.deepEqual(løp(P([3800, 4000], [3920, 4000]), står(1, 12, 3710, 4000)), [['post', 1]]); // ringen er minst 10 m, selv om postene står 12 m fra hverandre
  assert.deepEqual(løp(P([3800, 4000], [3920, 4000]), står(1, 30, 3690, 4000)), []);
  const vill = står(4, 40, 3450, 4000, 4); vill[5][1] = 3800; assert.deepEqual(løp(P([3800, 4000]), vill), []); // én måling 35 m unna de andre avgjør ikke noe
  const tett = P([1500, 3000], [3800, 4000], [3920, 4000]); assert.deepEqual(løp(tett, [...står(1, 15, 3800, 4000), ...står(16, 60, 3920, 4000)], [[50_500, 'hopp', 1]]), [['annen', 2], ['annen', 3]]); // «Hopp over posten» gjør at appen kan si fra igjen
  const naer = () => M.ny('Naer', M.ny('Regler', M.inn(REGLER))), legg = (N, x, feil, s) => M.kall(N, 'legg', M.F(x), M.F(400), M.F(feil), s * 1000), T = M.tall, A = naer(); [5, 24, 5, 24, 24].forEach((f, i) => legg(A, 100, f, i)); assert.equal(M.kall(A, 'ring', M.F(1000)), 24.5); assert.equal(M.kall(A, 'ring', M.F(12)), 12); // den midterste feilen teller
  const B = naer(); for (let s = 0; s < 5; s++) legg(B, 100, 5, s); assert.deepEqual([[400, 10], [400, 26], [401, 27]].map(([x, s]) => legg(B, x, 5, s)), [T.MAALING_HOPP, T.MAALING_HOPP, T.MAALING_OK]); // et nytt sted trenger tre målinger, ikke bare 15 sekunder
});
test('to poster 30 til 40 m fra hverandre blir tatt hver for seg, og ikke før løperen er der', () => {
  for (const m of [30, 35, 40]) for (const feil of [3, 5, 12, 20]) { // løperen går 2 m i sekundet forbi den første, og til den andre
    const loype = { rekke: 1, p: [[0, 0, 1000, 4000], [1, 31, 3000, 4000], [1, 32, 3000 + m * 10, 4000]] }, punkter = Array.from({ length: 160 }, (_, s) => [(s + 1) * 1000, Math.min(2000 + (s + 1) * 20, 3000 + m * 10), 4000, feil]), { svar } = spill(M, { loype, punkter }), sted = ms => punkter[ms / 1000 - 1][1] / 10;
    assert.deepEqual(svar.map(q => [q[1], q[2]]), [['post', 1], ['post', 2]], `${m} m, feil ${feil}`); for (const [ms, , i] of svar) assert.ok(Math.abs(sted(ms) - loype.p[i][2] / 10) <= m / 2, `post ${i} ble tatt ${Math.abs(sted(ms) - loype.p[i][2] / 10)} m unna`);
    assert.deepEqual(spill(M, { loype, punkter: punkter.map(([ms, x, y, f]) => [ms, Math.min(x, 3000), y, f]) }).svar.map(q => q[2]), [1]); // den som stopper ved den første, får ikke den andre
  }
});
test('en post tatt med knappen kan angres, men bare den siste', () => {
  const L = begynn(M, LOYPE), T = M.tall, p = M.liste('Float', [380, 338, 5].map(M.F)); assert.equal(M.kall(L, 'kanAngre'), -1); M.kall(L, 'knapp', 1, 60_000, null); M.kall(L, 'knapp', 2, 90_000, p); assert.equal(M.kall(L, 'kanAngre'), 2);
  M.kall(L, 'angre', 2); assert.equal(M.kall(L, 'neste'), 2); assert.equal(M.hent(L, 'avstand')[2], -1); assert.equal(M.kall(L, 'kanAngre'), 1); assert.equal(M.hent(L, '_fra'), 60_000);
  for (let s = 100; s < 120; s++) M.kall(L, 'maaling', ...punkt(M, 3800, 3380, 5), s * 1000); assert.equal(M.hent(L, 'maate')[2], T.TATT_GPS); assert.equal(M.kall(L, 'kanAngre'), -1); // GPS-en så løperen ved post 2, så post 1 står
  M.kall(L, 'knapp', 3, 200_000, null); M.kall(L, 'avslutt', 230_000); assert.equal(M.kall(L, 'kanAngre'), -1);
});
test('tvil før «Jeg er ved posten»', () => { const L = begynn(M, LOYPE), T = M.tall, spør = p => M.kall(L, 'tviler', 1, p && M.liste('Float', p.map(M.F))); assert.equal(spør(null), T.TVIL_UTEN); assert.equal(spør([380, 400, 30]), T.TVIL_UTEN); assert.equal(spør([380, 430, 8]), T.TVIL_NEI); assert.equal(spør([380, 445, 8]), T.TVIL_LANGT); });
test('pakker klokka ikke kan bruke, blir sagt fra om før løpet', () => {
  const hel = pakke(LOYPE), sjekk = d => M.kall('Pakke', 'sjekk', M.inn(d)), T = M.tall; assert.equal(sjekk(hel), T.PAKKE_OK); assert.equal(sjekk({ ...hel, v: 2 }), T.PAKKE_NY); for (const d of [null, 'nei', [], { venter: 1 }, { ...hel, p: [] }, { ...hel, p: [[0, 0, 1, 2], [1, 31, 'x', 2]] }, { ...hel, g: hel.g.slice(1) }, { ...hel, id: 7 }]) assert.equal(sjekk(d), T.PAKKE_FEIL, JSON.stringify(d));
  for (const navn of Object.keys(REGLER)) { const { [navn]: _, ...r } = REGLER; assert.equal(sjekk({ ...hel, r }), T.PAKKE_FEIL, navn); }
});
test('GPS blir til plass i utsnittet med under 1 cm feil', () => { // et oppdiktet sted midt i Atlanterhavet
  const { g } = pakke(LOYPE); for (let i = 0; i <= 20; i++) for (let k = 0; k <= 20; k++) { const o = (i - 10) * 1.7 + .123, a = (k - 10) * 1.1 + .071, [x, y] = M.kall('Plass', 'sted', M.inn(g), M.liste('Double', [M.D(45 + a / 1000), M.D(-30 + o / 1000)])), rett = n => (g[n] + g[n + 1] * o + g[n + 2] * a + g[n + 3] * o * a + g[n + 4] * o * o) / 10; assert.ok(Math.hypot(x - rett(2), y - rett(7)) < .01, `${x} ${rett(2)} ${y} ${rett(7)}`); }
  const feil = [0, 1, 2, 3, 4].map(k => M.kall('Plass', 'feil', k)); assert.deepEqual(feil, [30, 30, 30, 18, 8]); assert.ok(feil.slice(0, 3).every(f => f > REGLER.grov));
});
test('mange poster tett sammen tar ikke for lang tid', () => {
  const p = [[0, 0, 3000, 3000], ...Array.from({ length: 60 }, (_, i) => [1, 31 + i, 2400 + i % 10 * 130, 2600 + Math.floor(i / 10) * 130])]; let mest = 0; for (const rekke of [0, 1]) { const L = begynn(M, { rekke, p }); for (let s = 1; s < 90; s++) { M.steg(); M.kall(L, 'maaling', ...punkt(M, 2400 + s * 14, 2665 + (s % 7) * 9, 5), s * 1000); const n = M.steg(); mest = Math.max(mest, n); } } { const L = begynn(M, { rekke: 0, p }); for (let i = 60; i > 0; i--) M.kall(L, 'knapp', i, (61 - i) * 1000, null); M.steg(); assert.deepEqual(M.kall(L, 'resultat').map(q => q[0]), Array.from({ length: 60 }, (_, i) => 60 - i)); const n = M.steg(); taaler(n, 'resultatet med 60 poster', PER_STEG_REGLER); } console.log(`  60 poster på 120 x 80 m: ${mest} steg på det meste`); taaler(mest, 'en måling med 60 poster tett sammen', PER_STEG_REGLER);
});
test('resultatet i postplukk står i den rekkefølgen postene ble tatt, også når de er mange', () => {
  let s = 5; const R = () => (s = (s * 1103515245 + 12345) % 2147483648) / 2147483648; for (const n of [1, 2, 3, 17, 60]) { const p = [[0, 0, 3000, 3000], ...Array.from({ length: n }, (_, i) => [1, 31 + i, 2400 + i % 10 * 700, 2600 + Math.floor(i / 10) * 700]), [2, 0, 9000, 9000]], L = begynn(M, { rekke: 0, p }), rad = Array.from({ length: n }, (_, i) => [i + 1, R()]).sort((a, b) => a[1] - b[1]).map(q => q[0]), tatt = rad.slice(0, Math.ceil(n * .7)); tatt.forEach((i, k) => M.kall(L, 'knapp', i, 1000 * (1 + (k >> 1)), null)); // to og to på samme tid: da er den første i løypa først
    const venter = [...tatt.map((i, k) => [i, k >> 1]).sort((a, b) => a[1] - b[1] || a[0] - b[0]).map(q => q[0]), ...rad.slice(tatt.length).sort((a, b) => a - b)]; assert.deepEqual(M.kall(L, 'resultat').map(q => q[0]), venter); }
});
test('klokkeslett', () => { for (const [ms, t] of [[0, '0:00'], [247_999, '4:07'], [3_753_000, '1:02:33'], [-5, '0:00']]) assert.equal(M.kall('Regning', 'klokke', ms), t); });

test('oversetteren stopper det en klokke ville stoppet på', () => {
  const prøv = (kode, ...v) => { const Q = last([['prove.mc', `import Toybox.Lang;\nmodule A { ${kode} }`]]); return Q.kall('A', 'f', ...v); }, f = (inn, ut, k) => `function f(${inn}) as ${ut} { ${k} }`;
  assert.equal(prøv(f('a as Number', 'Number', 'return a / 2;'), 5), 2); assert.equal(prøv(f('a as Number', 'Number', 'return a * a;'), 65536), 0); assert.equal(prøv(f('a as Number', 'Float', 'return a / 10.0;'), 1), Math.fround(.1)); assert.equal(prøv(f('a as Number', 'Number', 'return -a / 2;'), 5), -2);
  for (const [k, hvorfor] of [['return a + null;', /går ikke/], ['return a / 0;', /Deling/], ['var l = [1]; return l[a];', /finnes ikke i en liste/], ['return a + 0.5;', /ventet Number/], ['return f(a, a);', /tar 1/], ['return b;', /b finnes ikke/], ['if (a > 1) { return 1; }', /return/], ['return a.toString() == "x" ? 1 : 2;', /teksten/], ['if (a) { return 1; } return 2;', /ja eller nei/], ['var b = 1; return a;', /b blir aldri brukt/], ['return Math.sqrt(4.0).toNumber();', /ikke hentet/], ['return a.toHex();', /ikke prøvd/]]) assert.throws(() => prøv(f('a as Number', 'Number', k), 5), hvorfor, k);
});
