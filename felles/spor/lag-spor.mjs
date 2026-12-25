// Lager lop.json: oppdiktede GPS-spor til emulatoren og simulatoren. De følger prøveløypa i felles/bro/bro.json, som ligger til havs.
// node felles/spor/lag-spor.mjs
import fs from 'node:fs';

const { kall } = JSON.parse(fs.readFileSync(new URL('../bro/bro.json', import.meta.url), 'utf8'));
const { g, p } = kall.find(k => k.hva === 'lop.start').send.data.pakke;
const FART = 3; // meter i sekundet
const FEIL = 5; // meter, slik telefonen melder den

/** Plassen i utsnittet, i desimeter, for et sted o og a tusendels grader fra stedet g regner fra. Formelen står i felles/plass/les-meg.md. */
const plass = (o, a) => [2, 7].map(i => g[i] + g[i + 1] * o + g[i + 2] * a + g[i + 3] * o * a + g[i + 4] * o * o);

/** Den andre veien, fra plass til grader: gjett, se hvor mye det bommer, og rett. Tre runder holder. */
function grader(x, y) {
  let o = 0, a = 0;
  for (let runde = 0; runde < 3; runde++) {
    const [u, v] = plass(o, a), vekk = x - u, ned = y - v, nevner = g[3] * g[9] - g[4] * g[8];
    o += (vekk * g[9] - ned * g[4]) / nevner;
    a += (ned * g[3] - vekk * g[8]) / nevner;
  }
  return [(g[0] + o * 1e4) / 1e7, (g[1] + a * 1e4) / 1e7];
}

/** Ett punkt i sekundet gjennom stedene i rekken. Løperen svinger litt, og blir stående noen sekunder ved hvert sted. */
function spor(rekke, vent = 6) {
  const punkter = [];
  const legg = (x, y) => {
    const nr = punkter.length, skjev = [Math.sin(nr / 9) * 25, Math.cos(nr / 13) * 25]; // GPS-en bommer med opptil 2,5 meter hver vei
    const [lon, lat] = grader(x + skjev[0], y + skjev[1]);
    punkter.push([nr * 1000, Number(lon.toFixed(7)), Number(lat.toFixed(7)), FEIL]);
  };
  rekke.forEach((til, nr) => {
    const [, , x, y] = p[til];
    if (nr) {
      const [, , x0, y0] = p[rekke[nr - 1]], steg = Math.ceil(Math.hypot(x - x0, y - y0) / 10 / FART);
      for (let i = 1; i < steg; i++) {
        const del = i / steg, bue = Math.sin(Math.PI * del) * 40;
        legg(x0 + (x - x0) * del + bue, y0 + (y - y0) * del - bue);
      }
    }
    for (let i = 0; i < vent; i++) legg(x, y);
  });
  return punkter;
}

const LOP = [
  { navn: 'hele løypa i riktig rekkefølge', rekke: [0, 1, 2, 3, 4], svar: [['post', 1], ['post', 2], ['post', 3], ['mål', 4]] },
  { navn: 'post 2 før post 1', rekke: [0, 2, 1, 2, 3, 4], svar: [['annen', 2], ['post', 1], ['post', 2], ['post', 3], ['mål', 4]] },
];
const om = 'Oppdiktede GPS-spor til havs, for prøveløypa i felles/bro/bro.json. Laget av lag-spor.mjs, og forklart i les-meg.md.';
const linjer = LOP.map(({ navn, rekke, svar }) => `{"navn":${JSON.stringify(navn)},"svar":${JSON.stringify(svar)},\n"punkter":${JSON.stringify(spor(rekke))}}`);
fs.writeFileSync(new URL('./lop.json', import.meta.url), `{"om":${JSON.stringify(om)},\n"lop":[\n${linjer.join(',\n')}\n]}\n`);
for (const { navn, rekke } of LOP) console.log(`${navn}: ${spor(rekke).length} sekunder`);
