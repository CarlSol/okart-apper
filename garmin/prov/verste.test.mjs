// De verste tilfellene, bare med vår egen kode. De hører til lista i verste.md, og kan kjøres hvor som helst: ingenting fra Garmin trengs
// node --test garmin/prov/verste.test.mjs
import test from 'node:test'; import assert from 'node:assert/strict'; import fs from 'node:fs'; import { last } from './monkeyc.mjs'; import { les } from './tjener.mjs'; import { PER_STEG_REGLER, taaler } from './grense.mjs';
const HER = import.meta.dirname, FILER = ['Postlop.mc', 'Pakke.mc', 'Fotspor.mc', 'Utsnitt.mc', 'Tider.mc'].map(f => `${HER}/../source/${f}`), M = last(FILER), eks = n => les(new URL(`../../felles/pakke/eksempler/${n}.okk`, import.meta.url)).loype, FASIT = JSON.parse(fs.readFileSync(`${HER}/../../felles/fasit/fasit.json`, 'utf8'));
const tilfeldig = s => () => (s = s * 48271 % 2147483647) / 2147483647;
/** Et løp med n poster. tett er meter mellom postene. */
function lop(n, rekke, tett) { const J = eks(rekke ? 'knekk-kart' : 'poeng-kart'); J.p = [[0, 0, 3000, 3000], ...Array.from({ length: n }, (_, i) => [1, 31 + i, 2400 + i % 10 * tett * 10, 2600 + Math.floor(i / 10) * tett * 10, 'Stein', '']), [2, 0, 3600, 3300, '', '']]; for (const k of ['k', 'kl', 'km']) delete J[k]; if (J.po) J.po = J.p.map(q => q[0] === 1 ? 10 : 0); const d = M.inn(J); assert.equal(M.kall('Pakke', 'sjekk', d), 0); const P = M.ny('Pakke', d), L = M.ny('Postlop', P); M.kall(L, 'begynn', 0); return { P, L }; }
const steg = (hva, f) => { M.steg(); const svar = f(); taaler(M.steg(), hva, PER_STEG_REGLER); return svar; };

test('60 poster i postplukk, tatt i omvendt og i tilfeldig rekkefølge', () => {
  for (const frø of [0, 1, 2, 3]) for (const rekke of [0, 1]) { const { P, L } = lop(60, rekke, 80), R = tilfeldig(frø * 7919 + 1), orden = Array.from({ length: 60 }, (_, i) => 60 - i); if (frø) orden.sort(() => R() - .5);
    orden.forEach((i, k) => { steg('en post tatt med knappen', () => M.kall(L, 'knapp', i, (k + 1) * 60_000, null)); steg('strekkene, som regnes ut når en post er tatt', () => M.kall('Tider', 'forsinket', M.liste('Array', M.kall('Tider', 'strekk', P, L).map(q => M.liste('Numeric', [q[0], q[1], M.F(q[2])]))))); });
    const r = steg('resultatet', () => M.kall(L, 'resultat')); assert.deepEqual(r.map(q => q[0]), rekke ? orden.toSorted((a, b) => a - b) : orden); }
});
test('60 poster på 120 x 80 m: hver måling, også den første', () => {
  for (const rekke of [0, 1]) { const { L } = lop(60, rekke, 13); for (let i = 1; i < 90; i++) steg(`måling ${i}`, () => M.kall(L, 'maaling', M.F((2400 + i * 14) / 10), M.F((2665 + i % 7 * 9) / 10), M.F(5), i * 1000)); }
});
test('hull i GPS-sporet: 32 og 64 biter gir samme svar, og korte hull gir samme poster', () => {
  const M2 = last(FILER, { float: 64 }), kjør = (M, l, hopp) => { const d = M.inn({ v: 1, id: 'prove', u: 1, navn: 'Prøve', rekke: l.loype.rekke, g: [-300000000, 450000000, 5000, 788, 0, 0.01, 0, 5000, 0, -1111, 0, 0.002], p: l.loype.p, r: l.r ?? FASIT.regler ?? JSON.parse(fs.readFileSync(`${HER}/../../felles/fasit/regler.json`, 'utf8')) }), L = M.ny('Postlop', M.ny('Pakke', d)), svar = []; M.kall(L, 'begynn', 0); for (let k = 0; k < l.punkter.length; k += hopp()) { const [ms, x, y, feil] = l.punkter[k]; for (const q of M.kall(L, 'maaling', M.F(x / 10), M.F(y / 10), M.F(feil), ms)) svar.push([ms, ...q]); } return svar; };
  let like = 0, korte = 0; const helt = FASIT.lop.filter(l => l.svar.at(-1)?.[1] === 'mål' && l.svar.length === l.loype.p.length - 1); assert.ok(helt.length >= 5);
  for (const [nr, l] of helt.entries()) for (let frø = 1; frø <= 6; frø++) { const lag = () => { const R = tilfeldig(nr * 101 + frø * 7919); return () => R() < .1 ? 1 + Math.floor(R() * 16) : 1; }, a = kjør(M, l, lag()), b = kjør(M2, l, lag()); assert.deepEqual(a, b, `${l.navn}, ${frø}`); like++;
    if (l.punkter[1][0] - l.punkter[0][0] <= 1000) { const R = tilfeldig(nr * 7 + frø), k = kjør(M, l, () => R() < .15 ? 2 + Math.floor(R() * 3) : 1); assert.deepEqual(k.filter(q => q[1] === M.tall.HENDT_POST).map(q => q[2]), l.svar.filter(q => q[1] === 'post').map(q => q[2]), `${l.navn}, ${frø}: høyst fire sekunder mellom målingene`); korte++; } }
  console.log(`  ${like} løp med lange hull, ${korte} med korte`);
});
