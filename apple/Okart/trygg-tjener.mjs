// Liksom-tjeneren til Trygg trening, på en Mac hos GitHub. Appen i simulatoren bruker den som om den var den ekte, med https. Prøvene er treneren, og styrer den med /prove/<hva>.
//   node apple/Okart/trygg-tjener.mjs <sertifikat> <nøkkel>
import fs from 'node:fs';
import https from 'node:https';
import { Tjener } from '../../android/prov/trygg-tjener.mjs';

const [sertifikat, nokkel] = process.argv.slice(2), t = new Tjener();
let nede = false;
const gjor = {
  nullstill() { t.nullstill(); Object.assign(t, { paa: true, taus: false }); nede = false; },
  av() { t.paa = false; }, nede() { nede = true; }, taus() { t.taus = true; }, oppe() { nede = false; t.taus = false; },
  koble() { t.koblet = true; }, inne() { t.inne = true; }, ute() { t.inne = false; }, nei() { t.slutt = 'nei'; },
  kommer() { t.jegGaar(); }, ferdig() { t.ferdigMedHjelpen(); }, tom() { t.steder.clear(); t.meldinger.length = 0; }, stand() {},
};
https.createServer({ cert: fs.readFileSync(sertifikat), key: fs.readFileSync(nokkel) }, (be, svar) => {
  const hva = be.url.split('/prove/')[1];
  if (!hva) return nede ? be.socket.destroy() : t.kall(be, svar);
  if (hva !== 'stand') console.log(new Date().toISOString().slice(11, 19), hva);
  const kjent = Object.hasOwn(gjor, hva);
  if (kjent) gjor[hva]();
  const siste = t.meldinger.at(-1);
  svar.writeHead(kjent ? 200 : 404, { 'Content-Type': 'application/json' }).end(JSON.stringify({
    meldinger: t.meldinger.length, steder: t.steder.size, medSteder: t.meldinger.filter(m => m.p.length).length, hull: t.hull()[0] ?? 0, lange: t.hull().filter(h => h > 12_000).length, feil: t.feil.length,
    numre: t.meldinger.map(m => m.n), ko: siste?.ko ?? 0, gps: siste?.g ?? '', hjelp: t.hjelp ? 1 : 0, fremtid: [...t.steder.keys()].filter(v => v > Date.now() + 2000).length,
  }));
  if (t.feil.length) console.log('FEIL', t.feil.at(-1));
}).listen(8766, '127.0.0.1', () => console.log('Klar'));
