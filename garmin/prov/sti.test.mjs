// Korteste vei på stiene, med oppdiktede stier. node --test garmin/prov/sti.test.mjs
import test from 'node:test'; import assert from 'node:assert/strict'; import { fileURLToPath } from 'node:url'; import { last } from './monkeyc.mjs';
const sti = f => fileURLToPath(new URL(f, import.meta.url)), M = last(['Postlop.mc', 'Pakke.mc', 'Fotspor.mc', 'Sti.mc'].map(f => sti(`../source/${f}`)));
const STEG = 100_000; // høyst så mange små utregninger om gangen. Klokka stopper en app ved omtrent 240 000
/** Et rutenett på 10 m. sperr sier om ruten i meter er sperret. */
function fare(b, h, sperr = () => false) { const rad = Math.ceil(b / 24), r = Array(rad * h).fill(0); for (let j = 0; j < h; j++) for (let i = 0; i < b; i++) if (sperr(i * 10 + 5, j * 10 + 5)) r[j * rad + (i / 24 | 0)] |= 1 << i % 24; return { c: 100, x: 0, y: 0, b, h, r }; }
const dm = a => a.map(v => Math.round(v * 10));
/** Finner veien, og svarer med lengden, punktene fra stedet til løperen, og hva det kostet. */
function finn(d, fra, til) { M.steg(); const inn = M.inn(d); assert.equal(M.kall('Sti', 'finnes', inn), true); const S = M.ny('Sti', inn, ...[...fra, ...til].map(M.F)); let mest = M.steg(), runder = 0; while (!M.hent(S, 'ferdig')) { M.kall(S, 'steg'); mest = Math.max(mest, M.steg()); runder++; } const fritt = M.kall(S, 'fritt'), v = M.kall(S, 'vei'); mest = Math.max(mest, M.steg()); return { m: M.hent(S, 'lengde'), vei: Array.from({ length: v.length / 2 }, (_, i) => [v[2 * i], v[2 * i + 1]]), mest, runder, fritt }; }
const langs = v => v.slice(1).reduce((s, p, i) => s + Math.hypot(p[0] - v[i][0], p[1] - v[i][1]), 0);
// en rundløype på 640 m som ender nær start, og en sti på 50 m rett ned dit
const RUNDT = { sti: { k: dm([100, 100, 300, 100, 300, 260, 100, 150]), e: [[0, 1], [1, 2], [2, 3, ...dm([140, 260])], [3, 0]] }, fare: fare(60, 60) };

test('rundløype som ender nær start: svaret er den korte stien, rundt 50 meter', () => { const r = finn(RUNDT, [100, 150], [100, 100]); assert.ok(Math.abs(r.m - 50) < 1, `${r.m}`); assert.deepEqual(r.vei[0], [100, 100]); assert.deepEqual(r.vei.at(-1), [100, 150]); assert.ok(Math.abs(langs(r.vei) - r.m) < 1); });
test('løperen står litt fra stien, og stedet midt på en annen', () => { const r = finn(RUNDT, [108, 156], [200, 100]); assert.ok(r.m > 145 && r.m < 170, `${r.m}`); assert.ok(Math.abs(langs(r.vei) - r.m) < 1, `${langs(r.vei)} ${r.m}`); });
test('begge på den samme stien', () => { for (const [a, b] of [[120, 260], [260, 120]]) { const r = finn(RUNDT, [a, 100], [b, 100]); assert.ok(Math.abs(r.m - 140) < 1); assert.ok(Math.abs(langs(r.vei) - 140) < 1); } });
test('klokka går aldri rett over vann eller stup for å komme til en sti', () => {
  const vann = { ...RUNDT, fare: fare(60, 60, (x, y) => x > 160 && x < 200 && y > 110 && y < 250) }; // et vann midt i runden
  const r = finn(vann, [215, 180], [100, 100]); assert.ok(r.m > 0); assert.ok(r.vei.at(-2)[0] > 200, `${r.vei.at(-2)}`); // hun er sendt til stien på sin egen side
  const omringet = { ...RUNDT, fare: fare(60, 60, (x, y) => Math.max(Math.abs(x - 220), Math.abs(y - 180)) > 15) }; assert.equal(finn(omringet, [220, 180], [100, 100]).m, -1);
  assert.equal(finn(RUNDT, [900, 900], [100, 100]).m, -1); // utenfor rutenettet
});
test('stier som ikke henger sammen, gir ingen vei', () => { const d = { sti: { k: dm([0, 0, 100, 0, 0, 200, 100, 200]), e: [[0, 1], [2, 3]] }, fare: fare(60, 60, (x, y) => y > 90 && y < 110) }; assert.equal(finn(d, [50, 5], [50, 195]).m, -1); });
test('eldre pakker mangler feltene, og ødelagte blir ikke brukt', () => { for (const d of [{}, { sti: RUNDT.sti }, { fare: RUNDT.fare }, { sti: RUNDT.sti, fare: { ...RUNDT.fare, r: [1, 2] } }, { sti: 7, fare: 'x' }]) assert.equal(M.kall('Sti', 'finnes', M.inn(d)), false); });
test('det største nettet formatet tillater, er den korteste veien og tar ikke for lang tid', () => {
  let s = 5; const R = () => { s = Math.imul(s ^ s >>> 15, 2246822519) + 0x6D2B79F5 | 0; return ((s ^ s >>> 14) >>> 0) / 2 ** 32; }, B = 15, H = 9, k = [], e = []; for (let j = 0; j < H; j++) for (let i = 0; i < B; i++) k.push(60 + i * 130 + R() * 60, 60 + j * 180 + R() * 60);
  const P = n => [k[2 * n], k[2 * n + 1]], kant = (a, b) => { const n = 4, m = []; for (let q = 1; q <= n; q++) { const t = q / (n + 1); m.push(P(a)[0] + (P(b)[0] - P(a)[0]) * t + R() * 20 - 10, P(a)[1] + (P(b)[1] - P(a)[1]) * t + R() * 20 - 10); } e.push([a, b, ...dm(m)]); }; for (let j = 0; j < H; j++) for (let i = 0; i < B; i++) { if (i + 1 < B) kant(j * B + i, j * B + i + 1); if (j + 1 < H && e.length < 250) kant(j * B + i, j * B + i + B); }
  const d = { sti: { k: dm(k), e: e.slice(0, 250) }, fare: fare(200, 200) }, r = finn(d, [70, 70], [1850, 1500]); console.log(`  ${k.length / 2} kryss, ${d.sti.e.length} stier: ${r.m.toFixed(0)} m, ${r.runder} runder, ${r.mest} steg på det meste, pakken: sti ${JSON.stringify(d.sti).length} og fare ${JSON.stringify(d.fare).length} byte`);
  const lengde = q => { const v = [P(q[0]), ...Array.from({ length: q.length / 2 - 1 }, (_, i) => [q[2 + 2 * i] / 10, q[3 + 2 * i] / 10]), P(q[1])]; return langs(v); }, D = Array(135).fill(Infinity); D[0] = 0; for (let n = 0; n < 135; n++) for (const q of d.sti.e) { const l = lengde(q); D[q[1]] = Math.min(D[q[1]], D[q[0]] + l); D[q[0]] = Math.min(D[q[0]], D[q[1]] + l); }
  const [S] = [finn(d, P(0), P(134))]; assert.ok(Math.abs(S.m - D[134]) < 2, `${S.m} ${D[134]}`); assert.ok(Math.abs(langs(S.vei) - S.m) < 2, `${langs(S.vei)} ${S.m}`); assert.ok(r.mest < STEG, `${r.mest} steg`);
});
test('mens løperen følger stien: meter igjen, hvor pila peker, og når hun er utenfor', () => {
  const r = finn(RUNDT, [300, 200], [100, 100]), R = M.ny('Rute', M.liste('Float', r.vei.flat().map(M.F))), naa = (x, y) => { M.kall(R, 'naa', M.F(x), M.F(y)); return [M.hent(R, 'igjen'), M.hent(R, 'borte')]; };
  assert.ok(Math.abs(naa(300, 200)[0] - 300) < 1); const [igjen, borte] = naa(200, 104); assert.ok(Math.abs(igjen - 100) < 1 && Math.abs(borte - 4) < .1); const [x, y] = M.kall(R, 'sikte', M.F(25)); assert.ok(Math.abs(x - 179) < 1 && Math.abs(y - 100) < .1, `${x} ${y}`); assert.ok(naa(200, 160)[1] > 55); assert.deepEqual(M.kall(R, 'sikte', M.F(25)), [200, 100]); // langt borte: pila peker inn på stien
});
test('de siste 12 meterne: ingen strek over et gjerde, og løperen får vite det', () => {
  const gjerde = { ...RUNDT, fare: fare(60, 60, (x, y) => y > 100 && y < 110) }; // rett ved siden av stien på y = 100
  const r = finn(gjerde, [200, 111], [120, 100]); assert.equal(r.fritt, false); assert.deepEqual(r.vei.at(-1), [200, 100]); // veien begynner på stien, og ikke der hun står
  const fri = finn(RUNDT, [200, 111], [120, 100]); assert.equal(fri.fritt, true); assert.deepEqual(fri.vei.at(-1), [200, 111]);
  const to = { sti: { k: dm([0, 100, 300, 100, 0, 125, 300, 125, 320, 112]), e: [[0, 1], [2, 3], [1, 4], [3, 4]] }, fare: fare(60, 60, (x, y) => y > 100 && y < 110) }, q = finn(to, [150, 111], [320, 112]); assert.equal(q.fritt, true); assert.equal(q.vei.at(-2)[1], 125); // stien på den frie siden, 14 m unna, og ikke den 11 m unna bak gjerdet
});
test('«Hvilken vei?»: den korteste øverst, og eget spor når det er omtrent like langt', () => { for (const [spor, sti, først] of [[170, 620, true], [600, 600, true], [719, 600, true], [721, 600, false], [1400, 700, false]]) assert.equal(M.kall('Strek', 'sporetForst', M.F(spor), M.F(sti)), først, `${spor} og ${sti}`); });
