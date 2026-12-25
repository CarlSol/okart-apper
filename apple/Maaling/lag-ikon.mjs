// Lager ikonet: en postskjerm, hvit og oransje, delt på skrå. Det samme som i android/. Kjør: node apple/Maaling/lag-ikon.mjs
// Apple godtar ikke gjennomsiktige ikoner, så bildet har bare rødt, grønt og blått. Legg den nye sjekksummen i skript/vakt.json.
import fs from 'node:fs'; import zlib from 'node:zlib';
const N = 1024, FRA = 272, TIL = 752, rad = 1 + N * 3, b = Buffer.alloc(N * rad), GRONN = [0x00, 0x69, 0x5c], HVIT = [255, 255, 255], ORANSJE = [0xf2, 0x6b, 0x1d];
for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) {
  const inni = x >= FRA && x < TIL && y >= FRA && y < TIL, d = Math.max(0, Math.min(1, (x + y + 1) - (FRA + TIL) + 0.5)); // skråkanten er myk
  const farge = inni ? HVIT.map((h, i) => Math.round(h + (ORANSJE[i] - h) * d)) : GRONN;
  b.set(farge, y * rad + 1 + x * 3);
}
const del = (navn, data) => { const q = Buffer.alloc(12 + data.length); q.writeUInt32BE(data.length, 0); q.write(navn, 4, 'latin1'); data.copy(q, 8); q.writeUInt32BE(zlib.crc32(q.subarray(4, 8 + data.length)), 8 + data.length); return q; };
const hode = Buffer.alloc(13); hode.writeUInt32BE(N, 0); hode.writeUInt32BE(N, 4); hode.set([8, 2, 0, 0, 0], 8);
fs.writeFileSync(new URL('./App/Assets.xcassets/AppIcon.appiconset/ikon.png', import.meta.url), Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), del('IHDR', hode), del('IDAT', zlib.deflateSync(b, { level: 9 })), del('IEND', Buffer.alloc(0))]));
