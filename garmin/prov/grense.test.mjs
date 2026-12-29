// Klokka stopper en app som regner for lenge i ett drag. Slik stoppet kartet over hele løypa på Forerunner 255 med 45 poster
import test from 'node:test'; import assert from 'node:assert/strict'; import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path'; import { last } from './monkeyc.mjs'; import { les } from './tjener.mjs'; import { KLOKKER, PER_STEG_LES, PER_STEG_VISNING, taaler } from './grense.mjs';
const HER = import.meta.dirname, M = last(['Postlop.mc', 'Pakke.mc', 'Fotspor.mc', 'Utsnitt.mc', 'Tider.mc'].map(f => `${HER}/../source/${f}`));

test('alle klokkene appen lages for, har en grense', () => {
  const ute = [...fs.readFileSync(`${HER}/../manifest.xml`, 'utf8').matchAll(/<iq:product id="(\w+)"/g)].map(m => m[1]); assert.ok(ute.length > 0); assert.deepEqual(Object.keys(KLOKKER).sort(), ute.sort());
  for (const [k, v] of Object.entries(KLOKKER)) for (const n of ['regner', 'skjerm', 'minne']) assert.ok(v[n] > 0, `${k}: ${n}`);
});
const mappe = process.platform === 'win32' ? path.join(process.env.APPDATA ?? '', 'Garmin/ConnectIQ/Devices') : path.join(os.homedir(), 'Library/Application Support/Garmin/ConnectIQ/Devices');
test('grensene er de samme som i Garmins egne filer', { skip: !fs.existsSync(mappe) && 'Garmins filer finnes ikke her' }, () => {
  for (const [k, v] of Object.entries(KLOKKER)) { const s = fs.readdirSync(path.join(mappe, k)).filter(f => f.endsWith('.json')).map(f => fs.readFileSync(path.join(mappe, k, f), 'utf8')).join('\n'); const tall = [...s.matchAll(/"watchdogCount"\s*:\s*(\d+)/g)].map(m => +m[1]); assert.ok(tall.length && tall.every(t => t === v.regner), `${k}: ${tall}`); }
});
test('den største løypa går på alle klokkene, også dem som får regne minst', () => {
  const J = structuredClone(les(new URL('../../felles/pakke/eksempler/knekk-kart.okk', import.meta.url)).loype), n = 60;
  J.p = Array.from({ length: n + 2 }, (_, i) => [i ? i > n ? 2 : 1 : 0, 30 + i, 1000 + i * 150, 1000 + i * 150, 'Stein', '']); J.k = Array.from({ length: 50 }, (_, i) => [i + 1, ...Array(8).fill(2000)]); J.kl = Array.from({ length: n + 1 }, (_, i) => [i + 1, 300]);
  const d = M.inn(J), maal = (hva, f, per) => { M.steg(); const svar = f(); taaler(M.steg(), hva, per); return svar; };
  let p; maal('løypa leses når appen åpnes', () => { assert.equal(M.kall('Pakke', 'sjekk', d), 0); p = M.ny('Pakke', d); }, PER_STEG_LES);
  for (const { skjerm } of Object.values(KLOKKER)) { maal('hele løypa', () => M.kall('Visning', 'hele', d, skjerm), PER_STEG_VISNING); for (const i of [1, 50, 60]) { maal('strekket', () => M.kall('Visning', 'strekk', d, i, skjerm), PER_STEG_VISNING); maal('posten', () => M.kall('Visning', 'posten', d, i, skjerm), PER_STEG_VISNING); } }
  maal('meter igjen', () => M.kall('Tider', 'luft', p, 0, n + 1));
});
