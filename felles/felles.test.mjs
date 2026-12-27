// Prøver det appene deler: broen, lydene, ordene, sporene og prøveskogen.   node --test felles/felles.test.mjs
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { alle, lik } from './lyd/lag-lyd.mjs';

const les = fil => fs.readFileSync(new URL(fil, import.meta.url), 'utf8');
const bro = JSON.parse(les('bro/bro.json')), avtale = les('bro/bro.md'), prove = les('bro/prove/prove.js');

test('hvert kall har et eksempel med spørsmål og svar som hører sammen', () => {
  for (const { hva, send, svar, nei = [], valgfritt = [] } of bro.kall) {
    assert.equal(send.hva, hva);
    assert.equal(send.v, 1);
    assert.deepEqual([svar.v, svar.id, svar.ok], [1, send.id, true], hva);
    assert.ok('data' in svar, hva);
    for (const feil of nei) assert.ok(bro.ord.feil.includes(feil), `${hva}: ${feil}`);
    for (const felt of valgfritt) assert.equal(typeof felt, 'string');
  }
  assert.equal(bro.nei.ok, false);
});

test('avtalen forklarer hvert kall, hver beskjed og hvert ord', () => {
  for (const hva of [...bro.kall, ...bro.fra].map(kall => kall.hva)) assert.ok(avtale.includes(`\`${hva}\``), `${hva} mangler i bro.md`);
  for (const gruppe of ['feil', 'gps', 'innstillinger', 'posisjon', 'varsler', 'lyd']) for (const ord of bro.ord[gruppe]) assert.ok(avtale.includes(ord), `${ord} mangler i bro.md`);
  const { kan } = bro.kall[0].svar.data;
  for (const { hva } of bro.kall) assert.ok(hva.startsWith('app.') || kan[hva.split('.')[0]], `${hva} hører ikke til noe i kan`);
});

test('prøvesiden gjør alle kallene', () => {
  for (const { hva } of bro.kall) assert.ok(prove.includes(`'${hva}'`), hva);
});

test('løypa i eksemplet følger formatet', () => {
  const { pakke } = bro.kall.find(kall => kall.hva === 'lop.start').send.data, format = les('pakke/format.md');
  for (const felt of Object.keys(pakke)) assert.ok(new RegExp(`^\\| .*\`${felt}\`.*\\|`, 'm').test(format), `${felt} mangler i format.md`);
  assert.equal(pakke.g.length, 12);
  assert.deepEqual(Object.keys(pakke.r).sort(), Object.keys(JSON.parse(les('fasit/regler.json'))).sort());
  assert.deepEqual([pakke.p[0][0], pakke.p.at(-1)[0]], [0, 2]);
  for (const [, , x, y] of pakke.p) assert.ok(x > 0 && y > 0 && x < pakke.s[0] && y < pakke.s[1]);
});

test('lydfilene er laget av tallene i bro.json', () => {
  const filer = alle();
  assert.equal(filer.length, bro.ord.lyd.length);
  for (const [fil, innhold] of filer) assert.ok(lik(fs.readFileSync(fil), innhold), `${fil.pathname} er ikke slik lag-lyd.mjs lager den`);
});

test('ordene er korte, og feltene i klammer er forklart', () => {
  const ord = JSON.parse(les('tekster/nb.json')), forklart = les('tekster/les-meg.md');
  for (const [navn, tekst] of Object.entries(ord)) {
    assert.match(navn, /^[a-z][a-z_]*$/, 'Android bruker navnet, og det kan bare ha små bokstaver');
    assert.ok(tekst.length <= 110, `${navn} er for lang`);
    for (const [felt] of tekst.matchAll(/\{\w+\}/g)) assert.ok(forklart.includes(felt), `${navn}: ${felt} er ikke forklart`);
  }
});

test('sporene er like dem lag-spor.mjs lager, og går gjennom postene i løypa', () => {
  const { lop } = JSON.parse(les('spor/lop.json')), { g, p } = bro.kall.find(kall => kall.hva === 'lop.start').send.data.pakke;
  for (const { navn, punkter, svar } of lop) {
    assert.ok(punkter.every(([ms], nr) => ms === nr * 1000), navn);
    const steder = punkter.map(([, lon, lat]) => {
      const o = (lon * 1e7 - g[0]) / 1e4, a = (lat * 1e7 - g[1]) / 1e4;
      return [2, 7].map(i => g[i] + g[i + 1] * o + g[i + 2] * a + g[i + 3] * o * a + g[i + 4] * o * o);
    });
    for (const [, i] of svar) assert.ok(steder.some(([x, y]) => Math.hypot(x - p[i][2], y - p[i][3]) < 40), `${navn}: går ikke innom ${i}`);
  }
});

test('prøveskogen er en hel pakke, og sier hvem som har laget den', () => {
  const fil = fs.readFileSync(new URL('pakke/prove.okk', import.meta.url));
  assert.equal(fil.toString('latin1', 0, 4), 'OKK1');
  const slutt = 8 + fil.readUInt32BE(4), pakke = JSON.parse(fil.toString('utf8', 8, slutt));
  assert.equal(slutt + pakke.b.flatMap(bilde => bilde.l).reduce((sum, n) => sum + n, 0), fil.length);
  assert.ok(pakke.om.some(linje => linje.includes('Laget med O-map maker av Sondre Strømberg')));
  assert.ok(pakke.om.some(linje => linje.includes('©')));
});

test('Trygg trening: kallene og svarene er forklart, og har de samme feltene overalt', () => {
  const trygg = JSON.parse(les('trygg/bro.json')), tjener = JSON.parse(les('trygg/tjener.json')), om = les('trygg/les-meg.md'), side = les('bro/prove/trygg.js') + les('bro/prove/lop.js');
  const felt = Object.keys(trygg.kall[0].svar.data);
  for (const { hva, send, svar, nei = [] } of trygg.kall) {
    assert.deepEqual([send.hva, send.v, svar.v, svar.id, svar.ok], [hva, 1, 1, send.id, true]);
    if (hva === 'trygg.stille') assert.equal(svar.data, null); else assert.deepEqual(Object.keys(svar.data), felt, hva);
    for (const navn of [hva, ...nei, ...felt]) assert.ok(om.includes(`\`${navn}\``), `${navn} mangler i les-meg.md`);
    if (svar.data) for (const [navn, lov] of Object.entries(trygg.ord)) assert.ok(svar.data[navn] === null || lov.includes(svar.data[navn]), `${hva}: ${navn}`);
    assert.ok(side.includes(`'${hva}'`), hva);
  }
  const send = tjener.kall.filter(k => k.kall === 'POST /t/send');
  for (const { navn, inn, status, svar } of send) {
    assert.equal(Object.keys(inn).sort().join(), 'b,g,h,ko,n,naa,p', navn);
    if (status === 200) assert.equal(svar.fikk, inn.n, navn);
    for (const [tid, bredde, lengde, feil] of inn.p) assert.ok(tid <= inn.naa && Math.abs(bredde) <= 90 && Math.abs(lengde) <= 180 && Number.isInteger(feil), navn);
  }
});

test('Trygg trening: tekstene sier aldri at det går bra med et barn, og «Sendt» står bare ett sted', () => {
  const tekster = Object.entries(JSON.parse(les('tekster/nb.json'))).filter(([navn]) => navn.startsWith('trygg_'));
  for (const [navn, tekst] of tekster) assert.doesNotMatch(tekst, /\bok(ay|ei)?\b|alt bra|postflagg|fløyt|år gammel|alder/i, navn);
  assert.deepEqual(tekster.filter(([, tekst]) => tekst.startsWith('Sendt')).map(([navn]) => navn), ['trygg_hjelp_sendt']);
});
