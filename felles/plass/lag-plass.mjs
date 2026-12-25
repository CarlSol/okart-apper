// Lager plass.json: tre oppdiktede kartutsnitt til havs, med tallene appene får i pakken og punkter med riktig svar.
// Svaret regnes med full kartprojeksjon (UTM, Krügers rekke på GRS80), så prøvene i appene ikke bare sammenligner formelen med seg selv.
// node felles/plass/lag-plass.mjs
import fs from 'node:fs';

const RAD = Math.PI / 180, FLAT = 1 / 298.257222101, N = FLAT / (2 - FLAT), RADIUS = 6378137 / (1 + N) * (1 + N ** 2 / 4 + N ** 4 / 64);
const LEDD = [N / 2 - 2 / 3 * N ** 2 + 5 / 16 * N ** 3, 13 / 48 * N ** 2 - 3 / 5 * N ** 3, 61 / 240 * N ** 3];
/** Øst og nord i meter, i sonen med denne midtlinjen. */
function utm(lon, lat, midt) {
  const e = 2 * Math.sqrt(N) / (1 + N), s = Math.sin(lat * RAD), t = Math.sinh(Math.atanh(s) - e * Math.atanh(e * s)), l = (lon - midt) * RAD;
  const xi = Math.atan2(t, Math.cos(l)), eta = Math.asinh(Math.sin(l) / Math.hypot(t, Math.cos(l))); let nord = xi, ost = eta;
  LEDD.forEach((k, i) => { const j = 2 * i + 2; nord += k * Math.sin(j * xi) * Math.cosh(j * eta); ost += k * Math.cos(j * xi) * Math.sinh(j * eta); });
  return [500000 + 0.9996 * RADIUS * ost, 0.9996 * RADIUS * nord];
}
/** De fem tallene som gir minst feil i kvadrat. Hver rad er [1, o, a, o·a, o·o, svaret]. */
function tilpass(rader) {
  const m = [0, 1, 2, 3, 4].map(i => [0, 1, 2, 3, 4, 5].map(j => rader.reduce((sum, q) => sum + q[i] * q[j], 0)));
  for (let i = 0; i < 5; i++) for (let j = 0; j < 5; j++) if (j !== i) { const k = m[j][i] / m[i][i]; m[j] = m[j].map((v, c) => v - k * m[i][c]); }
  return m.map((q, i) => Number((q[5] / q[i]).toPrecision(8)));
}

const STEDER = [ // midten av utsnittet, midtlinjen i sonen, grader kartet er dreid, bredde og høyde i meter
  { navn: '45 grader nord', lon: -29.6, lat: 45.2, midt: -27, dreid: -12, b: 4000, h: 4000 },
  { navn: '65 grader nord', lon: -30.2, lat: 65.1, midt: -33, dreid: 9, b: 1900, h: 2770 },
  { navn: '71 grader nord, ved kanten av sonen', lon: -5.9, lat: 70.9, midt: -3, dreid: 15, b: 4000, h: 4000 },
];
const ut = STEDER.map(({ navn, lon, lat, midt, dreid, b, h }) => {
  const [e0, n0] = utm(lon, lat, midt), c = Math.cos(dreid * RAD), s = Math.sin(dreid * RAD);
  const svar = (p, q) => { const [e, n] = utm(p, q, midt), de = e - e0, dn = n - n0; return [b / 2 + de * c - dn * s, h / 2 - de * s - dn * c]; }; // y går nedover
  const [vei, opp] = [[1, 0], [0, 1]].map(([i, j]) => { const d = 1e-3, [x, y] = svar(lon + i * d, lat + j * d); return Math.hypot(x - b / 2, y - h / 2) / d; }), kant = Math.hypot(b, h) / 2; // meter per grad
  const rute = n => Array.from({ length: n * n }, (_, k) => [lon + (k % n / (n - 1) * 2 - 1) * kant / vei, lat + (Math.floor(k / n) / (n - 1) * 2 - 1) * kant / opp]).filter(q => { const [x, y] = svar(...q); return x >= -50 && x <= b + 50 && y >= -50 && y <= h + 50; });
  const o0 = Math.round(lon * 1e7), a0 = Math.round(lat * 1e7), rader = i => rute(21).map(q => { const o = (q[0] * 1e7 - o0) / 1e4, a = (q[1] * 1e7 - a0) / 1e4; return [1, o, a, o * a, o * o, svar(...q)[i] * 10]; });
  return { navn, g: [o0, a0, ...tilpass(rader(0)), ...tilpass(rader(1))], punkter: rute(8).map(q => { const [p, r] = q.map(v => Number(v.toFixed(7))); return [p, r, ...svar(p, r).map(v => Number(v.toFixed(2)))]; }) };
});
const om = 'Fra GPS til plass i utsnittet. Alle steder er oppdiktet, og ligger til havs. Laget av lag-plass.mjs, og forklart i les-meg.md.';
fs.writeFileSync(new URL('./plass.json', import.meta.url), `{"om":${JSON.stringify(om)},\n"steder":[\n${ut.map(q => JSON.stringify(q)).join(',\n')}\n]}\n`);
for (const { navn, g, punkter } of ut) {
  const feil = punkter.map(([lon, lat, x, y]) => { const o = (lon * 1e7 - g[0]) / 1e4, a = (lat * 1e7 - g[1]) / 1e4, f = i => (g[i] + g[i + 1] * o + g[i + 2] * a + g[i + 3] * o * a + g[i + 4] * o * o) / 10; return Math.hypot(f(2) - x, f(7) - y); });
  console.log(`${navn}: ${punkter.length} punkter, bommer med ${(Math.max(...feil) * 100).toFixed(1)} cm på det meste`);
}
