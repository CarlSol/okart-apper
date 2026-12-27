// Varselet ved en post skal være ferdig før løperen er 15 meter unna, også i fart. Tallene er lest fra Varsel.mc, og løperen flytter seg jevnt mens GPS-en gir ett punkt i sekundet
import test from 'node:test'; import assert from 'node:assert/strict'; import fs from 'node:fs'; import { fileURLToPath } from 'node:url'; import { last } from './monkeyc.mjs';
const sti = f => fileURLToPath(new URL(f, import.meta.url)), M = last(['Postlop.mc', 'Pakke.mc', 'Plass.mc', 'Postvarsel.mc'].map(f => sti(`../source/${f}`))), kode = fs.readFileSync(sti('../source/Varsel.mc'), 'utf8'), les = navn => JSON.parse(kode.match(new RegExp(`const ${navn} = (\\[.*?\\]|\\d+)(?: as [^;]*)?;`, 's'))[1]);
const RIST = les('POSTRIST'), BITER = les('POSTBITER'), IGJEN = les('POSTIGJEN'), sum = a => a.reduce((s, x) => s + x, 0);
/** Svarer med når bitene kom, og hvor langt løperen var kommet da den siste var ferdig. fart(ms) er m/s, forsinket er hvor gammelt GPS-punktet er */
function løp(valg, fart, { støy = 0, forsinket = 0 } = {}) {
  const F = M.ny('Fart'), hvor = ms => { let m = 0; for (let t = -6000; t < ms; t += 100) m += fart(t) / 10; return m; }, gps = s => hvor(s * 1000 - forsinket) + (s % 2 ? støy : -støy), null0 = gps(0), bit = sum(RIST[valg]), biter = []; let sist = -5; const til = ms => { while (sist * 1000 <= ms) { M.kall(F, 'legg', M.F(gps(sist)), M.F(0), sist * 1000 + 10_000); sist++; } };
  let t = 0; for (let runde = 0; runde < 2; runde++) for (let b = 0; b < BITER[valg]; b++) { t = runde * IGJEN + b * bit; til(t); const s = sist - 1, borte = M.F(Math.abs(gps(s) - null0)), f = M.F(M.kall(F, 'naa')); if (t && !(b ? M.kall('Postvarsel', 'videre', borte, f, t - s * 1000, bit) : M.kall('Postvarsel', 'staar', borte, f))) { return { biter, ferdig: biter.at(-1) + bit, meter: hvor(biter.at(-1) + bit) - hvor(0) }; } biter.push(t); }
  return { biter, ferdig: t + bit, meter: hvor(t + bit) - hvor(0) };
}
test('varselet er ferdig innen 15 meter i 3 til 6 m/s, med alle fire ristingene', () => {
  for (let v = 0; v < RIST.length; v++) for (const fart of [3, 4, 5, 6]) for (const støy of [0, 1]) { const r = løp(v, () => fart, { støy }); assert.ok(r.meter <= 15 + 2 * støy, `risting ${v + 1}, ${fart} m/s: ${r.meter.toFixed(1)} m`); assert.ok(r.ferdig <= 3000 && r.biter.length >= 1); if (!v && !støy) console.log(`  ${fart} m/s: ${r.biter.length} biter, ${r.ferdig} ms, ${r.meter.toFixed(1)} m`); }
});
test('den som bråstopper ved posten og løper videre, får det ikke igjen', () => { const r = løp(0, t => t < 0 ? 5 : t < 2000 ? 1 : 5); assert.equal(r.biter.length, 3); assert.ok(r.meter < 15); });
test('den som står stille, får det én gang til, og ikke mer', () => { for (const støy of [0, 1]) for (let v = 0; v < RIST.length; v++) { const r = løp(v, t => t < 0 ? 3 : 0, { støy: støy / 2 }); assert.equal(r.biter.length, 2 * BITER[v], `risting ${v + 1}`); assert.ok(r.ferdig <= 7500); } });
