// Klokka stopper en app som regner for lenge i ett drag. Slik stoppet kartet over hele løypa på Forerunner 255 med 45 poster
import test from 'node:test'; import assert from 'node:assert/strict'; import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path'; import { KLOKKER } from './grense.mjs';
const HER = import.meta.dirname;

test('alle klokkene appen lages for, har en grense', () => {
  const ute = [...fs.readFileSync(`${HER}/../manifest.xml`, 'utf8').matchAll(/<iq:product id="(\w+)"/g)].map(m => m[1]); assert.ok(ute.length > 0); assert.deepEqual(Object.keys(KLOKKER).sort(), ute.sort());
  for (const [k, v] of Object.entries(KLOKKER)) for (const n of ['regner', 'skjerm', 'minne']) assert.ok(v[n] > 0, `${k}: ${n}`);
});
const mappe = process.platform === 'win32' ? path.join(process.env.APPDATA ?? '', 'Garmin/ConnectIQ/Devices') : path.join(os.homedir(), 'Library/Application Support/Garmin/ConnectIQ/Devices');
test('grensene er de samme som i Garmins egne filer', { skip: !fs.existsSync(mappe) && 'Garmins filer finnes ikke her' }, () => {
  for (const [k, v] of Object.entries(KLOKKER)) { const s = fs.readdirSync(path.join(mappe, k)).filter(f => f.endsWith('.json')).map(f => fs.readFileSync(path.join(mappe, k, f), 'utf8')).join('\n'); const tall = [...s.matchAll(/"watchdogCount"\s*:\s*(\d+)/g)].map(m => +m[1]); assert.ok(tall.length && tall.every(t => t === v.regner), `${k}: ${tall}`); }
});
